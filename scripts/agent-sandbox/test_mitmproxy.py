"""Exercise the proxy with disposable credentials and isolated HTTPS origins."""
from contextlib import ExitStack
import base64
import http.client
import http.server
import json
import os
from pathlib import Path
import runpy
import select
import shutil
import socket
import ssl
import subprocess
import sys
import tempfile
import time

SCRIPT = Path(__file__).resolve()
PROFILES = ("personal", "public", "work")
PROXY = "http://127.0.0.1:18080"


def wait_for(check, process):
    for _ in range(300):
        if process.poll() is not None:
            raise RuntimeError(f"{process.args[0]} exited during startup")
        if check():
            return
        time.sleep(.05)
    raise TimeoutError(process.args[0])


def listening(port):
    with socket.socket() as sock:
        return sock.connect_ex(("127.0.0.1", port)) == 0


def serve(profile):
    token = ("ghp_" + os.urandom(18).hex() if profile in ("public", "work")
             else "github_pat_" + os.urandom(20).hex())
    Path("/token").write_text(token)
    basic = base64.b64encode(("x-access-token:" + token).encode()).decode()
    repo = Path("/tmp/owner/test.git")
    subprocess.run(["git", "init", "-q", "--bare", "-b", profile, repo], check=True)
    subprocess.run(["git", "-C", repo, "config", "http.receivepack", "true"], check=True)

    class Origin(http.server.BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            path, _, query = self.path.partition("?")
            size = self.headers.get("Content-Length", "0")
            body = self.rfile.read(int(size))
            if self.headers["Host"] == "api.github.com":
                if self.headers["Authorization"] != "Bearer " + token:
                    self.send_error(401)
                    return
                if query == "redirect":
                    self.send_response(302)
                    self.send_header("Location", "https://other.test/user")
                    self.end_headers()
                    return
                if query == "expired":
                    self.send_error(401)
                    return
                if expired:
                    self.send_error(401)
                    return
                response = {"login": profile, "id": account}
                if path == "/graphql":
                    query = json.loads(body)["query"]
                    repo = {"id": "R_test", "name": "test", "nameWithOwner": "owner/test",
                            "owner": {"login": "owner"}, "viewerPermission": "WRITE",
                            "defaultBranchRef": {"name": "main"}, "isFork": False,
                            "pullRequests": {"nodes": [], "totalCount": 0,
                                             "pageInfo": {"hasNextPage": False}}}
                    data = {"repository": repo, "viewer": {"login": profile},
                            "search": {"nodes": [], "issueCount": 0, "pageInfo": {}}}
                    if "viewer" in query and "repository" not in query and "search" not in query:
                        data = {"viewer": {"login": profile}}
                    if "createPullRequest(" in query:
                        if not json.loads(body)["variables"]["input"]["draft"]:
                            self.send_error(403)
                            return
                        data["createPullRequest"] = {"pullRequest": {
                            "url": "https://github.com/owner/test/pull/1", "number": 1}}
                    response = {"data": data}
                self.send_response(200)
                if granted:
                    self.send_header("X-OAuth-Scopes", granted)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(json.dumps(response).encode())
                return
            if self.headers["Authorization"] != "Basic " + basic:
                self.send_error(401)
                return
            env = dict(os.environ, GIT_PROJECT_ROOT="/tmp", GIT_HTTP_EXPORT_ALL="1",
                       PATH_INFO=path, QUERY_STRING=query, REQUEST_METHOD=self.command,
                       CONTENT_TYPE=self.headers.get("Content-Type", ""), CONTENT_LENGTH=size,
                       REMOTE_USER="test")
            result = subprocess.check_output(["git", "http-backend"], env=env, input=body)
            headers, data = result.split(b"\r\n\r\n", 1)
            self.send_response(200)
            self.send_header("Content-Length", str(len(data)))
            self.flush_headers()
            self.wfile.write(headers + b"\r\n\r\n" + data)

        do_POST = do_GET

    subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes",
                    "-keyout", "key", "-out", "cert", "-subj", "/CN=github.com",
                    "-addext", "subjectAltName=DNS:github.com,DNS:api.github.com", "-days", "1"],
                   check=True, stderr=subprocess.DEVNULL)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain("cert", "key")
    origin = http.server.ThreadingHTTPServer(("127.0.0.1", 443), Origin)
    origin.socket = context.wrap_socket(origin.socket, server_side=True)
    command = ["mitmdump", "-q", "--mode", "regular@127.0.0.1:18081",
               "--set", "confdir=/tmp/ca", "--set", "flow_detail=0",
               "--set", "ssl_verify_upstream_trusted_ca=/tmp/cert", "-s", "/addon.py"]
    env = dict(os.environ, PROXY_PROFILE=profile)
    origin.timeout = .2
    scopes = {"public": "public_repo", "work": "repo"}.get(profile)
    invalid = [(True, 20577151, scopes), (False, 1, scopes)]
    if scopes:
        invalid.append((False, 20577151, scopes + ", workflow"))
    for expired, account, granted in invalid:
        with subprocess.Popen(command, env=env) as rejected:
            while rejected.poll() is None:
                origin.handle_request()
                assert not Path("/share/socket").exists()
            assert rejected.returncode != 0
    expired, account, granted = False, 20577151, scopes
    # A redirect must fail before a connection reaches the second origin.
    with socket.create_server(("127.0.0.2", 443)) as redirect_target:
        proxy = subprocess.Popen(command, env=env)
        while proxy.poll() is None:
            ready, _, _ = select.select([origin, redirect_target], [], [], 0.2)
            assert redirect_target not in ready, "redirect escaped the proxy allowlist"
            if origin in ready:
                origin.handle_request()
    raise RuntimeError("service died")


def client(profile):
    assert not any(listening(port) for port in (18080, 18081, 443))
    assert set(Path("/share").iterdir()) == {Path("/share/socket"), Path("/share/public.pem")}
    assert not Path("/tmp/ca").exists()
    relay = subprocess.Popen(["socat", "TCP-LISTEN:18080,bind=127.0.0.1,fork",
                              "UNIX-CONNECT:/share/socket"])
    wait_for(lambda: listening(18080), relay)
    os.environ.update(GIT_CONFIG_GLOBAL="/run/agent-sandbox/proxy.gitconfig",
                      SSL_CERT_FILE="/share/public.pem", GH_TOKEN="dummy",
                      GH_NO_UPDATE_NOTIFIER="1", GIT_TERMINAL_PROMPT="0")
    for name in ("git", "gh"):
        assert shutil.which(name).startswith("/nix/store/")
    command = ["gh", "api", "user", "--jq", ".login"]
    os.environ["HTTPS_PROXY"] = PROXY
    assert subprocess.check_output(command).strip() == profile.encode()
    status = subprocess.run(["gh", "auth", "status"], capture_output=True)
    assert status.returncode == 0 and profile.encode() in status.stdout + status.stderr

    def gh(*args):
        return subprocess.check_output(["gh", *args]).strip()

    assert gh("repo", "view", "owner/test", "--json", "name", "--jq", ".name") == b"test"
    assert gh("pr", "list", "-R", "owner/test", "--json", "number") == b"[]"
    assert gh("pr", "create", "-R", "owner/test", "--base", "main", "--head", "topic",
              "--title", "fixture", "--body", "test", "--draft").endswith(b"/pull/1")
    assert subprocess.run(["gh", "api", "unexpected"], stderr=subprocess.DEVNULL).returncode
    for query in ("expired", "redirect"):
        result = subprocess.run(["gh", "api", "user?" + query], capture_output=True)
        assert result.returncode
        for prefix in (b"github_pat_", b"ghp_"):
            assert prefix not in result.stdout + result.stderr
    assert not Path("/token").exists()
    assert not Path("/tmp/key").exists()
    context = ssl.create_default_context(cafile="/share/public.pem")
    for host, port in [("github.com.invalid", 443), ("api.github.com", 8443)]:
        conn = http.client.HTTPSConnection("127.0.0.1", 18080, context=context)
        conn.set_tunnel(host, port)
        try:
            conn.connect()
        except OSError as error:
            assert "403" in str(error)
        else:
            raise AssertionError("unexpected CONNECT accepted")
        finally:
            conn.close()
    for host, auth in [("github.com", "Bearer dummy"), ("api.github.com", "Bearer wrong")]:
        conn = http.client.HTTPSConnection("127.0.0.1", 18080, context=context)
        conn.set_tunnel("api.github.com", 443)
        conn.request("GET", "/user", headers={"Host": host, "Authorization": auth})
        assert conn.getresponse().status == 403
        conn.close()
    url = "https://github.com/owner/test.git"
    del os.environ["HTTPS_PROXY"]
    credentials = subprocess.check_output(["git", "credential", "fill"],
                                          input=b"url=https://github.com/owner/test.git\n\n")
    assert credentials.splitlines() == [b"protocol=https", b"host=github.com",
                                        b"username=x-access-token", b"password=dummy"]

    def git(*args):
        return subprocess.check_output(["git", *args])

    git("-c", "init.defaultBranch=main", "clone", "-q", url, "checkout")
    os.chdir("checkout")
    git("-c", "user.name=Fixture", "-c", "user.email=test@example.org",
        "commit", "-q", "--allow-empty", "-m", profile)
    branch = profile + "-" + os.urandom(6).hex()
    git("push", "-q", "origin", "HEAD:refs/heads/" + branch)
    git("fetch", "-q")
    git("pull", "-q", "origin", branch)
    assert f"refs/heads/{branch}\n".encode() in git("ls-remote", url)
    os.environ["HTTPS_PROXY"] = PROXY
    relay.kill()
    relay.wait()
    assert subprocess.run(command, stderr=subprocess.DEVNULL).returncode != 0


def sandbox(directory, role, profile):
    args = ["bwrap", "--die-with-parent", "--unshare-pid", "--unshare-ipc",
            "--ro-bind", "/nix/store", "/nix/store", "--proc", "/proc", "--dev", "/dev",
            "--tmpfs", "/tmp", "--dir", "/run/agent-sandbox", "--chdir", "/tmp",
            "--ro-bind", SCRIPT, "/test.py", "--ro-bind", directory.parent / "hosts",
            "/etc/hosts", "--ro-bind", directory.parent / "dns", "/etc/resolv.conf"]
    if role == "serve":
        args.extend(["--unshare-user", "--uid", "0", "--gid", "0", "--unshare-net",
                     "--cap-add", "CAP_NET_BIND_SERVICE",
                     "--symlink", "/tmp/cert", "/ca.pem",
                     "--ro-bind", "modules/agents [n]/github_proxy.py", "/addon.py",
                     "--bind", directory, "/share", "--bind", directory.parent / (profile + ".token"), "/token"])
    elif role == "client":
        for name in ("socket", "public.pem"):
            args.extend(["--ro-bind", directory / name, "/share/" + name])
        args.extend(["--ro-bind", directory.parent / "gitconfig", "/run/agent-sandbox/proxy.gitconfig",
                     "--symlink", "/share/public.pem", "/run/agent-sandbox/proxy.pem",
                     "--unshare-net", "--symlink", shutil.which("bash"), "/bin/sh"])
    args.extend(["--", sys.executable, "-IB", "/test.py", role, profile])
    launcher = runpy.run_path("modules/agents [n]/sandbox.py")
    cfg = {"shell": shutil.which("bash"), "slirp": shutil.which("slirp4netns")}
    return launcher["run_sandbox"](cfg, args, dict(os.environ, HOME="/tmp"), [],
                                   role == "network")


def disconnected(path):
    with socket.socket(socket.AF_UNIX) as sock:
        return sock.connect_ex(str(path)) != 0


def launch(directory, role):
    return subprocess.Popen([sys.executable, "-IB", SCRIPT, "sandbox", directory, role])


def service_startup(root):
    module = Path("modules/agents [n]").resolve()
    share = root / "startup"
    share.mkdir()
    config = dict(profile="personal", shell=shutil.which("bash"), bwrap=shutil.which("bwrap"),
                  slirp=shutil.which("slirp4netns"), path=os.environ["PATH"],
                  mitmdump=shutil.which("mitmdump"), dns=str(root / "dns"),
                  launcher=str(module / "sandbox.py"), addon=str(module / "github_proxy.py"))
    settings = root / "settings"
    settings.write_text(json.dumps(config))
    token = root / "synthetic"
    command = [sys.executable, "-IB", module / "proxy_service.py", settings, share, token]
    for value in (None, "invalid", "ghp_" + os.urandom(18).hex()):
        if value:
            token.write_text(value)
        assert subprocess.run(command, timeout=10, capture_output=True).returncode
        assert not (share / "socket").exists()
    token.write_text("github_pat_" + os.urandom(20).hex())
    broken = root / "broken.py"
    broken.write_text("raise RuntimeError('fixture')\n")
    settings.write_text(json.dumps(dict(config, addon=str(broken))))
    assert subprocess.run(command, timeout=10, capture_output=True).returncode
    assert not (share / "socket").exists()
    # Exercise supervisor readiness offline. The TLS fixture above tests real validation.
    ready = root / "ready.py"
    ready.write_text((module / "github_proxy.py").read_text() +
                     "\ndef validate_token(token): return True\n")
    settings.write_text(json.dumps(dict(config, addon=str(ready))))
    with subprocess.Popen(command) as process:
        try:
            wait_for((share / "socket").is_socket, process)
            assert not disconnected(share / "socket")
            assert set(share.iterdir()) == {share / "socket", share / "public.pem"}
        finally:
            process.kill()
    print("PASS  Isolated service startup, broken addon and missing or invalid token")


def main(endpoint=None):
    with tempfile.TemporaryDirectory() as tmp, ExitStack() as stack:
        root = Path(tmp)
        (root / "hosts").write_text("127.0.0.1 localhost github.com api.github.com\n"
                                    "127.0.0.2 other.test\n")
        (root / "dns").write_text("nameserver 10.0.2.3\n")
        if endpoint:
            return sandbox(root / "work", "network", endpoint)
        service_startup(root)
        launcher = runpy.run_path("modules/agents [n]/sandbox.py")
        (root / "gitconfig").write_text(launcher["PROXY_GIT_CONFIG"])
        services = {}
        for profile in PROFILES:
            directory = root / profile
            directory.mkdir()
            (root / (profile + ".token")).touch()
            process = launch(directory, "serve")
            stack.callback(process.wait, timeout=10)
            stack.callback(process.kill)
            services[directory] = process
        for directory, process in services.items():
            wait_for((directory / "socket").is_socket, process)
        # An unrelated host-network session must not see any of the listeners.
        clients = [launch(d, "client") for d in [*services, root / "personal"]]
        clients.append(launch(root / "work", "host"))
        for process in clients:
            stack.callback(process.wait, timeout=10)
            stack.callback(process.kill)
        results = [process.wait(timeout=30) for process in clients]
        assert not any(results), results
        assert all(process.poll() is None for process in services.values())
        directory = root / "personal"
        services[directory].kill()
        services[directory].wait(timeout=10)
        for _ in range(100):
            if disconnected(directory / "socket"):
                break
            time.sleep(.05)
        else:
            raise RuntimeError("socket still accepts connections after launcher crash")
        print("PASS  Concurrent Git and gh, relay failure and host loopback isolation")


if __name__ == "__main__":
    os.umask(0o077)
    match sys.argv[1:]:
        case ["--check-network", endpoint]:
            sys.exit(main(endpoint))
        case ["network", endpoint]:
            host, port = endpoint.rsplit(":", 1)
            with socket.create_connection((host, int(port)), timeout=5):
                print("PASS  Isolated DNS and outbound TCP", endpoint)
        case ["serve", profile]:
            serve(profile)
        case ["host", "work"]:
            assert not Path("/share").exists()
            assert not any(listening(port) for port in (18080, 18081))
        case ["client", profile]:
            client(profile)
        case ["sandbox", directory, role]:
            sys.exit(sandbox(Path(directory), role, Path(directory).name))
        case []:
            main()
        case _:
            sys.exit("Unexpected arguments")
