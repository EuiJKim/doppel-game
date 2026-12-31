#!/usr/bin/env bash
# 회색 상자의 지표를 잰다. 100판에 3분쯤.   bash tools/metrics.sh [판 수] [--write]
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
rojo build default.project.json -o build/TrapRing.rbxl >/dev/null
lune run tools/metrics.luau "$@"
