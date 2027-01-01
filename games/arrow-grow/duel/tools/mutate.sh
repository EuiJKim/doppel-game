#!/usr/bin/env bash
# 일부러 고장 내 보기: 코드를 한 군데씩 틀리게 바꾸고, 시험이 그것을 잡아내는지 본다.
# 원본은 건드리지 않는다. 임시 폴더에 베낀 것을 고친다.   bash tools/mutate.sh
set -uo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
number=0

mutate() { # 설명, 파일, 원래 글, 바꿀 글, 돌릴 시험 이름의 일부
	number=$((number + 1))
	while [ "$(jobs -rp | wc -l)" -ge "$(nproc)" ]; do wait -n; done
	one "$number" "$@" &
}

one() {
	local home="$WORK/$1" label="$2" file="$3" from="$4" to="$5" name="$6"
	mkdir -p "$home/build"
	cp -r src tests default.project.json "$home/"
	if ! python3 -I - "$home/$file" "$from" "$to" <<'PY'; then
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
		cd "$home" || exit 9
		rojo build default.project.json -o build/ArrowDuelTest.rbxl >/dev/null || exit 9
		lune run tests/run.luau "$name"
	) >"$home/log" 2>&1
	local code=$?
	if [ $code -eq 9 ]; then
		echo "건너뜀  $label (빌드 실패)"
	elif [ $code -ne 0 ]; then
		echo "잡음    $label  -> $(grep -m1 -A1 'FAIL' "$home/log" | tail -1 | sed 's/^ *- *//' | cut -c1-70)"
	else
		echo "놓침    $label"
	fi
}

R=src/shared/DuelRules.luau
M=src/client/Main.luau
mutate "피할 길을 확인하지 않고 알린다" $R "if not fair(state, fresh) then" "if false then" "씨앗 750개"
mutate "물결을 셋까지 겹친다" $R "if waves(state) >= O.waves then" "if waves(state) >= 3 then" "물결은 둘까지"
mutate "팔이 다른 공격과 함께 나온다" $R "		if till > t then" "		if false then" "물결은 둘까지"
mutate "열차가 내 줄을 비껴간다" $R "{ [mine] = true }" "{ [mine % 5 + 1] = true }" "물결은 둘까지"
mutate "구르는 내내 안 맞지 않는다" $R "t <= dash.at + P.rollSafe + 1e-9" "false" "아슬"
mutate "맞은 뒤 바로 또 맞는다" $R "state.safeUntil = t + P.hitSafe" "state.safeUntil = t" "목숨 하나"
mutate "판정을 프레임마다 한 번만 본다" $R "while state.left >= TICK - 1e-9 and not state.over do" "if state.left >= TICK then state.t += state.left - TICK state.left = TICK end while state.left >= TICK - 1e-9 and not state.over do" "프레임에서 같다"
mutate "주저앉아도 떠 있던 공격이 남는다" $R "	clearAttacks(state, true)" "" "무기 부수기"
mutate "도움 목숨이 없다" src/shared/DuelConfig.luau "player.lives + math.max(0, lost - player.helpAfter + 1)" "player.lives" "numbers.md"
mutate "바위가 너무 단단하다" src/shared/DuelConfig.luau "hp = 0.35," "hp = 1.2," "보통 사람"
mutate "열차 알림이 짧다" src/shared/DuelConfig.luau "		warn = 1.1,
		halfWidth" "		warn = 0.6,
		halfWidth" "실수 없는 사람"
mutate "진 화면에서 바로 눌려 넘어간다" $M "return screenAge >= DuelConfig.Flow.restartDelay" "return true" "다시 시작"
mutate "다시 시작이 구르기 키를 안 받는다" $M "		again()
		return" "		return" "다시 시작"
mutate "새 판에 철판이 안 돌아온다" src/client/DuelView.luau "BossModel.restore(boss)" "" "다시 시작"
mutate "죽어도 판이 안 끝난다" $M "state.over = \"lose\"
			finish()" "" "죽거나"
mutate "Space 를 안 삼킨다" src/client/DuelInput.luau "return Enum.ContextActionResult.Sink" "return Enum.ContextActionResult.Pass" "죽거나"
mutate "새 몸의 점프를 안 막는다" src/client/DuelBody.luau "humanoid.JumpHeight = 0" "" "죽거나"
mutate "카메라를 처음 한 번만 맞춘다" src/client/DuelCamera.luau "if camera.CameraType ~= Enum.CameraType.Scriptable then" "if false then" "창을 벗어나거나"
mutate "좁은 화면에서 시야각을 안 넓힌다" src/client/DuelCamera.luau "return math.clamp(need, CAMERA.fov, CAMERA.maxFov)" "return CAMERA.fov" "네 귀"
mutate "창을 벗어나도 계속 쏜다" src/client/DuelInput.luau "	mouseHeld = false
	padHeld = false
end" "end" "창을 벗어나거나"
mutate "휴대전화가 저절로 쏘지 않는다" src/client/DuelInput.luau "return true -- " "return mouseHeld -- " "휴대전화: 저절로"
mutate "기본 점프 단추가 되살아난다" src/client/DuelHud.luau "jump.Visible = false" "" "휴대전화: 저절로"
mutate "열차 그림이 판정보다 앞선다" src/client/DuelView.luau "local front = head - (index - 1) * CAR_LENGTH" "local front = head - (index - 1) * CAR_LENGTH + 14" "같은 자리"
mutate "팔 그림이 판정과 어긋난다" src/client/DuelView.luau "arm.base = world(DuelHazard.armX(hazard, now), 2.6, -5)" "arm.base = world(DuelHazard.armX(hazard, now) + 7, 2.6, -5)" "같은 자리"
mutate "철판이 두 장씩 떨어진다" src/client/DuelView.luau "		dropPlate(true)" "		dropPlate(true) dropPlate(true)" "화면 코드로 싸운다: fast"
mutate "화살이 적게 나간다" $M "volley + dt * rate)" "volley + dt * rate * 0.5)" "휴대전화: 저절로"
mutate "번쩍임을 막지 않는다" src/client/Comfort.luau "if Comfort.calm() then" "if false then" "움직임 줄이기"
mutate "구르기 거리가 프레임을 탄다" src/client/DuelBody.luau "if x and z and not state.over then" "if false then" "14스터드"
mutate "벽이 판정보다 좁다" src/server/ArenaBuilder.luau "{ w / 2 + 1, d / 2, 2, d + 8 }" "{ w / 2 - 2, d / 2, 2, d + 8 }" "서버"
mutate "판마다 그림 조각이 쌓인다" src/client/DuelView.luau "function DuelView.reset()" "function DuelView.reset() for _ = 1, 100 do flat('Leak', Enum.PartType.Ball, C.gold) end" "화면 코드로 싸운다: slow"
wait
