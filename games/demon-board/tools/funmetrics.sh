#!/usr/bin/env bash
# 재미의 대리 지표(docs/design.md 의 표)를 로봇으로 재서 표로 낸다.
#   bash tools/funmetrics.sh            씨앗 200개씩
#   bash tools/funmetrics.sh 40         씨앗 40개씩(빨리 볼 때)
#   bash tools/funmetrics.sh --write    docs/funmetrics.md 에도 적는다
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
rojo build default.project.json -o build/DemonBoard.rbxl >/dev/null
lune run tools/funmetrics.luau "$@"
