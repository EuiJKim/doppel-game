-- 화면: 세 가지 조작, 그림(모자이크)의 Frame 수, 화면 크기, 대역, 소리, 3D 방과 마왕, 오래 돌리기.

local Check = require("../harness/Check")
local Play = require("../harness/Play")
local Pure = require("../harness/Pure")
local Sim = Check.Sim
local test = Check.test
local Enum = Sim.R.Enum

local BOARD, HUD = Play.BOARD, Play.HUD

-- 화면 한 대가 한꺼번에 들고 있어도 되는 Frame 의 수(README "성능" 참고).
local FRAME_CAP = 6500
local EMPTY_CAP = 1006

local function toPrep(sim, clients)
	Play.untilPhase(sim, "card", 60)
	sim:run(0.2)
	for _, client in clients do
		Play.input(client).card(1)
	end
	Play.untilPhase(sim, "prep", 30)
	sim:run(0.2)
end

local function freeCell(sim, col, row)
	local g = Play.match(sim).board.g
	return col + (row - 1) * g.cols
end

Check.group("조작 세 가지")

test("마우스·키보드: 탑을 고르고 칸을 누르면 놓인다. 숫자 키, 스페이스, E, X", function(t)
	local sim, client = Play.start(t, {})
	local m = Play.match(sim)
	local Hud = client:require("ReplicatedStorage.Client.Hud")
	m.board.gold[1] = 300
	sim:run(0.2)
	t.eq(client:click(HUD .. "TowerBar.Tower_arrow"), true, "화살탑 단추")
	t.eq(Hud.selected(), "arrow", "골랐다")
	local cell = freeCell(sim, 8, 2)
	local button = client:find(BOARD .. "Buttons.Cell" .. cell)
	sim.engine:fire(button, "MouseEnter", 0, 0)
	sim.sched:flushDeferred()
	t.ok(client:find(BOARD .. "Fx.Cursor").Visible, "가리키는 칸 표시")
	t.ok(client:find(BOARD .. "Marks.Range").Visible, "놓기 전에 사거리가 보인다")
	t.eq(client:click(button), true, "칸을 누른다")
	sim:run(0.3)
	t.eq(m.board.grid[cell] and m.board.grid[cell].kind, "arrow", "한 번에 놓였다")
	t.ok(client:find(BOARD .. "Structures.TowerArrow1") ~= nil, "그림이 생겼다")
	-- 숫자 키.
	client:keyPress(Enum.KeyCode.Three)
	t.eq(Hud.selected(), "cannon", "3 = 대포")
	client:keyPress(Enum.KeyCode.Five, true)
	t.eq(Hud.selected(), "cannon", "채팅에 쓰는 글자는 무시한다")
	client:keyPress(Enum.KeyCode.Escape)
	t.eq(Hud.selected(), nil, "Esc = 고르기 취소")
	-- 놓인 탑을 누르면 탑 창.
	client:click(button)
	sim:run(0.1)
	t.ok(client:find(HUD .. "TowerPanel").Visible, "탑 창")
	t.ok(client:sees("화살탑 1단계"), "이름과 단계")
	t.ok(client:sees("강화 (골드 21)"), "강화 값")
	client:keyPress(Enum.KeyCode.E)
	sim:run(0.3)
	t.eq(m.board.grid[cell].level, 2, "E = 강화")
	t.ok(client:sees("화살탑 2단계"), "창이 따라 바뀐다")
	t.ok(client:sees("습격 중에는 못 판다"), "습격 중에는 팔기 단추가 꺼져 있다")
	toPrep(sim, { client })
	t.ok(client:find(HUD .. "Ready").Visible, "덤벼 단추")
	t.ok(client:find(HUD .. "Demon.Bubble").Text ~= "", "선언문이 떠 있다")
	client:click(button)
	client:keyPress(Enum.KeyCode.X)
	sim:run(0.3)
	t.eq(m.board.grid[cell], nil, "X = 팔기")
	client:keyPress(Enum.KeyCode.Space)
	sim:run(0.3)
	t.eq(m.phase, "raid", "스페이스 = 덤벼!")
end)

test("터치: 한 번 누르면 고른 칸, 한 번 더 누르거나 '여기에 놓기'를 눌러야 놓인다", function(t)
	local sim, client = Play.start(t, { client = { touch = true, viewport = Sim.R.Vector2.new(812, 375) } })
	local m = Play.match(sim)
	local Hud = client:require("ReplicatedStorage.Client.Hud")
	local BoardView = client:require("ReplicatedStorage.Client.BoardView")
	t.eq(client:require("ReplicatedStorage.Client.InputMode").get(), "touch", "터치 화면")
	local layout = BoardView.layout()
	t.ok(layout.cell >= 32, "한 칸이 손가락만 하다(" .. layout.cell .. "픽셀)")
	t.eq(layout.compact, true, "휴대전화에서는 좁은 배치")
	t.eq(layout.scroll, false, "판 전체가 한 화면에 들어온다(밀지 않는다)")
	t.eq(client:find("DemonBoard.Area").ScrollingEnabled, false, "밀기 꺼짐")
	m.board.gold[1] = 300
	sim:run(0.2)
	t.ok(client:sees("두 번 눌러"), "터치용 안내 글")
	client:click(HUD .. "TowerBar.Tower_cannon")
	local cell = freeCell(sim, 8, 2)
	local button = client:find(BOARD .. "Buttons.Cell" .. cell)
	client:click(button)
	sim:run(0.3)
	t.eq(m.board.grid[cell], nil, "첫 누름에는 놓이지 않는다")
	t.ok(client:find(BOARD .. "Fx.Pending").Visible, "고른 칸 표시")
	t.ok(client:find(HUD .. "Confirm").Visible, "여기에 놓기 단추")
	-- 다른 칸을 누르면 고른 칸이 옮겨 간다.
	local other = freeCell(sim, 9, 2)
	client:click(BOARD .. "Buttons.Cell" .. other)
	sim:run(0.3)
	t.eq(m.board.grid[other], nil, "아직 놓이지 않았다")
	client:click(BOARD .. "Buttons.Cell" .. other)
	sim:run(0.3)
	t.eq(m.board.grid[other] and m.board.grid[other].kind, "cannon", "같은 칸을 두 번 누르면 놓인다")
	t.eq(client:find(HUD .. "Confirm").Visible, false, "단추가 사라진다")
	-- 확인 단추로.
	client:click(button)
	t.eq(client:click(HUD .. "Confirm.Yes"), true, "여기에 놓기")
	sim:run(0.3)
	t.ok(m.board.grid[cell] ~= nil, "놓였다")
	-- 취소.
	local third = freeCell(sim, 8, 3)
	client:click(BOARD .. "Buttons.Cell" .. third)
	client:click(HUD .. "Confirm.No")
	sim:run(0.3)
	t.eq(m.board.grid[third], nil, "취소하면 놓이지 않는다")
	t.eq(Hud.selected(), nil, "고르기도 풀린다")
end)

test("게임패드: 십자 단추로 칸, A 로 놓기, 어깨 단추로 탑 바꾸기, X 로 덤벼", function(t)
	local sim, client = Play.start(t, {})
	client:setPreferredInput(Enum.PreferredInput.Gamepad)
	local m = Play.match(sim)
	local Hud = client:require("ReplicatedStorage.Client.Hud")
	local Input = Play.input(client)
	t.eq(client:require("ReplicatedStorage.Client.InputMode").get(), "pad", "게임패드")
	m.board.gold[1] = 300
	sim:run(0.2)
	client:keyPress(Enum.KeyCode.ButtonR1)
	t.eq(Hud.selected(), "wall", "R1 = 다음 탑")
	client:keyPress(Enum.KeyCode.ButtonR1)
	client:keyPress(Enum.KeyCode.ButtonR1)
	t.eq(Hud.selected(), "cannon", "두 번 더")
	client:keyPress(Enum.KeyCode.ButtonL1)
	t.eq(Hud.selected(), "arrow", "L1 = 앞의 탑")
	-- 처음 십자 단추를 누르면 추천 칸에서 시작한다.
	client:keyPress(Enum.KeyCode.DPadRight)
	local start = Input.cursor()
	t.ok(start > 0, "칸이 잡혔다")
	client:keyPress(Enum.KeyCode.DPadRight)
	client:keyPress(Enum.KeyCode.DPadUp)
	local g = m.board.g
	local col, row = (start - 1) % g.cols + 1, (start - 1) // g.cols + 1
	local expect = math.min(g.cols, col + 1) + (math.max(1, row - 1) - 1) * g.cols
	t.eq(Input.cursor(), expect, "오른쪽 한 칸, 위로 한 칸")
	t.ok(client:find(BOARD .. "Fx.Cursor").Visible, "가리키는 칸 표시")
	-- 빈 칸을 찾아 놓는다.
	local guard = 0
	while (m.board.grid[Input.cursor()] or g.reserved[Input.cursor()]) and guard < 20 do
		client:keyPress(Enum.KeyCode.DPadRight)
		guard += 1
	end
	local at = Input.cursor()
	client:keyPress(Enum.KeyCode.ButtonA)
	sim:run(0.3)
	t.eq(m.board.grid[at] and m.board.grid[at].kind, "arrow", "A = 놓기")
	client:keyPress(Enum.KeyCode.ButtonA)
	sim:run(0.1)
	t.ok(client:find(HUD .. "TowerPanel").Visible, "놓인 탑 위에서 A = 탑 창")
	client:keyPress(Enum.KeyCode.ButtonY)
	sim:run(0.3)
	t.eq(m.board.grid[at].level, 2, "Y = 강화")
	-- 탑 창이 떠 있는 동안에는 창의 단추가 "고른 것"이 된다: 십자키와 A 는 그 단추의 것이고, 판의 칸은 움직이지 않는다.
	local GuiService = client.world.dm:GetService("GuiService")
	local picked = GuiService.SelectedObject
	t.ok(picked ~= nil and picked:IsDescendantOf(client:find(HUD .. "TowerPanel")), "탑 창의 단추가 골라져 있다")
	t.eq(client:find(HUD .. "TowerPanel.Sell").Selectable, true, "판매 단추도 고를 수 있다")
	local held = Input.cursor()
	client:keyPress(Enum.KeyCode.DPadRight)
	t.eq(Input.cursor(), held, "창이 떠 있는 동안 십자키는 판의 칸을 옮기지 않는다")
	client:keyPress(Enum.KeyCode.ButtonA)
	sim:run(0.2)
	t.eq(m.board.grid[at].level, 2, "A 가 판에 또 놓거나 강화하지 않는다(고른 단추의 몫이다)")
	-- 엔진이 화면 단추에 쓴 게임패드 입력(processed)은 판 조작으로 듣지 않는다.
	client:keyPress(Enum.KeyCode.ButtonY, true)
	sim:run(0.2)
	t.eq(m.board.grid[at].level, 2, "엔진이 쓴 입력은 버린다")
	client:keyPress(Enum.KeyCode.ButtonB)
	t.eq(client:find(HUD .. "TowerPanel").Visible, false, "B = 닫기")
	t.eq(GuiService.SelectedObject, nil, "창이 닫히면 고른 것이 풀린다")
	client:keyPress(Enum.KeyCode.DPadRight)
	t.ok(Input.cursor() ~= held or held % g.cols == 0, "닫힌 뒤에는 다시 판의 칸이 움직인다")
	-- 카드: 좌우로 고르고 A.
	Play.untilPhase(sim, "card", 60)
	sim:run(0.2)
	local offers = table.clone(m.seats[1].offers)
	client:keyPress(Enum.KeyCode.DPadRight)
	client:keyPress(Enum.KeyCode.ButtonA)
	sim:run(0.3)
	t.eq(m.cards[1], offers[2], "둘째 카드를 골랐다")
	Play.untilPhase(sim, "prep", 30)
	sim:run(0.2)
	client:keyPress(Enum.KeyCode.ButtonX)
	sim:run(0.3)
	t.eq(m.phase, "raid", "X = 덤벼!")
end)

test("추천 칸(금빛)을 그냥 누르면 추천 탑이 놓이고, 카드 창과 결과 창은 단추로 고른다", function(t)
	local sim, client = Play.start(t, {})
	local m = Play.match(sim)
	sim:run(1.2)
	local advice = client:state().advice
	t.ok(advice ~= nil and advice.action == "place", "서버가 추천을 보냈다")
	t.eq(advice.kind, "cannon", "공짜 대포")
	t.ok(client:find(BOARD .. "Fx.Hint").Visible, "금빛 칸")
	client:click(BOARD .. "Buttons.Cell" .. advice.cell)
	sim:run(0.3)
	t.eq(m.board.grid[advice.cell] and m.board.grid[advice.cell].kind, "cannon", "누르면 바로 놓인다")
	t.eq(m.board.gold[1], 30, "공짜라 골드는 그대로")
	Play.untilPhase(sim, "card", 60)
	sim:run(0.2)
	t.ok(client:find(HUD .. "Cards").Visible, "습격이 끝나면 카드 창이 한 번 저절로 펼쳐진다")
	t.eq(client:find(HUD .. "CardTab").Visible, false, "펼친 동안 단추는 숨는다")
	-- 판은 멈추지 않는다. "나중에"로 접고 먼저 지을 수 있다.
	t.eq(client:click(HUD .. "Cards.Later"), true, "나중에")
	sim:run(0.2)
	t.eq(client:find(HUD .. "Cards").Visible, false, "창이 접힌다")
	t.ok(client:find(HUD .. "CardTab").Visible, "카드가 와 있다는 단추가 보인다")
	t.ok(client:find(HUD .. "TowerBar").Visible, "접어 둔 동안에는 탑을 고를 수 있다")
	t.ok(m.seats[1].offers ~= nil, "카드는 아직 들고 있다")
	t.eq(client:click(HUD .. "CardTab"), true, "단추를 누르면")
	sim:run(0.2)
	t.ok(client:find(HUD .. "Cards").Visible, "다시 펼쳐진다")
	local offers = table.clone(m.seats[1].offers)
	t.eq(client:click(HUD .. "Cards.Card3"), true, "셋째 카드")
	sim:run(0.3)
	t.eq(m.cards[1], offers[3], "골랐다")
	t.eq(client:find(HUD .. "Cards").Visible, false, "창이 닫힌다")
end)

Check.group("그림과 화면")

test("그림 자료(Sprites)가 모두 있어 대역이 하나도 쓰이지 않는다", function(t)
	local sim, client = Play.start(t, { data = Play.easy })
	t.ok(Play.autoplay(sim, { client }), "한 판")
	sim:run(0.5)
	local MosaicView = client:require("ReplicatedStorage.Client.MosaicView")
	t.eq(MosaicView.standIns(), {}, "대역으로 그린 그림")
	local PieceFactory = client:require("ReplicatedStorage.Shared.PieceFactory")
	t.eq(PieceFactory.standIns(), {}, "대역으로 만든 3D 조각(화면)")
	local serverPieces = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.PieceFactory")
	t.eq(serverPieces.standIns(), {}, "대역으로 만든 3D 조각(서버)")
	t.eq(client:require("ReplicatedStorage.Client.DemonView").mode(), "rig", "마왕은 골격으로 섰다")
end)

test("그림 자료가 없어도(대역) 한 판이 끝까지 돈다", function(t)
	local sim, client = Play.start(t, {
		data = Play.easy,
		patch = function(Config)
			Config.FORCE_STAND_IN = true
		end,
	})
	t.ok(Play.autoplay(sim, { client }), "한 판")
	local MosaicView = client:require("ReplicatedStorage.Client.MosaicView")
	t.ok(#MosaicView.standIns() >= 10, "색 상자로 그렸다")
	t.eq(client:require("ReplicatedStorage.Client.DemonView").mode(), "standin", "마왕은 상자로 섰다")
	local structure = client:find(BOARD .. "Structures"):GetChildren()[1]
	t.ok(structure ~= nil and structure:GetAttribute("StandIn"), "대역 표시")
	t.ok(sim.server.dm:GetService("Workspace"):FindFirstChild("ThroneRoom") ~= nil, "방도 대역으로 선다")
end)

test("모자이크: 틀을 복제하고, 사각형 한도를 지키고, 프레임은 Visible 만 바꾼다", function(t)
	local sim, client = Play.start(t, {})
	local MosaicView = client:require("ReplicatedStorage.Client.MosaicView")
	local sprite = MosaicView.sprite("EnemyGrunt")
	t.ok(sprite ~= nil, "그림 자료")
	t.eq(#sprite.frames >= 2, true, "걷는 그림은 두 장 이상")
	local full = MosaicView.create("EnemyGrunt", { px = 2, frames = true })
	t.eq(full.Size.X.Offset, sprite.w * 2, "크기 = 그림 칸 × 배율")
	local f1 = full:FindFirstChild("F1")
	t.eq(#f1:GetChildren(), #sprite.frames[1] / 5, "사각형 하나에 Frame 하나")
	local capped = MosaicView.create("EnemyGrunt", { px = 2, frames = true, maxRects = 10 })
	t.eq(#capped:FindFirstChild("F1"):GetChildren(), 10, "한도만큼만 그린다")
	MosaicView.setFrame(full, 2)
	t.eq(full:FindFirstChild("F1").Visible, false, "첫 장을 감추고")
	t.eq(full:FindFirstChild("F2").Visible, true, "둘째 장을 보인다")
	MosaicView.setFrame(full, 3)
	t.eq(full:FindFirstChild("F1").Visible, #sprite.frames == 2, "돌아간다")
	-- 깨진 자료는 대역으로.
	t.eq(
		MosaicView.valid({ format = "mosaic", version = 1, w = 4, h = 4, palette = { { 1, 2, 3 } }, frames = { { 0, 0, 1, 1, 2 } } }),
		false,
		"없는 색 번호"
	)
	t.eq(MosaicView.valid({ format = "mosaic", version = 2, w = 4, h = 4, palette = {}, frames = { {} } }), false, "모르는 판")
	t.eq(
		MosaicView.valid({ format = "mosaic", version = 1, w = 4, h = 4, palette = { { 1, 2, 3 } }, frames = { { 0, 0, 1, 1 } } }),
		false,
		"다섯 개씩이 아닌 사각형"
	)
	local none = MosaicView.create("NoSuchSprite", { px = 2 })
	t.eq(none:GetAttribute("StandIn"), true, "없는 그림은 색 상자")
	MosaicView.register(
		"NoSuchSprite",
		{ format = "mosaic", version = 1, name = "x", w = 2, h = 2, palette = { { 255, 0, 0 } }, frames = { { 0, 0, 2, 2, 1 } } }
	)
	local now = MosaicView.create("NoSuchSprite", { px = 2 })
	t.eq(now:GetAttribute("StandIn"), nil, "자료를 넣으면 그 그림으로")
	t.eq(#now:GetChildren(), 1, "사각형 하나")
end)

test("적 60마리가 한꺼번에 떠도 화면의 Frame 수가 한도 안이다", function(t)
	local sim, client = Play.start(t, {})
	local m = Play.match(sim)
	local Board = Play.shared(sim, "Sim.Board")
	local base = Play.frames(client)
	local units = {}
	for index = 1, 200 do
		units[index] = if index % 7 == 0 then "shield" elseif index % 3 == 0 then "runner" else "grunt"
	end
	m.board.castle = 1000
	Board.startWave(m.board, units, 0.1, 1, {}, 400, 1)
	local peak, peakEnemies = 0, 0
	for _ = 1, 220 do
		sim:run(0.2)
		local frames = Play.frames(client)
		if frames > peak then
			peak = frames
		end
		peakEnemies = math.max(peakEnemies, client:state().count)
	end
	t.eq(peakEnemies, 60, "한꺼번에 60마리(규칙의 한도)")
	t.ok(#m.board.enemies <= 60, "서버도 60마리까지만")
	t.ok(peak <= FRAME_CAP, string.format("가장 많을 때 Frame %d개(빈 판 %d개), 한도 %d", peak, base, FRAME_CAP))
	-- 빈 판(시작 벽·탑과 정찰대 몇 마리)은 예전 2012개의 절반 아래다: 바닥은 색 판 하나, 길은 칸마다 하나.
	t.ok(base <= EMPTY_CAP, string.format("빈 판 Frame %d개, 한도 %d", base, EMPTY_CAP))
	t.eq(#client:find(BOARD .. "Ground"):GetChildren() <= 40, true, "바닥 층은 큰 판 하나와 드문 장식뿐")
	local stones, tiles = 0, 0
	for _, tile in client:find(BOARD .. "Path"):GetChildren() do
		tiles += 1
		stones += #tile:GetChildren()
		t.ok(#tile:GetChildren() <= 1, "길은 칸마다 Frame 하나(디딤돌이 있으면 둘)")
	end
	t.ok(stones >= 1 and stones <= tiles / 2, string.format("디딤돌은 드문드문(%d / %d칸)", stones, tiles))
	print(string.format("        (잰 값) 빈 판 Frame %d개, 적 60마리일 때 %d개", base, peak))
	-- 적이 사라지면 묶음은 풀로 돌아가 다시 쓰인다(Frame 수가 더 늘지 않는다).
	local enemies = client:find(BOARD .. "Enemies")
	local bundles = #enemies:GetChildren()
	t.ok(#m.board.enemies == 0 or m.board.nextId > 150, "200마리가 거의 다 지나갔다")
	t.ok(bundles <= 90, "적 묶음은 돌려쓴다: 200마리가 지나가도 " .. bundles .. "개")
	local _, _, made = client:require("ReplicatedStorage.Client.BoardView").enemyIdle()
	print(
		string.format("        (잰 값) 적 %d마리가 지나가는 동안 새로 만든 그림 묶음 %d개", m.board.nextId - 1, made)
	)
	t.ok(made <= (m.board.nextId - 1) * 0.6, "새로 만든 묶음은 지나간 적 수보다 훨씬 적다: " .. made .. "개")
end)

test(
	"화면 크기: 판은 정수 배율로 화면 안에 들어가고, 휴대전화에서도 판 전체가 한 화면에 보인다",
	function(t)
		local sim, client = Play.start(t, {})
		local Layout = client:require("ReplicatedStorage.Client.Layout")
		-- 넣는 크기는 화면 GUI 의 크기다(위쪽 단추 줄 58픽셀을 뺀 것).
		local sizes = {
			{ 1280, 720 },
			{ 1920, 1080 },
			{ 2560, 1440 },
			{ 1366, 768 },
			{ 1024, 768 },
			{ 812, 375 },
			{ 667, 375 },
			{ 740, 360 },
			{ 844, 390 },
			{ 932, 430 },
			{ 2532, 1170 },
			{ 480, 320 },
		}
		for _, size in sizes do
			for _, touch in { false, true } do
				local w, h = size[1], size[2] - 58
				local l = Layout.compute(w, h, 16, 9, touch)
				local label = string.format("%dx%d%s", size[1], size[2], if touch then " 터치" else "")
				t.eq(l.k, math.floor(l.k), label .. " 정수 배율")
				t.ok(l.k >= 1, label .. " 배율 1 이상")
				t.eq(l.cell, l.k * 16, label .. " 한 칸 = 16픽셀 그림의 정수 배")
				t.ok(l.areaX >= 0 and l.areaX + l.areaW <= w, label .. " 창이 화면 안(가로)")
				t.ok(l.areaY >= 0 and l.areaY + l.areaH <= h, label .. " 창이 화면 안(세로)")
				t.ok(l.areaX >= l.left and l.areaX + l.areaW <= w - l.right, label .. " 판이 양쪽 기둥에 가려지지 않는다")
				if touch then
					t.ok(l.cell >= 32, label .. " 칸이 손가락으로 누를 만하다(" .. l.cell .. "픽셀)")
				end
				if size[1] >= 600 then
					-- 문은 왼쪽 끝 줄, 성은 오른쪽 끝 줄에 있다. 판 전체가 창 안이면 둘이 함께 보인다.
					t.eq(l.scroll, false, label .. " 판 전체가 한 화면에 들어온다(문과 성이 함께 보인다)")
					t.ok(l.areaW == l.boardW and l.areaH == l.boardH, label .. " 창이 판과 같은 크기")
				end
				t.eq(l.scroll, l.boardW > l.areaW or l.boardH > l.areaH, label .. " 넘칠 때만 민다")
			end
		end
		t.eq(Layout.compute(1920, 1080 - 58, 16, 9, false).k, 4, "1080p 에서는 4배")
		-- 검토에서 잘린다고 한 세 휴대전화 화면.
		for _, size in { { 667, 375 }, { 740, 360 }, { 844, 390 } } do
			local l = Layout.compute(size[1], size[2] - 58, 16, 9, true)
			local label = size[1] .. "x" .. size[2]
			t.eq(l.compact, true, label .. " 좁은 배치")
			t.eq(l.boardW, 512, label .. " 판 너비 512")
			t.eq(l.areaW, 512, label .. " 보이는 너비도 512")
			t.eq(l.areaH, 288, label .. " 보이는 높이도 288")
			t.ok(l.hud >= Layout.COMPACT_MIN, label .. " 기둥의 글자가 너무 작지 않다(배율 " .. l.hud .. ")")
		end
		-- 노치가 있는 전화(양옆 47, 아래 21 을 뺀 844×390)에서도 들어간다.
		local notch = Layout.compute(844 - 94, 390 - 58 - 21, 16, 9, true)
		t.eq(notch.scroll, false, "노치를 빼도 판 전체가 보인다")
		-- 4:3 에서도 3D 마왕이 화면 안(왼쪽 기둥의 가운데)에 선다.
		for _, size in { { 1280, 720 }, { 1024, 768 }, { 2532, 1170 }, { 2048, 1536 } } do
			local l = Layout.compute(size[1], size[2] - 58, 16, 9, false)
			local x = Layout.demonX(l, size[1])
			local yaw = Layout.cameraYaw(size[1], size[2], 44, x)
			local halfH = math.deg(math.atan(math.tan(math.rad(22)) * size[1] / size[2]))
			t.ok(
				math.abs(yaw) < halfH,
				string.format("%dx%d 마왕이 가로 시야(±%.1f도) 안: %.1f도", size[1], size[2], halfH, yaw)
			)
			t.ok(x < -0.5 and x > -1, "왼쪽 기둥 쪽")
			-- 화면에서의 자리로 되돌려 보면 왼쪽 기둥의 가운데다.
			local back = math.tan(math.rad(yaw)) / math.tan(math.rad(halfH))
			t.near((back + 1) / 2 * size[1], l.left / 2, 2, "마왕의 가로 자리 = 왼쪽 기둥의 가운데")
		end
		-- 화면 크기가 바뀌면 다시 그린다.
		local BoardView = client:require("ReplicatedStorage.Client.BoardView")
		t.eq(BoardView.layout().k, 3, "720p 에서는 3배")
		t.eq(client:find("DemonBoard.Area.Board").Size.X.Offset, 16 * 48, "판의 너비")
	end
)

-- 두 사각형이 겹치는 넓이(화면 픽셀).
local function overlap(a, b)
	local w = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
	local h = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
	return if w > 0 and h > 0 then w * h else 0
end

local ENGINE -- 지금 시험의 흉내 엔진(사각형을 잴 때 쓴다)

local function rectOf(object)
	local size, pos = ENGINE:absolute(object)
	return { x = pos.X, y = pos.Y, w = size.X, h = size.Y }
end

-- 화면에 떠 있는 것들의 실제 사각형(UIScale 을 곱한 뒤의 화면 픽셀).
local function shown(client, names)
	local list = {}
	for _, name in names do
		local object = client:find(name)
		assert(object, "화면에 없다: " .. name)
		local visible = true
		local current = object
		while current do
			if Sim.Engine.isA(current.ClassName, "GuiObject") and not current.Visible then
				visible = false
			end
			current = current.Parent
		end
		if visible then
			table.insert(list, { name = name, rect = rectOf(object) })
		end
	end
	return list
end

test("표시는 로블록스 단추 줄·채팅 창과 겹치지 않고(실제 픽셀), 판을 가리지 않는다", function(t)
	for _, size in { { 1280, 720 }, { 1920, 1080 }, { 1366, 768 }, { 1024, 768 }, { 900, 540 } } do
		local sim, client = Play.start(t, { client = { viewport = Sim.R.Vector2.new(size[1], size[2]) } })
		ENGINE = sim.engine
		local m = Play.match(sim)
		toPrep(sim, { client })
		-- 탑 창도 띄운다.
		local Hud = client:require("ReplicatedStorage.Client.Hud")
		local towerCell
		for cell, s in m.board.grid do
			if s.kind ~= "wall" then
				towerCell = cell
				break
			end
		end
		Hud.showPanel(towerCell)
		sim:run(0.2)
		local label = size[1] .. "x" .. size[2]
		local core = sim.engine:coreRects(client.world)
		local pieces = shown(client, {
			HUD .. "Gold",
			HUD .. "Castle",
			HUD .. "Wave",
			HUD .. "Phase",
			HUD .. "Demon",
			HUD .. "TowerBar",
			HUD .. "TowerPanel",
			HUD .. "Ready",
			HUD .. "Seats",
		})
		t.ok(#pieces >= 9, label .. " 아홉 가지가 모두 떠 있다(" .. #pieces .. ")")
		local board = rectOf(client:find("DemonBoard.Area"))
		for _, piece in pieces do
			local r = piece.rect
			t.eq(overlap(r, core.topbar), 0, label .. " " .. piece.name .. " 이 로블록스 단추와 겹치지 않는다")
			t.ok(r.y >= 58, label .. " " .. piece.name .. " 은 단추 줄 아래에 있다(y " .. r.y .. ")")
			t.eq(overlap(r, core.chat), 0, label .. " " .. piece.name .. " 이 채팅 창과 겹치지 않는다")
			t.eq(overlap(r, board), 0, label .. " " .. piece.name .. " 이 판을 가리지 않는다")
			t.ok(r.x >= 0 and r.x + r.w <= size[1] + 0.5, label .. " " .. piece.name .. " 화면 안(가로)")
			t.ok(r.y + r.h <= size[2] + 0.5, label .. " " .. piece.name .. " 화면 안(세로)")
		end
		for i = 1, #pieces do
			for j = i + 1, #pieces do
				t.eq(
					overlap(pieces[i].rect, pieces[j].rect),
					0,
					label .. " " .. pieces[i].name .. " 과 " .. pieces[j].name .. " 이 서로 겹치지 않는다"
				)
			end
		end
		t.eq(client:find(HUD .. "Demon").Parent.Name, "Root", "넓은 배치에서는 마왕 창이 오른쪽 기둥")
		t.ok(rectOf(client:find(HUD .. "Demon")).x > board.x + board.w, label .. " 마왕 창은 판의 오른쪽")
	end
end)

test(
	"휴대전화(667×375, 740×360, 844×390): 표시가 판을 가리지 않고, 마왕의 말은 단추 줄의 빈 곳에 뜬다",
	function(t)
		local TOP = "DemonTop.Strip.Root."
		for _, size in { { 667, 375 }, { 740, 360 }, { 844, 390 } } do
			local sim, client = Play.start(t, { client = { touch = true, viewport = Sim.R.Vector2.new(size[1], size[2]) } })
			ENGINE = sim.engine
			local m = Play.match(sim)
			local label = size[1] .. "x" .. size[2]
			local g = m.board.g
			local board = rectOf(client:find("DemonBoard.Area"))
			t.eq(board.w, 512, label .. " 판 전체가 보인다(가로)")
			t.eq(board.h, 288, label .. " 판 전체가 보인다(세로)")
			t.ok(board.x >= 0 and board.x + board.w <= size[1], label .. " 판이 화면 안(가로)")
			t.ok(board.y >= 58 and board.y + board.h <= size[2], label .. " 판이 단추 줄 아래, 화면 안(세로)")
			-- 문과 성의 칸 단추가 모두 창 안에 있다.
			for _, cell in { g.gate[1], g.castle[1] } do
				local r = rectOf(client:find(BOARD .. "Buttons.Cell" .. cell))
				t.ok(r.x >= board.x and r.x + r.w <= board.x + board.w + 0.5, label .. " 문·성이 창 안(가로)")
				t.ok(r.y >= board.y and r.y + r.h <= board.y + board.h + 0.5, label .. " 문·성이 창 안(세로)")
				t.ok(r.w >= 32 and r.h >= 32, label .. " 칸 단추 32픽셀 이상")
			end
			toPrep(sim, { client })
			local core = sim.engine:coreRects(client.world)
			local pieces = shown(client, {
				HUD .. "Gold",
				HUD .. "Castle",
				HUD .. "Wave",
				HUD .. "Phase",
				HUD .. "TowerBar",
				HUD .. "Ready",
				TOP .. "Demon",
			})
			t.ok(#pieces >= 7, label .. " 일곱 가지가 모두 떠 있다(" .. #pieces .. ")")
			for _, piece in pieces do
				local r = piece.rect
				t.eq(overlap(r, board), 0, label .. " " .. piece.name .. " 이 판을 가리지 않는다")
				t.eq(overlap(r, core.topbar), 0, label .. " " .. piece.name .. " 이 로블록스 단추와 겹치지 않는다")
				t.ok(r.x >= 0 and r.x + r.w <= size[1] + 0.5, label .. " " .. piece.name .. " 화면 안(가로)")
				t.ok(r.y >= 0 and r.y + r.h <= size[2] + 0.5, label .. " " .. piece.name .. " 화면 안(세로)")
			end
			for i = 1, #pieces do
				for j = i + 1, #pieces do
					t.eq(
						overlap(pieces[i].rect, pieces[j].rect),
						0,
						label .. " " .. pieces[i].name .. " 과 " .. pieces[j].name .. " 이 서로 겹치지 않는다"
					)
				end
			end
			-- 마왕의 말은 단추 줄 안(높이 58)에 있다.
			local strip = rectOf(client:find(TOP .. "Demon"))
			t.ok(strip.y >= 0 and strip.y + strip.h <= 58, label .. " 마왕의 띠는 단추 줄 안")
			t.ok(strip.w >= 300, label .. " 띠의 너비 " .. strip.w)
			t.ok(client:find(TOP .. "Demon.Bubble").Text ~= "", label .. " 선언이 띠에 적힌다")
			-- 탑 단추는 손가락으로 누를 만하다.
			for _, kind in { "wall", "arrow", "cannon", "magic", "sniper" } do
				local r = rectOf(client:find(HUD .. "TowerBar.Tower_" .. kind))
				t.ok(r.w >= 44 and r.h >= 40, string.format("%s 탑 단추 %s: %.0f×%.0f", label, kind, r.w, r.h))
			end
			-- 탑 창은 고른 칸의 반대쪽에 뜬다(고른 탑을 가리지 않는다).
			local Hud = client:require("ReplicatedStorage.Client.Hud")
			for cell, s in m.board.grid do
				if s.kind ~= "wall" then
					Hud.showPanel(cell)
					sim:run(0.1)
					local panel = rectOf(client:find(HUD .. "TowerPanel"))
					local button = rectOf(client:find(BOARD .. "Buttons.Cell" .. cell))
					t.eq(overlap(panel, button), 0, label .. " 탑 창이 고른 탑을 가리지 않는다")
					t.ok(
						panel.x >= 0 and panel.x + panel.w <= size[1] and panel.y >= 0 and panel.y + panel.h <= size[2],
						label .. " 탑 창이 화면 안"
					)
				end
			end
			Hud.showPanel(nil)
			-- 카드 창과 결과 창은 화면 안에 들어오게 줄어든다.
			for _, name in { "Cards", "Result" } do
				local r = rectOf(client:find(HUD .. name))
				t.ok(r.w <= size[1] and r.h <= size[2] - 58, string.format("%s %s 창 %.0f×%.0f 이 화면 안", label, name, r.w, r.h))
			end
		end
	end
)

test("접속자 목록은 끄고, 카메라는 붙박고, 긴 글은 줄어든다. 창 뒤에는 어두운 깔개", function(t)
	local sim, client = Play.start(t, {})
	ENGINE = sim.engine
	sim:run(2)
	t.eq(client:find("DemonHud").IgnoreGuiInset, false, "화면 GUI 는 기본 여백을 쓴다(단추 줄을 엔진이 피해 준다)")
	t.eq(client:find("DemonBoard").IgnoreGuiInset, false, "판도 같다")
	t.eq(client:find("DemonTop").ScreenInsets, Enum.ScreenInsets.None, "단추 줄의 띠만 화면 전체 좌표")
	for _, item in client:find("DemonTop"):GetDescendants() do
		t.ok(not Sim.Engine.isA(item.ClassName, "GuiButton"), "단추 줄의 띠에는 누르는 것이 없다")
	end
	t.eq(client.world.coreGui.PlayerList, false, "접속자 목록을 껐다")
	t.eq(client.world.coreGui.Chat, nil, "채팅은 건드리지 않는다")
	local camera = client.world.dm:GetService("Workspace").CurrentCamera
	t.eq(camera.CameraType, Enum.CameraType.Scriptable, "카메라는 스크립트가 잡는다")
	t.near(camera.CFrame.Position.Z, -66, 0.01, "카메라 자리")
	t.eq(camera.FieldOfView, 44, "시야각")
	-- 글이 넘치지 않게: 길이가 바뀌는 글은 모두 줄어들거나 줄을 바꾼다.
	local labels = {
		"Demon.Bubble",
		"Demon.Answer",
		"Phase",
		"Ready",
		"Guide",
		"Notice",
		"Banner",
		"Result.Goal",
		"Result.Shards",
		"TowerPanel.Title",
	}
	for _, name in labels do
		local label = client:find(HUD .. name)
		t.ok(label ~= nil and label.TextScaled, name .. " 은 칸에 맞춰 줄어든다")
		t.ok(label:FindFirstChildOfClass("UITextSizeConstraint") ~= nil, name .. " 글자 크기 한도")
	end
	t.ok(client:find(HUD .. "Modal").Modal, "마우스가 잠기지 않게 하는 단추")
	-- 카드 고르기와 결과 화면은 판을 어둡게 덮는 깔개 위에 뜬다.
	local dim = client:find(HUD .. "Dim")
	t.eq(dim.Visible, false, "판을 하는 동안에는 깔개가 없다")
	Play.untilPhase(sim, "card", 60)
	sim:run(0.2)
	t.eq(dim.Visible, true, "카드 고르기: 깔개")
	t.ok(dim.BackgroundTransparency > 0.2 and dim.BackgroundTransparency < 0.7, "반쯤 비친다")
	t.ok(dim.ZIndex < client:find(HUD .. "Cards").ZIndex, "깔개는 창 아래")
	t.eq(dim.Active, true, "깔개가 떠 있는 동안 판은 눌리지 않는다")
	local board = rectOf(client:find("DemonBoard.Area"))
	local cover = rectOf(dim)
	t.ok(
		cover.x <= board.x and cover.y <= board.y and cover.x + cover.w >= board.x + board.w and cover.y + cover.h >= board.y + board.h,
		"깔개가 판 전체를 덮는다"
	)
	Play.input(client).card(1)
	Play.untilPhase(sim, "prep", 30)
	sim:run(0.2)
	t.eq(dim.Visible, false, "카드를 고르면 깔개가 걷힌다")
end)

test("소리는 로블록스에 기본으로 든 파일만 쓴다", function(t)
	local sim, client = Play.start(t, { data = Play.easy })
	local Sfx = client:require("ReplicatedStorage.Client.Sfx")
	for _, id in Sfx.ids() do
		t.ok(Play.BUILT_IN_SOUNDS[id], "기본 소리: " .. id)
	end
	Play.autoplay(sim, { client }, { timeout = 40 })
	local played, kinds = 0, 0
	for id, count in client.world.stats.sounds do
		t.ok(Play.BUILT_IN_SOUNDS[id], "실제로 낸 소리: " .. id)
		played += count
		kinds += 1
	end
	t.ok(played >= 10 and kinds >= 3, "소리가 났다(" .. played .. "번, " .. kinds .. "가지)")
	t.ok(played < 40 * 20, "같은 소리를 몰아서 내지 않는다(" .. played .. "번 / 40초)")
	local sounds = 0
	for _, item in client.world.dm:GetService("SoundService"):GetChildren() do
		if item.ClassName == "Sound" then
			sounds += 1
		end
	end
	t.ok(sounds <= #Sfx.ids(), "소리 틀은 종류마다 하나(" .. sounds .. "개)")
end)

Check.group("3D 왕좌의 방")

test("서버가 방을 만들고, 캐릭터는 발코니 자리에 붙박아 세운다", function(t)
	local sim, clients = Play.start(t, { count = 2 })
	sim:run(1)
	local workspace = sim.server.dm:GetService("Workspace")
	local room = workspace:FindFirstChild("ThroneRoom")
	t.ok(room ~= nil, "방")
	for _, name in { "Throne2", "ThroneRoomFloor1", "Balcony19", "BalconyFloor", "Spawn" } do
		t.ok(room:FindFirstChild(name, true) ~= nil, name)
	end
	local parts, loose = 0, 0
	for _, item in room:GetDescendants() do
		if Sim.Engine.isA(item.ClassName, "BasePart") then
			parts += 1
			if not item.Anchored then
				loose += 1
			end
		end
	end
	t.ok(parts > 50, "파트 " .. parts .. "개")
	t.eq(loose, 0, "모두 고정돼 있다(서버가 주인)")
	local spawn = room:FindFirstChild("Spawn", true)
	t.eq(spawn.ClassName, "SpawnLocation", "시작 자리")
	t.eq(spawn.Duration, 0, "보호막(ForceField) 없음")
	t.eq(workspace:FindFirstChild("DemonKing"), nil, "마왕의 몸은 서버가 만들지 않는다(화면마다 만든다)")
	local starter = sim.server.dm:GetService("StarterPlayer")
	t.eq(starter.CharacterUseJumpPower, false, "점프는 높이 값으로")
	local Config = Play.shared(sim, "Config")
	for index, client in clients do
		local character = client.serverCharacter
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		t.eq(humanoid.WalkSpeed, 0, index .. "번은 걷지 않는다")
		t.eq(humanoid.JumpHeight, 0, index .. "번은 뛰지 않는다")
		local root = character:FindFirstChild("HumanoidRootPart")
		t.near(root.CFrame.Position.X, Config.Room.seats[index], 0.01, index .. "번의 발코니 자리")
		t.near(
			root.CFrame.Position.Y,
			Config.Room.balcony[2] + Config.Room.deckTop + 3,
			0.01,
			"발바닥이 발코니 바닥에 닿는다(R6: 다리 2 + 몸통 절반 1)"
		)
		t.eq(sim.server.dm:GetService("Players"):FindFirstChild(client.name):GetAttribute("Seat"), index, "자리 번호")
	end
	-- 다시 태어나도(캐릭터가 세계에 놓이기 전에 CharacterAdded 가 온다) 같은 자리.
	clients[2]:spawnCharacter()
	sim:run(1)
	local root = clients[2].serverCharacter:FindFirstChild("HumanoidRootPart")
	t.near(root.CFrame.Position.X, Config.Room.seats[2], 0.01, "다시 태어나도 제자리")
end)

test("마왕은 판의 사건에 맞춰 움직인다(선언, 웃음, 움찔, 패배)", function(t)
	local sim, client = Play.start(t, { data = Play.easy })
	local DemonView = client:require("ReplicatedStorage.Client.DemonView")
	local workspace = client.world.dm:GetService("Workspace")
	local demon = workspace:FindFirstChild("DemonKing")
	t.ok(demon ~= nil, "화면 쪽에 마왕이 섰다")
	t.eq(DemonView.mode(), "rig", "골격")
	t.eq(DemonView.current(), "Idle", "대기 동작")
	local head = demon:FindFirstChild("HeadPartSkin", true)
	t.ok(head ~= nil, "머리 조각")
	local part = head:FindFirstChildWhichIsA("BasePart", true)
	local before = part.CFrame
	sim:run(1)
	t.ok(
		(part.CFrame.Position - before.Position).Magnitude > 1e-4 or part.CFrame ~= before,
		"숨을 쉰다(대기 동작으로 조각이 움직인다)"
	)
	t.ok(part.CFrame.Position.Y > 10, "머리는 높이 있다")
	t.ok(Play.autoplay(sim, { client }), "이기는 판")
	sim:run(0.5)
	t.ok(DemonView.count("Declare") + DemonView.count("Rage") >= 5, "습격마다 선언 동작")
	t.ok(DemonView.count("Slam") >= 5, "습격을 시작할 때 내려치기")
	t.ok(DemonView.count("Flinch") >= 1, "받아침에 움찔")
	t.eq(DemonView.count("Defeated"), 1, "지면 무릎을 꿇는다")
	t.eq(DemonView.current(), "Defeated", "무릎 꿇은 채로 있다")
	t.ok(client:find(HUD .. "Demon.Portrait.DemonDefeated").Visible, "초상도 패배 얼굴")
	-- 새 판에서는 다시 선다.
	client:click(HUD .. "Result.Again")
	sim:run(3)
	t.eq(DemonView.current(), "Idle", "새 판에서는 다시 대기")
end)

Check.group("오래 돌리기")

test("세 판을 이어서 해도 화면과 서버의 인스턴스 수가 늘지 않는다", function(t)
	local sim, client = Play.start(t, {})
	local counts = {}
	for game = 1, 3 do
		t.ok(Play.autoplay(sim, { client }), game .. "째 판")
		sim:run(0.5)
		local idle, bundles = client:require("ReplicatedStorage.Client.BoardView").enemyIdle()
		counts[game] = {
			idle = idle,
			bundles = bundles,
			gui = Play.instances(client:gui()),
			world = Play.instances(client.world.dm:GetService("Workspace")),
			server = Play.instances(sim.server.dm:GetService("Workspace")),
			sound = Play.instances(client.world.dm:GetService("SoundService")),
		}
		client:click(HUD .. "Result.Again")
		sim:runUntil(function()
			return client:state().phase == "raid" and client:state().wave == 0
		end, 5)
	end
	print(
		string.format(
			"        (잰 값) 판이 끝났을 때 화면 인스턴스: %d → %d → %d",
			counts[1].gui,
			counts[2].gui,
			counts[3].gui
		)
	)
	-- 판 끝의 수는 판마다 다르다(남은 탑과 벽, 풀에서 쉬는 적 그림 묶음). 다만 위로 한없이 늘지는 않는다:
	-- 쉬는 적 그림 묶음은 모든 종류를 합쳐 24개까지만 둔다(BoardView.ENEMY_IDLE_MAX).
	for game = 1, 3 do
		t.ok(counts[game].idle <= 24, game .. "째 판 끝: 쉬는 적 그림 묶음 " .. counts[game].idle .. "개(한도 24)")
		t.ok(counts[game].bundles <= 24 + 60, game .. "째 판 끝: 적 그림 묶음 " .. counts[game].bundles .. "개")
	end
	local most = math.max(counts[1].gui, counts[2].gui, counts[3].gui)
	t.ok(most <= 6500, "세 판 가운데 가장 많을 때도 한도 안(" .. most .. ")")
	t.eq(counts[3].world, counts[2].world, "화면 쪽 3D")
	t.eq(counts[3].server, counts[1].server, "서버 쪽 3D")
	-- 소리 틀은 종류마다 하나만 만든다(처음 날 때 만든다). 판을 거듭해도 종류 수를 넘지 않는다.
	local kinds = #client:require("ReplicatedStorage.Client.Sfx").ids()
	t.ok(counts[3].sound <= kinds and counts[3].sound >= counts[2].sound, "소리 틀 " .. counts[3].sound .. "개(종류 " .. kinds .. ")")
	t.eq(Play.stats(sim).matches >= 4, true, "판이 넷째까지 열렸다")
end)
