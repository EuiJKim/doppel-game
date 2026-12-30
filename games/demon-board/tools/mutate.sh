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

# 규칙
mutate "골드가 없어도 탑이 놓인다" src/shared/Sim/Board.luau \
	'if not free and (state.gold[slot] or 0) < def.cost then' 'if false then' "놓기"
mutate "길을 다 막아도 벽이 놓인다" src/shared/Sim/Board.luau \
	'if not keepsPath(state, cell) then' 'if false then' "길 막기"
mutate "남의 탑을 팔 수 있다" src/shared/Sim/Board.luau \
	'if (s.owner ~= slot and s.owner ~= 0) or state.gold[slot] == nil then' 'if state.gold[slot] == nil then' "팔기"
mutate "받아침에 골드를 더 주지 않는다" src/shared/Sim/Board.luau \
	'bounty *= econ.counterMul' 'bounty *= 1' "받아침"
mutate "진 판에는 조각을 주지 않는다" src/shared/Sim/Meta.luau \
	'Meta.MIN = 20' 'Meta.MIN = 0' "기억의 나무"
mutate "공짜 대포를 썼다는 것을 화면에 알리지 않는다" src/shared/Sim/Match.luau \
	'emit(m, "seat", slot) -- 공짜 탑을 썼다는 것을 화면에 알린다' '' "넷이서"

mutate "처음부터 있던 탑과 벽을 팔 수 있다" src/shared/Sim/Board.luau \
	'if s.start then
		return false, "start"
	end' '' "팔기"
mutate "나간 사람의 탑을 팔면 골드를 받는다" src/shared/Sim/Board.luau \
	'if s.owner == slot then
		state.gold[slot] += Board.sellValue(state, s)
	end' 'state.gold[slot] += Board.sellValue(state, s)' "팔기"
mutate "파괴병이 처음부터 있던 벽도 부순다" src/shared/Sim/Grid.luau \
	'return (s ~= nil and (s.kind ~= "wall" or s.start == true)) or g.post[n] == true' 'return (s ~= nil and s.kind ~= "wall") or g.post[n] == true' "파괴병"
mutate "한 번도 누르지 않은 사람도 조각을 받는다" src/shared/Sim/Meta.luau \
	'if inputs <= 0 then' 'if false then' "기억의 나무"
mutate "굳은 뒤에도 선언이 바뀐다" src/shared/Sim/Match.luau \
	'if not m.frozen and m.planVersion ~= board.gridVersion then' 'if m.planVersion ~= board.gridVersion then' "선언은 준비의"
mutate "나갔다 들어오면 지원군 보상을 또 받는다" src/shared/Sim/Match.luau \
	'board.gold[slot] = old.gold or 0' 'board.gold[slot] = (old.gold or 0) + m.rules.econ.lateGold * math.max(1, m.wave)' "나갔다 들어와도"
mutate "아무도 누르지 않아도 새 판이 열린다" src/shared/Sim/Match.luau \
	'if not someone then
			return
		end
		m.timer -= 1' 'm.timer -= 1' "지는 판"

mutate "선발대가 준비 중에 나오지 않는다" src/shared/Sim/Match.luau \
	'if m.vanIn <= 0 and #m.sent < Data.Flow.vanMax and #board.enemies < m.rules.board.maxAlive then' 'if false then' "선발대: 준비 중에"
mutate "선발대를 습격 예산 밖에서 더 보낸다(굳을 때 편성에서 빼지 않는다)" src/shared/Sim/Match.luau \
	'local index = table.find(rest, kind)' 'local index = nil :: number?' "흐름: 정찰대"
mutate "주력이 바뀌면 이미 나온 선발대를 편성에서 잊는다" src/shared/Sim/Match.luau \
	'sent = m.sent,' 'sent = nil,' "선발대로 이미 나온"
mutate "준비 중에는 받아침이 안 된다" src/shared/Sim/Match.luau \
	'Board.setDeclared(m.board, plan.declared) -- 선발대를 상성 탑으로 잡으면 준비 중에도 받아침이다' '' "선발대: 준비 중에"
mutate "카드가 뜨면 판이 멈춘다(습격이 끝난 뒤에야 나눠 준다)" src/shared/Sim/Match.luau \
	'if total == 0 or board.queueAt - 1 >= total * Data.Flow.cardAt then' 'if false then' "흐름: 정찰대"
mutate "카드를 든 채로 덤벼를 누를 수 있다" src/shared/Sim/Match.luau \
	'if seat.offers then
			return false, "card" -- 카드를 먼저 고른다(안 고른 채 습격이 시작하면 가장 왼쪽이 골라진다)
		end' '' "카드를 안 골라도"
mutate "대포 여럿이 번갈아 쏴 적을 끝없이 세워 둔다" src/shared/Sim/Board.luau \
	'if stun > 0 and state.tick >= enemy.stunFree then' 'if stun > 0 then' "지진포"

mutate "마법탑의 느려짐이 지진포의 멈춤을 늘인다" src/shared/Sim/Board.luau \
	'if state.tick <= enemy.slowUntil and enemy.slowFactor < factor and enemy.stunFree > enemy.slowUntil then' 'if false then' "지진포"
# 마왕
mutate "마왕이 예산을 넘겨 보낸다" src/shared/Director/init.luau \
	'mixPool(rules, read, maxCost, primary), budget - spent)' 'mixPool(rules, read, maxCost, primary), budget - spent + 20)' "아무 판"
mutate "선언한 유닛이 예산의 절반에 못 미친다" src/shared/Director/init.luau \
	'local share = if wave <= 2 then 0.55 else 0.65' 'local share = 0.2' "아무 판"
mutate "선언문의 탑 수가 판과 다르다" src/shared/Director/init.luau \
	'table.insert(facts, fact("count", count, word, { tower = top }))' 'table.insert(facts, fact("count", count + 1, word, { tower = top }))' "아무 판"
mutate "선언과 다른 것을 보낸다" src/shared/Sim/Match.luau \
	'Board.startWave(board, rest, plan.gap,' 'Board.startWave(board, { "grunt" }, plan.gap,' "선언 = 실행"
mutate "접속 이름으로 사람을 부른다" src/server/MatchService.luau \
	'name = entry.player.DisplayName, -- 마왕이 사람을 부를 때는 표시 이름만 쓴다' 'name = entry.player.Name,' "표시 이름"

# 서버
mutate "요청 속도 제한이 없다" src/server/MatchService.luau \
	'if not take(buckets, player, Config.Net.requestsPerSecond, Config.Net.burst) then' 'if false then' "너무 빠른"
mutate "남는 인자가 붙은 요청도 받는다" src/server/MatchService.luau \
	'if select("#", ...) > 0 or not validArgs(name, a, b) then' 'if not validArgs(name, a, b) then' "모양이 틀린"
mutate "첫 사람의 영구 강화가 판에 들지 않는다" src/server/MatchService.luau \
	'if Match.count(match) == 0 then' 'if Match.count(match) == 0 and match.tick > 0 then' "새 서버에서"
mutate "불러오기에 실패해도 저장한다" src/server/PlayerService.luau \
	'if not entry.loaded or not entry.saveOk then' 'if not entry.loaded then' "불러오기에 실패하면"
mutate "샀다는 신호만 믿고 게임 패스를 준다" src/server/ShopService.luau \
	'if owns == false then' 'if false then' "게임 패스를 사면"
mutate "캐릭터가 세계에 놓이기 전에 자리를 잡는다" src/server/WorldBuilder.luau \
	'while not character:IsDescendantOf(Workspace) do' 'while false do' "발코니"

mutate "화면이 준비되기 전에 판이 간다" src/server/MatchService.luau \
	'if waited < Config.Net.readyWait then' 'if false then' "새 판은"
mutate "결과의 조각 표를 빈 칸이 있는 표로 보낸다" src/server/MatchService.luau \
	'table.insert(bySlot, { slot, shards })' 'bySlot[slot] = shards :: any' "앞자리가"
mutate "남의 처치로도 첫 처치 단계를 적는다" src/server/MatchService.luau \
	'if slot == tower.owner then' 'if true then' "첫걸음 3"
mutate "저장소의 자료가 앞서 있어도 덮어쓴다" src/server/DataService.luau \
	'if oldRuns > (tonumber(data.runs) or 0) or oldEarned > (tonumber(data.earned) or 0) then' 'if false then' "고쳐 쓰기"
mutate "처음 온 사람의 단계를 여러 번 적는다" src/server/Funnel.luau \
	'seen[index] = true' 'seen[index] = false' "일곱 단계"
mutate "다시 온 사람의 단계도 적는다" src/server/Funnel.luau \
	'fresh[player] = runs == 0' 'fresh[player] = true' "다시 온 사람"

# 화면
mutate "화면의 적이 두 배로 빨리 걷는다" src/client/ClientState.luau \
	'Motion.advance(enemy, speed * dt, ctx)' 'Motion.advance(enemy, speed * dt * 2, ctx)' "스스로 걷게"
mutate "사각형 한도를 지키지 않는다" src/client/MosaicView.luau \
	'if maxRects and total > maxRects then' 'if false then' "모자이크"
mutate "터치에서 한 번 눌러도 놓인다" src/client/Input.luau \
	'if InputMode.get() == "touch" and pendingCell ~= cell then' 'if false then' "터치"
mutate "적 묶음을 돌려쓰지 않고 매번 새로 만든다" src/client/BoardView.luau \
	'local view = pool and table.remove(pool)' 'local view = nil :: any' "60마리"

mutate "휴대전화에서도 넓은 배치를 쓴다(판이 잘린다)" src/client/Layout.luau \
	'if touch and k < minK then' 'if false then' "휴대전화"
mutate "마왕 창을 채팅 창 자리(왼쪽 위)에 둔다" src/client/Hud.luau \
	'setBox(demonPanel, 1, 0, UDim2.new(1, -8, 0, 56), UDim2.fromOffset(COLUMN, 330))' 'setBox(demonPanel, 0, 0, UDim2.new(0, 8, 0, 66), UDim2.fromOffset(COLUMN, 330))' "표시는"
mutate "카메라 각도를 화면비와 상관없이 고정한다" src/client/Layout.luau \
	'local tanH = math.tan(halfV) * (width / math.max(1, height))' 'local tanH = math.tan(halfV) * (16 / 9)' "화면 크기"
mutate "게임패드로 창의 단추를 고를 수 없다" src/client/Hud.luau \
	'GuiService.SelectedObject = want' '' "게임패드"
mutate "카드·결과 창 뒤에 깔개가 없다" src/client/Hud.luau \
	'dim.Visible = cardPanel.Visible or resultPanel.Visible' 'dim.Visible = false' "깔개"
mutate "쉬는 적 그림 묶음을 끝없이 쌓아 둔다" src/client/BoardView.luau \
	'if enemyIdle > ENEMY_IDLE_MAX then' 'if false then' "세 판을"
mutate "카드 창이 접히지 않는다" src/client/Hud.luau \
	'cardsWanted = open and state.offers ~= nil' 'cardsWanted = state.offers ~= nil' "추천 칸"
mutate "바닥을 칸마다 그린다" src/client/BoardView.luau \
	'if pick < 1 and not g.reserved[cell] then' 'if true then' "60마리"

rojo build default.project.json -o build/DemonBoard.rbxl >/dev/null
echo
echo "잡음 $caught, 놓침 $missed"
[ "$missed" -eq 0 ]
