#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
packages=$(nix build --no-link --print-out-paths .#nixosConfigurations.night.pkgs.{mitmproxy,socat,gh,git,bubblewrap,openssl,python3,slirp4netns,bash})
path=
while read -r package; do
    if [[ -d $package/bin ]]; then path="${path:+$path:}$package/bin"; fi
done <<< "$packages"
exec env -i PATH="$path" python3 -IB scripts/agent-sandbox/test_mitmproxy.py "$@"
