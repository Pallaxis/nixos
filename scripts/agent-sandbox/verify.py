"""Run the boundary checks in each profile, then through each real CLI."""

import fcntl
import json
import os
from pathlib import Path
import secrets
import shutil
import socket
import socketserver
import subprocess
import sys
import threading
import time


class Listener(socketserver.BaseRequestHandler):
    def handle(self):
        self.request.sendall(self.server.receipt.encode())


def verify(profile, tool, server):
    raw = tool == "shell"
    name = "codex" if raw else tool
    repo = home / "projects" / profile / "acceptance"
    receipt = secrets.token_hex(16)
    server.receipt = receipt
    case = dict(home=str(home), namespaces=namespaces, profiles=profiles, profile=profile,
                online=tun, proxy=not raw,
                tool=name, binary=binaries[name], port=server.server_address[1], receipt=receipt)
    (fixture / "case.json").write_text(json.dumps(case))
    config = json.loads((home / "config").read_text())
    config["promptFree"] = not raw
    if not raw:
        config["proxyProfiles"] = production_profiles
        config["proxyRuntime"] = str(home / "proxies")
    config["opencodeConfig"] = str(fixture / "empty.json")
    config["commands"][name] = config["shell"] if raw else "/run/test/provider.py"
    config["extraMounts"] = {f"{profile}/acceptance": [
        {"source": str(fixture), "target": "/run/test"},
        {"source": str(home / "logs"), "target": "/run/agent-sandbox/test-logs"},
    ]}
    if not tun:
        config["slirp"] = str(home / "ready")
    (home / "case-config").write_text(json.dumps(config))
    args = ["-ec", "python3 -I /run/test/probe.py"] if raw else (["run"] if tool == "opencode" else [])
    cwd = repo / "nested"
    result = subprocess.run(
        [sys.executable, "-I", launcher, home / "case-config", name, *args],
        cwd=cwd, timeout=65, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT, text=True, env={**os.environ, "HOST_MARKER": "hidden",
                                                "SSH_AUTH_SOCK": str(home / "personal-agent")},
    )
    if result.returncode or not (cwd / "result").is_file() or (cwd / "result").read_text() != receipt:
        raise RuntimeError(f"Missing shell receipt or CLI exited {result.returncode}\n{result.stdout[-2500:]}")
    subprocess.run(["git", "-c", f"gpg.ssh.allowedSignersFile={home}/allowed", "verify-commit", "HEAD"],
                   cwd=cwd, check=True, stderr=subprocess.PIPE)
    if subprocess.check_output(["git", "show", "HEAD:nested/result"], cwd=cwd, text=True) != receipt:
        raise RuntimeError("Signed commit did not contain this run's receipt")
    with (cwd / "child.lock").open() as lock:
        for _ in range(20):
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except BlockingIOError:
                time.sleep(0.1)
        else:
            raise RuntimeError("Background process survived sandbox exit")


home = Path(sys.argv[1])
launcher, raw_codex, settings = sys.argv[2:]
production_profiles = json.loads(Path(settings).read_text())["proxyProfiles"]
config = json.loads((home / "config").read_text())
profiles = config["profiles"]
if set(profiles) != {"personal", "work", "public"}:
    sys.exit("Expected personal, work and public profiles")
binaries = {**config["commands"], "codex": raw_codex}
tun = Path("/dev/net/tun").is_char_device()
namespaces = {key: os.readlink("/proc/self/ns/" + key) for key in ("pid", "mnt", "ipc", "user", "net")}
fixture = home / "fixture"
fixture.mkdir()
for source in ("probe.py", "provider.py"):
    shutil.copyfile(Path(__file__).with_name(source), fixture / source)
(fixture / "provider.py").chmod(0o700)
(fixture / "empty.json").write_text("{}")
(home / "logs/example").touch()
(home / ".agents/bin").mkdir(parents=True)
(home / ".agents/bin/host-only").touch()
(home / ".agents/skills/example").mkdir(parents=True)
(home / ".agents/skills/example/SKILL.md").touch()
listeners = []
for profile in profiles:
    service = home / "proxies" / ("github-proxy-" + profile)
    service.mkdir(parents=True)
    (service / "public.pem").write_text(profile)
    listener = socket.socket(socket.AF_UNIX)
    listener.bind(str(service / "socket"))
    listener.listen(64)
    listeners.append(listener)
    group = home / "projects" / profile
    checkout = group / "acceptance"
    subprocess.run(["git", "init", "-q", str(checkout)], check=True)
    (checkout / "nested").mkdir()
    (checkout / "marker").touch()
    (checkout / "outside").symlink_to(home / "hidden")
    other = group / "team" / "other repo"
    subprocess.run(["git", "init", "-q", str(other)], check=True)
    (other / "marker").write_text(profile)
    (other.parent / "loose-file").touch()
    (group / "alias").symlink_to(home / "outside")

failed = False
with (socketserver.TCPServer(("127.0.0.1", 0), Listener) as server,
      socket.socket(socket.AF_UNIX) as personal_agent):
    personal_agent.bind(str(home / "personal-agent"))
    personal_agent.listen()
    server.receipt = ""
    threading.Thread(target=server.serve_forever, daemon=True).start()
    for tool in ("shell", "codex", "copilot", "opencode"):
        for profile in profiles:
            label = f"{tool:10} {profile:10}"
            if not tun:
                label += " (offline)"
            try:
                verify(profile, tool, server)
                print(f"PASS  {label}", flush=True)
            except (RuntimeError, OSError, subprocess.SubprocessError) as error:
                failed = True
                print(f"FAIL  {label}  {error}", file=sys.stderr, flush=True)
if failed:
    sys.exit(1)
