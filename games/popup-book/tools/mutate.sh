#!/usr/bin/env bash
# 일부러 고장 내 보기: 코드를 한 군데씩 틀리게 바꾸고, 시험이 그것을 잡아내는지 본다.
# 시험이 "통과만 하는 시험"이 아닌지 확인하는 용도다. 끝나면 원래대로 되돌린다.
#   bash tools/mutate.sh
set -uo pipefail
cd "$(dirname "$0")/.."

caught=0
missed=0

# 인자: 설명, 파일, 원래 글, 바꿀 글, 돌릴 시험 이름
mutate() {
	local label="$1" file="$2" from="$3" to="$4" filter="$5"
	cp "$file" "$file.orig"
	python3 - "$file" "$from" "$to" <<'PY'
import sys
path, old, new = sys.argv[1:4]
text = open(path, encoding="utf-8").read()
if text.count(old) != 1:
    sys.exit("바꿀 곳을 정확히 한 군데 찾지 못했다: " + old)
open(path, "w", encoding="utf-8").write(text.replace(old, new))
PY
	local changed=$?
	local result=1
	if [ $changed -eq 0 ]; then
		bash tools/test.sh "$filter" >build/mutate.log 2>&1
		result=$?
	fi
	mv "$file.orig" "$file"
	if [ $changed -ne 0 ]; then
		echo "  건너뜀  $label (바꿀 곳을 못 찾음)"
		missed=$((missed + 1))
	elif [ $result -ne 0 ]; then
		echo "  잡음    $label  → $(grep -c 'FAIL' build/mutate.log)개 시험이 실패"
		caught=$((caught + 1))
	else
		echo "  놓침    $label  → 시험이 모두 통과해 버렸다"
		missed=$((missed + 1))
	fi
}

echo "[일부러 고장 내 보기]"
mutate "1쪽 다리가 처음부터 놓여 있다(퍼즐이 없어짐)" src/shared/Pages/Page1.luau \
	'y = 1, base = 0, when = { min = { tab = 0.9 } } }' 'y = 1, base = 0 }' "퍼즐"
mutate "길이 아닌 곳에 선 사람도 장치를 다룬다" src/server/BookService.luau \
	'if not seat.legit or not Rules.holds(def.when, snap) then' 'if not Rules.holds(def.when, snap) then' "플레이"
mutate "길을 열지 않고 넘김 탭에 선 사람도 센다" src/server/BookService.luau \
	'if seat.legit and seat.zone ~= nil and seat.zone == tabPlatform then' 'if true then' "플레이"
mutate "장치를 멀리서도 다룰 수 있다" src/server/BookService.luau \
	'return dx * dx + dz * dz <= reach * reach and math.abs(feet - my) <= Config.Interact.reachY' 'return true' "플레이"
mutate "불러오기에 실패해도 저장한다" src/server/PlayerService.luau \
	'if not entry.loaded or not entry.saveOk then' 'if not entry.loaded then' "저장"
mutate "접힐 때 예비 동작의 방향이 거꾸로다" src/shared/Fold.luau \
	'local anti = -F.antiAmp * 90' 'local anti = F.antiAmp * 90' "규칙"
mutate "투표에 필요한 사람 수가 1명으로 고정된다" src/shared/Rules.luau \
	'return math.max(1, math.ceil(players / 2))' 'return 1' "규칙"

rojo build default.project.json -o build/PopupBook.rbxl >/dev/null
echo "잡은 것 $caught 개, 놓친 것 $missed 개"
if [ -n "$(find src -name '*.orig')" ]; then
	echo "되돌리지 못한 파일이 있다:"
	find src -name '*.orig'
	exit 1
fi
[ $missed -eq 0 ]
