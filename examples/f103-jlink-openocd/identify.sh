#!/usr/bin/env bash
# Read the image identity back and compare it with the firmware commit.
#
# Usage: identify.sh [elf] [expected]
#   expected defaults to EL:<git HEAD>:<dirty> in the *current* repository.
#   Pass it explicitly when HEAD is a docs-only or bench-only commit after
#   the firmware build: identify.sh build/app.elf EL:6d09bef:0
set -euo pipefail
ELF="${1:-build/Debug/f103_skills_test.elf}"
EXPECT="${2:-}"
SERIAL="${JLINK_SERIAL:-000063728956}"

if [ -z "$EXPECT" ]; then
    DIRTY=0
    [ -z "$(git status --porcelain)" ] || DIRTY=1
    EXPECT="EL:$(git rev-parse --short HEAD):${DIRTY}"
fi

SYM="$(arm-none-eabi-nm "$ELF" | awk '$3=="g_build_identity"{print $1; exit}')"
[ -n "$SYM" ] || { echo "no g_build_identity symbol in $ELF" >&2; exit 1; }

LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT
if ! openocd -f interface/jlink.cfg \
        -c "transport select swd" \
        -c "jlink serial $SERIAL" \
        -f target/stm32f1x.cfg \
        -c "init" -c "halt" -c "mdb 0x${SYM} 64" \
        -c "resume" -c "shutdown" >"$LOG" 2>&1; then
    echo "identify failed: openocd could not read the target" >&2
    cat "$LOG" >&2
    exit 1
fi

# mdb prints hex bytes without an ASCII column; decode them before matching.
HEX="$(grep '^0x' "$LOG" | sed -E 's/^0x[0-9a-f]+: //' | tr -d ' \n')"
GOT="$(printf '%s' "$HEX" | xxd -r -p 2>/dev/null | grep -aoE 'EL:[0-9a-f]+:[01]' | head -1 || true)"
[ -n "$GOT" ] || { echo "identity string not found in output" >&2; cat "$LOG" >&2; exit 1; }

if [ "$GOT" != "$EXPECT" ]; then
    echo "identity mismatch: got ${GOT}, expected ${EXPECT}" >&2
    exit 2
fi

echo "identity ok: ${GOT}"
