#!/usr/bin/env bash
# 장소 파일을 새로 빌드하고, 그 안의 스크립트를 Lune 위의 흉내 엔진에서 돌려 시험한다.
#   bash tools/test.sh                  전체(묶음마다 따로, 동시에)
#   bash tools/test.sh @play ["이름"]    묶음 하나, 또는 그 안에서 이 글자가 들어간 시험만
set -uo pipefail
cd "$(dirname "$0")/.."
mkdir -p build tools/.cache/test
rojo build default.project.json -o build/TrapRing.rbxl >/dev/null || exit 1
if [ $# -gt 0 ]; then
	exec lune run tests/run.luau "$@"
fi
SECONDS=0
suites=(rules traps bots screen play crowd)
pids=()
for s in "${suites[@]}"; do
	lune run tests/run.luau "@$s" >"tools/.cache/test/$s.log" 2>&1 &
	pids+=($!)
done
fail=0
for i in "${!suites[@]}"; do
	wait "${pids[$i]}" || fail=1
	cat "tools/.cache/test/${suites[$i]}.log"
done
passed=$(cat tools/.cache/test/{rules,traps,bots,screen,play,crowd}.log | grep -c '^  ok')
failed=$(cat tools/.cache/test/{rules,traps,bots,screen,play,crowd}.log | grep -c '^  FAIL')
echo
echo "모두 합쳐: ${passed}개 통과, ${failed}개 실패, ${SECONDS}초"
[ $fail -eq 0 ] && echo "TEST OK" || echo "TEST FAILED"
exit $fail
