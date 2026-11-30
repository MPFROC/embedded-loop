#!/usr/bin/env bash
# Build the field project. Usage: ./build.sh [project-dir]
set -euo pipefail
cd "${1:-.}"
cmake --preset Debug
cmake --build --preset Debug -j
