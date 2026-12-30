#!/usr/bin/env bash
# 2D 판의 대표 장면을 docs/scenes/*.json 으로 뽑는다. 형식: tools/BOARD_SCENE_FORMAT.md
#   bash tools/dump_board.sh [씨앗]
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build docs/scenes
rojo build default.project.json -o build/DemonBoard.rbxl >/dev/null
lune run tools/dump_board.luau "$@"
