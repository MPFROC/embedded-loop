#!/usr/bin/env bash
# Install the example hooks into the current repository.
set -euo pipefail

repo="$(git rev-parse --show-toplevel)"
here="$(cd "$(dirname "$0")" && pwd)"

install -m 0755 "$here/commit-msg" "$repo/.git/hooks/commit-msg"
install -m 0755 "$here/pre-commit" "$repo/.git/hooks/pre-commit"
echo "installed $repo/.git/hooks/{commit-msg,pre-commit}"
echo "note: .git/hooks is not cloned; run this on every checkout."
