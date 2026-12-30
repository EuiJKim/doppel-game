#!/usr/bin/env bash
# 장소 파일을 새로 빌드하고, 그 안의 스크립트를 Lune 위의 흉내 엔진에서 돌려 시험한다.
#   bash tools/test.sh            전체
#   bash tools/test.sh "저장"      이름에 이 글자가 들어간 시험만
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
rojo build default.project.json -o build/DemonBoard.rbxl >/dev/null
lune run tests/run.luau "$@"
