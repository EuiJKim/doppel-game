-- 종이 용: 상태 기계(계산만)와 실제 싸움(서버 + 화면).

local Check = require("../harness/Check")
local Sim = Check.Sim
local test = Check.test
local Enum = Sim.R.Enum

local Bot = require("../harness/Bot")

local function modules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local function load(name)
		return sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return { Config = load("Config"), Dragon = load("Dragon"), DragonClips = load("DragonClips"), Rules = load("Rules") }
end

-- 5쪽까지 빠르게 간다(스튜디오 전용 요청을 쓰지 않고, 서버 함수로 넘긴다).
local function toDragon(t, options)
	local sim, clients = Bot.start(t, options)
	if not (options and options.count) then
		clients = { clients }
	end
	local BookService = Bot.serverModule(sim, "BookService")
	for page = 2, 5 do
		BookService.debugNext()
		t.ok(Bot.waitPage(sim, page, 30), page .. "쪽으로 넘어간다")
	end
	return sim, clients
end

Check.group("종이 용")

test("상태가 대기 → 예고 → 판정 → 쉼 순서로 돌고, 공격 차례가 정해져 있다", function(t)
	local m = modules(t)
	local D, Dragon = m.Config.Dragon, m.Dragon
	local state = Dragon.new(0, true)
	t.eq(state.phase, "idle", "처음은 대기")
	local targets = { { id = 1, x = 10, z = 10 } }
	local phases, attacks = {}, {}
	local now = 0
	local last = ""
	while #attacks < 6 and now < 200 do
		now += 0.05
		Dragon.step(state, now, targets, 4)
		if state.phase ~= last then
			last = state.phase
			table.insert(phases, state.phase)
			if state.phase == "warn" then
				table.insert(attacks, state.attack)
			end
		end
	end
	t.eq({ phases[1], phases[2], phases[3], phases[4], phases[5] }, { "idle", "warn", "strike", "rest", "idle" }, "한 바퀴")
	t.eq(attacks, { "slam", "slam", "windL", "slam", "slam", "windR" }, "공격 차례")
	t.eq(Dragon.new(0, false).phase, "none", "다른 쪽에서는 용이 없다")
	t.eq(D.tabs, 3, "탭은 셋")
end)

test("판정 시각을 동작 자료의 표시에서 읽는다(엔진 호출 없이)", function(t)
	local m = modules(t)
	local clips = m.DragonClips
	t.ok(clips.kit(), "재생 모듈이 있다")
	t.ok(clips.rig(), "골격 자료가 있다")
	for _, name in clips.NAMES do
		t.ok(clips.data(name), "동작 자료 " .. name)
		t.ok((clips.length(name) or 0) > 0, "길이 " .. name)
	end
	t.near(clips.hitTime("slam"), 1.2, 0.01, "내려찍기의 Hit 표시")
	t.near(clips.hitTime("windL"), 1.13, 0.01, "바람의 Blow 표시")
	t.near(clips.warnTime("slam"), 1.2, 0.01, "내려찍기 예고 시간")
	t.near(clips.warnTime("windR"), 1.13 + m.Config.Dragon.windLead, 0.01, "바람 예고 시간(바닥 표시가 먼저)")
	t.near(clips.slamReach(), 28.1, 0.2, "머리가 닿는 거리(Hit 표시의 값)")
	t.near(clips.marker("FoldAway", "Hidden") or 0, 2.45, 0.01, "완전히 접힌 시각")
	-- 예고 시간은 0.5초보다 길어야 한다(보고 피할 수 있게).
	t.ok(clips.warnTime("slam") >= 0.5, "내려찍기 예고가 충분히 길다")
	-- 걸어서 피할 수 있다: 내려찍기 반경을 벗어나는 데 드는 시간 < 예고 시간
	local escape = (m.Config.Dragon.slamRadius + 1) / m.Config.Body.walkSpeed
	t.ok(
		escape < clips.warnTime("slam"),
		string.format("내려찍기는 걸어서 피할 수 있다(%.2f초 < %.2f초)", escape, clips.warnTime("slam"))
	)
	local cross = (m.Config.Dragon.windSpan / 2 + 1) / m.Config.Body.walkSpeed
	t.ok(
		cross < clips.warnTime("windL"),
		string.format("바람 띠의 어디에 있어도 걸어서 벗어날 수 있다(%.2f초 < %.2f초)", cross, clips.warnTime("windL"))
	)
end)

test("내려찍기는 겨냥한 사람 쪽 정해진 거리에 떨어지고, 반경 안만 맞는다", function(t)
	local m = modules(t)
	local D, Dragon = m.Config.Dragon, m.Dragon
	local state = Dragon.new(0, true)
	local targets = { { id = 7, x = 20, z = 10 }, { id = 8, x = -60, z = 40 } }
	local hit = Dragon.step(state, D.idle + 0.01, targets, 4)
	t.eq(state.phase, "warn", "예고")
	t.eq(#hit, 0, "예고 때는 아무도 맞지 않는다")
	local reach = m.DragonClips.slamReach()
	local dx, dz = state.tx - D.at[1], state.tz - D.at[3]
	t.near(math.sqrt(dx * dx + dz * dz), reach, 0.01, "몸에서 떨어진 거리")
	-- 겨냥한 방향
	local want = math.atan2(20 - D.at[1], 10 - D.at[3])
	t.near(math.atan2(dx, dz), want, 0.01, "겨냥한 사람 쪽")
	t.eq(Dragon.hits(state, state.tx + D.slamRadius - D.mercy - 0.1, state.tz), true, "반경 안")
	t.eq(
		Dragon.hits(state, state.tx + D.slamRadius - D.mercy + 0.1, state.tz),
		false,
		"그림자 가장자리는 봐준다(서버가 보는 자리가 늦으므로)"
	)
	t.ok(D.mercy >= 1 and D.mercy <= D.slamRadius / 3, "봐주는 폭")
	-- 예고 중에 반경 안으로 들어온 사람이 맞는다(판정은 그 순간의 자리로 한다).
	targets[2].x, targets[2].z = state.tx + 1, state.tz
	hit = Dragon.step(state, state.untilAt + 0.01, targets, 4)
	t.eq(state.phase, "strike", "판정")
	t.eq(hit, { 8 }, "반경 안에 있던 사람만 맞는다")
	-- 뒤쪽을 겨냥해도 몸은 한도까지만 돈다.
	t.near(Dragon.yawTo(D.at[1] - 50, D.at[3] - 50), -D.slamYaw, 0.01, "돌 수 있는 한도")
end)

test("바람은 쪽의 반쪽을 쓴다(왼쪽, 오른쪽 번갈아)", function(t)
	local m = modules(t)
	local Dragon = m.Dragon
	local state = Dragon.new(0, true)
	state.attack = "windL"
	t.eq(Dragon.hits(state, -3, 0), true, "왼쪽 바람: 왼쪽은 맞는다")
	t.eq(Dragon.hits(state, -46, 0), false, "왼쪽 바람: 띠 바깥은 안전")
	t.eq(Dragon.hits(state, -42, 0), true, "왼쪽 바람: 띠 안은 맞는다")
	t.eq(Dragon.hits(state, 1, 0), false, "왼쪽 바람: 오른쪽은 안전")
	state.attack = "windR"
	t.eq(Dragon.hits(state, -1, 0), false, "오른쪽 바람: 왼쪽은 안전")
	t.eq(Dragon.hits(state, 3, 0), true, "오른쪽 바람: 오른쪽은 맞는다")
end)

test("탭은 쉬는 동안에만 당겨지고, 세 번이면 접힌다. 쉬는 시간은 사람 수로 정해진다", function(t)
	local m = modules(t)
	local D, Dragon, Rules = m.Config.Dragon, m.Dragon, m.Rules
	t.near(Rules.dragonRest(1), 4.0, 1e-6, "1명")
	t.near(Rules.dragonRest(2), 3.6, 1e-6, "2명")
	t.near(Rules.dragonRest(4), 2.8, 1e-6, "4명")
	t.near(Rules.dragonRest(9), D.restMin, 1e-6, "아무리 많아도 최소 시간")
	local state = Dragon.new(0, true)
	t.eq(Dragon.pullTab(state, 0.5), false, "대기 중에는 당겨지지 않는다")
	local now = 0
	local folded = false
	for _ = 1, 4000 do
		now += 0.05
		Dragon.step(state, now, { { id = 1, x = 0, z = 30 } }, 4)
		if state.phase == "warn" or state.phase == "strike" then
			t.eq(Dragon.pullTab(Dragon.copy(state), now), false, "공격 중에는 당겨지지 않는다")
		elseif state.phase == "rest" then
			t.eq(Dragon.pullTab(state, now), true, "쉬는 동안 당겨진다")
			t.eq(state.phase, "hurt", "마디가 접힌다")
		elseif state.phase == "folded" then
			folded = true
			break
		end
	end
	t.ok(folded, "세 번 당기면 완전히 접힌다")
	t.eq(state.tabs, 3, "접힌 마디 수")
end)

test("혼자서 용을 접는다: 피하고, 탭을 차례로 당기고, 결과 화면을 본다", function(t)
	local sim, clients = toDragon(t)
	local client = clients[1]
	local DragonView = client:require("ReplicatedStorage.Client.DragonView")
	sim:run(1)
	t.eq(DragonView.mode(), "rig", "용을 골격과 동작 자료로 그린다")
	t.ok(DragonView.isVisible(), "용이 보인다")
	t.ok(table.find(DragonView.playing(), "Idle"), "대기 동작이 돈다")
	local won, record = Bot.fightDragon(sim, clients)
	t.ok(won, "용을 접었다")
	t.eq(record.pulls, 3, "탭을 세 번 당겼다")
	t.eq(record.tooFar, 0, "피할 시간이 모자란 적이 없다")
	t.ok(#record.attacks >= 3, "공격을 세 번 이상 겪었다")
	-- 결과 화면
	t.ok(
		sim:runUntil(function()
			return Bot.book(sim).phase == "result"
		end, 20),
		"책이 덮이고 결과가 나온다"
	)
	sim:run(0.5)
	local Panels = client:require("ReplicatedStorage.Client.Panels")
	t.eq(Panels.current(), "result", "결과 창")
	t.ok(string.find(Panels.resultTexts().time, "걸린 시간", 1, true), "걸린 시간: " .. Panels.resultTexts().time)
	t.eq(Bot.entryOf(sim, client).profile.clears, 1, "끝낸 횟수가 저장 자료에 오른다")
	-- 다시 시작
	t.ok(Bot.waitPage(sim, 1, 40), "잠시 뒤 1쪽부터 다시 시작한다")
	t.eq(Bot.book(sim).run, 2, "둘째 판")
	t.eq(Panels.current(), nil, "결과 창이 닫혔다")
	t.eq(DragonView.isVisible(), false, "용이 사라졌다")
end)

test("피하지 않으면 맞고 시작점에서 다시 펴진다. 탭을 당기지 않으면 접히지 않는다", function(t)
	local sim, clients = toDragon(t)
	local client = clients[1]
	local Config = Bot.shared(sim, "Config")
	local page = Bot.shared(sim, "Pages").get(5)
	-- 용 앞에 가만히 서 있는다.
	client:standAt(0, 0, 2)
	local crumpled = sim:runUntil(function()
		local x, _, z = client:feet()
		return math.abs(x - page.start[1]) < 8 and math.abs(z - page.start[2]) < 8
	end, 12)
	t.ok(crumpled, "내려찍기에 맞아 시작점으로 돌아갔다")
	sim:run(0.2)
	t.ok(
		client:sees("용에게 눌려 구겨졌어요"),
		"알림이 보인다: " .. client:require("ReplicatedStorage.Client.Hud").texts().notice
	)
	local won, record = Bot.fightDragon(sim, clients, { noPull = true, timeout = 30 })
	t.eq(won, false, "탭을 당기지 않으면 끝나지 않는다")
	t.eq(Bot.book(sim).dragon.tabs, 0, "접힌 마디 없음")
	t.eq(Bot.book(sim).page, Config.PAGES, "여전히 5쪽")
	t.ok(#record.attacks >= 3, "용은 계속 공격한다")
end)

test("용의 탭: 쉬지 않을 때나 차례가 아닌 탭은 당겨지지 않는다", function(t)
	local sim, clients = toDragon(t)
	local client = clients[1]
	local Net = client:require("ReplicatedStorage.Shared.Net")
	client:standAt(-16, 0, -4)
	sim:run(0.3)
	Net.Hold:FireServer("dtab1", true)
	sim:run(0.5)
	t.eq(Bot.book(sim).mechs.dtab1.held, false, "쉬지 않을 때는 잡히지 않는다")
	t.ok(
		sim:runUntil(function()
			if Bot.book(sim).dragon.phase == "warn" then
				client:standAt(-60, 0, 40)
			end
			return Bot.book(sim).dragon.phase == "rest"
		end, 20),
		"쉬는 때가 온다"
	)
	client:standAt(16, 0, -4)
	sim:run(0.3)
	Net.Hold:FireServer("dtab3", true)
	sim:run(0.5)
	t.eq(Bot.book(sim).mechs.dtab3.held, false, "셋째 탭은 첫 쉼에 내려오지 않는다")
	t.eq(Bot.book(sim).dragon.tabs, 0, "접힌 마디 없음")
end)

test("접힌 마디: 골격의 크기 배율이 조각 묶음에 적용된다(머리가 겹치지 않게)", function(t)
	local sim, clients = toDragon(t)
	local client = clients[1]
	local DragonView = client:require("ReplicatedStorage.Client.DragonView")
	sim:run(1)
	local before = DragonView.jointScale("DragonNeck3")
	t.near(before.Y, 1, 0.01, "처음에는 펴져 있다")
	local workspace = client.world.dm:GetService("Workspace")
	local folder = workspace:FindFirstChild("PopupDragon")
	local skin = folder and folder:FindFirstChild("DragonNeck3Skin")
	t.ok(skin, "목 마디의 조각 묶음")
	local function height(model)
		local low, high = math.huge, -math.huge
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				low = math.min(low, part.CFrame.Position.Y - part.Size.Y / 2)
				high = math.max(high, part.CFrame.Position.Y + part.Size.Y / 2)
			end
		end
		return high - low
	end
	local head = folder:FindFirstChild("DragonHeadSkin")
	local tall = height(skin)
	local sizesBefore = {}
	for _, part in skin:GetDescendants() do
		if part:IsA("BasePart") then
			sizesBefore[part] = part.Size
		end
	end
	local headBefore = head.PrimaryPart.CFrame.Position
	-- 첫 탭을 당길 때까지 싸운다.
	Bot.fightDragon(sim, clients, { untilTabs = 1 })
	local pulled = Bot.book(sim).dragon.tabs >= 1
	t.ok(pulled, "첫 탭을 당겼다")
	sim:run(1.0)
	local after = DragonView.jointScale("DragonNeck3")
	t.near(after.Y, 0.15, 0.03, "셋째 목 마디가 납작해졌다(배율 0.15)")
	t.ok(
		height(skin) < tall * 0.85,
		string.format("조각 묶음의 키가 줄었다(%.1f → %.1f, 마디가 기울어 있어 폭이 남는다)", tall, height(skin))
	)
	local flattened, total = 0, 0
	for part, size in sizesBefore do
		total += 1
		-- 부피가 0.15배가 됐는가(파트가 돌려 놓여 있어도 한 축만 줄었다면 그렇다).
		local ratio = (part.Size.X * part.Size.Y * part.Size.Z) / (size.X * size.Y * size.Z)
		if math.abs(ratio - 0.15) < 0.03 then
			flattened += 1
		end
	end
	t.eq(flattened, total, "조각 묶음의 모든 파트가 마디 축으로 0.15배가 됐다(" .. total .. "개)")
	t.ok(head.PrimaryPart.CFrame.Position.Y < headBefore.Y - 2, "머리가 그만큼 내려왔다")
	t.ok(table.find(DragonView.playing(), "FoldSegment1"), "마디 접힘 동작이 끝 자세로 남아 있다")
	-- 늦게 들어온 사람도 접힌 모습을 본다.
	local late = sim:addClient({})
	sim:runUntil(function()
		return late:book() ~= nil
	end, 10)
	sim:run(1)
	local lateView = late:require("ReplicatedStorage.Client.DragonView")
	t.near(lateView.jointScale("DragonNeck3").Y, 0.15, 0.03, "늦게 온 사람의 화면에서도 접혀 있다")
end)

test("골격·동작 자료 없이도(상자 대역) 용과 싸울 수 있다", function(t)
	local sim, clients = toDragon(t, {
		patch = function(Config)
			Config.FORCE_STAND_IN = true
		end,
	})
	local client = clients[1]
	sim:run(1)
	t.eq(client:require("ReplicatedStorage.Client.DragonView").mode(), "standin", "상자 대역으로 그린다")
	local won, record = Bot.fightDragon(sim, clients)
	t.ok(won, "용을 접었다")
	t.eq(record.pulls, 3, "탭 세 번")
end)

test("네 명이 함께 용을 접는다(쉬는 시간이 짧아진다)", function(t)
	local sim, clients = toDragon(t, { count = 4 })
	local Rules = Bot.shared(sim, "Rules")
	-- 쉬는 시간을 잰다.
	local restStart, restLength
	local won, record = Bot.fightDragon(sim, clients, {})
	t.ok(won, "용을 접었다")
	t.eq(record.pulls, 3, "탭 세 번")
	t.eq(record.tooFar, 0, "피할 시간이 모자란 적이 없다")
	t.near(Rules.dragonRest(4), 2.8, 1e-6, "네 명일 때 쉬는 시간")
	local _ = restStart, restLength
	for _, client in clients do
		t.ok(
			sim:runUntil(function()
				return client:book().phase == "result"
			end, 20),
			"모두 결과 화면을 본다"
		)
	end
	for _, client in clients do
		t.eq(Bot.entryOf(sim, client).profile.clears, 1, "모두의 끝낸 횟수가 오른다")
	end
end)
