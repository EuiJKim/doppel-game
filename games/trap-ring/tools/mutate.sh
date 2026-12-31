#!/usr/bin/env bash
# 일부러 고장 내 보기: 코드를 한 군데씩 틀리게 바꾸고, 시험이 그것을 잡아내는지 본다.
# 원본은 건드리지 않는다. 임시 폴더에 베낀 것을 고친다.   bash tools/mutate.sh
set -uo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

mutate() { # 설명, 파일, 원래 글, 바꿀 글, 돌릴 묶음
	local label="$1" file="$2" from="$3" to="$4" suite="$5"
	rm -rf "$WORK/g"
	mkdir -p "$WORK/g"
	cp -r src tests default.project.json "$WORK/g/"
	mkdir -p "$WORK/g/build"
	if ! python3 -I - "$WORK/g/$file" "$from" "$to" <<'PY'; then
import sys
path, old, new = sys.argv[1:4]
text = open(path, encoding="utf-8").read()
if text.count(old) != 1:
    sys.exit("바꿀 곳을 정확히 한 군데 찾지 못했다: " + old)
open(path, "w", encoding="utf-8").write(text.replace(old, new))
PY
		echo "건너뜀  $label"
		return
	fi
	(
		cd "$WORK/g" || exit 9
		rojo build default.project.json -o build/TrapRing.rbxl >/dev/null || exit 9
		lune run tests/run.luau "@$suite"
	) >"$WORK/log" 2>&1
	local code=$?
	if [ $code -eq 9 ]; then
		echo "건너뜀  $label (빌드 실패)"
	elif [ $code -ne 0 ]; then
		echo "잡음    $label  -> $(grep -m1 'FAIL' "$WORK/log" | sed 's/^ *FAIL *//' | cut -c1-60)"
	else
		echo "놓침    $label"
	fi
}

run() {
	mutate "자폭해도 항아리를 다 준다" src/shared/Rules.luau "local kept = pot * Config.BOOM_KEEP" "local kept = pot" rules
	mutate "칸 순서를 보지 않는다" src/shared/Rules.luau "if cell ~= Track.nextCell(prev) then" "if false then" rules
	mutate "같은 함정을 두 번 겪을 수 있다" src/shared/Rules.luau "if seat.resolved then
		return false" "if false then
		return false" rules
	mutate "한 단계 올릴 때 위상이 튄다" src/shared/Traps.luau "phases[index] = Traps.phase(trap, index, t)" "phases[index] = trap.phases[index]" traps
	mutate "징검돌 틈이 뛰는 거리보다 넓다" src/shared/Traps.luau "gap = { 3, 4, 5 }" "gap = { 3, 4, 9 }" traps
	mutate "다리가 예고 없이 꺼진다" src/shared/Traps.luau "warn = 0.6," "warn = 0.1," traps
	mutate "함정이 바뀌어도 로봇이 길을 다시 계산하지 않는다" src/shared/Bots.luau "if same and trap and trap.motion == motion then" "if true then" bots
	mutate "로봇이 한참 늦게 날아간다" src/shared/Bots.luau "local at = record.t0 + trace.tick * DT" "local at = record.t0 + trace.tick * DT + 0.4" bots
	mutate "배율을 준 화면이 왼쪽 위에 몰린다" src/client/Hud.luau "root.Size = UDim2.fromScale(1 / want, 1 / want)" "" screen
	mutate "딱지가 많아지면 배치 도구를 지운다" src/client/Hud.luau "if count >= BADGE_MAX and oldest then
		oldest:Destroy()" "if count >= BADGE_MAX and oldest then
		badges:GetChildren()[1]:Destroy()" screen
	mutate "막대에 맞아도 모른다" src/client/Runner.luau "if Traps.hit(trap.motion, now, x, feet, z) then" "if false then" play
	mutate "옆길로 가도 거둔 것으로 친다" src/client/Runner.luau "if mine and tookSide then" "if false then" play
	mutate "다시 생긴 캐릭터가 기다리는 발판에 갇힌다" src/client/Runner.luau "if feet > 15 then" "if false then" play
	mutate "조금 이른 소식을 버린다" src/server/MatchService.luau "t - item.at < Config.REPORT_HOLD" "false" play
	mutate "나간 사람의 함정이 남는다" src/shared/Rules.luau "removeTrap(m, trap, \"leave\")" "" crowd
	mutate "소리 사본을 지우지 않는다" src/client/Sfx.luau "			copy:Destroy()" "" crowd
}
run
