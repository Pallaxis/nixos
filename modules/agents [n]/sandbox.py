"""Build the Bubblewrap command on the host. Never run a CLI as a fallback."""

import base64
from contextlib import ExitStack
import hashlib
import html
import json
import os
from pathlib import Path
import re
import select
import signal
import socket
import stat
import subprocess
import sys
import tempfile
import threading
import time
from urllib.parse import urlsplit

RUN = Path("/run/agent-sandbox")
HOME = Path("/home/agent")
DAEMON = Path("/nix/var/nix/daemon-socket/socket")


PROXY_GIT_CONFIG = r"""
[http "https://github.com/"]
    proxy = http://127.0.0.1:18080
    sslCAInfo = /run/agent-sandbox/proxy.pem
[credential "https://github.com"]
    helper =
    helper = "!f() { if [ \"$1\" = get ]; then echo username=x-access-token; echo password=dummy; fi; }; f"
"""


def require(condition, message):
    if not condition:
        raise ValueError(message)


def mount_points():
    for line in Path("/proc/self/mountinfo").read_text().splitlines():
        target = re.sub(r"\\([0-7]{3})", lambda m: chr(int(m[1], 8)), line.split()[4])
        yield Path(target)


def check_mounts(root, mounts):
    for target in mounts:
        require(not target.is_relative_to(root), f"Unexpected mount at {target}")


def discover(cfg, mounts):
    cwd = Path.cwd()
    projects = Path(cfg["homeDirectory"]) / "projects"
    error = "Start inside a Git checkout under ~/projects/{personal,work,public}."
    require(cwd.is_relative_to(projects), error)
    parts = cwd.relative_to(projects).parts
    require(len(parts) >= 2 and parts[0] in cfg["profiles"], error)
    profile = projects / parts[0]
    root = cwd
    while root != profile and not os.path.lexists(root / ".git"):
        root = root.parent
    require(root != profile and ".git" not in cwd.parts, error)
    directory, common = git_layout(cfg, profile, root, mounts)
    protected = protected_paths(cfg, root, directory, common)
    return root, root.relative_to(projects), directory, common, protected


def git(cfg, root, *args):
    # Never inherit GIT_DIR, GIT_WORK_TREE, config overrides or host helpers.
    return subprocess.check_output(
        [cfg["git"], *args], cwd=root, text=True, stderr=subprocess.PIPE,
        env={"GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null"},
    ).removesuffix("\n")


def git_layout(cfg, profile, root, mounts):
    marker = root / ".git"
    require(not marker.is_symlink(), "Refusing a symlinked .git")
    check_mounts(root, mounts)

    top, directory, common = map(Path, git(cfg, root,
        "rev-parse", "--path-format=absolute", "--show-toplevel",
        "--absolute-git-dir", "--git-common-dir",
    ).splitlines())
    require(top == root, "Git worktree disagrees with the physical checkout")
    if marker.is_file():
        require(
            common.name == ".git" and common.parent != profile
            and common.is_relative_to(profile) and common.resolve(strict=True) == common
            and directory.parent == common / "worktrees"
            and directory.resolve(strict=True) == directory
            and (directory / "gitdir").read_text().strip() == str(marker)
            and not (directory / "gitdir").is_symlink()
            and not (directory / "commondir").is_symlink()
            and not root.is_relative_to(common.parent)
            and not common.is_relative_to(root),
            "Expected a linked worktree with a matching main checkout in the same profile",
        )
        check_mounts(common, mounts)
    else:
        require(marker.is_dir() and marker == directory == common, "Invalid .git directory")
    return directory, common


def sibling_checkouts(cfg, profile, root, mounts):
    # Grouping folders can contain loose files. Bind only actual checkout roots.
    for path, dirs, files in os.walk(profile):
        candidate = Path(path)
        if candidate != profile and (".git" in dirs or ".git" in files):
            dirs.clear()
            if candidate == root:
                continue
            try:
                directory, common = git_layout(cfg, profile, candidate, mounts)
                protected = protected_paths(cfg, candidate, directory, common)
                if (common / "worktrees").is_symlink():
                    continue
            except (OSError, ValueError, subprocess.CalledProcessError):
                # An unsupported checkout must not prevent work in a valid one.
                continue
            yield candidate, (directory, common, protected)
        else:
            dirs[:] = [d for d in dirs if d != ".git" and candidate / d not in mounts]


def protected_paths(cfg, root, directory, common):
    protected = [common / "config", common / "hooks"]
    for path in {common / "config.worktree", directory / "config.worktree"}:
        if os.path.lexists(path):
            protected.append(path)
    for path in protected:
        require(not path.is_symlink(), f"Refusing symlinked Git path {path}")
        if path.name == "hooks":
            require(not path.exists() or path.is_dir(), "Invalid Git hooks directory")
            continue
        require(path.is_file() and path.stat().st_nlink == 1, f"Invalid Git file {path}")
        keys = git(cfg, root, "config", "--no-includes", "--file", str(path), "--name-only", "--list")
        for key in keys.lower().splitlines():
            require(not key.startswith(("include.", "includeif.", "core.hookspath")),
                    f"Unsupported repository setting {key}")
    return protected


PR_LINK = re.compile(r"https://github\.com/[A-Za-z0-9-]+/(?!\.{1,2}/)[A-Za-z0-9_.-]+/pull/[1-9][0-9]*/?")
URL_SOCKET = RUN / "open-url.sock"
IMAGE_DIR = Path("/mnt/data")
IMAGE = re.compile(r"sandbox:/mnt/data/([A-Za-z0-9_-][A-Za-z0-9_. -]{0,200}\.(png|jpg|jpeg|webp|gif|svg))", re.I | re.ASCII)
IMAGE_LIMIT = 16 * 1024 * 1024
CHUNK = 65536


def confirm(cfg, source, label, url):
    result = subprocess.run([
        cfg["notifySend"], "--transient", "--expire-time=30000",
        "--action=default=Open", "--action=deny=Deny", "--",
        f"{html.escape(source)} — Open {html.escape(label)}?",
        "Middle-click to open. Dismiss to deny.\n" + html.escape(url),
    ], stdout=subprocess.PIPE, timeout=32)
    return result.returncode == 0 and result.stdout.strip() == b"default"


def launch_browser(cfg, url):
    return subprocess.run(
        [cfg["xdgOpen"], url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10
    ).returncode == 0


def open_url(cfg, source, url):
    if not re.fullmatch(r"[!-~]{1,4096}", url) or "\\" in url:
        return False
    parsed = urlsplit(url)
    if (parsed.scheme not in ("http", "https") or not parsed.hostname
            or parsed.username is not None or parsed.port == 0
            or not re.fullmatch(r"[a-z0-9_.:-]+", parsed.hostname)):
        return False
    if not PR_LINK.fullmatch(url) and not confirm(cfg, source, parsed.hostname, url):
        return False
    return launch_browser(cfg, url)


def preview_image(cfg, source, match, client, directory):
    # Only the sandbox resolves the file. Treat every packet as untrusted.
    data = bytearray()
    deadline = time.monotonic() + 5
    while True:
        require(time.monotonic() < deadline, "Image transfer timed out")
        packet = client.recv(CHUNK + 1)
        if not packet:
            break
        require(len(packet) <= CHUNK and len(data) + len(packet) <= IMAGE_LIMIT, "Image too large")
        data.extend(packet)
    if not data or not confirm(cfg, source, match[1], match[0]):
        return False
    ext = match[2].lower()
    mime = {"svg": "svg+xml", "jpg": "jpeg"}.get(ext, ext)
    # Keep SVG in an image context. Never open sandbox markup as a document.
    with tempfile.NamedTemporaryFile(dir=directory, suffix=".html", delete=False) as page:
        page.write(f"""<!doctype html><meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:">
<title>{html.escape(match[1])}</title>
<img src="data:image/{mime};base64,""".encode())
        page.write(base64.b64encode(data))
        page.write(b'">')
    return launch_browser(cfg, Path(page.name).as_uri())


def serve_urls(listener, cfg, source, directory):
    while True:
        try:
            client, _ = listener.accept()
        except OSError:
            return
        with client:
            try:
                client.settimeout(2)
                url = client.recv(4097).decode("ascii")
                image = IMAGE.fullmatch(url)
                if image:
                    allowed = preview_image(cfg, source, image, client, directory)
                else:
                    allowed = open_url(cfg, source, url)
                client.sendall(b"ok" if allowed else b"denied")
            except (OSError, ValueError, subprocess.TimeoutExpired):
                pass
        time.sleep(1)


def request_url(argv):
    if len(argv) != 1:
        sys.exit("Usage: open-url URL")
    with socket.socket(socket.AF_UNIX, socket.SOCK_SEQPACKET) as client:
        client.settimeout(45)
        client.connect(str(URL_SOCKET))
        image = IMAGE.fullmatch(argv[0])
        if argv[0].startswith("sandbox:") and not image:
            sys.exit("Expected a PNG, JPEG, GIF, WebP or SVG directly under sandbox:/mnt/data/")
        client.sendall(argv[0].encode())
        if image:
            fd = os.open(IMAGE_DIR / image[1], os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
            with os.fdopen(fd, "rb") as file:
                require(stat.S_ISREG(os.fstat(fd).st_mode), "Expected a regular image file")
                data = file.read(IMAGE_LIMIT + 1)
            require(0 < len(data) <= IMAGE_LIMIT, "Expected a nonempty image up to 16 MiB")
            for offset in range(0, len(data), CHUNK):
                client.sendall(data[offset:offset + CHUNK])
            client.shutdown(socket.SHUT_WR)
        if client.recv(16) != b"ok":
            sys.exit("Link denied or browser unavailable.")


def run_sandbox(cfg, args, env, fds, isolated, source=None):
    # Hold the child until slirp reports a configured tap. Closing the exit
    # pipe tears down slirp even when the supervisor dies.
    with ExitStack() as stack:
        if source is not None:
            # A private socket per launch fixes the source label on the host.
            directory = stack.enter_context(tempfile.TemporaryDirectory(dir=env["XDG_RUNTIME_DIR"]))
            path = str(Path(directory) / "url")
            listener = stack.enter_context(socket.socket(socket.AF_UNIX, socket.SOCK_SEQPACKET))
            listener.bind(path)
            listener.listen(1)
            args[1:1] = ["--ro-bind", path, URL_SOCKET]
            threading.Thread(target=serve_urls, args=(listener, cfg, source, directory), daemon=True).start()

        def pipe():
            reader, writer = os.pipe()
            return (stack.enter_context(os.fdopen(reader, "rb", buffering=0)),
                    stack.enter_context(os.fdopen(writer, "wb", buffering=0)))

        status, report = pipe()
        args[1:1] = ["--info-fd", str(report.fileno())]
        inherited = [*fds, report.fileno()]
        if isolated:
            # EOF on --block-fd would also release the child on failure.
            # Supply the exec script only once the network is ready.
            gate, release = pipe()
            args[1:1] = ["--unshare-net", "--ro-bind-data", str(gate.fileno()), RUN / "start"]
            index = args.index("--") + 1
            args[index:index] = [cfg["shell"], RUN / "start"]
            inherited.append(gate.fileno())
        child = subprocess.Popen(args, env=env, pass_fds=inherited)
        report.close()
        if isolated:
            gate.close()
        try:
            pid = json.load(status)["child-pid"]
            # --new-session makes Bubblewrap's child the leader of a separate
            # process group. The terminal only signals the launcher's group.
            def resize(signum, frame):
                try:
                    os.killpg(pid, signum)
                except ProcessLookupError:
                    pass  # The group is starting up or has already exited.

            previous = signal.signal(signal.SIGWINCH, resize)
            stack.callback(signal.signal, signal.SIGWINCH, previous)
            if not isolated:
                return child.wait()

            ready, notify = pipe()
            stop, lifetime = pipe()
            with subprocess.Popen([
                cfg["slirp"], "--configure", "--disable-host-loopback",
                f"--ready-fd={notify.fileno()}", f"--exit-fd={stop.fileno()}",
                str(pid), "tap0",
            ], env=env, pass_fds=[notify.fileno(), stop.fileno()],
                stdout=subprocess.DEVNULL) as network:
                notify.close()
                stop.close()
                try:
                    require(select.select([ready], [], [], 10)[0] and ready.read(1),
                            "Could not start isolated networking. Check /dev/net/tun.")
                    release.write(b'exec "$@"\n')
                    release.close()
                    return child.wait()
                finally:
                    lifetime.close()
                    if child.poll() is None:
                        network.terminate()
        finally:
            if child.poll() is None:
                child.kill()
                child.wait()


def raven_access(cfg, project, runtime, mounts, args, env, info):
    if project.parts[0] != "public" or str(project) != cfg.get("ravenCheckout"):
        return

    # Only the selected compositor socket, never the host runtime directory.
    display = os.environ.get("WAYLAND_DISPLAY")
    if display:
        source = runtime / display
        if (source.parent == runtime and re.fullmatch(r"wayland-[0-9]+", source.name)
                and not source.is_symlink() and source.is_socket() and source.stat().st_uid == os.getuid()):
            args += ["--ro-bind", source, runtime / "wayland-0"]
            env["WAYLAND_DISPLAY"] = "wayland-0"
            info["wayland"] = True

    # Render nodes and NVIDIA userspace devices only. Do not expose KMS cards or input.
    devices = [*Path("/dev/dri").glob("renderD[0-9]*"), *Path("/dev").glob("nvidia[0-9]*")]
    devices = [node for node in devices if re.fullmatch(r"(renderD|nvidia)[0-9]+", node.name)
               and node.is_char_device() and not node.is_symlink()]
    if devices and Path("/run/opengl-driver").is_dir():
        for node in devices:
            args += ["--dev-bind", node, node]
        if any(node.name.startswith("nvidia") for node in devices):
            for node in ("/dev/nvidiactl", "/dev/nvidia-modeset", "/dev/nvidia-uvm"):
                if Path(node).is_char_device():
                    args += ["--dev-bind", node, node]
        for path in ("/run/opengl-driver", "/run/opengl-driver-32", "/sys/devices",
                     "/sys/dev/char", "/sys/class/drm", "/sys/bus/pci", "/sys/module/nvidia"):
            args += ["--ro-bind-try", path, path]
        env["VULKANINFO"] = cfg["vulkaninfo"]
        info["gpu"] = True

    host = Path(cfg["homeDirectory"])
    prefix = host / ".local/share/raven/shadow-warrior-2"
    if prefix.is_dir():
        require(prefix.resolve() == prefix, "Unexpected Raven prefix symlink")
        check_mounts(prefix, mounts)
        args += ["--overlay-src", prefix, "--tmp-overlay", "/prefix"]
        env["RAVEN_PREFIX"] = "/prefix"
    fhs = host / ".local/opt/raven-nightly/nixos-env/bin/raven-fhs"
    if fhs.is_file():
        resolved = fhs.resolve(strict=True)
        if resolved.is_relative_to("/nix/store"):
            env["RAVEN_FHS"] = str(resolved)
        elif resolved == fhs:
            args += ["--ro-bind", fhs, RUN / "raven-fhs"]
            env["RAVEN_FHS"] = str(RUN / "raven-fhs")


def launch(cfg, tool, argv):
    mounts = set(mount_points())
    root, project, gitdir, common, protected = discover(cfg, mounts)
    profile = project.parts[0]
    host = Path(cfg["homeDirectory"])
    siblings = {}
    if profile in ("personal", "work"):
        siblings = dict(sorted(sibling_checkouts(cfg, host / "projects" / profile, root, mounts)))
    uid = os.getuid()
    runtime = Path(f"/run/user/{uid}")
    state = Path(cfg["state"]) / profile / tool
    if profile == "public":
        state = state / hashlib.sha256(os.fsencode(root)).hexdigest()
    state.mkdir(mode=0o700, parents=True, exist_ok=True)
    require(state.resolve() == state, "Unexpected sandbox state symlink")
    check_mounts(state, mounts)
    signing = Path(cfg["signingSocket"].replace("%r", str(runtime)))
    public = host / ".ssh/agent-signing.pub"
    signing_missing = []
    if not signing.is_socket():
        signing_missing.append("agent-socket")
    if not public.is_file():
        signing_missing.append("public-key")
    signed = not signing_missing
    extras = cfg["extraMounts"].get(str(project), [])
    proxy = profile in cfg.get("proxyProfiles", [])
    info = {
        "project": str(project), "checkout": str(root), "profile": profile, "tool": tool,
        "gitCommonDir": str(common), "writableSiblingCheckouts": list(map(str, siblings)),
        "network": "isolated", "nixDaemon": True,
        "signingMissing": signing_missing,
        "signingSocket": signed, "githubProxy": False, "wayland": False, "gpu": False,
        "extraMounts": [{"target": m["target"], "readOnly": m.get("readOnly", True)} for m in extras],
    }
    env = {
        "HOME": str(HOME), "USER": cfg["username"], "LOGNAME": cfg["username"],
        "PATH": cfg["path"], "SHELL": cfg["shell"], "LANG": "C.UTF-8",
        "BROWSER": "open-url",
        "TERM": os.environ.get("TERM", "xterm-256color"), "XDG_RUNTIME_DIR": str(runtime),
        "GIT_CONFIG_GLOBAL": "/dev/null", "GH_CONFIG_DIR": "/tmp/gh",
        "NIX_REMOTE": "daemon", "NIX_PATH": "nixpkgs=" + cfg["nixpkgs"],
        "NIX_SSL_CERT_FILE": "/etc/ssl/certs/ca-bundle.crt",
        # Copilot supplies SSL_CERT_DIR, but curl needs the CA bundle file.
        "SSL_CERT_FILE": "/etc/ssl/certs/ca-bundle.crt",
    }
    # tmux-256color alone doesn't advertise 24-bit colour to the TUI.
    if os.environ.get("COLORTERM") in ("truecolor", "24bit"):
        env["COLORTERM"] = os.environ["COLORTERM"]
    args = [
        cfg["bwrap"], "--die-with-parent", "--new-session", "--unshare-user",
        "--unshare-pid", "--unshare-ipc", "--unshare-uts", "--cap-drop", "ALL",
        "--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp",
        "--perms", "0700", "--dir", runtime, "--dir", HOME,
        "--ro-bind", "/nix/store", "/nix/store", "--ro-bind", DAEMON, DAEMON,
        "--ro-bind", "/run/current-system/sw", "/run/current-system/sw",
        "--symlink", cfg["shell"], "/bin/sh",
        "--symlink", "/run/current-system/sw/bin/env", "/usr/bin/env",
        "--ro-bind", cfg["gitConfig"], "/etc/gitconfig",
    ]
    raven_access(cfg, project, runtime, mounts, args, env, info)
    if proxy:
        env["PATH"] = cfg["proxyPath"]
        env["GIT_CONFIG_GLOBAL"] = str(RUN / "proxy.gitconfig")
        service = Path(cfg.get("proxyRuntime", runtime)) / f"github-proxy-{profile}"
        with socket.socket(socket.AF_UNIX) as probe:
            probe.settimeout(1)
            available = (service / "public.pem").is_file() and probe.connect_ex(str(service / "socket")) == 0
        if available:
            args += ["--ro-bind", service / "socket", RUN / "proxy.sock",
                     "--ro-bind", service / "public.pem", RUN / "proxy.pem"]
            info["githubProxy"] = True
        else:
            print("GitHub proxy unavailable. Continuing locally.", file=sys.stderr)
    # Bind parent checkouts before any nested checkout or Git protection.
    for sibling in siblings:
        args += ["--bind", sibling, sibling]
    args += ["--bind", root, root, "--chdir", Path.cwd()]
    if host != HOME:
        args += ["--symlink", host / "projects", HOME / "projects"]
    for path in [f"/etc/profiles/per-user/{cfg['username']}", "/etc/ssl/certs/ca-bundle.crt",
                 "/etc/nix/registry.json", "/etc/localtime", "/etc/hosts", "/etc/services"]:
        args += ["--ro-bind", path, path]
    args += ["--symlink", "/etc/ssl/certs/ca-bundle.crt", "/etc/ssl/certs/ca-certificates.crt"]
    # Mount each shared Git directory once, then reopen only the worktree
    # metadata belonging to visible checkouts. Apply protections last.
    layouts = {root: (gitdir, common, protected), **siblings}
    protected = []
    for shared in sorted({layout[1] for layout in layouts.values()}):
        args += ["--bind", shared, shared]
        worktrees = shared / "worktrees"
        require(not worktrees.is_symlink(), "Symlinked worktrees directory")
        if worktrees.is_dir():
            args += ["--ro-bind", worktrees, worktrees]
    for checkout, (directory, shared, paths) in layouts.items():
        protected.extend(paths)
        if directory != shared:
            args += ["--ro-bind", checkout / ".git", checkout / ".git",
                     "--bind", directory, directory]
            if shared.parent not in layouts:
                protected += [shared / name for name in ("HEAD", "index") if (shared / name).exists()]
            protected += [directory / "gitdir", directory / "commondir"]
    protected = list(dict.fromkeys(protected))
    for path in protected:
        require(not path.is_symlink(), f"Refusing symlinked Git path {path}")
        if path.exists():
            args += ["--ro-bind", path, path]
        else:
            args += ["--perms", "0555", "--tmpfs", path, "--remount-ro", path]
    if signed:
        args += ["--ro-bind", signing, RUN / "signing", "--ro-bind", public, RUN / "signing.pub"]
        env["SSH_AUTH_SOCK"] = str(RUN / "signing")
    for mount in extras:
        args += ["--ro-bind" if mount.get("readOnly", True) else "--bind",
                 mount["source"], mount["target"]]

    # Only sandboxed Codex shares login state. Its history stays in the profile.
    if tool == "codex":
        shared = Path(cfg["state"]) / "codex-auth"
        shared.mkdir(mode=0o700, exist_ok=True)
        require(shared.resolve() == shared, "Unexpected Codex auth directory symlink")
        check_mounts(shared, mounts)
        args += ["--bind", shared, RUN / "codex-auth"]

    for subdir in [".config", ".local", ".cache", "." + tool]:
        path = state / subdir
        path.mkdir(mode=0o700, exist_ok=True)
        require(not path.is_symlink(), f"Refusing symlinked state directory {path}")
        args += ["--bind", path, HOME / subdir]
    skills = host / ".agents/skills"
    if skills.is_dir():
        for skill in skills.iterdir():
            source = skill.resolve()
            if source.is_dir() and source.is_relative_to(host / ".agents"):
                args += ["--ro-bind", source, HOME / ".agents/skills" / skill.name]
    instructions = {"codex": ".codex/AGENTS.md", "copilot": ".copilot/copilot-instructions.md",
                    "opencode": ".config/opencode/AGENTS.md"}
    args += ["--ro-bind", cfg["instructions"], HOME / instructions[tool]]
    if tool == "opencode":
        require(not any(a.split("=")[0] in ("--server", "--attach", "--no-standalone",
                                            "--standalone") for a in argv)
                and argv[:1] != ["service"], "OpenCode requires a private sandbox server")
        args += ["--ro-bind", cfg["opencodeConfig"], HOME / ".config/opencode/opencode.json"]
        # Only the TUI and run accept --auto. Local path inspection has no server.
        if cfg["promptFree"]:
            if argv[:1] == ["run"]:
                argv = ["run", "--auto", *argv[1:]]
            elif not argv or argv[0].startswith("-") or Path(argv[0]).is_dir():
                argv = ["--auto", *argv]
        if argv[:2] != ["debug", "paths"]:
            argv = ["--standalone", *argv]
    elif cfg["promptFree"]:
        argv = [{"codex": "--dangerously-bypass-approvals-and-sandbox",
                 "copilot": "--allow-all"}[tool], *argv]

    files = []
    def data(target, text):
        file = tempfile.TemporaryFile()
        file.write(text.encode())
        file.seek(0)
        files.append(file)
        args.extend(["--ro-bind-data", str(file.fileno()), target])

    if proxy:
        data(RUN / "proxy.gitconfig", PROXY_GIT_CONFIG)
    info["protected"] = list(map(str, protected))
    data(RUN / "info", json.dumps(info, indent=2) + "\n")
    data("/etc/passwd", f"{env['USER']}:x:{uid}:{os.getgid()}::{HOME}:{env['SHELL']}\n")
    data("/etc/group", f"users:x:{os.getgid()}:\n")
    data("/etc/nix/nix.conf", "experimental-features = nix-command flakes\n")
    data("/etc/resolv.conf", "nameserver 10.0.2.3\n")
    args += ["--"]
    if proxy:
        args.append(cfg["proxyStart"])
    args += [cfg["commands"][tool], *argv]
    fds = [file.fileno() for file in files]
    # Label only this pane from the host. The sandbox never gets the tmux socket.
    source = f"{tool} ({ascii(str(project))[1:-1]})"
    pane = os.environ.get("TMUX_PANE")
    if not (pane and os.environ.get("TMUX") and sys.stdin.isatty()):
        return run_sandbox(cfg, args, env, fds, True, source)

    def label(*options):
        try:
            subprocess.run([cfg["tmux"], "set-option", "-p", "-t", pane, *options],
                           stderr=subprocess.DEVNULL, timeout=2)
        except (OSError, subprocess.TimeoutExpired):
            pass

    name = profile if tool == "codex" else "".join(c if c.isprintable() else "?" for c in root.name)
    label("@agent_label", f"{name} - {tool}")
    try:
        return run_sandbox(cfg, args, env, fds, True, source)
    finally:
        label("-u", "@agent_label")


if __name__ == "__main__":
    os.umask(0o077)
    try:
        if sys.argv[1] == "open-url":
            sys.exit(request_url(sys.argv[2:]))
        sys.exit(launch(json.loads(Path(sys.argv[1]).read_text()), sys.argv[2], sys.argv[3:]))
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f"agent-sandbox: {error}")
