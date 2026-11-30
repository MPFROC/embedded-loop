#!/usr/bin/env bash
# Prove probe + target before trusting a measurement.
# `jlink serial` is OpenOCD's J-Link driver; other drivers use another flag.
set -euo pipefail
SERIAL="${JLINK_SERIAL:-000063728956}"
TARGET="${TARGET_CFG:-target/stm32f1x.cfg}"
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT

if ! openocd -f interface/jlink.cfg \
        -c "transport select swd" \
        -c "jlink serial $SERIAL" \
        -f "$TARGET" \
        -c "init" -c "halt" -c "reg pc" -c "mdw 0xE000ED00 2" \
        -c "resume" -c "shutdown" >"$LOG" 2>&1; then
    echo "link not proven: openocd failed" >&2
    cat "$LOG" >&2
    exit 1
fi

grep -q "DPIDR 0x" "$LOG" || { echo "no DPIDR in output" >&2; cat "$LOG" >&2; exit 1; }
grep -q "pc: 0x" "$LOG" || { echo "no PC in output" >&2; cat "$LOG" >&2; exit 1; }

VT="$(grep -oE 'VTarget = [0-9.]+ V' "$LOG" | grep -oE '[0-9.]+' | head -1 || true)"
[ -n "$VT" ] || { echo "no target voltage in output" >&2; cat "$LOG" >&2; exit 1; }
awk -v v="$VT" 'BEGIN { exit !(v >= 3.0 && v <= 3.6) }' || {
    echo "target voltage ${VT} V outside 3.0-3.6 V" >&2
    exit 1
}

DPIDR="$(grep -oE 'DPIDR 0x[0-9a-f]+' "$LOG" | head -1 | awk '{print $2}')"
echo "link proven: serial=${SERIAL} dpidr=${DPIDR} vtarget=${VT}V"
