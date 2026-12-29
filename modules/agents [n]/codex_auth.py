"""Run inside Bubblewrap. Share only Codex file auth and serialize token rotation."""

from contextlib import contextmanager
import fcntl
import hashlib
from http.client import HTTPSConnection
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import secrets
import signal
import subprocess
import sys
import tempfile
import threading
import time

SHARED = Path("/run/agent-sandbox/codex-auth")
LIMIT = 65536


@contextmanager
def locked(directory):
    fd = os.open(directory, os.O_DIRECTORY)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        yield
    finally:
        os.close(fd)


def prepare(home, shared):
    home.mkdir(mode=0o700, exist_ok=True)
    with locked(shared):
        for name in ("auth.lock", "auth.json"):
            path = home / name
            target = shared / name
            if path.is_symlink() and path.readlink() == target:
                continue
            if path.is_symlink() or (path.exists() and not path.is_file()):
                sys.exit("Unexpected Codex auth path. Check the sandbox state.")
            if path.exists():
                # Never copy an old refresh token into another login stream.
                previous = home / (name + ".before-sharing")
                if os.path.lexists(previous):
                    sys.exit("Previous Codex credentials already archived. Check sandbox state.")
                path.rename(previous)
            path.symlink_to(target)


def upstream(body):
    connection = HTTPSConnection("auth.openai.com", timeout=15)
    try:
        connection.request("POST", "/oauth/token", body, {"Content-Type": "application/json"})
        response = connection.getresponse()
        data = response.read(LIMIT + 1)
        if len(data) > LIMIT:
            raise ValueError()
        return response.status, data
    finally:
        connection.close()


def fingerprint(token):
    return hashlib.sha256(token.encode()).hexdigest()


class Refresh(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def reply(self, status, body=b"{}"):
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        if self.path != self.server.route:
            return self.reply(404)
        size = int(self.headers["Content-Length"])
        if not 0 < size <= LIMIT:
            return self.reply(400)
        body = self.rfile.read(size)
        request = json.loads(body)
        if request["grant_type"] != "refresh_token":
            return self.reply(400)
        old = request["refresh_token"]
        shared = self.server.shared
        auth = shared / "auth.json"
        rotation = shared / "rotation"
        # Native Codex locks the save, but concurrent sessions can submit the
        # same single-use refresh token before either of them starts saving.
        with locked(shared):
            current = json.loads(auth.read_bytes())["tokens"]
            previous = json.loads(rotation.read_bytes()) if rotation.exists() else None
            if old != current["refresh_token"]:
                if previous != [fingerprint(old), fingerprint(current["refresh_token"])]:
                    return self.reply(409)
                tokens = {k: current[k] for k in ("id_token", "access_token", "refresh_token") if k in current}
                return self.reply(200, json.dumps(tokens).encode())

            if previous and previous[0] == fingerprint(old):
                # The last process received a new token but exited before saving it.
                # A second redemption of the old token could revoke the login.
                return self.reply(409)
            status, data = self.server.exchange(body)
            if status != 200:
                return self.reply(status, data)
            new = json.loads(data).get("refresh_token")
            if not new or new == old:
                return self.reply(status, data)
            with tempfile.NamedTemporaryFile(dir=shared, delete=False, mode="w") as tmp:
                json.dump([fingerprint(old), fingerprint(new)], tmp)
            os.replace(tmp.name, rotation)
            self.reply(status, data)
            # Let Codex update its own file atomically under its native locks.
            # Hold our independent lock until other sessions can see the result.
            for _ in range(200):
                if json.loads(auth.read_bytes())["tokens"]["refresh_token"] != old:
                    break
                time.sleep(0.025)


class Coordinator(HTTPServer):
    def __init__(self, shared, exchange=upstream):
        self.shared = shared
        self.exchange = exchange
        self.route = "/" + secrets.token_urlsafe(32)
        super().__init__(("127.0.0.1", 0), Refresh)
        self.url = f"http://127.0.0.1:{self.server_port}{self.route}"

    def get_request(self):
        conn, addr = super().get_request()
        conn.settimeout(5)
        return conn, addr

    def handle_error(self, request, client_address):
        # No headers, request bodies or exceptions containing credential data.
        print("Codex login refresh failed.", file=sys.stderr)


def run(command, home, shared, exchange=upstream):
    prepare(home, shared)
    with Coordinator(shared, exchange) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        env = dict(os.environ, CODEX_REFRESH_TOKEN_URL_OVERRIDE=server.url)
        with subprocess.Popen(command, env=env) as child:
            # The foreground process group sends terminal signals to Codex too.
            signal.signal(signal.SIGINT, signal.SIG_IGN)
            result = child.wait()
        # Codex logout unlinks the profile symlink, leaving its target behind.
        with locked(shared):
            if not os.path.lexists(home / "auth.json"):
                (shared / "auth.json").unlink(missing_ok=True)
                (shared / "rotation").unlink(missing_ok=True)
                (home / "auth.json").symlink_to(shared / "auth.json")
        return result


if __name__ == "__main__":
    os.umask(0o077)
    sys.exit(run(sys.argv[1:], Path.home() / ".codex", SHARED))
