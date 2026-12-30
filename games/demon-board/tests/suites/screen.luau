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
	t.eq(layout.scroll, true, "작은 화면에서는 판을 밀어서 본다")
	t.eq(client:find("DemonBoard.Area").ScrollingEnabled, true, "밀기 켜짐")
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
	client:keyPress(Enum.KeyCode.ButtonB)
	t.eq(client:find(HUD .. "TowerPanel").Visible, false, "B = 닫기")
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
	t.ok(client:find(HUD .. "Cards").Visible, "카드 창")
	t.eq(client:find(HUD .. "TowerBar").Visible, false, "카드를 고르는 동안에는 탑 줄을 감춘다")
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
	print(string.format("        (잰 값) 빈 판 Frame %d개, 적 60마리일 때 %d개", base, peak))
	-- 적이 사라지면 묶음은 풀로 돌아가 다시 쓰인다(Frame 수가 더 늘지 않는다).
	local enemies = client:find(BOARD .. "Enemies")
	local bundles = #enemies:GetChildren()
	t.ok(#m.board.enemies == 0 or m.board.nextId > 150, "200마리가 거의 다 지나갔다")
	t.ok(bundles <= 90, "적 묶음은 돌려쓴다: 200마리가 지나가도 " .. bundles .. "개")
end)

test("화면 크기: 판은 정수 배율로 화면 안에 들어가고, 손가락 화면에서는 칸이 32픽셀 이상", function(t)
	local sim, client = Play.start(t, {})
	local Layout = client:require("ReplicatedStorage.Client.Layout")
	local sizes = {
		{ 1280, 720 },
		{ 1920, 1080 },
		{ 2560, 1440 },
		{ 1366, 768 },
		{ 1024, 768 },
		{ 812, 375 },
		{ 667, 375 },
		{ 2532, 1170 },
		{ 480, 320 },
	}
	for _, size in sizes do
		for _, touch in { false, true } do
			local l = Layout.compute(size[1], size[2], 16, 9, touch)
			local label = string.format("%dx%d%s", size[1], size[2], if touch then " 터치" else "")
			t.eq(l.k, math.floor(l.k), label .. " 정수 배율")
			t.ok(l.k >= 1, label .. " 배율 1 이상")
			t.eq(l.cell, l.k * 16, label .. " 한 칸 = 16픽셀 그림의 정수 배")
			t.ok(l.areaX >= 0 and l.areaX + l.areaW <= size[1], label .. " 창이 화면 안(가로)")
			t.ok(l.areaY >= 0 and l.areaY + l.areaH <= size[2], label .. " 창이 화면 안(세로)")
			if touch then
				t.ok(l.cell >= 32, label .. " 손가락 크기")
			else
				t.ok(l.scroll == false or size[1] < 600, label .. " 마우스 화면에서는 판이 한눈에 들어온다")
			end
			t.eq(l.scroll, l.boardW > l.areaW or l.boardH > l.areaH, label .. " 넘칠 때만 민다")
		end
	end
	local big = Layout.compute(1920, 1080, 16, 9, false)
	t.eq(big.k, 4, "1080p 에서는 4배")
	for _, size in sizes do
		local l = Layout.compute(size[1], size[2], 16, 9, true)
		local side = math.floor(Layout.SIDE * l.hud + 0.5)
		t.ok(
			l.areaX >= side and l.areaX + l.areaW <= size[1] - side,
			size[1] .. "x" .. size[2] .. " 판이 양쪽 기둥(마왕 창·탑 창)에 가려지지 않는다"
		)
	end
	-- 화면 크기가 바뀌면 다시 그린다.
	local BoardView = client:require("ReplicatedStorage.Client.BoardView")
	t.eq(BoardView.layout().k, 3, "720p 에서는 3배")
	t.eq(client:find("DemonBoard.Area.Board").Size.X.Offset, 16 * 48, "판의 너비")
end)

test("위쪽 표시는 채팅(왼쪽 위)을 피하고, 접속자 목록은 끄고, 카메라는 붙박는다", function(t)
	local sim, client = Play.start(t, {})
	sim:run(2)
	local gold = client:find(HUD .. "Gold")
	t.ok(gold.Position.X.Offset >= 190, "골드 표시는 로블록스 단추 오른쪽에서 시작한다")
	t.ok(client:find(HUD .. "Demon").Position.Y.Offset >= 60, "마왕 창은 위쪽 줄 아래")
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
		counts[game] = {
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
	t.ok(counts[3].gui <= counts[2].gui * 1.1 + 50, string.format("화면 %d → %d", counts[2].gui, counts[3].gui))
	t.eq(counts[3].world, counts[2].world, "화면 쪽 3D")
	t.eq(counts[3].server, counts[1].server, "서버 쪽 3D")
	t.eq(counts[3].sound, counts[2].sound, "소리")
	t.eq(Play.stats(sim).matches >= 4, true, "판이 넷째까지 열렸다")
end)
