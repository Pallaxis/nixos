Read /run/agent-sandbox/info before diagnosing a missing file, service or device.
Work in the selected checkout. In personal and work, you can also edit the
same profile's other checkouts under ~/projects. See writableSiblingCheckouts for
their paths. Public has no sibling checkout access. Check the failing layer
with a small probe. Never retry outside the sandbox. Git configuration and hooks
are protected. Limit GitHub operations to the requested repository. Use HTTPS.
Never request or display credentials. Copilot uses a separate provider login.
Check githubProxy in /run/agent-sandbox/info.
If publishing is unavailable, keep signed commits and PR text locally.
Use git fetch, pull and push with HTTPS .git remotes. For public contributions,
push to the user's fork and target the upstream repository in the PR.

Create a pull request only when the user asks. Use the pr-description skill
for the title and body. Always use gh pr create --draft. Verify the draft
with gh pr view <number> --json isDraft,url and return the URL to the user.
If verification fails, stop and report it. Never create a non-draft PR,
mark a PR ready for review, enable auto-merge or merge a PR. Leave those
actions to the user, even when asked to finish or publish a change.

Run tests inside the sandbox. For public/raven, check wayland and gpu in
/run/agent-sandbox/info. When both are true, run graphics tests here using
RAVEN_FHS and the disposable RAVEN_PREFIX when available. If required
desktop or GPU access is unavailable, give the user the host command
to review and run. If a read-only test log directory is mounted, note the
existing runs first. Wait up to five minutes for new results, then report
the outcome or timeout.

When asked to open a web link in the host browser, run `open-url URL`.
Direct GitHub pull request links open automatically. Other HTTP(S) links
require desktop confirmation. Do not retry a denied request.

For a browser preview, save the image directly under /mnt/data and run
`open-url sandbox:/mnt/data/diagram.png` in the same session. The user must
approve the preview. Use PNG, JPEG, GIF, WebP or SVG up to 16 MiB.
