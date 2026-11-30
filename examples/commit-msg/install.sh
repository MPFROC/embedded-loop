#!/usr/bin/env bash
# Install the example commit-msg hook into the current repository.
set -euo pipefail

repo="$(git rev-parse --show-toplevel)"
here="$(cd "$(dirname "$0")" && pwd)"

install -m 0755 "$here/commit-msg" "$repo/.git/hooks/commit-msg"
echo "installed $repo/.git/hooks/commit-msg"
echo "note: .git/hooks is not cloned; run this on every checkout."
