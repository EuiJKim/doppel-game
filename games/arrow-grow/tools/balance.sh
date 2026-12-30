#!/usr/bin/env bash
# 지금 설정(Config.luau)으로 화살마다 얻는 데 걸리는 시간을 계산해서 보여 준다.
#   bash tools/balance.sh [판 수]
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
rojo build default.project.json -o build/ArrowGrow.rbxl >/dev/null
lune run tests/balance.luau "$@"
