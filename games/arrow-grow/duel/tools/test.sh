#!/usr/bin/env bash
# 장소 파일을 새로 빌드하고, 그 안의 스크립트를 Lune 위의 흉내 엔진에서 돌려 시험한다.
# 시험 하나하나를 따로 띄워 CPU 수만큼 동시에 돌리고(긴 것부터), 결과는 원래 차례로 모아서 보여 준다.
#   bash tools/test.sh            전체
#   bash tools/test.sh "저장"      이름에 이 글자가 들어간 시험만
#   DUEL_JOBS=1                  동시에 돌릴 수(기본: CPU 수)
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
rojo build default.project.json -o build/ArrowDuelTest.rbxl >/dev/null

started=$(date +%s)
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
DUEL_LIST=1 lune run tests/run.luau "$@" >"$out/list"
total=$(wc -l <"$out/list")
if [ "$total" -eq 0 ]; then
	echo "그런 이름의 시험이 없다"
	exit 1
fi
export OUT="$out"
# 시험이 떨어져도 나머지는 계속 돈다. 끝까지 돌았는지는 아래에서 마지막 줄로 확인한다.
xargs -P "${DUEL_JOBS:-$(nproc)}" -I{} bash -c \
	'DUEL_ONLY={} lune run tests/run.luau >"$OUT/{}.log" 2>&1 || true' <"$out/list"

passed=0 failed=0 checks=0 group=""
for index in $(sort -n "$out/list"); do
	log="$out/$index.log"
	summary=$(grep -E '^[0-9]+개 통과, [0-9]+개 실패, 확인 [0-9]+가지' "$log" | tail -1 || true)
	name=$(grep -m1 -E '^\[.*\]$' "$log" || true)
	if [ -n "$name" ] && [ "$name" != "$group" ]; then
		group="$name"
		printf '\n%s\n' "$group"
	fi
	if [[ "$summary" =~ ^([0-9]+)개\ 통과,\ ([0-9]+)개\ 실패,\ 확인\ ([0-9]+)가지 ]] &&
		[ $((BASH_REMATCH[1] + BASH_REMATCH[2])) -eq 1 ]; then
		passed=$((passed + BASH_REMATCH[1]))
		failed=$((failed + BASH_REMATCH[2]))
		checks=$((checks + BASH_REMATCH[3]))
		grep -vE '^$|^\[.*\]$|^[0-9]+개 통과' "$log" || true
	else
		failed=$((failed + 1))
		echo "  FAIL  ${index}번 시험이 끝까지 돌지 못했다"
		cat "$log"
	fi
done
printf '\n%d개 통과, %d개 실패, 확인 %d가지, %d초\n' "$passed" "$failed" "$checks" "$(($(date +%s) - started))"
[ "$failed" -eq 0 ]
