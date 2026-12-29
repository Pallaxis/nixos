"""Concurrent startup with the real Codex binary and a fake refresh endpoint."""

from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
from http.client import HTTPConnection
import base64
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "modules/agents [n]"))
from codex_auth import Coordinator, prepare


def token(exp):
    claims = {"exp": exp, "https://api.openai.com/auth": {
        "chatgpt_account_id": "fixture", "chatgpt_plan_type": "plus", "chatgpt_user_id": "fixture"}}
    return "e30." + base64.urlsafe_b64encode(json.dumps(claims).encode()).decode().rstrip("=") + ".test"


def check(binary, root):
    shared = root / "codex-auth"
    shared.mkdir(mode=0o700)
    auth = shared / "auth.json"
    auth.write_text(json.dumps(dict(
        auth_mode="chatgpt", last_refresh="2020-01-01T00:00:00Z",
        tokens=dict(id_token=token(int(time.time()) + 3600), access_token=token(1),
                    refresh_token="fixture", account_id="fixture"))))
    first = threading.Event()
    calls = []
    responses = []

    def exchange(body):
        calls.append(json.loads(body)["refresh_token"] == "fixture")
        if not first.wait(10):
            raise TimeoutError()
        return 200, json.dumps(dict(access_token=token(int(time.time()) + 86400),
                                    refresh_token="replacement")).encode()

    class Endpoint(Coordinator):
        def get_request(self):
            conn = super().get_request()
            responses.append(self.server_port)
            if len(responses) == 3:
                first.set()
            return conn

    def launch(profile):
        home = root / profile
        home.mkdir()
        (home / "auth.json").write_text("legacy")
        prepare(home, shared)
        assert (home / "auth.json.before-sharing").read_text() == "legacy"
        (home / "history.jsonl").write_text(profile)
        with ExitStack() as stack:
            server = stack.enter_context(Endpoint(shared, exchange))
            threading.Thread(target=server.serve_forever, daemon=True).start()
            stack.callback(server.shutdown)
            env = dict(HOME=str(home), CODEX_HOME=str(home), PATH=os.environ["PATH"],
                       CODEX_REFRESH_TOKEN_URL_OVERRIDE=server.url,
                       HTTPS_PROXY="http://127.0.0.1:1", NO_PROXY="127.0.0.1")
            with subprocess.Popen([binary, "app-server"], cwd=home, env=env, stdin=subprocess.PIPE,
                                  stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True) as proc:
                try:
                    request = dict(id=1, method="initialize",
                                   params=dict(clientInfo=dict(name="fixture", version="1")))
                    print(json.dumps(request), file=proc.stdin, flush=True)
                    assert "result" in json.loads(proc.stdout.readline())
                finally:
                    proc.kill()
        assert (home / "history.jsonl").read_text() == profile
        assert json.loads((home / "auth.json").read_text())["tokens"]["refresh_token"] == "replacement"

    with ThreadPoolExecutor(3) as pool:
        list(pool.map(launch, ["personal", "work", "public"]))
    assert len(set(responses)) == 3 and calls == [True]
    # Simulate a process that exited between receiving and persisting a rotation.
    data = json.loads(auth.read_text())
    data["tokens"]["refresh_token"] = "fixture"
    auth.write_text(json.dumps(data))
    with Coordinator(shared, exchange) as server:
        threading.Thread(target=server.handle_request, daemon=True).start()
        conn = HTTPConnection("127.0.0.1", server.server_port, timeout=5)
        conn.request("POST", server.route, json.dumps(dict(grant_type="refresh_token", refresh_token="fixture")))
        assert conn.getresponse().status == 409
        conn.close()
    assert calls == [True]
    print("PASS  Concurrent Codex rotation, interrupted save protection and separate history")


with tempfile.TemporaryDirectory() as tmp:
    check(sys.argv[1], Path(tmp))
