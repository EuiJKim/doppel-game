-- 2판 그림 시험: 화살이 쏟아지고, 맞은 자리부터 부서지고, 다시 쌓인다.
-- 서버 규칙과 상관없이 그리는 쪽만 본다: 상태와 결과를 꾸며 넣는다.
-- 여기서 재는 시간은 흉내 엔진(Lune)에서 잰 값이라 실제 로블록스의 시간이 아니다.

local Check = require("../harness/Check")
local Sim = require("../harness/Sim")

local R = Sim.R
local Vector3 = R.Vector3
local test = Check.test

Check.group("그림: 쏟아지고 부서지는 맛")

local function setup(t, stage, gatesBroken, tier)
	local sim = t.sim()
	local server = sim.engine:createWorld("server", sim.placeBytes)
	sim.server = server
	sim.engine:requirePath(server, "ServerScriptService.Server.WorldBuilder").build()
	local client = sim:addClient({ scripts = false, position = Vector3.new(0, 3, 0) })
	local s = { sim = sim, client = client, stage = stage, server = server }
	for _, name in { "ArrowFx", "StageView", "ClientState", "Rubble", "DebrisPool", "Bodies", "BossBuilder" } do
		s[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	for _, name in { "Config", "Layout", "Formulas", "Rules" } do
		s[name] = client:require("ReplicatedStorage.Shared." .. name)
	end
	s.workspace = client.world.dm:GetService("Workspace")
	s.x = s.Layout.stageX(stage)
	function s.stand(at)
		client:moveTo(s.Layout.stageX(at), 8)
		s.workspace.CurrentCamera.CFrame =
			R.CFrame.lookAt(Vector3.new(s.Layout.stageX(at) + 5, 9, 24), Vector3.new(s.Layout.stageX(at), 12, s.Layout.WALL_Z))
	end
	s.stand(stage)
	local gates, gateHp, bossHp, golden = {}, {}, {}, {}
	for i, def in s.Config.Stages do
		gates[i] = gatesBroken
		gateHp[i], bossHp[i], golden[i] = def.gateHp, def.bossHp, 0
	end
	s.state = {
		profile = { equipped = tier or stage, gates = gates, skin = "default" },
		session = { gateHp = gateHp, bossHp = bossHp, goldenEnd = golden, charge = 0, stormEnd = 0 },
	}
	s.ClientState.set(s.state)
	s.StageView.start()
	s.ArrowFx.start()
	client.world.running = true
	s.broke = {}
	s.StageView.broke:Connect(function(kind, at, _point, pieces)
		table.insert(s.broke, { kind = kind, stage = at, pieces = pieces })
	end)
	sim:run(0.3)
	s.bow = client:position() + Vector3.new(1, 1.5, -1.5)
	return s
end

local function named(parent, name)
	local found = {}
	for _, item in parent:GetDescendants() do
		if item.Name == name then
			table.insert(found, item)
		end
	end
	return found
end

local function result(s, extra)
	local def = s.Config.Stages[s.stage]
	local out = {
		kind = s.Rules.KIND_GATE,
		stage = s.stage,
		cells = 0,
		hp = def.gateHp,
		maxHp = def.gateHp,
		flag = false,
		finale = false,
		golden = false,
		damage = 1,
		crit = false,
	}
	for key, value in extra do
		out[key] = value
	end
	return out
end

local function countBroke(s, kind)
	local n = 0
	for _, item in s.broke do
		if item.kind == kind then
			n += 1
		end
	end
	return n
end

test("몸통 하나는 파트 8개까지, 작은 것은 2개, 큰 한 방은 보스 키의 0.8배까지", function(t)
	local s = setup(t, 1, true)
	for tier = 1, 10 do
		t.ok(#s.Bodies.shape(tier).pieces <= 8, tier .. "번 몸통은 8개까지: " .. #s.Bodies.shape(tier).pieces)
		t.ok(#s.Bodies.small(tier) <= 2, tier .. "번 작은 것은 2개까지")
		for _, def in s.Config.Stages do
			t.ok(s.Bodies.finaleDiameter(tier, def.bossH) <= def.bossH * 0.8 + 1e-6, "큰 한 방의 지름")
		end
	end
end)

test("성문은 맞은 자리에서 가장 가까운 칸부터 떨어진다", function(t)
	local s = setup(t, 2, false)
	local def = s.Config.Stages[2]
	local door = s.StageView.folder():FindFirstChild("Door2")
	local cells = named(door, "Cell")
	t.eq(#cells, def.gateCells, "처음에는 모든 칸이 있다")
	local point = Vector3.new(s.x + def.gateW * 0.4, def.gateH * 0.8, s.Layout.WALL_Z)
	table.sort(cells, function(a, b)
		return (a.Position - point).Magnitude < (b.Position - point).Magnitude
	end)
	local oneLess = def.gateHp * (1 - 1.01 / def.gateCells)
	s.StageView.onHit(result(s, { cells = 1, hp = oneLess }), point)
	t.eq(cells[1].Parent, nil, "가장 가까운 칸이 먼저 떨어진다")
	t.eq(#named(door, "Cell"), def.gateCells - 1, "한 칸만 떨어진다")
	t.eq(countBroke(s, "gate"), 1, "부서졌다고 한 번 알린다")
	t.ok(s.DebrisPool.active() > 0, "조각이 튄다")
	s.sim:run(s.DebrisPool.LIFE + 0.3)
	t.eq(s.DebrisPool.active(), 0, "조각은 4초 뒤 사라진다")
	s.StageView.onHit(result(s, { hp = 0, flag = true }), point)
	t.eq(s.StageView.folder():FindFirstChild("Door2"), nil, "다 부서지면 문이 없다")
	t.ok(s.StageView.folder():FindFirstChild("Boss2"), "보스가 나온다")
end)

test("갑옷도 맞은 자리부터 떨어지고, 황금 보스는 쓰러지면 보통 보스로 바뀐다", function(t)
	local s = setup(t, 7, true)
	local def = s.Config.Stages[7]
	s.state.session.goldenEnd[7] = 1e12
	s.ClientState.set(s.state)
	local folder = s.StageView.folder()
	t.ok(#named(folder.Boss7, "Sparkle") > 0, "황금 보스는 반짝인다")
	local plates = named(folder.Boss7, "Armor")
	t.eq(#plates, def.armorCells, "갑옷 조각 수")
	local maxHp = s.Formulas.bossHp(7, true)
	local point = plates[3].Position + Vector3.new(0, 0, 1)
	local boss = s.Rules.KIND_BOSS
	s.StageView.onHit(result(s, { kind = boss, cells = 1, hp = maxHp * (1 - 1.01 / def.armorCells), maxHp = maxHp, golden = true }), point)
	t.eq(plates[3].Parent, nil, "맞은 자리의 조각이 떨어진다")
	t.eq(#named(folder.Boss7, "Armor"), def.armorCells - 1, "한 조각만")
	s.state.session.goldenEnd[7] = 0
	s.StageView.onHit(result(s, { kind = boss, hp = 0, maxHp = maxHp, flag = true }), point)
	t.eq(countBroke(s, "boss"), 1, "보스가 부서졌다고 알린다")
	t.eq(#named(folder.Boss7, "Sparkle"), 0, "다음 보스는 보통 보스")
	t.eq(#named(folder.Boss7, "Armor"), def.armorCells, "새 갑옷을 입었다")
end)

test("여러 갈래: 갈래 수만큼 그리고, 오래 쏟아도 물건이 늘지 않는다", function(t)
	local s = setup(t, 10, true)
	local aim = s.StageView.aimPoint(10, 0)
	s.ArrowFx.volley(s.bow, aim, 1, "default", 1, false, 10)
	local one = s.ArrowFx.stats().arrows + s.ArrowFx.stats().bodies
	s.sim:run(3)
	s.ArrowFx.volley(s.bow, aim, 1, "default", 6, false, 10)
	t.eq(one, 1, "한 갈래는 하나")
	t.eq(s.ArrowFx.stats().arrows + s.ArrowFx.stats().bodies, 6, "여섯 갈래는 여섯")
	local function pour(seconds)
		for _ = 1, seconds * 10 do
			s.ArrowFx.volley(s.bow, s.StageView.aimPoint(10, 1), 10, "default", 12, true, 10)
			s.ArrowFx.showHit(aim, 1e6, true, false, "default")
			s.sim:run(0.1)
		end
	end
	-- 재사용할 파트는 필요할 때 상한까지만 만든다. 화살 자리(84개)가 덜 찼으면 그만큼만 더 늘 수 있다.
	pour(30)
	local before, made = #s.workspace:GetDescendants(), s.ArrowFx.stats().made
	pour(20)
	local more = s.ArrowFx.stats().made - made
	t.ok(made + more <= 84 * 2, "화살 파트 상한: " .. made + more)
	t.eq(#s.workspace:GetDescendants(), before + more, "20초 더 쏟아도 화살 자리 말고는 늘지 않는다")
	t.ok(#named(s.DebrisPool.folder(), "Chip") <= s.Config.Draw.desktop.debris, "파편 파트 상한")
	t.ok(s.DebrisPool.active() <= s.Config.Draw.desktop.debris, "파편 상한")
end)

test("큰 몸통과 쏟아지는 것이 보스를 오래 가리지 않는다", function(t)
	-- 카메라에서 보스 앞면으로 격자 광선을 그어, 화살에 막힌 칸의 비율을 잰다(둘러싼 공으로 어림).
	for _, stage in { 5, 7, 10 } do
		local s = setup(t, stage, true)
		local eye = s.workspace.CurrentCamera.CFrame.Position
		local box = s.Layout.targetBox(stage, true)
		local sum, worst, samples = 0, 0, 0
		for _ = 1, 24 do
			s.ArrowFx.volley(s.bow, s.StageView.aimPoint(stage, 1), stage, "default", 12, true, stage)
			for _ = 1, 2 do
				s.sim:run(0.08)
				local balls = {}
				for _, part in s.ArrowFx.folder():GetDescendants() do
					if (part.Name == "Arrow" or part.Name == "Body") and part.Position.Y > -20 and part.Transparency < 0.5 then
						-- 길쭉한 것은 짧은 두 변의 평균을 반지름으로 본다.
						local a, b, c = part.Size.X, part.Size.Y, part.Size.Z
						table.insert(balls, { part.Position, (a + b + c - math.max(a, b, c)) / 4 })
					end
				end
				local hidden = 0
				for i = 1, 8 do
					for j = 1, 12 do
						local at = Vector3.new(
							box.minX + (box.maxX - box.minX) * (i - 0.5) / 8,
							box.minY + (box.maxY - box.minY) * (j - 0.5) / 12,
							box.maxZ
						)
						local dir = (at - eye).Unit
						local far = (at - eye).Magnitude
						for _, item in balls do
							local along = (item[1] - eye):Dot(dir)
							if along > 0 and along < far + 2 and (item[1] - eye - dir * along).Magnitude < item[2] then
								hidden += 1
								break
							end
						end
					end
				end
				local share = hidden / 96
				sum += share
				worst = math.max(worst, share)
				samples += 1
			end
		end
		print(
			string.format(
				"        %d번 성 보스 가림: 평균 %.0f%%, 가장 많을 때 %.0f%%",
				stage,
				sum / samples * 100,
				worst * 100
			)
		)
		t.ok(sum / samples < 0.35, stage .. "번 평균 가림 35% 미만")
		t.ok(worst < 0.7, stage .. "번 순간 가림 70% 미만")
	end
end)

test("성 전체가 무너지고, 멀리 가면 되돌아오고, 다른 사람 성은 그대로다", function(t)
	local s = setup(t, 6, true)
	local other = s.sim:addClient({ scripts = false, position = Vector3.new(s.x, 3, 8) })
	local function solid(world)
		local shown, blocking = 0, 0
		for _, part in world.dm:GetService("Workspace").ArrowWorld.Castle6:GetDescendants() do
			if part:IsA("BasePart") then
				shown += if part.Transparency < 1 then 1 else 0
				blocking += if part.CanCollide then 1 else 0
			end
		end
		return shown, blocking
	end
	local shown, blocking = solid(s.client.world)
	local otherShown = solid(other.world)
	local serverShown = solid(s.server)
	s.StageView.collapse(6)
	t.ok(s.Rubble.isRuined(6), "폐허가 됐다")
	t.eq(countBroke(s, "collapse"), 1, "한 번 알린다")
	local after, stillBlocking = solid(s.client.world)
	t.ok(after < shown / 3, "내 화면의 성은 조각으로 바뀐다: " .. shown .. " → " .. after)
	t.eq(stillBlocking, blocking, "부딪힘은 그대로다")
	t.eq(solid(other.world), otherShown, "다른 사람 화면의 성은 그대로")
	t.eq(solid(s.server), serverShown, "서버의 성도 그대로")
	s.sim:run(3)
	s.stand(1)
	s.sim:run(1)
	t.ok(not s.Rubble.isRuined(6), "멀리 가면 폐허가 사라진다")
	t.eq(solid(s.client.world), otherShown, "성이 처음처럼 돌아왔다")
end)

test("성벽은 빗나간 화살에 구멍이 나고 25초 뒤 다시 쌓인다", function(t)
	local s = setup(t, 5, true)
	local def = s.Config.Stages[5]
	local point = Vector3.new(s.x + def.gateW / 2 + 8, 12, s.Layout.WALL_Z + 1)
	s.Rubble.ensure(5)
	local full, total = s.Rubble.count(5)
	t.ok(total >= s.Config.Wall.cells, "성벽 칸 수: " .. total)
	t.eq(full, total, "처음에는 온전하다")
	s.StageView.onHit(result(s, { kind = s.Rules.KIND_BOSS, hp = def.bossHp / 2, maxHp = def.bossHp, finale = true }), point)
	t.eq(s.Rubble.count(5), full - s.Config.Wall.finaleCells, "큰 한 방은 성벽 다섯 칸을 부순다")
	t.ok(countBroke(s, "wall") >= 1, "성벽이 부서졌다고 알린다")
	s.sim:run(s.Config.Wall.regrowSeconds - 2)
	t.ok(s.Rubble.count(5) < full, "25초 전에는 아직 구멍이 있다")
	s.sim:run(10)
	t.eq(s.Rubble.count(5), full, "다시 다 쌓였다")
end)

test("화면 밖 성은 일을 하지 않고, 가장 바쁠 때도 한 프레임 계산이 짧다", function(t)
	local s = setup(t, 1, true, 10)
	s.sim:run(4)
	local stats = s.client.world.stats
	local function moved(seconds)
		local from = stats.bulkMoved or 0
		s.sim:run(seconds)
		return (stats.bulkMoved or 0) - from
	end
	local far = s.StageView.folder().Boss10
	local was = far:GetDescendants()
	local position
	for _, item in was do
		if item:IsA("BasePart") then
			position = item.CFrame
			moved(1)
			t.eq(item.CFrame, position, "먼 성의 보스는 움직이지 않는다")
			break
		end
	end
	s.stand(10)
	s.sim:run(0.2)
	s.bow = s.client:position() + Vector3.new(1, 1.5, -1.5)
	local frames, spent, worst = 0, 0, 0
	for n = 1, 150 do
		if n % 6 == 0 then
			s.ArrowFx.volley(s.bow, s.StageView.aimPoint(10, 1), 10, "default", 12, true, 10)
		end
		if n == 75 then
			s.StageView.collapse(10)
		end
		local from = os.clock()
		s.StageView.step(1 / 60)
		s.ArrowFx.step(1 / 60)
		local took = (os.clock() - from) * 1000
		frames += 1
		spent += took
		worst = math.max(worst, took)
	end
	print(
		string.format(
			"        그림 계산: 한 프레임 평균 %.2fms, 가장 길 때 %.2fms (흉내 엔진에서 잰 값)",
			spent / frames,
			worst
		)
	)
	t.ok(spent / frames < 16, "흉내 엔진에서도 평균 16ms 미만")
end)
