# Agent sandbox

Run `codex`, `copilot` or `opencode` from inside a Git checkout. The
Home Manager launcher starts Bubblewrap in the current directory. The
checkout's physical path selects the profile. Launching from a profile
root or outside these directories fails.

## What each profile can access

| Checkout | Git checkouts the agent can read and edit | GitHub token |
| --- | --- | --- |
| `~/projects/personal/<repo>` | Personal checkouts, including siblings | Fine-grained, selected repositories |
| `~/projects/work/<repo>` | Work checkouts, including siblings | Classic, `repo` |
| `~/projects/public/<repo>` | Selected checkout only | Classic, `public_repo` |

**Local file access and GitHub permissions are separate.** A public session
can see only one checkout, but its token can write to other public repositories
where the account has write access. Visible checkouts include ignored files
and uncommitted changes. Keep secrets outside them.

Each CLI gets a private home with configuration, cache and history under
`~/.local/state/agent-sandbox/<profile>/<cli>`. Public sessions also separate
state by checkout. Sandboxed Codex shares one ChatGPT login across profiles.
The launcher hides the rest of the host home and the other profiles. It
mounts Git configuration, hooks, shared skills and agent instructions
read-only. Agents can read the Nix store and use the Nix daemon for builds.

All three profiles use separate network namespaces, even when GitHub access is disabled. slirp4netns
provides outbound access and blocks host loopback. The public Raven checkout
has [additional graphics access](#tests-that-need-desktop-or-gpu-access).

The launcher discovers checkouts at startup, including those under grouping
directories. It skips symlink aliases, invalid checkouts and repositories with
nested mounts. Files outside checkouts and other projects' extra mounts stay
hidden. Run `jq .writableSiblingCheckouts /run/agent-sandbox/info` inside the sandbox
to see the list. Restart the CLI to pick up new repositories.

## Preview an image in the host browser

In the session that created the image, run `open-url sandbox:/mnt/data/diagram.png`.
Approve the desktop prompt to open the preview. The terminal does not need
a system-wide handler for `sandbox:` links.

Use a regular PNG, JPEG, GIF, WebP or SVG file up to 16 MiB directly under
`/mnt/data`. The sandbox sends the image bytes to the host. The launcher
embeds them in a private HTML page and removes the page when the session
ends. Save a copy in the checkout if you need it later.

## GitHub access

Git and `gh` send placeholder credentials to a local relay. The relay
connects through a Unix socket to the profile's mitmproxy service. SOPS
decrypts the token on the host. The service checks the GitHub destination,
TLS connection and request route before replacing the placeholder. The
sandbox receives the socket and public CA certificate. The token and CA
private key stay on the host.

Git signs commits separately. All profiles share a dedicated host
`ssh-agent` through `SSH_AUTH_SOCK`. The sandbox receives the public signing
key and can request signatures. It has no access to the private key file
or the user's normal SSH agent. See [Commit signing](#commit-signing).

The launcher mounts `modules/agents [n]/sandbox.md` as each CLI's instruction
file. It tells agents to create PRs only on request, verify draft status,
and leave marking ready, enabling auto-merge and merging to the user.
These are instructions. The proxy permits GraphQL mutations.

Organisation IP allowlists still apply. Verify that the host uses an
approved network or VPN before testing access to restricted repositories.
Check `jq '{profile, githubProxy}' /run/agent-sandbox/info`. A false value
means the launcher did not mount a proxy. If a service fails, keep your
commits and PR text locally.

### Profile proxies

Any process with access to the socket can use the profile token. The proxy
does not enforce checkout selection, fork ownership or draft-only PRs.
Check branch protections, bypass rights and account policy before enabling
a profile. Before exposing a socket, each service calls GitHub to verify that the
token is valid and belongs to Pallaxis (account ID 20577151). Work and public
also require the exact classic scope. Personal requires a fine-grained token.
Check its selected repositories and permissions in GitHub settings because
the account endpoint does not report them. The work token can access private
repositories across organisations wherever the account and policy permit.
The public token can write to public repositories where the account can write.

1. Provision separate tokens in the user's SOPS file. Personal uses a
   fine-grained PAT under `github-proxy-personal`. Public uses a classic PAT
   with only `public_repo` under `github-proxy-public`. Work uses a classic
   PAT with only `repo` under `github-proxy-work`.
2. Select the profiles in `proxyProfiles` in `modules/agents [n]/agents.nix`.
   Rebuild and relaunch. Check `systemctl --user status github-proxy-personal`
   on the host and `githubProxy` inside the session. A restart rotates the
   service CA and socket. Relaunch existing sessions after a restart.
3. Use HTTPS remotes ending in `.git`. Check `git fetch`, `gh repo view`
   and `gh pr list`. With approved write access, use `git push` and
   `gh pr create --draft`. Leave ready and merge actions to the user.
4. To disable authentication, remove the profile from `proxyProfiles`,
   rebuild and relaunch. This does not revoke a token on GitHub.

Only Git's GitHub configuration and the gh launcher select the relay.
Other programs retain their normal TLS settings. The gh launcher suppresses
`gh auth token` so Copilot cannot mistake a placeholder for a provider login.
Run `scripts/test-mitmproxy.sh` for the isolated synthetic suite.

### Public contributions

Create the fork on GitHub first. Add its HTTPS remote from a host terminal
because the sandbox protects repository configuration. For example, run
`git remote add fork https://github.com/Pallaxis/raven.git` in the Raven
checkout. With approval to publish, push the topic branch to the fork and
open a draft against the upstream repository.

```bash
git push fork HEAD:refs/heads/topic
gh pr create --repo mirkobrombin/raven --head Pallaxis:topic --draft
```

## First use

Run `codex-default` from a host terminal to use Codex's built-in sandbox
anywhere, including outside Git checkouts. It uses `~/.codex-default` for
configuration, login and history. Sign in once with `codex-default login`.
It inherits the host environment and has no Bubblewrap profile restrictions.

Keep checkouts under `~/projects/personal`, `~/projects/work`, or
`~/projects/public`. To edit the agents repo, use a separate clone under
`~/projects/personal/agents`. A host timer runs code from `~/.agents`, so
review updates before pulling them into that live installation.

### Codex login

Close old sandboxed Codex sessions before switching to the shared login.
After rebuilding, run `codex login --device-auth` once from a trusted personal
checkout. On first use, each profile archives its old login in its own
`.codex/auth.json.before-sharing`. The launcher does not copy those tokens
into the shared store. Treat the archives as credentials.

Only sandboxed Codex mounts `~/.local/state/agent-sandbox/codex-auth`.
All three profiles can read and change that login, including code running
in a public project. Running `codex logout` clears the shared login.
Close open sessions before changing accounts. `codex-default` stays separate.

Each sandbox starts a local refresh coordinator. It locks the shared directory
during refresh and waits for Codex to save the new credentials. Concurrent
sessions reuse the result. If a refresh was interrupted before Codex saved
it, sign in again. The launcher relies on Codex's refresh URL override and
file storage behavior. Rerun the concurrent startup test after CLI upgrades.

### Other CLIs

Sign in separately for Copilot and OpenCode in each profile. Use device-code
login when available because personal and public projects cannot receive browser callbacks
through host localhost. OpenCode runs with a private server inside Bubblewrap.

### Copilot login

From a checkout in each profile you use, run `copilot login --device-code`
and follow the GitHub prompt. Then start `copilot`. The sandbox has no desktop
keyring, so Copilot may ask to save its login in its private profile directory.
Processes in that Copilot profile can read credentials saved there.

If Copilot reports that GitHub CLI could not provide a token for the selected
account, quit and repeat the device login in that same profile. Copilot can
[fall back to GitHub CLI credentials](https://docs.github.com/en/copilot/how-tos/copilot-cli/set-up-copilot-cli/authenticate-copilot-cli).
The launcher supplies no repository credentials for that fallback.

### Commit signing

Check `jq .signingMissing /run/agent-sandbox/info`. The launcher mounts
the signing socket and public key only when both exist on the host. An empty list does not guarantee that the key is loaded.

Create a dedicated key once on the host. Register only the
public key on GitHub as a **signing key**. Keep your existing login key separate.

```sh
ssh-keygen -t ed25519 -f ~/.ssh/agent-signing -C agent-signing
cat ~/.ssh/agent-signing.pub
```

The dedicated agent starts at login and loads `~/.ssh/agent-signing` on
every start. Leave the passphrase empty for unattended loading. Anyone
who obtains the private key file can then use it without a passphrase.
After creating or replacing the key, restart the service on the host
and open a new sandbox session.

```sh
systemctl --user restart agent-signing.service
SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/agent-signing/socket" ssh-add -T ~/.ssh/agent-signing.pub
```

If you choose a passphrase, load the key manually after each agent start
with `SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/agent-signing/socket" ssh-add ~/.ssh/agent-signing`
before running the verification command.

Commits require a signature by default. The socket lets any process inside
the sandbox sign data. A signature identifies the key and gives no assurance
that you reviewed the change.

## Tests that need desktop or GPU access

Only `~/projects/public/raven` gets direct graphics access. The launcher
matches the physical checkout path, so replacing the repo at that path
grants the replacement the same permissions. Remove `ravenCheckout` from
the launcher settings to disable the exception.

Launch the CLI from your Wayland session. Check `wayland` and `gpu` in
`/run/agent-sandbox/info` before testing. These indicate mounts, not a
successful driver probe. All processes in this checkout can talk to your
actual compositor and GPU driver. They may be able to read clipboard data
or capture desktop content depending on compositor policy. The launcher
does not mount the session bus, host input devices or X11 socket.

The launcher exposes the existing Raven FHS wrapper through `RAVEN_FHS`.
It mounts `~/.local/share/raven/shadow-warrior-2` at `/prefix` with a
temporary writable overlay. The game and agent can read the original
prefix, including saves. Prefix changes disappear when the session ends.
Save diagnostic logs in the checkout. The normal public network, shared
Codex login, signing and GitHub proxy settings still apply.

From a fresh Raven sandbox, check Vulkan and run the checkout build with

```bash
"$RAVEN_FHS" "$VULKANINFO" --summary
"$RAVEN_FHS" "$PWD/build/runtime/raven" --run-process --execution=native --desktop=wayland \
  "$RAVEN_PREFIX/drive_c/Games/Shadow Warrior 2/ShadowWarrior2.exe"
```

For other checkouts, run headless tests in the sandbox. If a test needs the desktop or GPU,
review the command and build before running it on the host. If the checkout
has a read-only log mount, the agent can inspect the results there. Check
`extraMounts` in `/run/agent-sandbox/info` for the path.

## Verify the prompt-free launchers

The three launchers enable automatic command approval inside Bubblewrap.
To restore CLI approval prompts, set `promptFree = false` in
[agents.nix](../modules/agents%20%5Bn%5D/agents.nix), rebuild and start new sessions.

Run the acceptance suite from a host terminal on `night`. You can run it
before switching to a new configuration.

```sh
cd ~/.nixos
bash scripts/test-agent-sandbox.sh
```

The suite builds the launcher from the working tree. It uses temporary
checkouts, separate test homes, credential isolation checks and a temporary signing key.
It leaves your normal approval settings unchanged.

The suite checks a plain shell with proxies disabled and uses disposable
proxy sockets with the configured profiles through the actual shell tools of
Codex, Copilot and OpenCode in each of the three profiles. The test launcher
enables unrestricted CLI permissions in its temporary configuration. A local
HTTP server supplies a scripted tool call in place of a paid model request.
The test verifies the tool result, signed commit and subprocess cleanup.
OpenCode runs with a private server and no third-party plugins.

The checks cover checkout selection, nested mounts, Git protections, profile
state, hidden host paths and sockets, network namespaces, host loopback and
outbound HTTPS. The suite also tests failed launches and the untrusted Nix
daemon with a real build. No real login or GitHub write is required.

| Result | Meaning |
| --- | --- |
| `PASS` (exit 0) | All required checks passed, including live networking. |
| `INCOMPLETE` (exit 2) | This environment lacks `/dev/net/tun`. All profiles ran offline with a simulated network startup signal. Rerun on the host. |
| Failure | Inspect the failed check and restore prompts if the boundary is in doubt. |

Only the final suite result counts. Run the suite again after changes to
the launcher or CLI versions, before activating them. Test live
account permissions and hardware access separately when needed.

## Limits

- Keep separate projects as siblings. A repository nested inside the writable
  checkout is part of that writable tree. Linked worktrees share Git objects,
  refs and metadata, so commits can affect shared history across checkouts.
  Configure tracking branches from the host.
- The launcher rejects nested mounts, symlinked Git metadata, custom hooks
  paths, local config includes and linked worktrees across profiles. Add
  occasional host paths to `extraMounts` in `agents.nix`. They default to read-only.
- Sandboxed Codex shares login credentials across profiles. CLI history stays
  separate by profile and, for public projects, by checkout.
  Programs can send visible data over the network. All three proxy profiles
  block host loopback but can reach LAN addresses. The Nix store is visible and
  daemon builds can consume host resources.
- Restic excludes `~/projects/work/` and sandbox state. Personal and public
  projects follow the usual backup rules.

## Proxy tests

Run `scripts/test-mitmproxy.sh` for isolated Git and gh tests. The suite uses
synthetic credentials, a disposable HTTPS origin and local Git repositories.
Run `scripts/test-agent-sandbox.sh` to check the packaged launcher, signing,
mounts and service failure handling. Verify live permissions separately.
