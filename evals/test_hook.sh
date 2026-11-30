#!/usr/bin/env bash
# Hook matrix: the commit-msg and pre-commit examples, pass and fail.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOOKS="$ROOT/examples/commit-msg"
pass=0
fail=0
dirs=()

cleanup() {
    for d in "${dirs[@]}"; do rm -rf "$d"; done
}
trap cleanup EXIT

check() { # name got want
    if [ "$2" -eq "$3" ]; then
        pass=$((pass + 1))
        echo "PASS $1"
    else
        fail=$((fail + 1))
        echo "FAIL $1 (got $2 want $3)"
    fi
}

new_repo() {
    local d
    d="$(mktemp -d)"
    dirs+=("$d")
    git -C "$d" init -q
    git -C "$d" config user.name t
    git -C "$d" config user.email t@t
    git -C "$d" config commit.gpgsign false
    install -m 0755 "$HOOKS/commit-msg" "$d/.git/hooks/commit-msg"
    install -m 0755 "$HOOKS/pre-commit" "$d/.git/hooks/pre-commit"
    printf '%s\n' "$d"
}

try_commit() { # dir file content message -> exit code
    local d=$1 file=$2 content=$3 msg=$4 rc
    printf '%s\n' "$content" > "$d/$file"
    git -C "$d" add "$file"
    printf '%s\n' "$msg" > "$d/msg"
    set +e
    ( cd "$d" && git commit -q -F msg ) >/dev/null 2>&1
    rc=$?
    set -e
    printf '%s\n' "$rc"
}

ALL=$'Measured: 1\nRefuted: none\nExperiment: E-1'

d=$(new_repo); check "firmware: no verdict" "$(try_commit "$d" a.c 'int x;' 'no verdict')" 1
d=$(new_repo); check "firmware: only Measured" "$(try_commit "$d" a.c 'int x;' 'Measured: 1')" 1
d=$(new_repo); check "firmware: only Refuted" "$(try_commit "$d" a.c 'int x;' 'Refuted: none')" 1
d=$(new_repo); check "firmware: all three" "$(try_commit "$d" a.c 'int x;' "$ALL")" 0
d=$(new_repo); check "docs only" "$(try_commit "$d" a.txt 'docs' 'docs only')" 0
d=$(new_repo); check "staged BENCH_" "$(try_commit "$d" a.c 'int x; // BENCH_foo' "$ALL")" 1
d=$(new_repo); check "staged #region DEBUG" "$(try_commit "$d" a.c '// #region DEBUG' "$ALL")" 1

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
