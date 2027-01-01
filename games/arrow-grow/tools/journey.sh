#!/usr/bin/env bash
# 환생과 끝없는 성의 진행을 실제 규칙 코드로 재서 찍는다(docs/v3/metrics.md 의 숫자).
#   bash tools/journey.sh [사람 수] [exact|first|days|choice|rebirth|flow|morning]
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
rojo build default.project.json -o build/ArrowGrow.rbxl >/dev/null
lune run tests/journey.luau "$@"
