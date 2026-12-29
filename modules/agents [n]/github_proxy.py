"""Loaded by mitmdump inside the profile service's private namespace."""
import asyncio
import base64
from http.client import HTTPSConnection
import json
import os
from pathlib import Path
import re
import shutil
import ssl
import subprocess

from mitmproxy import http

GIT = "github.com"
API = "api.github.com"
REPO = r"/[A-Za-z0-9_-]+/[A-Za-z0-9_-][A-Za-z0-9_.-]*"
PLACEHOLDER = "Basic " + base64.b64encode(b"x-access-token:dummy").decode()
ROUTES = {
    "GET": (r"/user", "/repos" + REPO + r"(?:/pulls(?:/[0-9]+)?)?"),
    "POST": (r"/graphql", "/repos" + REPO + "/pulls"),
}


def validate_token(token):
    profile = os.environ["PROXY_PROFILE"]
    scope = {"public": "public_repo", "work": "repo"}.get(profile)
    if profile == "personal":
        if not re.fullmatch(r"github_pat_[a-zA-Z0-9_]{20,255}", token):
            return False
    elif not scope or not re.fullmatch(r"ghp_[A-Za-z0-9]{36}", token):
        return False
    # Check GitHub's granted scopes before publishing the socket. Do not follow redirects.
    api = HTTPSConnection(API, timeout=10, context=ssl.create_default_context(cafile="/ca.pem"))
    try:
        api.request("GET", "/user", headers={"User-Agent": "agent-sandbox",
                                              "Authorization": "Bearer " + token})
        response = api.getresponse()
        # Fine-grained PATs omit classic scopes. GitHub does not list their grants here.
        return (response.status == 200
                and response.getheader("X-OAuth-Scopes") == scope
                and json.load(response)["id"] == 20577151)  # Pallaxis
    finally:
        api.close()


def approved(request):
    path = request.path
    if request.host == API:
        # gh auth status reads the scope headers from the API root.
        if request.method == "GET" and path == "/":
            return True
        route = path.partition("?")[0]
        return any(re.fullmatch(pattern, route) for pattern in ROUTES.get(request.method, ()))
    if request.method == "GET":
        return re.fullmatch(REPO + r"\.git/info/refs\?service=git-(upload|receive)-pack", path)
    return request.method == "POST" and re.fullmatch(REPO + r"\.git/git-(upload|receive)-pack", path)


class Github:
    def __init__(self):
        self.tunnels = {}

    def running(self):
        # The relay is the only entry point. Never publish it before startup succeeds.
        try:
            token = Path("/token").read_text().strip()
            if not validate_token(token):
                raise ValueError
            self.basic = "Basic " + base64.b64encode(("x-access-token:" + token).encode()).decode()
            self.bearer = "Bearer " + token
            shutil.copyfile("/tmp/ca/mitmproxy-ca-cert.pem", "/share/public.pem")
            self.relay = subprocess.Popen(["socat", "UNIX-LISTEN:/share/socket,fork",
                                           "TCP:127.0.0.1:18081"])
            self.monitor = asyncio.create_task(self.watch_relay())
        except Exception:
            os._exit(1)

    async def watch_relay(self):
        while self.relay.poll() is None:
            await asyncio.sleep(1)
        os._exit(1)

    def http_connect(self, flow):
        request = flow.request
        if (request.host not in (GIT, API) or request.port != 443
                or request.authority != request.host + ":443"
                or flow.client_conn.id in self.tunnels):
            flow.response = http.Response.make(403)
            return
        self.tunnels[flow.client_conn.id] = request.host

    def client_disconnected(self, client):
        self.tunnels.pop(client.id, None)

    def request(self, flow):
        # mitmproxy normally continues after hook errors. Deny before evaluating policy.
        flow.response = http.Response.make(403)
        request = flow.request
        server = flow.server_conn
        name = self.tunnels.get(flow.client_conn.id)
        if (name not in (GIT, API) or flow.client_conn.sni != name
                or not flow.client_conn.tls_established or request.scheme != "https"
                or request.host != name or request.port != 443
                or server.address != (name, 443) or server.sni != name
                or not server.tls_established or server.via is not None
                or "proxy-authorization" in request.headers or "upgrade" in request.headers):
            return
        authorities = request.headers.get_all("host")
        if request.authority:
            authorities.append(request.authority)
        if len(authorities) != 1 or authorities[0] not in (name, name + ":443"):
            return
        if not approved(request):
            return
        auth = request.headers.get_all("authorization")
        if name == GIT and not auth:
            flow.response = http.Response.make(401, b"", {"WWW-Authenticate": 'Basic realm="GitHub"'})
            return
        expected = (["token dummy"], ["Bearer dummy"]) if name == API else ([PLACEHOLDER],)
        if auth not in expected:
            return
        request.headers["authorization"] = self.basic if name == GIT else self.bearer
        flow.response = None

    def responseheaders(self, flow):
        flow.request.headers.pop("authorization", None)


addons = [Github()]
