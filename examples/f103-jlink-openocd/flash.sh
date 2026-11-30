#!/usr/bin/env bash
# Flash and verify, then stop. Reset is a separate, observable step:
# `program ... reset exit` failed at the reset step on this J-Link/OpenOCD
# while the flash itself verified. Do not treat that as a failed flash.
# After reset, run identify.sh to compare the image with the firmware commit.
#
# Usage: JLINK_SERIAL=... ./flash.sh [elf]
set -euo pipefail
ELF="${1:-build/Debug/f103_skills_test.elf}"
SERIAL="${JLINK_SERIAL:-000063728956}"

openocd -f interface/jlink.cfg \
  -c "transport select swd" \
  -c "jlink serial $SERIAL" \
  -f target/stm32f1x.cfg \
  -c "program $ELF verify" \
  -c "shutdown"
