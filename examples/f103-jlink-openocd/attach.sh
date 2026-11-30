#!/usr/bin/env bash
# Prove probe + target before trusting a measurement.
# `jlink serial` is OpenOCD's J-Link driver; other drivers use another flag.
set -euo pipefail
SERIAL="${JLINK_SERIAL:-000063728956}"
TARGET="${TARGET_CFG:-target/stm32f1x.cfg}"

openocd -f interface/jlink.cfg \
  -c "transport select swd" \
  -c "jlink serial $SERIAL" \
  -f "$TARGET" \
  -c "init" -c "halt" -c "reg pc" -c "mdw 0xE000ED00 2" -c "resume" -c "shutdown"
