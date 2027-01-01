#!/usr/bin/env bash
# 1판과 2판의 "쏟아지고 부서지는 정도"를 같은 사람 모형으로 재서 표로 찍는다(docs/v2/metrics.md 의 숫자).
#   bash tools/metrics.sh [판 수] [1판 커밋] [2판 커밋]
# 1판과 2판은 깃에서 꺼내 tools/.cache 에 빌드한다. 3판의 진행은 tools/journey.sh 로 잰다.
set -euo pipefail
cd "$(dirname "$0")/.."
RUNS="${1:-2000}"
V1="${2:-a48dc3d}"
V2="${3:-7a4e2d9}"
place() {
	local out="tools/.cache/$1"
	rm -rf "$out" && mkdir -p "$out"
	git archive "$2" src default.project.json | tar xf - -C "$out"
	rojo build "$out/default.project.json" -o "$out/$1.rbxl" >/dev/null
}
place v1 "$V1"
place v2 "$V2"
lune run tests/metrics.luau tools/.cache/v1/v1.rbxl tools/.cache/v2/v2.rbxl "$RUNS"
