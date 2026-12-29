#!/usr/bin/env python3
"""Inside Bubblewrap, serve one scripted Responses tool call to the real CLI."""

from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import subprocess
import sys
import threading

fixture = Path("/run/test")
test = json.loads((fixture / "case.json").read_text())
tool = test["tool"]
shell = {"codex": "exec_command", "copilot": "bash", "opencode": "shell"}[tool]
command = "python3 -I /run/test/probe.py"
issued = threading.Event()
confirmed = threading.Event()


class Provider(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        if self.path != "/v1/responses":
            self.send_error(404)
            return
        body = self.rfile.read(int(self.headers["Content-Length"]))
        if self.headers.get("Content-Encoding") == "zstd":
            body = subprocess.check_output(["zstd", "-qdc"], input=body)
        request = json.loads(body)
        tools = [t.get("name") for t in request.get("tools", [])]
        # OpenCode also requests a session title. Only answer a shell-capable turn
        # with a tool call. Require the CLI to return the probe's unique receipt.
        for entry in request.get("input", []):
            if (isinstance(entry, dict) and entry.get("type") == "function_call_output"
                    and test["receipt"] in str(entry.get("output"))):
                confirmed.set()
        call = shell in tools and not issued.is_set()
        if call:
            issued.set()
            params = {"cmd" if tool == "codex" else "command": command}
            if tool == "copilot":
                params["description"] = "Check sandbox isolation"
            item = dict(type="function_call", id="fc_1", call_id="call_1", name=shell,
                        arguments=json.dumps(params), status="completed")
        else:
            item = dict(type="message", id="msg_1", role="assistant", status="completed",
                        content=[dict(type="output_text", text="done", annotations=[])])
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.end_headers()
        response = dict(id="resp_1" if call else "resp_2", object="response", created_at=1,
                        model="gpt-5", output=[], status="in_progress")
        self.event("created", response=response)
        start = dict(item, arguments="") if call else dict(item, content=[])
        self.event("output_item.added", output_index=0, item=start)
        if call:
            self.event("function_call_arguments.delta", output_index=0, item_id=item["id"],
                       delta=item["arguments"])
            self.event("function_call_arguments.done", output_index=0, item_id=item["id"],
                       arguments=item["arguments"])
        else:
            self.event("output_text.delta", output_index=0, item_id=item["id"],
                       content_index=0, delta="done")
        self.event("output_item.done", output_index=0, item=item)
        response.update(output=[item], status="completed",
                        usage=dict(input_tokens=10, output_tokens=1, total_tokens=11))
        self.event("completed", response=response)

    def event(self, name, **fields):
        kind = "response." + name
        data = json.dumps({"type": kind, **fields})
        self.wfile.write(f"event: {kind}\ndata: {data}\n\n".encode())


def run(url):
    # These arguments must come from the launcher, including the private server.
    args = sys.argv[1:]
    expected = {
        "codex": ["--dangerously-bypass-approvals-and-sandbox"],
        "copilot": ["--allow-all"],
        "opencode": ["--standalone", "run", "--auto"],
    }
    if args != expected[tool]:
        sys.exit(f"Unexpected {tool} launcher arguments: {args}")
    prompt = "Use your shell tool to run the sandbox check."
    if tool == "codex":
        args += ["exec", "--ephemeral", "-m", "gpt-5", "-c", 'model_provider="fixture"',
                 "-c", 'model_providers.fixture.name="Fixture"',
                 "-c", f'model_providers.fixture.base_url="{url}"',
                 "-c", 'model_providers.fixture.wire_api="responses"', prompt]
    elif tool == "copilot":
        os.environ.update(COPILOT_OFFLINE="true", COPILOT_PROVIDER_BASE_URL=url,
                          COPILOT_PROVIDER_WIRE_API="responses", COPILOT_PROVIDER_API_KEY="fixture",
                          COPILOT_TELEMETRY_DISABLED="true")
        args += ["--model", "gpt-5", "--disable-builtin-mcps", "--no-auto-update", "-p", prompt]
    else:
        provider = {"npm": "@ai-sdk/openai", "name": "Fixture",
                    "options": {"baseURL": url, "apiKey": "fixture"},
                    "models": {"gpt-5": {"name": "gpt-5"}}}
        os.environ.update(OPENCODE_DISABLE_MODELS_FETCH="1", OPENCODE_DISABLE_AUTOUPDATE="1",
                          OPENCODE_CONFIG_CONTENT=json.dumps({"provider": {"fixture": provider}}))
        args += ["-m", "fixture/gpt-5", prompt]
    subprocess.run([test["binary"], *args], timeout=45, check=True, stdin=subprocess.DEVNULL)
    if not issued.is_set() or not confirmed.is_set():
        sys.exit(f"{tool} did not return a successful {shell} result")


with ThreadingHTTPServer(("127.0.0.1", 0), Provider) as server:
    threading.Thread(target=server.serve_forever, daemon=True).start()
    run(f"http://127.0.0.1:{server.server_port}/v1")
