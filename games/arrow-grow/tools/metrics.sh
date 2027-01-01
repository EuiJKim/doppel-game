#!/usr/bin/env bash
# 1판과 2판의 "쏟아지고 부서지는 정도"를 같은 사람 모형으로 재서 표로 찍는다(docs/v2/metrics.md 의 숫자).
#   bash tools/metrics.sh [판 수] [1판 커밋]
# 1판은 깃에서 꺼내 tools/.cache/v1 에 빌드한다.
set -euo pipefail
cd "$(dirname "$0")/.."
RUNS="${1:-2000}"
V1="${2:-a48dc3d}"
OUT="tools/.cache/v1"
rm -rf "$OUT" && mkdir -p "$OUT" build
git archive "$V1" src default.project.json | tar xf - -C "$OUT"
rojo build "$OUT/default.project.json" -o "$OUT/v1.rbxl" >/dev/null
rojo build default.project.json -o build/ArrowGrow.rbxl >/dev/null
lune run tests/metrics.luau "$OUT/v1.rbxl" "$RUNS"
