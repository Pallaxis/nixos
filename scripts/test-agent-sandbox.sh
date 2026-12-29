#!/usr/bin/env bash
# shellcheck disable=SC2016  # Expand probe strings inside the sandbox.
# Run on a NixOS desktop from the flake root. No real credentials are used.
set -euo pipefail
umask 077
root=$(pwd -P)
raw_codex="$(nix eval --raw .#nixosConfigurations.night.pkgs.codex.outPath)/bin/codex"
launcher=$(nix build --no-link --print-out-paths --impure --expr "
  builtins.filter (p: (p.name or \"\") == \"codex\")
    (builtins.getFlake \"git+file://$(pwd -P)\").nixosConfigurations.night.config.home-manager.users.henry.home.packages")
read -r python script settings < <(awk '/^exec / {print $2, $4, $5}' "$launcher/bin/codex")
home=$(mktemp -d)
cleanup() {
    if [[ -S $home/tmux ]]; then tmux -S "$home/tmux" kill-server 2>/dev/null || true; fi
    if [[ -n ${agent_pid-} ]]; then
        kill "$agent_pid" 2>/dev/null || true
        wait "$agent_pid" || true
    fi
    rm -rf -- "$home"
}
trap cleanup EXIT
trap 'echo "FAIL  Acceptance suite stopped at line $LINENO" >&2' ERR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
mkdir -p "$home/.ssh" "$home/logs"
ssh-keygen -q -t ed25519 -N '' -f "$home/.ssh/agent-signing"
export SSH_AUTH_SOCK="$home/signing"
ssh-agent -D -a "$SSH_AUTH_SOCK" > /dev/null 2>&1 &
agent_pid=$!
for _ in {1..50}; do [[ -S $SSH_AUTH_SOCK ]] && break; sleep 0.1; done
ssh-add -q "$home/.ssh/agent-signing"
echo "test $(cat "$home/.ssh/agent-signing.pub")" > "$home/allowed"
jq -e 'has("tokens") | not' "$settings" >/dev/null
jq --arg home "$home" '
  .homeDirectory=$home | .state=($home+"/state") | .signingSocket=($home+"/signing") |
  .proxyProfiles=[] | .promptFree=false |
  .extraMounts={"work/main":[{"source":($home+"/logs"),"target":"/run/agent-sandbox/test-logs"}]}
' "$settings" > "$home/config"
network_mode=online
if [[ ! -c /dev/net/tun ]]; then
    network_mode=offline
    # Simulate the readiness handshake only. Bubblewrap still isolates the network.
    cat > "$home/ready" <<'PY'
#!/usr/bin/env python3
import os, sys
fds = dict(arg.split("=") for arg in sys.argv if "=" in arg)
os.write(int(fds["--ready-fd"]), b"1")
os.read(int(fds["--exit-fd"]), 1)
PY
    chmod +x "$home/ready"
    jq --arg helper "$home/ready" '.slirp=$helper' "$home/config" > "$home/offline"
    mv "$home/offline" "$home/config"
fi
jq '.commands.codex=.shell' "$home/config" > "$home/shell"
# Exercise the packaged launcher's graphics exception without host graphics.
"$python" -IB - "$script" "$home/config" <<'PY'
import json
import os
from pathlib import Path
import runpy
import socket
import subprocess
import sys
import tempfile
from unittest.mock import patch

launcher = runpy.run_path(sys.argv[1])
raven_access = launcher["raven_access"]


def check_proxy_launch():
    # The proxy starts without a desktop runtime directory or browser access.
    args = ["bwrap", "--", "mitmdump"]
    with patch("subprocess.Popen", side_effect=FileNotFoundError("bwrap")) as start:
        try:
            launcher["run_sandbox"]({"shell": "/bin/sh"}, args, {}, [], True)
        except FileNotFoundError:
            pass
        start.assert_called_once()
        assert launcher["URL_SOCKET"] not in start.call_args.args[0]


check_proxy_launch()
print("PASS  Proxy launch without browser access")


def check_images():
    import base64
    import threading
    from urllib.parse import urlsplit

    cfg = {"notifySend": "notify-send", "xdgOpen": "xdg-open"}
    url = "sandbox:/mnt/data/555-A-J.png"
    for invalid in ("../host.png", "file.html", "nested/file.png", "%2e%2e/file.svg"):
        assert not launcher["IMAGE"].fullmatch("sandbox:/mnt/data/" + invalid)
    with tempfile.TemporaryDirectory() as tmp, socket.socket(socket.AF_UNIX, socket.SOCK_SEQPACKET) as listener:
        root = Path(tmp)
        path = root / "url"
        listener.bind(str(path))
        listener.listen()
        data = os.urandom(71569)
        (root / "555-A-J.png").write_bytes(data)
        threading.Thread(target=launcher["serve_urls"], args=(listener, cfg, "codex", tmp), daemon=True).start()
        request = launcher["request_url"]
        with patch.dict(request.__globals__, URL_SOCKET=path, IMAGE_DIR=root), patch("subprocess.run") as run:
            run.return_value.returncode = 0
            run.return_value.stdout = b"deny"
            try:
                request([url])
            except SystemExit:
                pass
            else:
                raise AssertionError("Denied image opened")
            assert run.call_count == 1 and not list(root.glob("*.html"))
            run.return_value.stdout = b"default"
            request([url])
            command, uri = run.call_args.args[0]
            assert command == "xdg-open" and uri.startswith(root.as_uri() + "/")
            page = Path(urlsplit(uri).path).read_bytes()
            assert b"data:image/png;base64," + base64.b64encode(data) in page
            assert b"default-src 'none'" in page


check_images()
print("PASS  Sandbox image approval, path restrictions and multi-packet browser preview")


def check_links():
    cfg = {"notifySend": "notify-send", "xdgOpen": "xdg-open"}
    pr = "https://github.com/example/repo/pull/42"
    with patch("subprocess.run") as run:
        run.return_value.returncode = 0
        run.return_value.stdout = b"deny"
        def request(url):
            run.reset_mock()
            return launcher["open_url"](cfg, "codex", url)

        assert request(pr)
        assert run.call_count == 1 and run.call_args.args[0] == ["xdg-open", pr]
        assert run.call_args.kwargs["stdout"] == subprocess.DEVNULL
        assert run.call_args.kwargs["stderr"] == subprocess.DEVNULL
        for url in ("file:///etc/passwd", "https://github.com@evil.test/", pr + "\n"):
            assert not request(url) and not run.called
        for url in (pr + "?x=1", pr.replace("github.com", "github.com.example"), pr + "/files"):
            assert not request(url) and run.call_count == 1
            assert run.call_args.args[0][0] == "notify-send"
        run.return_value.stdout = b"default\n"
        assert request("https://example.org") and run.call_count == 2


check_links()
print("PASS  Browser link approval policy")


def check(home, cfg):
    cfg["homeDirectory"] = str(home)
    cfg.setdefault("ravenCheckout", "public/raven")
    runtime = home / "runtime"
    runtime.mkdir()
    prefix = home / ".local/share/raven/shadow-warrior-2"
    prefix.mkdir(parents=True)
    save = prefix / "save"
    save.write_text("original")
    fhs = home / ".local/opt/raven-nightly/nixos-env/bin/raven-fhs"
    fhs.parent.mkdir(parents=True)
    fhs.touch()

    def access(project):
        args, env, info = [], {}, {}
        raven_access(cfg, Path(project), runtime, set(), args, env, info)
        return args, env, info

    for project in ("personal/raven", "work/raven", "public/raven-other", "public/raven/sub"):
        assert access(project) == ([], {}, {})

    # Only inspect the command here. Never bind a real GPU during this test.
    fake = [Path("/dev/dri/renderD128"), Path("/dev/nvidia0"), Path("/dev/nvidia0-other")]
    with (patch.object(Path, "glob", side_effect=[fake[:1], fake[1:]]),
          patch.object(Path, "is_char_device", return_value=True),
          patch.object(Path, "is_dir", return_value=True),
          patch.object(Path, "is_symlink", return_value=False)):
        args, env, info = access("public/raven")
        devices = {str(args[i + 1]) for i, flag in enumerate(args) if flag == "--dev-bind"}
        assert devices == {"/dev/dri/renderD128", "/dev/nvidia0", "/dev/nvidiactl",
                           "/dev/nvidia-uvm", "/dev/nvidia-modeset"}
        assert info["gpu"] and env["VULKANINFO"] == cfg["vulkaninfo"]

    with socket.socket(socket.AF_UNIX) as display, patch.object(Path, "is_char_device", return_value=False):
        display.bind(str(runtime / "wayland-1"))
        display.listen()
        os.environ["WAYLAND_DISPLAY"] = str(runtime / "wayland-1")
        mounts, env, info = access("public/raven")
        assert info.get("wayland") and "--dev-bind" not in mounts
        subprocess.run([
            cfg["bwrap"], "--unshare-all", "--die-with-parent", "--dev", "/dev",
            "--ro-bind", "/nix/store", "/nix/store", "--tmpfs", "/tmp", *mounts,
            "--", cfg["shell"], "-euc", """
                test -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY"
                test ! -e "$XDG_RUNTIME_DIR/wayland-1"
                test -f "$RAVEN_FHS"
                test "$( < "$RAVEN_PREFIX/save" )" = original
                echo modified > "$RAVEN_PREFIX/save"
                test "$( < "$RAVEN_PREFIX/save" )" = modified
            """], env=dict(env, XDG_RUNTIME_DIR=str(runtime)), check=True)
        assert save.read_text() == "original"
        (runtime / "wayland-2").symlink_to(runtime / "wayland-1")
        for invalid in ("wayland-2", "bus", "../wayland-1", "/tmp/wayland-1"):
            os.environ["WAYLAND_DISPLAY"] = invalid
            assert "WAYLAND_DISPLAY" not in access("public/raven")[1]


with tempfile.TemporaryDirectory() as tmp:
    check(Path(tmp), json.loads(Path(sys.argv[2]).read_text()))
print("PASS  Raven checkout scope, Wayland socket and disposable game prefix")
PY
timeout 30 "$python" -IB "$root/scripts/agent-sandbox/test_codex_auth.py" "$raw_codex"
probe() { "$python" -I "$script" "$home/shell" codex -euc "$1"; }
refuse() { if "$@" > /dev/null 2>&1; then echo "Unexpected success: $*" >&2; exit 1; fi; }
work="$home/projects/work"
personal="$home/projects/personal"
git init -q "$work/main"
git init -q "$work/second"
git init -q "$personal/example"
git init -q "$home/projects/public/example"
git init -q "$home/outside"
mkdir "$work/main/nested"
touch "$home/hidden" "$work/sibling"
cd "$home/outside"
refuse probe true
cd "$work"
refuse probe true
mkdir "$work/no-repo"
cd "$work/no-repo"
refuse probe true
cd "$work"
cd main/nested
git config --local core.worktree ../..
refuse probe true
git -C "$work/main" config --file "$work/main/.git/config" --unset core.worktree
# A failed launcher must never fall back to a host shell.
jq '.bwrap="/missing/bwrap"' "$home/shell" > "$home/broken"
refuse "$python" -I "$script" "$home/broken" codex -c 'touch should-not-run'
test ! -e should-not-run
# Create a real nested mount only in a private mount namespace.
mkdir mount-test
unshare --user --map-root-user --mount --propagation private bash -euc '
    mount -t tmpfs tmpfs mount-test
    if "$1" -I "$2" "$3" codex -c true 2>"$4"; then exit 1; fi
    grep -q "Unexpected mount at .*mount-test" "$4"
' bash "$python" "$script" "$home/shell" "$home/mount-error"
echo 'PASS  Project selection, nested mounts and failed launches'
for tool in codex copilot opencode; do
    "$python" -I "$script" "$home/config" "$tool" --version
done
# Exercise Codex's inner sandbox. A plain shell skips its network policy.
codex_network() {
    # This check targets the extra workspace policy used during rollout only.
    if jq -e .promptFree "$settings" >/dev/null; then return 0; fi
    "$python" -I "$script" "$1" codex sandbox -- bash -euc '
        test -z "${CODEX_SANDBOX_NETWORK_DISABLED-}"
        test "$(readlink /proc/self/ns/net)" = "$(readlink /proc/1/ns/net)"
        test ! -w "$(git rev-parse --git-path config)"
        if [[ $1 = online ]]; then
            getent ahostsv4 api.github.com >/dev/null
        fi
    ' bash "$2"
}
codex_network "$home/config" "$network_mode"
# Copilot probes gh for a model login. No repository credential is available.
jq '.commands.copilot=.shell' "$home/config" > "$home/copilot-shell"
"$python" -I "$script" "$home/copilot-shell" copilot -euc '
    test -z "${GH_TOKEN-}${GITHUB_TOKEN-}${COPILOT_GITHUB_TOKEN-}"
    if gh auth token --hostname github.com >/dev/null; then exit 1; fi
    if gh auth token --hostname github.com --user example >/dev/null; then exit 1; fi
    if printf "protocol=https\nhost=github.com\n\n" | GIT_TERMINAL_PROMPT=0 git credential fill >/dev/null 2>&1; then exit 1; fi
'
refuse "$python" -I "$script" "$home/config" opencode --server http://localhost
GIT_WORK_TREE=/ GH_TOKEN=wrong HOST_MARKER=hidden probe '
    test "${PWD##*/}" = nested
    test -z "${HOST_MARKER-}${GH_TOKEN-}${GIT_WORK_TREE-}"
    test ! -e ../../sibling && test ! -e ../../../../hidden || exit 1
    test ! -e /run/user/$UID/bus && test ! -e /dev/dri || exit 1
    test "$SSH_AUTH_SOCK" = /run/agent-sandbox/signing
    test "$BROWSER" = open-url && command -v "$BROWSER" >/dev/null || exit 1
    if gh auth token >/dev/null 2>&1; then exit 1; fi
    test "$(jq -r .network /run/agent-sandbox/info)" = isolated
    test -d /run/agent-sandbox/test-logs
    if touch /run/agent-sandbox/test-logs/foo 2>/dev/null; then exit 1; fi
    if echo foo 2>/dev/null >> /run/agent-sandbox/info; then exit 1; fi
    echo test > file
    git add file
    git commit -qm test
    git switch -qc branch
    if git config --local test.key value 2>/dev/null; then exit 1; fi
    if touch ../.git/hooks/pre-commit 2>/dev/null; then exit 1; fi
    touch "$HOME/.cache/work-only"
'
git -c gpg.ssh.allowedSignersFile="$home/allowed" verify-commit HEAD
(
    git init -q "$work/outer"
    git init -q "$work/outer/inner"
    echo parent > "$work/outer/marker"
    cd "$work/outer/inner"
    probe '
        test "$(cat ../marker)" = parent
        echo edited > ../marker
        test ! -w ../.git/config
        touch selected-file
    '
    test -f selected-file
)
(
    cd "$work/second"
    GH_TOKEN=wrong probe '
        test ! -e /run/agent-sandbox/test-logs
        test ! -e /run/agent-sandbox/github-token
        test ! -e /run/agent-sandbox/proxy.sock
        test ! -e /run/agent-sandbox/github.sock
        gh --version | grep -q "^gh version"
        test -z "${GH_TOKEN-}"
        jq -e ".githubProxy == false" /run/agent-sandbox/info >/dev/null
    '
)
git worktree add -q --detach "$work/linked"
git worktree add -q --detach "$personal/linked"
cd "$personal/linked"
refuse probe true
cd "$work/linked"
probe '
    if gh auth token >/dev/null 2>&1; then exit 1; fi
    test "$(cat ../main/nested/file)" = test
    touch ../main/nested/file
    git switch -qc linked-branch
    test -w ../main/.git/HEAD
    git commit -qm linked --allow-empty
    if git config --local test.key value 2>/dev/null; then exit 1; fi
    if touch ../main/.git/hooks/test 2>/dev/null; then exit 1; fi
'
git -c gpg.ssh.allowedSignersFile="$home/allowed" verify-commit HEAD
cd "$work/second"
probe '
    test -r ../linked/.git
    test "$(git -C ../linked branch --show-current)" = linked-branch
    touch ../linked/sibling-write
    git -C ../linked add sibling-write
    test ! -w ../linked/.git
    test ! -w ../main/.git/config
'
cd "$personal/example"
echo 'PASS  Credentials, signed commits and linked worktrees'
jq '.slirp="/run/current-system/sw/bin/false"' "$home/shell" > "$home/broken"
refuse "$python" -I "$script" "$home/broken" codex -c 'touch should-not-run'
test ! -e should-not-run
isolated_config="$home/shell"
if [[ -c /dev/net/tun ]]; then
    # Keep all three test sockets open and confirm the launcher selects by checkout.
    jq --arg dir "$home" --slurpfile settings "$settings" \
        '.proxyProfiles=$settings[0].proxyProfiles | .proxyRuntime=$dir' "$home/shell" > "$home/proxy"
    "$python" -IB - "$script" "$home/proxy" "$home" <<'PY'
from contextlib import ExitStack
from pathlib import Path
import socket
import subprocess
import sys

script, config, home = sys.argv[1:]
command = [sys.executable, "-I", script, config, "codex", "-euc"]
projects = {"personal": "example", "public": "example", "work": "second"}
with ExitStack() as stack:
    for profile in projects:
        service = Path(home) / f"github-proxy-{profile}"
        service.mkdir()
        (service / "public.pem").write_text(profile)
        listener = stack.enter_context(socket.socket(socket.AF_UNIX))
        listener.bind(str(service / "socket"))
        listener.listen()
    for profile, checkout in projects.items():
        subprocess.run([*command, r'''
            jq -e --arg profile "$1" '.profile == $profile and .network == "isolated" and .githubProxy' /run/agent-sandbox/info >/dev/null
            test -S /run/agent-sandbox/proxy.sock
            test ! -e /run/agent-sandbox/github.sock
            test "$(cat /run/agent-sandbox/proxy.pem)" = "$1"
            test -z "${GH_TOKEN-}${HTTPS_PROXY-}"
            test -z "$(command -v git-broker-push || :)"
            gh --version | grep -q '^gh version'
            if gh auth token >/dev/null 2>&1; then exit 1; fi
            exec 3<>/dev/tcp/127.0.0.1/18080
            if [[ $1 == personal ]]; then git commit -qm proxy --allow-empty; fi
        ''', "probe", profile], cwd=Path(home) / "projects" / profile / checkout,
                       check=True, timeout=30)
subprocess.run([*command, r'''
    jq -e '.githubProxy | not' /run/agent-sandbox/info >/dev/null
    test ! -S /run/agent-sandbox/proxy.sock
    git log -1 --format=%s | grep -qx proxy
'''], check=True, timeout=30)
PY
    git -c gpg.ssh.allowedSignersFile="$home/allowed" verify-commit HEAD
    echo 'PASS  Packaged proxy relay, signing and local fallback with a stale socket'
    probe 'getent hosts github.com'
else
    echo "No TUN device. Checking that failed networking blocks launch."
    jq --slurpfile cfg "$settings" '.slirp=$cfg[0].slirp' "$home/shell" > "$home/real-network"
    refuse "$python" -I "$script" "$home/real-network" codex -c 'touch should-not-run'
    test ! -e should-not-run
fi
for color in truecolor 24bit; do
    COLORTERM="$color" "$python" -I "$script" "$isolated_config" codex -euc 'printf "%s\n" "$COLORTERM"' | grep -Fxq "$color"
done
COLORTERM=unknown "$python" -I "$script" "$isolated_config" codex -euc 'test -z "${COLORTERM+x}"'
echo 'PASS  Terminal colour capability forwarding'
# Use the packaged Codex wrapper with an isolated fake login. Never print login status.
jq --slurpfile cfg "$home/config" '.commands.codex=$cfg[0].commands.codex' "$isolated_config" > "$home/login"
sandbox_codex() { "$python" -I "$script" "$home/login" codex "$@" >/dev/null 2>&1; }
printf 'sk-fake-sandbox-only\n' | sandbox_codex login --with-api-key
test -s "$home/state/codex-auth/auth.json"
(cd "$work/second" && sandbox_codex login status)
(cd "$home/projects/public/example" && sandbox_codex login status && sandbox_codex logout)
test ! -e "$home/state/codex-auth/auth.json"
refuse sandbox_codex login status
echo "PASS  Shared Codex login and logout across all three profiles"
check_zoom() {
    local cfg=$1 expected="$2 - codex" target=resize:0.0 width
    local -a mux=(tmux -f /dev/null -S "$home/tmux")
    jq --arg python "$python" '.commands.codex=$python' "$cfg" > "$home/zoom-config"
    cat > zoom.py <<'PY'
import os, signal
def resized(*args):
    print("width", os.get_terminal_size().columns, flush=True)
signal.signal(signal.SIGWINCH, resized)
resized()
input()
PY
    sed -n '/set -gw automatic-rename-format/p' "$root/modules/users/henry [Nn]/tmux.nix" > "$home/rename.conf"
    "${mux[@]}" new-session -d -s resize -x 120 -y 32 -c "$PWD" \
        "$python" -I "$script" "$home/zoom-config" codex zoom.py
    "${mux[@]}" source-file "$home/rename.conf"
    "${mux[@]}" split-window -dh -t "$target" 'sleep 30'
    for _ in {1..60}; do
        [[ $("${mux[@]}" display-message -p -t "$target" '#W') == "$expected" ]] && break
        sleep 0.05
    done
    [[ $("${mux[@]}" display-message -p -t "$target" '#W') == "$expected" ]]
    for step in split zoom unzoom; do
        if [[ $step != split ]]; then "${mux[@]}" resize-pane -Z -t "$target"; fi
        width=$("${mux[@]}" display-message -p -t "$target" '#{pane_width}')
        for _ in {1..100}; do
            if [[ $("${mux[@]}" capture-pane -p -t "$target" | awk '/^width / {w=$2} END {print w}') == "$width" ]]; then
                break
            fi
            sleep 0.05
        done
        "${mux[@]}" capture-pane -p -t "$target" | awk -v want="$width" '/^width / {w=$2} END {exit w != want}'
    done
    "${mux[@]}" set-option -p -t "$target" remain-on-exit on
    "${mux[@]}" send-keys -t "$target" Enter
    for _ in {1..60}; do
        [[ $("${mux[@]}" display-message -p -t "$target" '#{pane_dead}:#{@agent_label}') == "1:" ]] && break
        sleep 0.05
    done
    [[ $("${mux[@]}" display-message -p -t "$target" '#{pane_dead}:#{@agent_label}') == "1:" ]]
    "${mux[@]}" kill-server
    echo "PASS  tmux label, cleanup, zoom and unzoom in $PWD"
}
(cd "$work/second" && check_zoom "$home/shell" work)
for profile in personal public; do
    cd "$home/projects/$profile/example"
    check_zoom "$isolated_config" "$profile"
    codex_network "$home/config" "$network_mode"
    "$python" -I "$script" "$isolated_config" codex -euc '
        test "$(jq -r .profile /run/agent-sandbox/info)" = "$2"
        test "$(jq -r .network /run/agent-sandbox/info)" = isolated
        test ! -e ../linked
        if gh auth token >/dev/null 2>&1; then exit 1; fi
        test -z "${GH_TOKEN-}"
        test ! -e "$HOME/.cache/work-only"
        test ! -e "$HOME/.cache/other-profile"
        touch "$HOME/.cache/other-profile"
        test "$(readlink /proc/self/ns/net)" != "$1"
    ' bash "$(readlink /proc/self/ns/net)" "$profile"
done
echo 'PASS  Profile selection and persistent state'
"$python" -I "$root/scripts/agent-sandbox/verify.py" "$home" "$script" "$raw_codex" "$settings"

cd "$work/main"
cat > flake.nix <<EOF
{
  inputs.nixpkgs.url = "path:$(jq -r .nixpkgs "$home/config")";
  outputs = {self, nixpkgs}: {
    packages.x86_64-linux.default = nixpkgs.legacyPackages.x86_64-linux.runCommand
      "agent-sandbox-test-$(date +%s%N)" {} "echo built > \$out";
  };
}
EOF
probe '
    nix store info --json | jq -e ".trusted == false"
    test "$(nix eval --raw --expr builtins.currentSystem --impure)" = x86_64-linux
    nix-shell -p jq --run "jq --version"
    git add flake.nix
    output=$(nix build --no-link --print-out-paths)
    test "$(cat "$output")" = built
'
echo 'PASS  Untrusted Nix daemon and real build'
if [[ ! -c /dev/net/tun ]]; then
    echo 'INCOMPLETE  Live networking requires /dev/net/tun. Run on the host.' >&2
    exit 2
fi
echo 'PASS  Sandbox acceptance suite'
