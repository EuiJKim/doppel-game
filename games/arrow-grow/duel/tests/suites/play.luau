-- 실제 화면 코드로 한 판씩: 시작, 짐, 다시, 이김, 죽음, 창 전환, 세 가지 조작, 누수.
local Bot = require("../harness/DuelBot")
local Check = require("../harness/Check")
local DuelSim = require("../harness/DuelSim")
local rules = require("../harness/Rules")

local test = Check.test
local R = DuelSim.R
local Enum, Vector2 = R.Enum, R.Vector2
local Config = rules.Config
Check.group("결투")

local function open(t, options, simOptions)
	local sim = t.sim(simOptions)
	sim:startServer()
	local c = sim:addClient(options)
	sim:run(0.1)
	return sim, c
end

-- 사람 모형이 끝날 때까지 싸운다.
local function fight(sim, c, kind, seed, each)
	local bot = nil
	local limit = sim.sched.now + 320
	while sim.sched.now < limit do
		local peek = c:peek()
		if peek.screen ~= "fight" then
			return peek
		end
		if not bot then
			bot = Bot.new(rules, kind, seed)
			bot.match = peek.state
		end
		c:drive(bot)
		sim.sched:step(sim.dt)
		if each then
			each(c:peek())
		end
	end
	return c:peek()
end

local function count(c)
	return #c.world.dm:GetDescendants()
end

-- 지금 이 판을 곧바로 지게 한다(실제 맞음으로).
local function lose(sim, c)
	c:peek().state.lives = 1
	return sim:runUntil(function()
		return c:peek().screen == "lost"
	end, 60)
end

test("들어오면 설명 창 없이 바로 시작하고, 누르고 있으면 초당 18발 넘게 쏟아진다", function(t)
	local sim, c = open(t)
	t.eq(c:peek().screen, "fight", "바로 싸운다")
	t.eq(c:peek().numbers.tries, 1, "도전 1")
	sim:run(1.6)
	t.ok(c:sees("누르고 있어!"), "안 쏘면 알려 준다")
	c:mouseDown()
	sim:run(0.2)
	t.ok(not c:sees("누르고 있어!"), "쏘면 사라진다")
	local fx = c:require("Client.ArrowFx")
	for _, name in { "Arrow5", "Arrow6", "Arrow10" } do
		c:click("DuelHud.Trial." .. name)
		c:peek().state.lives = 9
		local before = fx.stats().launched
		sim:run(3)
		t.ok((fx.stats().launched - before) / 3 >= 18, name .. " 쏟아짐")
	end
	t.eq(c:peek().tier, 10, "달 화살")
	c:mouseUp()
	local before = fx.stats().launched
	sim:run(1)
	t.ok(fx.stats().launched - before <= 1, "떼면 멈춘다")
end, 6)

test("첫 공격들은 답을 한마디와 그림으로 알려 준다", function(t)
	local sim, c = open(t)
	local words = {}
	sim:runUntil(function()
		c:peek().state.lives = 9
		for _, word in { "비켜!", "쏴!", "걸어!", "굴러!" } do
			if not words[word] and c:sees(word) then
				words[word] = sim.sched.now
			end
		end
		return words["굴러!"] ~= nil
	end, 40)
	for _, word in { "비켜!", "쏴!", "걸어!", "굴러!" } do
		t.ok(words[word], word)
	end
	t.ok(words["비켜!"] < words["쏴!"] and words["쏴!"] < words["걸어!"], "하나씩 차례로")
end, 4)

test("지면 남은 체력과 커다란 다시, 한 번 누르면 바로 다시 시작", function(t)
	local sim, c = open(t)
	c:mouseDown()
	sim:run(6)
	t.ok(lose(sim, c), "졌다")
	t.ok(c:sees("보스 체력 "), "남은 체력")
	t.ok(c:sees("% 남음"), "퍼센트")
	t.ok(c:sees("다시"), "다시")
	local cause = false
	for _, word in Config.Words do
		cause = cause or c:sees(word.lost)
	end
	t.ok(cause, "무엇에 맞았는지")
	t.ok(c:key(Enum.KeyCode.Space), "Space 를 삼킨다")
	t.eq(c:peek().screen, "lost", "0.6초 전에는 안 받는다")
	sim:run(0.8)
	local pressed = sim.sched.now
	c:key(Enum.KeyCode.Space)
	t.eq(c:peek().screen, "fight", "한 번에 다시")
	t.eq(c:peek().numbers.tries, 2, "도전 2")
	sim:runUntil(function()
		return c:peek().firstShot ~= nil
	end, 5)
	t.ok(sim.sched.now - pressed <= 1, "1초 안에 첫 화살: " .. sim.sched.now - pressed)
	t.near(c:peek().numbers.lastWait, 0.8, 0.1, "다시 누르기까지의 초")
	t.near(c:root().CFrame.Position.Z, 922, 1, "시작 자리")
	t.ok(not c:sees("% 남음"), "진 화면이 사라진다")
	t.eq(c:require("Client.DuelView").platesOn(), 60, "철판이 다시 60장")
	-- 마우스로, 단추로도 된다
	lose(sim, c)
	sim:run(1)
	c:mouseDown()
	t.eq(c:peek().screen, "fight", "아무 데나 눌러도")
	lose(sim, c)
	sim:run(1)
	c:click("DuelHud.Again")
	t.eq(c:peek().numbers.tries, 4, "단추로도")
	-- 구르기 단추를 연거푸 눌러도 한 번만 시작한다
	lose(sim, c)
	sim:run(1)
	c:key(Enum.KeyCode.Space)
	c:key(Enum.KeyCode.Space)
	c:mouseDown()
	t.eq(c:peek().numbers.tries, 5, "한 번만")
end, 8)

for index, spec in { { "fast", 11, 3 }, { "normal", 5, 4 }, { "slow", 9, 4 } } do
	test("사람 모형이 실제 화면 코드로 싸운다: " .. spec[1], function(t)
		local sim, c = open(t, nil, { dt = 1 / 30 })
		c:mouseDown()
		local flashes = c:require("Client.Comfort")
		local view = c:require("Client.DuelView")
		local base, worst, marks = nil, 0, {}
		for round = 1, spec[3] do
			local last = fight(sim, c, spec[1], spec[2] + round, function(peek)
				-- 그린 철판 수는 규칙의 수와 늘 같다
				if view.platesOn() ~= peek.state.plates and not peek.state.over then
					t.fail("철판 그림과 규칙이 다르다")
				end
				local root = c:root().CFrame.Position
				if math.abs(root.X) > 24.01 or root.Z < 900.99 or root.Z > 935.01 then
					t.fail("경기장 밖으로 나갔다")
				end
				table.insert(marks, flashes.total())
				if #marks > 30 then
					worst = math.max(worst, marks[#marks] - marks[#marks - 30])
				end
			end)
			t.ok(last.screen ~= "fight", "판이 끝난다")
			print(
				string.format(
					"        %s %d판째: %s %.0f초, 남은 %d%%, 목숨 %d",
					spec[1],
					round,
					last.screen,
					last.state.t,
					rules.Rules.percent(last.state),
					last.state.maxLives
				)
			)
			sim:run(4)
			if last.state.over == "win" then
				t.ok(c:sees("이겼다!"), "이긴 화면")
				t.eq(view.platesOn(), 0, "철판이 모두 터졌다")
			end
			c:key(Enum.KeyCode.Space)
			t.eq(c:peek().screen, "fight", "다시 시작")
			sim:run(1)
			if round == 1 then
				base = count(c)
			else
				t.ok(count(c) - base <= 60, "판이 거듭돼도 물건이 쌓이지 않는다: " .. count(c) - base)
			end
		end
		t.ok(worst <= 2, "번쩍임이 1초에 2번 안: " .. worst)
		t.eq(c.jumps, 0, "한 번도 안 뛴다")
		t.eq(#sim.sched.frameHooks, 1, "걸어 둔 것이 늘지 않는다")
		t.eq(#c.world.steps, 1, "그리기 단계도 하나")
	end, 20 + index)
end

test("이기면 기관차가 터지고, 그 뒤 다시 할 수 있다", function(t)
	local sim, c = open(t)
	c:mouseDown()
	sim:run(3)
	local state = c:peek().state
	state.hp = 0.5
	state.lives = 9
	sim:runUntil(function()
		return c:peek().screen == "won"
	end, 20)
	local pool = c:require("Client.DebrisPool")
	local most = 0
	for _ = 1, 20 do
		sim:run(0.1)
		most = math.max(most, pool.active())
	end
	t.ok(most >= 80, "조각이 쏟아진다: " .. most)
	t.ok(not c:sees("이겼다!"), "터지는 동안은 글이 없다")
	c:key(Enum.KeyCode.Space)
	t.eq(c:peek().screen, "won", "터지는 동안은 안 넘어간다")
	sim:run(2)
	t.ok(c:sees("이겼다!"), "이긴 화면")
	c:mouseDown()
	t.eq(c:peek().screen, "fight", "다시")
	t.eq(c:peek().numbers.wins, 1, "승리 1")
end, 4)

test("죽거나 초기화하면 진 것으로 끝나고, 다시 태어나면 이어서 할 수 있다", function(t)
	local sim, c = open(t)
	c:mouseDown()
	sim:run(3)
	c:die()
	sim:run(0.5)
	t.eq(c:peek().screen, "lost", "진 것")
	c:key(Enum.KeyCode.Space)
	t.eq(c:peek().screen, "lost", "몸이 없으면 시작하지 않는다")
	sim:run(1)
	c:spawn()
	sim:run(1)
	t.eq(c.camera.CameraType, Enum.CameraType.Scriptable, "카메라가 다시 고정")
	t.near(c.camera.FieldOfView, 50, 0.01, "시야각")
	t.eq(c:humanoid().JumpHeight, 0, "새 몸도 점프 없음")
	c:key(Enum.KeyCode.Space)
	t.eq(c:peek().screen, "fight", "다시")
	c:move(1, 0)
	local x = c:root().CFrame.Position.X
	sim:run(0.5)
	t.ok(c:root().CFrame.Position.X > x + 5, "걷는다")
	c:key(Enum.KeyCode.Space)
	t.eq(c.jumps, 0, "안 뛴다")
end, 3)

test("바닥보다 늦게 떨어졌거나 튕겨 나가면 바닥 위로 되돌린다", function(t)
	local sim, c = open(t)
	c:root().CFrame = R.CFrame.new(4, -60, 920)
	sim:run(0.1)
	t.between(c:root().CFrame.Position.Y, 2, 5, "바닥 위")
end)

test("캐릭터가 늦게 생겨도 시작한다", function(t)
	local sim, c = open(t, { character = false })
	sim:run(1)
	t.eq(c:peek().screen, "wait", "기다린다")
	c:spawn()
	sim:run(0.2)
	t.eq(c:peek().screen, "fight", "생기면 바로")
end)

test("창을 벗어나거나 메뉴를 열면 멈추고, 돌아오면 이어진다", function(t)
	local sim, c = open(t)
	c:mouseDown()
	sim:run(2)
	for _, pair in { { "UserInputService", "WindowFocusReleased", "WindowFocused" }, { "GuiService", "MenuOpened", "MenuClosed" } } do
		c:signal(pair[1], pair[2])
		local at = c:peek().state.t
		sim:run(5)
		t.eq(c:peek().state.t, at, "시간이 멈춘다")
		t.ok(c:sees("잠깐 멈춤"), "알려 준다")
		-- 벗어난 사이 다른 것이 카메라를 바꿔 놓아도
		c.camera.CameraType = Enum.CameraType.Custom
		c.camera.FieldOfView = 70
		c:signal(pair[1], pair[3])
		sim:run(0.3)
		t.eq(c:peek().state.t, at, "돌아오자마자 맞지 않게 잠깐 둔다")
		sim:run(0.5)
		t.ok(c:peek().state.t > at, "이어진다")
		t.eq(c.camera.CameraType, Enum.CameraType.Scriptable, "카메라가 되돌아온다")
		t.near(c.camera.FieldOfView, 50, 0.01, "시야각도")
		local fx = c:require("Client.ArrowFx")
		local before = fx.stats().launched
		sim:run(0.5)
		t.eq(fx.stats().launched, before, "떼인 마우스로 저절로 쏘지 않는다")
		c:mouseDown()
		sim:run(0.5)
		t.ok(fx.stats().launched > before, "다시 누르면 쏜다")
	end
end, 5)

test("휴대전화: 저절로 쏘고, 점프 단추 자리의 구르기 단추로 구른다", function(t)
	local sim, c = open(t, { touch = true, viewport = Vector2.new(844, 390) })
	sim:run(1.5)
	local fx = c:require("Client.ArrowFx")
	local before = fx.stats().launched
	sim:run(3)
	t.ok((fx.stats().launched - before) / 3 >= 18, "저절로 초당 18발")
	t.ok(not c.jumpButton.Visible, "기본 점프 단추를 숨긴다")
	c.jumpButton.Visible = true -- 로블록스가 다시 켜도
	sim:run(0.1)
	t.ok(not c.jumpButton.Visible, "다시 숨긴다")
	local roll = c:rect("DuelHud.Roll")
	local jump = c:rect(c.jumpButton)
	t.ok(
		roll.x0 <= jump.x0 and roll.x1 >= jump.x1 - 1 and roll.y0 <= jump.y0 and roll.y1 >= jump.y1 - 1,
		"점프 단추 자리를 덮는다"
	)
	c:move(1, 0)
	c:tap(c:find("DuelHud.Roll"))
	sim:run(0.5)
	t.eq(c:peek().state.stats.rolls, 1, "굴렀다")
	t.ok(c:root().CFrame.Position.X > 12, "오른쪽으로")
	t.ok(lose(sim, c), "진다")
	sim:run(1)
	t.ok(not c:visible(c:find("DuelHud.Roll")), "진 화면에서는 구르기 단추가 없다")
	c:tap(nil, 100, 15, true)
	t.eq(c:peek().screen, "lost", "시험용 단추를 누른 것은 다시가 아니다")
	c:tap(nil, 100, 250, true)
	t.eq(c:peek().screen, "fight", "막대 자리(왼쪽 아래)를 눌러도 다시")
end, 5)

test("게임패드: R2 로 쏘고 B 나 A 로 구른다", function(t)
	local sim, c = open(t, { pad = true })
	c:padHold(Enum.KeyCode.ButtonR2, true)
	sim:run(2)
	t.ok(c:require("Client.ArrowFx").stats().launched > 20, "쏜다")
	c:move(-1, 0)
	t.ok(c:key(Enum.KeyCode.ButtonB), "B")
	sim:run(1.1)
	t.ok(c:key(Enum.KeyCode.ButtonA), "A")
	sim:run(0.5)
	t.eq(c:peek().state.stats.rolls, 2, "두 번 굴렀다")
	t.eq(c.jumps, 0, "안 뛴다")
	c:padHold(Enum.KeyCode.ButtonR2, false)
	local before = c:require("Client.ArrowFx").stats().launched
	sim:run(1)
	t.ok(c:require("Client.ArrowFx").stats().launched - before <= 1, "떼면 멈춘다")
end, 4)

test(
	"구르기는 걷는 쪽으로 14스터드, 몸이 돌고 제자리로 돌아온다(R15, R6, 새 관절, 관절 없는 몸)",
	function(t)
		for _, rig in { "R15", "R6", "constraint", "plain" } do
			local sim, c = open(t, { rig = rig })
			local motor, slot = nil, "C0"
			for _, item in c.character:GetDescendants() do
				motor = if item.ClassName == "Motor6D" then item else motor
				if item.ClassName == "AnimationConstraint" then
					motor, slot = item.Attachment0, "CFrame"
				end
			end
			t.eq(motor ~= nil, rig ~= "plain", rig .. " 관절")
			local rest = motor and motor[slot]
			c:move(1, 0)
			sim:run(0.3)
			local x = c:root().CFrame.Position.X
			c:key(Enum.KeyCode.Space)
			sim:run(0.2)
			if motor then
				t.ok(motor[slot] ~= rest, rig .. " 몸이 돈다")
			end
			c:move(0, 0)
			sim:run(0.4)
			t.near(c:root().CFrame.Position.X - x, 14, 1.2, rig .. " 거리")
			if motor then
				t.eq(motor[slot], rest, rig .. " 제자리")
			end
		end
	end,
	3
)

test("그림이 판정과 같은 자리에서 움직인다(열차 머리, 팔)", function(t)
	local sim, c = open(t)
	local boss = c.world.dm:GetService("Workspace").DuelView
	local seen = { train = 0, arm = 0 }
	sim:runUntil(function()
		local state = c:peek().state
		state.lives = 9
		local now = rules.Rules.now(state)
		for _, hazard in state.hazards do
			if hazard.cancelled or now < hazard.from or now > hazard.till or seen[hazard.kind] == nil then
				continue
			end
			if hazard.kind == "train" then
				-- 그 줄에 그려진 것 가운데 가장 앞(카메라 쪽)
				local head = rules.Hazard.trainHead(hazard, now)
				if head < 2 or head > 35 then
					continue
				end
				local front, wide = -math.huge, 0
				for _, part in boss:GetDescendants() do
					if
						part.Name == "Train"
						and part.CFrame.Position.Y < 50
						and math.abs(part.CFrame.Position.X - hazard.x) < 4
						and part.Shape == R.Enum.PartType.Block
					then
						front = math.max(front, part.CFrame.Position.Z + part.Size.Z / 2 - 900)
						wide = math.max(wide, part.Size.X)
					end
				end
				seen.train += 1
				t.near(front, head, 1, "열차 머리")
				t.near(wide, 7.6, 0.01, "열차 폭")
			else
				local near = math.huge
				for _, part in boss:GetDescendants() do
					if part.Name == "Pole" and part.CFrame.Position.Y < 4 then
						near = math.min(near, math.abs(part.CFrame.Position.X - rules.Hazard.armX(hazard, now)))
					end
				end
				seen.arm += 1
				t.ok(near < 0.1, "팔 막대: " .. near)
			end
		end
		return seen.train >= 20 and seen.arm >= 20
	end, 60)
	t.ok(seen.train >= 20 and seen.arm >= 20, "둘 다 봤다")
end, 5)

test("움직임 줄이기: 흔들림도 번쩍임도 없다", function(t)
	local sim, c = open(t, { calm = true })
	c:mouseDown()
	local fx = c:require("Client.ArrowFx")
	local most = 0
	for _ = 1, 20 * 30 do
		sim:run(1 / 30)
		c:peek().state.lives = 9
		most = math.max(most, fx.shakeOffset().Magnitude)
	end
	t.eq(most, 0, "흔들림")
	t.eq(c:require("Client.Comfort").total(), 0, "번쩍임")
end, 5)

test("마우스로 가리킨 바위를 먼저 쏜다", function(t)
	local sim, c = open(t)
	c:mouseDown()
	local input = c:require("Client.DuelInput")
	local view = c:require("Client.DuelView")
	local picked = false
	sim:runUntil(function()
		local state = c:peek().state
		state.lives = 9
		for _, hazard in state.hazards do
			if hazard.kind == "boulder" and not hazard.gone and state.t > hazard.warnAt + 0.4 then
				local at = DuelSim.project(c.world, c.camera, view.pointOf({ kind = "boulder", id = hazard.id }, state))
				c.world.mouse = Vector2.new(at.X, at.Y)
				local wish = input.aim(state)
				picked = wish ~= nil and wish.kind == "boulder"
				return true
			end
		end
		return false
	end, 30)
	t.ok(picked, "마우스 밑의 바위")
end, 3)

test("서버: 벽과 시작 자리, 사람끼리 부딪히지 않고 서로 안 보인다", function(t)
	local sim, c = open(t)
	local home = sim.server.dm:GetService("Workspace").DuelArena
	-- 벽 안쪽 면에서 몸 반지름을 빼면 규칙의 경기장과 같다
	local low, high = { -math.huge, -math.huge }, { math.huge, math.huge }
	for _, part in home:GetChildren() do
		if part.Name == "Wall" then
			t.ok(part.CanCollide and part.Transparency == 1, "보이지 않는 벽")
			local at, half = part.CFrame.Position, part.Size / 2
			if half.X < half.Z then
				if at.X < 0 then
					low[1] = at.X + half.X
				else
					high[1] = at.X - half.X
				end
			elseif at.Z < 918 then
				low[2] = at.Z + half.Z
			else
				high[2] = at.Z - half.Z
			end
		end
	end
	t.eq({ low[1], high[1], low[2], high[2] }, { -25, 25, 900, 936 }, "벽의 안쪽")
	t.near(home.Start.CFrame.Position.Z, 922, 0.01, "시작 자리")
	t.eq(sim.server.groups.Duelists.Duelists, false, "서로 안 부딪힌다")
	t.eq(c.serverCharacter.HumanoidRootPart.CollisionGroup, "Duelists", "몸이 그 무리에 든다")
	-- 다른 사람의 몸이 내 화면에 나타나면 숨긴다
	local other = R.Instance.new("Player")
	other.Name = "Other"
	other.Parent = c.world.dm:GetService("Players")
	local body = c.character:Clone()
	other.Character = body
	body.Parent = c.world.dm:GetService("Workspace")
	sim:run(0.1)
	t.eq(sim.engine:stateFor(body.HumanoidRootPart).localClear, 1, "안 보인다")
	t.ok(not body.HumanoidRootPart.CanCollide, "안 막는다")
end, 2)
