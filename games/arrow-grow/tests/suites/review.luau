-- 검토에서 찾은 문제를 그때의 상황 그대로 되살려, 다시 생기지 않는지 본다.

local Check = require("../harness/Check")
local Sim = Check.Sim
local Bot = require("../harness/Bot")
local R = Sim.R
local Vector3 = R.Vector3
local test = Check.test
local HUD = Bot.HUD
local entryOf, start, layoutOf, faceStage, targetsFolder = Bot.entryOf, Bot.start, Bot.layoutOf, Bot.faceStage, Bot.targetsFolder

Check.group("검토에서 찾은 것")

local function resync(sim, entry)
	sim.sched:spawn(function()
		Bot.serverModule(sim, "PlayerService").sync(entry)
	end)
	sim:run(0.5)
end

local function strong(sim, client, tier, gatesLeft)
	local entry = entryOf(sim, client)
	local p = entry.profile
	for i = 1, tier do
		p.owned[i] = true
		p.gates[i] = not gatesLeft
	end
	p.equipped = tier
	p.speedLv, p.critLv, p.stormLv = 24, 0, 0
	entry.session.goldenStreak = -1e9 -- 황금 보스가 끼어들지 않게
	resync(sim, entry)
	return entry
end

-- 모듈의 함수를 감싸 부를 때마다 note 를 먼저 부른다.
local function spy(client, name, method, note)
	local module = client:require("ReplicatedStorage.Client." .. name)
	local original = module[method]
	module[method] = function(...)
		note(...)
		return original(...)
	end
end

local function countNamed(parent, name)
	local n = 0
	for _, item in parent:GetDescendants() do
		if item.Name == name then
			n += 1
		end
	end
	return n
end

test("번쩍임: 가장 빨리 쏴도 보스와 성문 전체가 1초에 두 번까지만, 옅게 번쩍이고, 움찔한다", function(t)
	for _, name in { "Boss10", "Door10" } do
		local sim, client = start(t)
		local entry = strong(sim, client, 10, name == "Door10")
		entry.session.charge = -1e9
		faceStage(client, 10, 22)
		client:mouseDown()
		sim:run(1)
		local flashes, before, strongest, moves = {}, 1, 1, 0
		local target = targetsFolder(client)[name]
		local glow = target:FindFirstChildOfClass("Highlight")
		local part = target:FindFirstChild("Cell") or target:FindFirstChildWhichIsA("BasePart")
		local z = part.CFrame.Position.Z
		for _ = 1, 60 * 4 do
			sim:run(1 / 60)
			if glow.FillTransparency < before - 0.03 then
				table.insert(flashes, sim.sched.now)
			end
			before = glow.FillTransparency
			strongest = math.min(strongest, before)
			for _, item in target:GetDescendants() do
				if item.Name == "Cell" and math.abs(item.CFrame.LookVector.Y) > 0.04 then
					moves += 1
				end
			end
			if math.abs(part.CFrame.Position.Z - z) > 0.02 then
				moves += 1
			end
		end
		client:mouseUp()
		t.ok(#flashes >= 4, name .. ": 번쩍임은 남아 있다 " .. #flashes)
		for i = 3, #flashes do
			t.ok(flashes[i] - flashes[i - 2] >= 0.95, name .. ": 1초에 세 번 번쩍이지 않는다")
		end
		t.ok(strongest >= 0.7, name .. ": 옅다 " .. strongest)
		t.ok(moves > 60, name .. ": 맞으면 움찔한다 " .. moves)
	end
end)

test("번쩍임을 끈 것은 저장되어 다음 접속에도 꺼져 있고, 이상한 값은 켬으로 본다", function(t)
	local sim, client, store = start(t)
	client:keyPress(R.Enum.KeyCode.K)
	client:click(HUD .. "SkinPanel.List.Setting_Calm.EffectsButton")
	sim:run(0.3)
	sim:removeClient(client)
	sim:run(2)
	sim:shutdownServer()
	local _, again = start(t, { store = store, client = { userId = 1001 } })
	t.eq(again:text(HUD .. "SkinPanel.List.Setting_Calm.EffectsButton"), "번쩍임 끔", "다시 들어와도 꺼져 있다")
	t.eq(again:require("ReplicatedStorage.Client.ClientState").calm(), true, "그리는 쪽도 안다")
	local Profile = again:require("ReplicatedStorage.Shared.Profile")
	t.eq(Profile.sanitize({ calm = "yes" }).calm, false, "이상한 값")
end)

test("시작 자리: 성마다 목표가 화면 높이의 35~60%이고 성벽 윗부분이 잘리지 않는다", function(t)
	local sim, client = start(t)
	sim:run(0.5)
	local Layout, Config = layoutOf(client)
	local camera = client.world.dm:GetService("Workspace").CurrentCamera
	local half = math.tan(math.rad(35))
	-- 화면 아래 0, 위 1
	local function screen(x, y, z)
		local p = camera.CFrame:PointToObjectSpace(Vector3.new(x, y, z))
		return 0.5 + p.Y / -p.Z / (2 * half)
	end
	for stage, def in Config.Stages do
		local x, z = Layout.startPoint(stage)
		client:moveTo(x, z)
		sim:run(0.2)
		client.serverPlayer:SetAttribute("ArrowStart", 100 + stage)
		sim:run(0.2)
		local _, _, bossZ = Layout.bossFeet(stage)
		local boss = screen(x, def.bossH, bossZ) - screen(x, 0, bossZ)
		local gate = screen(x, def.gateH, Layout.WALL_Z) - screen(x, 0, Layout.WALL_Z)
		local top = screen(x, def.wallH + 3, Layout.WALL_Z)
		print(
			string.format(
				"        %d번 성: 벽까지 %.0f, 성문 %.0f%%, 보스 %.0f%%, 성벽 꼭대기 %.0f%%",
				stage,
				z - Layout.WALL_Z,
				gate * 100,
				boss * 100,
				top * 100
			)
		)
		t.between(boss, 0.35, 0.6, stage .. "번 보스")
		t.between(gate, 0.35, 0.6, stage .. "번 성문")
		t.ok(top <= 1, stage .. "번 성벽 꼭대기가 화면 안")
		t.ok(screen(x, 0, bossZ) >= 0, stage .. "번 보스의 발이 화면 안")
		t.eq(Layout.zoneOf(x, z), stage, stage .. "번 성 구역 안")
	end
end)

test("큰 한 방이 떨어지는 동안에도 결과와 강화 단추가 멈추지 않고, 몰려 나오지 않는다", function(t)
	for _, stage in { 1, 10 } do
		local sim, client = start(t)
		local entry = strong(sim, client, stage)
		entry.profile.gold = 1e15
		entry.profile.mats[stage] = 1e6
		resync(sim, entry)
		local shown, serverOrder, screenOrder, big = {}, {}, {}, nil
		local Hits = sim.engine:signalFor(client.world.remotes.Hit, "OnClientEvent")
		Hits:Connect(function(result)
			table.insert(serverOrder, result.shotId .. ":" .. result.hp .. ":" .. tostring(result.finale))
			if result.incoming or result.finale then
				big = big or sim.sched.now
			end
		end)
		local falls, landings = {}, {}
		spy(client, "ArrowFx", "finale", function(_, _, _, _, _, seconds)
			table.insert(falls, sim.sched.now + (seconds or 0.95))
		end)
		spy(client, "ArrowFx", "showHit", function()
			table.insert(shown, sim.sched.now)
		end)
		spy(client, "StageView", "onHit", function(result)
			if result.finale then
				table.insert(landings, sim.sched.now)
			end
			table.insert(screenOrder, result.shotId .. ":" .. result.hp .. ":" .. tostring(result.finale))
		end)
		faceStage(client, stage, 22)
		client:mouseDown()
		sim:run(1)
		entry.session.charge = 1
		t.ok(
			sim:runUntil(function()
				return big ~= nil
			end, 15),
			"큰 한 방이 나갔다"
		)
		-- 떨어지는 동안 강화한다
		local was, pressed = entry.profile.enh[stage], sim.sched.now
		client:require("ReplicatedStorage.Shared.Net").Action:FireServer("Enhance", stage)
		sim:runUntil(function()
			return client:state().profile.enh[stage] > was
		end, 3)
		local answer = sim.sched.now - pressed
		t.ok(answer < 0.45, string.format("%d번 성: 강화가 바로 보인다 %.2f초", stage, answer))
		sim:run(2)
		client:mouseUp()
		sim:run(1.5)
		local gap, crowd, same = 0, 1, 1
		for i = 2, #shown do
			if shown[i] > big - 0.5 and shown[i] < big + 2 then
				gap = math.max(gap, shown[i] - shown[i - 1])
				same = if shown[i] - shown[i - 1] < 1e-4 then same + 1 else 1
				crowd = math.max(crowd, same)
			end
		end
		t.ok(gap < 0.3, string.format("%d번 성: 결과가 비는 시간 %.2f초", stage, gap))
		t.ok(crowd <= 2, stage .. "번 성: 한 프레임에 나온 결과 " .. crowd)
		t.eq(#landings, #falls, stage .. "번 성: 떨어진 수 = 맞은 수")
		for i, at in landings do
			t.near(at, falls[i], 0.05, stage .. "번 성: 큰 한 방이 닿는 그림과 피해가 같은 때")
		end
		t.eq(screenOrder, serverOrder, stage .. "번 성: 화면의 차례 = 서버의 차례")
		local hp = client:require("ReplicatedStorage.Client.ClientState").target(stage)
		t.eq(hp, entry.session.bossHp[stage], stage .. "번 성: 체력이 같다")
		Bot.sameProfile(t, client, entry, stage .. "번 성: 자료가 같다")
	end
end, 4)

test("부서짐은 화살이 실제로 닿는 때에: 모든 화살, 보통과 폭풍, 가까이와 멀리", function(t)
	local sim = t.sim()
	local server = sim.engine:createWorld("server", sim.placeBytes)
	sim.server = server
	sim.engine:requirePath(server, "ServerScriptService.Server.WorldBuilder").build()
	local client = sim:addClient({ scripts = false, position = Vector3.new(0, 3, 0) })
	local ArrowFx = client:require("ReplicatedStorage.Client.ArrowFx")
	local Layout = client:require("ReplicatedStorage.Shared.Layout")
	ArrowFx.start()
	client:moveTo(Layout.stageX(10), 0)
	sim:run(0.2)
	local dt = 1 / 480
	local worst = 0
	for tier = 1, 10 do
		for _, storm in { false, true } do
			for _, distance in { 15, 40, 72 } do
				for _ = 1, 480 do
					ArrowFx.step(1 / 60) -- 앞의 화살을 치우고 몸통을 다시 그릴 수 있게
				end
				local to = Vector3.new(Layout.stageX(10), 20, Layout.WALL_Z + 2)
				local from = to + Vector3.new(0, -12, distance)
				local seconds = ArrowFx.volley(from, to, tier, "default", if storm then 6 else 3, storm, 10)
				local tracks, time = {}, 0
				for _ = 1, 480 do
					ArrowFx.step(dt)
					time += dt
					for _, part in ArrowFx.folder():GetDescendants() do
						if (part.Name == "Arrow" or part.Name == "Body") and part.Position.Y > -20 then
							local track = tracks[part] or {}
							tracks[part] = track
							table.insert(track, { time, part.Position.Z })
						end
					end
				end
				-- 닿은 때: 꽂히거나 튕기는 것은 길의 끝 쪽에서 앞으로 가는 빠르기가 가장 크게 준 때, 큰 몸통은 부서져 사라진 때
				local landed = {}
				for part, track in tracks do
					landed[part] = track[#track][1]
					if part.Name == "Arrow" then
						local first, far, most = track[1][2], math.huge, 0
						for _, at in track do
							far = math.min(far, at[2])
						end
						for i = 3, #track do
							local drop = (track[i][2] - track[i - 1][2]) - (track[i - 1][2] - track[i - 2][2])
							if track[i - 1][2] < first - (first - far) * 0.7 and drop > most then
								most, landed[part] = drop, track[i][1]
							end
						end
						if most / dt < 10 then
							landed[part] = nil -- 뒤에 길게 끌리는 꼬리는 빙글 돌며 꺾여서 닿은 때를 잴 수 없다. 같은 화살의 머리로 잰다
						end
					end
				end
				local count = 0
				for _, at in landed do
					count += 1
					worst = math.max(worst, math.abs(at - seconds))
				end
				t.ok(count >= 3, tier .. "번 화살: 잰 것 " .. count)
				for part, at in landed do
					if math.abs(at - seconds) > 0.05 then
						t.fail(
							string.format(
								"%d번 화살 %s %d스터드 %s: 닿음 %.3f초, 결과 %.3f초",
								tier,
								if storm then "폭풍" else "보통",
								distance,
								part.Name,
								at,
								seconds
							)
						)
						break
					end
				end
			end
		end
	end
	print(string.format("        닿는 때와 부서지는 때의 차이: 가장 클 때 %.3f초", worst))
end, 9)

test("황금 보스는 쏘는 중에 달아나도 한 번만 사라진다", function(t)
	local sim, client = start(t)
	local entry = strong(sim, client, 1)
	entry.session.charge = -1e9
	local Workspace = sim.server.dm:GetService("Workspace")
	for round = 1, 4 do
		entry.session.goldenEnd[1] = sim.engine:wrap(Workspace):GetServerTimeNow() + 1.2 + round * 0.03
		entry.session.bossHp[1] = 216
		entry.profile.enh[1] = 0
		resync(sim, entry)
		faceStage(client, 1, 22)
		client:mouseDown()
		local flips, was, seen = 0, nil, false
		for _ = 1, 60 * 3 do
			entry.session.bossHp[1] = math.max(entry.session.bossHp[1], 150) -- 잡히지 않게
			sim:run(1 / 60)
			local golden = countNamed(targetsFolder(client).Boss1, "Sparkle") > 0
			seen = seen or golden
			if was ~= nil and golden ~= was then
				flips += 1
			end
			was = golden
		end
		client:mouseUp()
		sim:run(1)
		t.ok(seen, "황금 보스가 서 있었다")
		t.eq({ flips, was }, { 1, false }, round .. "번째: 한 번만 바뀌고 보통 보스가 남는다")
	end
end)

test("떠난 사이 황금 보스가 달아난 성에는 갑옷을 다 입은 보통 보스가 서 있다", function(t)
	local sim, client = start(t)
	local entry = strong(sim, client, 2)
	entry.session.goldenEnd[1] = sim.engine:wrap(sim.server.dm:GetService("Workspace")):GetServerTimeNow() + 2
	entry.session.bossHp[1] = 50
	resync(sim, entry)
	faceStage(client, 2)
	sim:run(3)
	resync(sim, entry)
	faceStage(client, 1)
	sim:run(1)
	resync(sim, entry)
	local _, Config = layoutOf(client)
	local hp, maxHp = client:require("ReplicatedStorage.Client.ClientState").target(1)
	t.eq(hp, maxHp, "체력은 가득")
	t.eq(countNamed(targetsFolder(client).Boss1, "Armor"), Config.Stages[1].armorCells, "갑옷도 다 있다")
end)

test("낮은 성을 한 방씩 잡아도 화면은 1초에 한 번까지만 흔들린다", function(t)
	local sim, client = start(t)
	local entry = strong(sim, client, 10)
	entry.session.charge = -1e9
	local shakes = 0
	spy(client, "ArrowFx", "shake", function()
		shakes += 1
	end)
	faceStage(client, 1)
	local kills = entry.profile.kills[1]
	client:mouseDown()
	sim:run(6)
	client:mouseUp()
	sim:run(0.5)
	t.ok(entry.profile.kills[1] - kills > 20, "많이 잡았다")
	t.between(shakes, 3, 7, "6초 동안 흔들린 수")
end)

test("게임이 30초 멈췄다 돌아와도 남의 화살이 몰려 나오지 않는다", function(t)
	local sim, client = start(t)
	local other = sim:addClient({ position = Vector3.new(0, 3, 10) })
	sim:runUntil(function()
		return other:state() ~= nil
	end, 10)
	faceStage(client, 1)
	faceStage(other, 1, 4)
	other:mouseDown()
	sim:run(2)
	local ArrowFx = client:require("ReplicatedStorage.Client.ArrowFx")
	ArrowFx.step(30)
	local most = 0
	for _ = 1, 30 do
		sim:run(1 / 60)
		most = math.max(most, ArrowFx.stats().arrows)
	end
	other:mouseUp()
	t.ok(most <= 5, "함께 보이는 남의 화살 " .. most)
end)

test("무너져 보이지 않는 성은 조준에 걸리지 않고, 다시 서면 걸린다", function(t)
	local sim, client = start(t)
	local StageView = client:require("ReplicatedStorage.Client.StageView")
	faceStage(client, 1)
	sim:run(0.5)
	local castle = client.world.dm:GetService("Workspace").ArrowWorld.Castle1
	local ArrowRay = client:require("ReplicatedStorage.Client.ArrowRay")
	local body = sim.engine:wrap(client.world.dm:GetService("Players")).LocalPlayer.Character
	-- 조각마다 바로 위에서 내려다본 광선이 그 윗면에 맞는지 센다. 둘째 값은 안 보이는데 맞는 것.
	local function aimable()
		local n, ghosts = 0, 0
		for _, part in castle:GetDescendants() do
			if part:IsA("BasePart") and (part.CanQuery or part.CanCollide) then
				local up = part.CFrame.UpVector
				local top = part.CFrame.Position + up * (part.Size.Y / 2)
				local at = ArrowRay.cast(body, top + up * 0.2, up * -0.3)
				if at and (at - top).Magnitude < 0.01 then
					n += 1
					ghosts += if part.Transparency >= 1 then 1 else 0
				end
			end
		end
		return n, ghosts
	end
	local before = aimable()
	t.ok(before > 10, "서 있을 때는 맞는다 " .. before)
	sim.sched:spawn(function()
		StageView.collapse(1)
	end)
	sim:run(0.1)
	local _, ghosts = aimable()
	t.eq(ghosts, 0, "안 보이는데 걸리는 조각")
	sim:run(3)
	faceStage(client, 6)
	sim:run(2)
	t.eq((aimable()), before, "돌아오면 처음과 같다")
end)

test("황금 보스를 이미 만난 사람은 다시 접속해도 여섯 마리째에 또 만나지 않는다", function(t)
	local sim = t.sim()
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local function load(name)
		return sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	local Rules, Profile, Config = load("Rules"), load("Profile"), load("Config")
	local profile = Profile.new()
	profile.gates[1] = true
	profile.owned[2] = true
	local function firstGolden()
		local session = Rules.newSession(profile)
		for kill = 1, 40 do
			session.bossHp[1] = 1
			local result = Rules.resolveShot(profile, session, 1, function()
				return 0.9
			end, 0)
			if result.golden then
				return kill
			end
		end
		return nil
	end
	t.eq(firstGolden(), Config.Golden.first - 1, "처음에는 다섯 마리를 잡으면 여섯째가 황금")
	profile = Profile.sanitize(Profile.copy(profile)) -- 저장하고 다시 읽은 것과 같다
	t.eq(firstGolden(), Config.Golden.pity - 1, "다음 접속부터는 보통 한도")
end)

test("자료를 늦게 불러와도 그사이 걸어간 사람을 끌어오지 않는다", function(t)
	for _, walk in { true, false } do
		local store = Sim.newStore("ok")
		store.getDelay = 4
		local sim = t.sim()
		sim:startServer({ store = store })
		local client = sim:addClient({})
		sim:run(1)
		if walk then
			client:moveTo(60, 30)
		end
		t.ok(
			sim:runUntil(function()
				return client:state() ~= nil
			end, 20),
			"불러왔다"
		)
		sim:run(1)
		local Layout = layoutOf(client)
		if walk then
			t.near(client:position().X, 60, 1, "걷던 자리 그대로")
		else
			t.near(client:position().X, Layout.stageX(1), 12, "가만히 있던 사람은 성 앞으로")
		end
	end
end)

test("성벽 조각이 덜 왔으면 기다렸다가, 다 온 뒤에 칸으로 바꾼다", function(t)
	local sim, client = start(t)
	local Rubble = client:require("ReplicatedStorage.Client.Rubble")
	local castle = client.world.dm:GetService("Workspace").ArrowWorld.Castle4
	local wall = castle:FindFirstChild("Wall")
	wall.Parent = nil
	t.eq(Rubble.ensure(4), nil, "한 조각이 모자라면 아직")
	wall.Parent = castle
	t.ok(Rubble.ensure(4) ~= nil, "다 오면 바꾼다")
	t.eq(wall.Transparency, 1, "늦게 온 벽도 숨긴다")
	sim:run(0.1)
end)

test("강화 창은 화면 배율이 굴림 길이에 걸리지 않아도 마지막 줄까지 굴러간다", function(t)
	local sim, client = start(t)
	local list = client:find(HUD .. "UpgradePanel.List")
	local rows = 13 * 62
	-- 배율 1.4가 창에는 걸리고 굴림 길이에는 안 걸리는 엔진을 흉내 낸다
	sim.engine.getters.AbsoluteCanvasSize = nil
	sim.engine.getters.AbsoluteSize = table.clone(sim.engine.getters.AbsoluteSize)
	sim.engine:getter("ScrollingFrame", "AbsoluteCanvasSize", function(_, real)
		return R.Vector2.new(0, real.CanvasSize.Y.Offset)
	end)
	table.insert(sim.engine.getters.AbsoluteSize, 1, {
		class = "ScrollingFrame",
		fn = function(_, real)
			return R.Vector2.new(0, real.Size.Y.Offset * 1.4)
		end,
	})
	client:keyPress(R.Enum.KeyCode.E)
	sim:run(0.2)
	t.ok(list.CanvasSize.Y.Offset >= rows * 1.4 - 20, "굴림 길이 " .. list.CanvasSize.Y.Offset)
end)
