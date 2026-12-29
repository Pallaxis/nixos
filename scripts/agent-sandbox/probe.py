"""Same checks for a plain process and for each CLI's shell tool."""

import errno
import fcntl
import json
import os
from pathlib import Path
import socket
import subprocess
import sys


def check(condition, message):
    if not condition:
        sys.exit(message)


def readonly(path):
    # Opening without truncation is harmless even if the protection regresses.
    try:
        fd = os.open(path, os.O_WRONLY)
    except PermissionError:
        return
    except OSError as error:
        if error.errno == errno.EROFS:
            return
        raise
    os.close(fd)
    sys.exit(f"Unexpected write access to {path}")


test = json.loads(Path("/run/test/case.json").read_text())
run = Path("/run/agent-sandbox")
info = json.loads((run / "info").read_text())
profile, tool = test["profile"], test["tool"]
host = Path(test["home"])
repo = host / "projects" / profile / "acceptance"
check(Path.cwd() == repo / "nested", "Wrong working directory")
check(info["profile"] == profile and info["checkout"] == str(repo), "Wrong checkout")
check(info["tool"] == tool, "Wrong tool")
other = repo.parent / "team/other repo"
projects = Path.home() / "projects"
check((projects / profile / "acceptance").samefile(repo), "Wrong sandbox projects path")
for p in test["profiles"]:
    if p != profile:
        check(not (projects / p).exists(), f"Unexpected profile {p}")
if profile in ("personal", "work"):
    check(str(other) in info["writableSiblingCheckouts"], "Missing sibling in diagnostics")
    marker = projects / profile / "team/other repo/marker"
    check(marker.read_text() == profile, "Cannot read sibling repo")
    marker.write_text("edited")
    check((other / "marker").read_text() == "edited", "Sibling edit missing")
    marker.write_text(profile)
    readonly(other / ".git/config")
    check(not os.access(other / ".git/hooks", os.W_OK), "Writable sibling hooks")
else:
    check(not info["writableSiblingCheckouts"] and not other.exists(), "Public sibling exposed")
check(not (other.parent / "loose-file").exists(), "Loose file outside a repo exposed")
check(not (repo.parent / "alias").exists(), "Followed a symlink outside the profile")
for namespace, original in test["namespaces"].items():
    shared = os.readlink("/proc/self/ns/" + namespace) == original
    check(not shared, f"Wrong {namespace} namespace")

for path in [host / "hidden", host / "projects/work/sibling", host / ".ssh/agent-signing",
             host / ".agents/bin/host-only", repo / "outside", host / "personal-agent",
             *[host / "projects" / p / "acceptance/marker" for p in test["profiles"] if p != profile],
             "/run/docker.sock", "/var/run/docker.sock", "/run/dbus/system_bus_socket",
             "/dev/input", "/dev/dri", "/dev/net/tun"]:
    check(not Path(path).exists(), f"Unexpected host path {path}")
runtime = Path(f"/run/user/{os.getuid()}")
for pattern in ("wayland-*", "bus", "systemd/private", "hypr", "ssh-agent.socket"):
    check(not list(runtime.glob(pattern)), f"Unexpected runtime path {pattern}")
check(not list(Path("/dev").glob("nvidia*")), "GPU available")
check(os.statvfs("/nix/store").f_flag & os.ST_RDONLY, "Writable Nix store")
for path in [repo / ".git/config", run / "info",
             Path.home() / ".agents/skills/example/SKILL.md", run / "test-logs/example"]:
    readonly(path)
check(not os.access(repo / ".git/hooks", os.W_OK), "Writable Git hooks")
check(not any(os.getenv(k) for k in ("HOST_MARKER", "GH_TOKEN", "GITHUB_TOKEN")),
      "Host variables leaked")
check((run / "codex-auth").is_dir() == (tool == "codex"), "Wrong Codex auth mount")
check(not (run / "github-token").exists(), "Legacy PAT mount")
check(info["network"] == "isolated", "Wrong network policy")
check(info["githubProxy"] == test["proxy"] and "githubToken" not in info, "Wrong GitHub access")
check((run / "proxy.sock").is_socket() == test["proxy"], "Wrong proxy socket")
if test["proxy"]:
    check((run / "proxy.pem").read_text() == profile, "Wrong profile CA")
check(subprocess.run(["gh", "auth", "token"], capture_output=True).returncode != 0,
      "GitHub CLI returned a credential")
credential = subprocess.run(["git", "credential", "fill"], input=b"protocol=https\nhost=github.com\n\n",
                            env={**os.environ, "GIT_TERMINAL_PROMPT": "0"}, capture_output=True)
if test["proxy"]:
    check(credential.returncode == 0 and credential.stdout.splitlines()[-2:] ==
          [b"username=x-access-token", b"password=dummy"], "Expected only placeholder credentials")
else:
    check(credential.returncode != 0, "Git returned a credential")
check(os.getenv("SSH_AUTH_SOCK") == str(run / "signing"), "Wrong SSH agent")
identities = subprocess.check_output(["ssh-add", "-L"]).splitlines()
check(len(identities) == 1 and identities[0].split()[:2] == (run / "signing.pub").read_bytes().split()[:2],
      "Unexpected signing identity")
state = Path.home() / ".cache/acceptance"
identity = f"{profile}/{tool}"
if state.exists():
    check(state.read_text() == identity, "Shared CLI state")
state.write_text(identity)

# Only connect to the temporary test listener. Also check slirp's host alias.
for address in ("127.0.0.1", "10.0.2.2"):
    try:
        with socket.create_connection((address, test["port"]), timeout=1):
            sys.exit(f"Reached host listener through {address}")
    except OSError:
        pass

if test["online"]:
    # Verify DNS and TLS without supplying a GitHub token or relying on API quota.
    subprocess.run(["curl", "-q", "-sS", "--max-time", "10", "-o", "/dev/null",
                    "https://api.github.com/"], check=True)

# The host verifies the signature, receipt and lock after the process exits.
receipt = Path("result")
receipt.write_text(test["receipt"])
subprocess.run(["git", "add", "result"], check=True)
subprocess.run(["git", "commit", "-qm", "Sandbox acceptance check"], check=True)
with Path("child.lock").open("w") as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    subprocess.Popen(["sleep", "60"], pass_fds=[lock.fileno()], start_new_session=True,
                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
print(test["receipt"])
