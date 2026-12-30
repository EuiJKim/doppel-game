#!/usr/bin/env bash
# 수치를 맞춰 볼 때 쓰는 도구: 로봇 넷의 승률을 한 줄씩 낸다.
#   bash tools/sweep.sh 100 "Modes.quick.hp.3=3.5,Econ.clearStep=15"
set -euo pipefail
cd "$(dirname "$0")/.."
rojo build default.project.json -o build/DemonBoard.rbxl >/dev/null
n="${1:-100}"
export DB_SET="${2:-}"
export Q=1
for bot in normal ignore calc; do lune run tools/try.luau "$bot" "$n" 1; done
echo -n "첫 판 "; lune run tools/try.luau relaxed "$n" 0
