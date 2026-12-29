"""Host supervisor. Only the isolated mitmdump child opens the profile token."""
import json
from pathlib import Path
import runpy
import sys

cfg = json.loads(Path(sys.argv[1]).read_text())
share = Path(sys.argv[2])
for name in ("socket", "public.pem"):
    (share / name).unlink(missing_ok=True)
args = [
    cfg["bwrap"], "--die-with-parent", "--unshare-user", "--unshare-pid",
    "--unshare-ipc", "--unshare-uts", "--cap-drop", "ALL", "--new-session",
    "--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp", "--chdir", "/tmp",
    "--ro-bind", "/nix/store", "/nix/store", "--bind", share, "/share",
    "--ro-bind", sys.argv[3], "/token", "--ro-bind", cfg["dns"], "/etc/resolv.conf",
    "--ro-bind", cfg["addon"], "/addon.py",
    "--ro-bind", "/etc/ssl/certs/ca-bundle.crt", "/ca.pem",
    "--", cfg["mitmdump"], "-q", "--mode", "regular@127.0.0.1:18081",
    "--set", "confdir=/tmp/ca", "--set", "ssl_verify_upstream_trusted_ca=/ca.pem",
    "--set", "flow_detail=0", "--set", "connection_strategy=eager",
    "-s", "/addon.py",
]
env = {"HOME": "/tmp", "PATH": cfg["path"], "PROXY_PROFILE": cfg["profile"]}
sys.exit(runpy.run_path(cfg["launcher"])["run_sandbox"](cfg, args, env, [], True))
