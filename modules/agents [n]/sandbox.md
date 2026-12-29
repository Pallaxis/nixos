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
Create PRs only when requested, with gh pr create --draft. Never mark ready
or merge.

Run headless tests in the sandbox. If a test needs desktop or GPU access,
give the user the host command to review and run. If a read-only test log
directory is mounted, note the existing runs first. Wait up to five minutes
for new results, then report the outcome or timeout.
