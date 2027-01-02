-- 2판 그림 시험: 화살이 쏟아지고, 맞은 자리부터 부서지고, 다시 쌓인다.
-- 서버 규칙과 상관없이 그리는 쪽만 본다: 상태와 결과를 꾸며 넣는다.
-- 여기서 재는 시간은 흉내 엔진(Lune)에서 잰 값이라 실제 로블록스의 시간이 아니다.

local Check = require("../harness/Check")
local Sim = require("../harness/Sim")

local R = Sim.R
local Vector3 = R.Vector3
local test = Check.test

Check.group("그림: 쏟아지고 부서지는 맛")

local function setup(t, stage, gatesBroken, tier, touch)
	local sim = t.sim()
	local server = sim.engine:createWorld("server", sim.placeBytes)
	sim.server = server
	sim.engine:requirePath(server, "ServerScriptService.Server.WorldBuilder").build()
	local client = sim:addClient({ scripts = false, position = Vector3.new(0, 3, 0), touch = touch })
	local s = { sim = sim, client = client, stage = stage, server = server }
	for _, name in
		{
			"ArrowFx",
			"StageView",
			"ClientState",
			"Rubble",
			"DebrisPool",
			"Bodies",
			"BossBuilder",
			"Aura",
			"Rebirth",
			"SlotSkin",
			"FieldView",
		}
	do
		s[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	for _, name in { "Config", "Layout", "Formulas", "Rules", "Theme", "Skills" } do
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
		profile = { equipped = tier or stage, gates = gates, skin = "default", rebirths = 0 },
		session = { gateHp = gateHp, bossHp = bossHp, goldenEnd = golden, charge = 0, stormEnd = 0, deep = 10 },
	}
	s.ClientState.set(s.state)
	s.StageView.start()
	s.ArrowFx.start()
	s.Aura.start()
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

-- 10번 자리에 n번 성을 세운다. 실제 게임처럼 자리를 먼저 바꾸고 상태를 넣는다.
local function deepen(s, n)
	s.stage = n
	s.state.session.deep = n
	s.state.session.gateHp[10] = s.Formulas.stageDef(n).gateHp
	s.state.session.bossHp[10] = s.Formulas.bossHp(n, false)
	s.StageView.setSlotStage(10, n)
	s.ClientState.set(s.state)
end

local function result(s, extra)
	local def = s.Formulas.stageDef(s.stage)
	local out = {
		kind = s.Rules.KIND_GATE,
		stage = s.stage,
		cells = 0,
		crushed = 0,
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
	-- 벽 칸의 조각(Cell)도 한 줄이 처음 빠질 때 넷씩 더 만든다. 그것은 따로 세어 한도를 본다.
	local function things()
		local cells = #s.workspace.ArrowRubble:GetChildren()
		return #s.workspace:GetDescendants() - cells, cells
	end
	local before, cells = things()
	local made = s.ArrowFx.stats().made
	pour(20)
	local more = s.ArrowFx.stats().made - made
	t.ok(made + more <= 84 * 2, "화살 파트 상한: " .. made + more)
	local after, now = things()
	t.ok(now - cells <= 8, "벽 칸의 조각: " .. cells .. " → " .. now)
	t.eq(after, before + more, "20초 더 쏟아도 화살 자리 말고는 늘지 않는다")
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

----------------------------------------------------------------------------------------------------
-- 3판: 빛의 단계, 끝없는 성, 환생

Check.group("그림: 빛의 단계와 끝없는 성과 환생")

-- seconds 동안 쉬지 않고 쏘고 맞힌다.
local function fire(s, seconds)
	for _ = 1, math.floor(seconds * 10) do
		local aim = s.StageView.aimPoint(s.stage, 1)
		s.ArrowFx.volley(s.bow, aim, s.stage, "default", 12, true, s.stage)
		local hp = s.Formulas.stageDef(s.stage).bossHp
		s.StageView.onHit(result(s, { kind = s.Rules.KIND_BOSS, hp = hp, maxHp = hp }), aim)
		s.sim:run(0.1)
	end
end

local function shown(parent, names)
	local n = 0
	for _, part in parent:GetDescendants() do
		if part:IsA("BasePart") and names[part.Name] and part.Transparency < 1 and part.Position.Y > -30 then
			n += 1
		end
	end
	return n
end

test("빛의 단계: 더하는 파트와 입자가 표의 상한 안이고, 단계를 오가도 늘지 않는다", function(t)
	for _, touch in { false, true } do
		local s = setup(t, 7, true, nil, touch)
		local kind = if touch then "touch" else "desktop"
		t.eq(#s.Theme.Light, s.Config.LIGHT_MAX, "그림이 있는 단계 수가 규칙과 같다")
		local seen = {}
		for level = 1, s.Config.LIGHT_MAX do
			local def = s.Config.Light[level]
			s.Aura.set(level)
			s.sim:run(1)
			local from = s.Aura.stats().sparked
			local most = 0
			for _ = 1, 4 do
				for _ = 1, 5 do
					fire(s, 0.1)
					most = math.max(most, shown(s.Aura.folder(), { Mark = true, Petal = true }))
				end
			end
			local stats = s.Aura.stats()
			t.ok(stats.parts <= def.parts[kind], string.format("%s %d단계 파트 %d", kind, level, stats.parts))
			t.ok(most <= def.parts[kind], "보이는 것도 상한 안")
			if level == 8 then
				-- 오로라는 폭풍 때만 보인다.
				s.state.session.stormEnd = 1e12
				s.ClientState.set(s.state)
				s.sim:run(0.6)
				most = 0
				for _, item in s.Aura.folder():GetDescendants() do
					if item.ClassName == "Beam" and item.Enabled then
						most += 1
					end
				end
				s.state.session.stormEnd = 0
				s.ClientState.set(s.state)
			end
			t.ok(def.parts[kind] == 0 or most > 0, kind .. " " .. level .. "단계는 더하는 그림이 보인다")
			t.ok((stats.sparked - from) / 2 <= def.rate[kind] + 1, string.format("초당 입자 %.1f", (stats.sparked - from) / 2))
			local look = s.Theme.light(level)
			local key = string.format(
				"%s/%s/%s/%s/%s",
				tostring(look.trail),
				tostring(look.mark),
				tostring(look.feet),
				tostring(look.sky),
				tostring(look.color)
			)
			t.ok(not seen[key], "앞 단계와 다른 그림")
			seen[key] = true
		end
		local parts = #s.Aura.folder():GetDescendants()
		for round = 1, 30 do
			s.Aura.set(round % 12 + 1)
			s.sim:run(0.05)
		end
		s.Aura.set(7)
		s.sim:run(0.2)
		t.ok(#s.Aura.folder():GetDescendants() <= parts, "단계를 서른 번 바꿔도 물건이 늘지 않는다")
	end
end)

test("폭풍 하늘은 보스 앞을 비우고, 해는 성이 무너질 때만 뜬다", function(t)
	for _, touch in { false, true } do
		for level = 8, 12 do
			local s = setup(t, 7, true, nil, touch)
			s.Aura.set(level)
			local function lit()
				local list = {}
				for _, item in s.Aura.folder():GetDescendants() do
					if item.ClassName == "Beam" and item.Enabled and item.Parent.Name == "StormSky" then
						table.insert(list, item)
					end
				end
				return list
			end
			s.sim:run(0.3)
			t.eq(#lit(), 0, "보통 때는 꼬리와 고리뿐이다")
			s.state.session.stormEnd = 1e12
			s.ClientState.set(s.state)
			s.sim:run(0.8)
			local beams = lit()
			t.ok(#beams >= 2, level .. "단계 폭풍 하늘이 켜진다")
			local middle = s.Layout.stageX(7)
			local half = s.Config.Stages[7].castleW / 2
			for _, beam in beams do
				for _, at in { beam.Attachment0, beam.Attachment1 } do
					local point = (beam.Parent.CFrame * at.CFrame).Position
					if level ~= 11 then
						t.ok(
							math.abs(point.X - middle) > half or point.Z < s.Layout.WALL_Z - 10,
							"장막은 성 옆이나 성 너머에 있다"
						)
					else
						t.ok(point.Y < 2, "은하는 바닥에 있다")
					end
				end
			end
			if level == 12 then
				local sun = named(s.Aura.folder(), "SkyOrb")[1]
				t.ok(sun.Position.Y < -50, "폭풍만으로는 해가 뜨지 않는다")
				s.Aura.sunrise()
				s.sim:run(2)
				t.ok(sun.Position.Y > 30 and sun.Size.Y > 30, "성이 무너지면 크게 뜬다")
				s.sim:run(4)
				t.ok(sun.Position.Y < -50, "다시 진다")
			end
		end
	end
end)

test("단계가 오르는 연출: 먼저 비우고, 1.5초 뒤 새 그림만 남고, 화살은 멈추지 않는다", function(t)
	local s = setup(t, 5, true)
	s.Aura.set(5)
	fire(s, 1)
	s.Aura.levelUp(6)
	s.sim:run(0.1)
	t.ok(s.Aura.hushed(), "앞 0.3초는 비운다")
	t.eq(shown(s.Aura.folder(), { Mark = true, Petal = true }), 0, "비우는 동안 자국도 꽃잎도 없다")
	s.ArrowFx.volley(s.bow, s.StageView.aimPoint(5, 0), 5, "default", 3, false, 5)
	s.sim:run(0.05)
	t.ok(s.ArrowFx.stats().arrows + s.ArrowFx.stats().bodies > 0, "화살은 그대로 날아간다")
	s.sim:run(0.6)
	t.ok(s.Aura.stats().rising > 0, "빛기둥이 솟는다")
	s.Aura.set(6)
	s.sim:run(1)
	t.eq(s.Aura.stats().rising, 0, "연출이 끝나면 치운다")
	t.eq(s.Aura.level(), 6, "새 단계가 됐다")
	t.ok(shown(s.Aura.folder(), { Petal = true }) > 0, "꽃잎이 돈다")
end)

test("맞은 자국은 보스의 얼굴 높이로 올라가지 않는다", function(t)
	for _, level in { 3, 4, 5 } do
		local s = setup(t, 9, true)
		s.Aura.set(level)
		local height = s.Config.Stages[9].bossH
		local face = height * 0.78
		for n = 1, 20 do
			local point = s.StageView.aimPoint(9, 0)
			s.Aura.mark(Vector3.new(point.X + n % 5 - 2, height * 0.95, point.Z), 9, true)
			for _ = 1, 6 do
				s.sim:run(0.08)
				for _, part in named(s.Aura.folder(), "Mark") do
					local p = part.Position
					if math.abs(p.X - s.x) < height * 0.16 and p.Y > face then
						t.ok(false, level .. "단계 자국이 얼굴에 걸렸다: " .. p.Y / height)
						return
					end
				end
			end
		end
		t.ok(true, level .. "단계")
	end
end)

test("남의 빛은 가까운 네 사람까지, 꼬리와 절반 크기 발밑만", function(t)
	local s = setup(t, 5, true)
	for n = 1, 6 do
		local other = s.sim:addClient({ scripts = false, position = Vector3.new(s.x + n * 6, 3, 10) })
		other.serverPlayer:SetAttribute("LightLevel", 7)
	end
	s.sim:run(1)
	local stats = s.Aura.stats()
	t.ok(stats.others > 0, "남의 발밑 빛이 보인다")
	t.ok(stats.others <= s.Aura.OTHERS * 4, "네 사람 몫까지: " .. stats.others)
	t.eq(stats.parts, 0, "내 것은 그대로 1단계")
end)

test("1~120번 화살과 성과 보스가 모두 안 깨지고, 번호마다 다르게 보인다", function(t)
	local s = setup(t, 10, true)
	local castle = s.workspace.ArrowWorld.Castle10
	local function colors()
		local out = {}
		for _, part in castle:GetDescendants() do
			if part:IsA("BasePart") then
				table.insert(out, string.format("%d%d%d%s", part.Color.R * 99, part.Color.G * 99, part.Color.B * 99, part.Material.Name))
			end
		end
		return table.concat(out, ",")
	end
	local first = colors()
	local last = first
	local count = #castle:GetDescendants()
	for n = 1, s.Config.MAX_STAGE do
		t.ok(#s.Bodies.shape(n).pieces <= 8 and #s.Bodies.small(n) <= 2, n .. "번 화살의 파트 수")
		t.ok(s.Theme.stageLook(n) ~= nil and s.Bodies.diameter(n) > 0, n .. "번 모습")
		if n > 10 then
			deepen(s, n)
			s.state.profile.equipped = n
			local now = colors()
			t.ok(now ~= last, n .. "번 성은 앞 번호와 다르다")
			last = now
			if n % 5 == 0 or n < 20 then
				fire(s, 0.2)
				s.ArrowFx.finale(s.bow, s.StageView.aimPoint(n, 0), n, "default", n)
				s.sim:run(0.3)
			end
		end
	end
	t.eq(#castle:GetDescendants(), count, "성의 조각 수는 그대로다")
	t.eq(#s.StageView.folder():GetChildren(), 10, "보스는 자리마다 하나")
	deepen(s, 10)
	s.sim:run(2)
	t.eq(colors(), first, "10번으로 돌아오면 처음 모습 그대로다")
end)

test("다음 번호의 성: 옛 성이 무너지는 것을 보인 뒤에 새 성이 올라온다", function(t)
	local s = setup(t, 10, true)
	local wall = s.workspace.ArrowWorld.Castle10
	local function paint()
		for _, part in wall:GetDescendants() do
			if part:IsA("BasePart") and part.Color == s.Theme.stageLook(11).wall then
				return true
			end
		end
		return false
	end
	s.StageView.collapse(10)
	deepen(s, 11)
	s.sim:run(0.5)
	t.ok(s.Rubble.isRuined(10), "아직 무너지는 중이다")
	t.ok(not paint(), "새 색을 아직 입지 않았다")
	s.StageView.onHit(result(s, { kind = s.Rules.KIND_BOSS, hp = 1, maxHp = 2 }), s.StageView.aimPoint(11, 0))
	s.sim:run(3)
	t.ok(not s.Rubble.isRuined(10) and paint(), "새 성이 섰다")
	t.ok(s.StageView.folder():FindFirstChild("Boss10"), "새 보스가 있다")
end)

test("보스가 한 발에 연달아 쓰러져도 무너지는 그림은 모아서 보인다", function(t)
	local s = setup(t, 10, true)
	deepen(s, 12)
	s.sim:run(3)
	local point = s.StageView.aimPoint(12, 0)
	for _ = 1, 16 do
		s.StageView.onHit(result(s, { kind = s.Rules.KIND_BOSS, hp = 0, maxHp = 1, flag = true }), point)
		s.sim:run(0.125)
	end
	t.ok(countBroke(s, "boss") <= 2 / s.Config.BATCH_SECONDS + 1, "2초에 " .. countBroke(s, "boss") .. "번")
	t.ok(countBroke(s, "boss") >= 5, "그래도 계속 무너진다")
	t.ok(s.StageView.folder():FindFirstChild("Boss10"), "보스가 서 있다")
end)

-- 연출 앞뒤의 화면: 물건 수, 카메라, 하늘
local function scene(s)
	local light = s.client.world.dm:GetService("Lighting")
	local camera = s.workspace.CurrentCamera
	return {
		left = s.workspace:FindFirstChild("ArrowRebirth"),
		camera = camera.CameraType,
		at = camera.CFrame.Position,
		clock = light.ClockTime,
		ambient = light.Ambient,
		brightness = light.Brightness,
	}
end

test("환생: 15초 안에 끝나고 남는 것이 없고, 끝났다는 신호는 꼭 한 번이다", function(t)
	for _, way in { "끝까지", "건너뛰기", "잔잔하게", "두 번 겹쳐" } do
		local s = setup(t, 1, false)
		s.sim:run(1)
		local before = scene(s)
		if way == "잔잔하게" then
			s.ClientState.setCalm(true)
		end
		local done = 0
		local function onDone()
			done += 1
		end
		s.StageView.rebirth(onDone, 28)
		t.ok(s.workspace:FindFirstChild("ArrowRebirth"), way .. ": 시작했다")
		local most, seconds = 0, 0
		local moved = false
		while done == 0 and seconds < 20 do
			s.sim:run(0.1)
			seconds += 0.1
			local folder = s.workspace:FindFirstChild("ArrowRebirth")
			most = math.max(most, if folder then #folder:GetChildren() else 0)
			moved = moved or (s.workspace.CurrentCamera.CFrame.Position - before.at).Magnitude > 1
			if way == "건너뛰기" and seconds > 4 then
				s.StageView.skipRebirth()
			elseif way == "두 번 겹쳐" and seconds > 2 then
				s.StageView.rebirth(onDone, 5)
				s.StageView.skipRebirth()
			end
		end
		t.ok(seconds <= 15, string.format("%s: %.1f초", way, seconds))
		t.ok(most <= 190, way .. ": 파트 " .. most)
		t.eq(moved, way ~= "잔잔하게", way .. ": 카메라")
		t.eq(done, if way == "두 번 겹쳐" then 2 else 1, way .. ": 끝났다는 신호 수")
		s.StageView.skipRebirth()
		s.sim:run(6)
		t.eq(done, if way == "두 번 겹쳐" then 2 else 1, way .. ": 끝난 뒤 건너뛰어도 다시 부르지 않는다")
		local after = scene(s)
		t.eq(after.left, nil, way .. ": 연출 물건이 남지 않는다")
		t.eq(after.camera, before.camera, way .. ": 카메라를 돌려준다")
		t.ok(math.abs(after.clock - before.clock) < 0.5, way .. ": 하늘이 돌아온다 " .. before.clock .. " → " .. after.clock)
		t.eq(after.ambient, before.ambient, way .. ": 둘레의 빛")
		t.eq(after.brightness, before.brightness, way .. ": 해의 밝기")
		t.ok(not s.Rubble.isRuined(1), way .. ": 성이 다시 서 있다")
		t.ok(s.StageView.folder():FindFirstChild("Door1"), way .. ": 성문도 다시 섰다")
	end
end)

----------------------------------------------------------------------------------------------------

Check.group("그림: 마차 길과 채석장")

local function now(s)
	return 1798500000 + s.sim.engine.sched.now
end

local function target(s, place, extra)
	local cells = if place == "rock" then 36 elseif extra and extra.train then 20 else 8
	local out = {
		id = 1,
		stage = 4,
		train = false,
		loaded = true,
		jam = false,
		hp = cells,
		maxHp = cells,
		cells = cells,
		gold = 1,
		mats = 0,
		crystals = 0,
		frag = 0,
		bornAt = now(s),
	}
	for key, value in extra or {} do
		out[key] = value
	end
	return out
end

-- 그 섬에 서서 부술 것을 세운다.
local function visit(t, place, extra, touch)
	local s = setup(t, 1, true, 4, touch)
	local x, z = s.Layout.fieldStart(place)
	s.client:moveTo(x, z)
	s.client.player:SetAttribute("Place", place)
	s.workspace.CurrentCamera.CFrame = R.CFrame.lookAt(Vector3.new(x, 7, z + 12), Vector3.new(x, 8, s.Layout.Fields[place].targetZ))
	s.place = place
	s.target = target(s, place, extra)
	s.FieldView.start()
	s.fell = {}
	s.FieldView.broke:Connect(function(kind, _place, _point, pieces)
		s.fell[kind] = (s.fell[kind] or 0) + pieces
	end)
	s.FieldView.set(place, s.target)
	s.sim:run(0.9)
	return s
end

local function strike(s, left, extra)
	extra = extra or {}
	local was = s.target
	local next = table.clone(was)
	next.hp = math.max(0, left)
	if left <= 0 then
		next.id += 1
		next.hp = was.maxHp
		next.bornAt = now(s) + (extra.gap or 0.5)
	end
	local out = result(s, {
		kind = if s.place == "wagon" then s.Rules.KIND_WAGON else s.Rules.KIND_ROCK,
		hp = math.max(0, left),
		maxHp = was.maxHp,
		flag = left <= 0,
		finale = extra.finale == true,
	})
	out.field = { place = s.place, id = was.id, train = was.train, loaded = was.loaded, load = extra.load or 50, target = next }
	s.target = next
	s.FieldView.onHit(out, s.FieldView.aimPoint(s.place, 1))
end

test("부술 것의 파트 수: 마차 30, 황금 기차 90, 수정 50 안이고 판정 상자 안에 있다", function(t)
	for _, case in
		{
			{ "wagon", { loaded = true }, 30 },
			{ "wagon", { loaded = false }, 30 },
			{ "wagon", { train = true }, 90 },
			{ "rock", { loaded = true }, 50 },
			{ "rock", { loaded = false }, 50 },
		}
	do
		local s = visit(t, case[1], case[2])
		s.sim:run(0.5)
		local shown = s.FieldView.stats().shown
		t.ok(shown > 10 and shown <= case[3], string.format("%s 파트 %d", case[1], shown))
		local box = s.Layout.fieldBox(case[1], s.target, now(s))
		for _, item in s.FieldView.folder():GetChildren() do
			local p = item.Position
			if p.Y > -50 and item.Transparency < 1 then
				t.ok(
					p.X > box.minX - 2 and p.X < box.maxX + 2 and p.Y < box.maxY + 2 and p.Z > box.minZ - 2 and p.Z < box.maxZ + 2,
					"상자 안: " .. item.Name
				)
			end
		end
	end
end)

-- 시작 화면에서 부술 것의 몇 할을 내 캐릭터가 가리는가. 화면을 촘촘히 훑어 광선으로 센다.
local function covered(s, place)
	local startX, startZ = s.Layout.fieldStart(place)
	local pitch = s.Layout.fieldPitch(place)
	local eyeY, eyeZ = s.Layout.startCamera(startZ, pitch)
	local body = {
		{ -2.1, 0, 2.1, 4.1 }, -- 몸통과 팔과 다리
		{ -0.8, 4, 0.8, 5.6 }, -- 머리
		{ 1.2, 1.4, 2.8, 5.8 }, -- 활
	}
	local pieces = {}
	for _, item in s.FieldView.folder():GetChildren() do
		if item.Position.Y > -50 and item.Transparency < 0.9 then
			table.insert(pieces, { cf = item.CFrame, half = item.Size / 2 })
		end
	end
	local half = math.tan(math.rad(s.Layout.CAMERA_FOV / 2))
	local sin, cos = math.sin(pitch), math.cos(pitch)
	local seen, behind = 0, 0
	for row = -40, 40 do
		for column = -60, 60 do
			local up, across = row / 40 * half, column / 60 * half * 16 / 9
			local way = Vector3.new(across, sin + up * cos, -cos + up * sin).Unit
			local hit = false
			for _, piece in pieces do
				local from = piece.cf:PointToObjectSpace(Vector3.new(startX, eyeY, eyeZ))
				local to = piece.cf:VectorToObjectSpace(way)
				local h = piece.half
				local box = { minX = -h.X, maxX = h.X, minY = -h.Y, maxY = h.Y, minZ = -h.Z, maxZ = h.Z }
				if s.Layout.rayBox(from.X, from.Y, from.Z, to.X, to.Y, to.Z, box, 0) then
					hit = true
					break
				end
			end
			if hit then
				seen += 1
				local t = (startZ - eyeZ) / way.Z
				local x, y = way.X * t, eyeY + way.Y * t
				for _, part in body do
					if x > part[1] and x < part[3] and y > part[2] and y < part[4] then
						behind += 1
						break
					end
				end
			end
		end
	end
	return behind / math.max(1, seen), seen
end

test("시작 화면에서 내 캐릭터가 부술 것을 가리는 비율은 10% 아래", function(t)
	local cases = {
		{ "마차", "wagon", { loaded = true } },
		{ "빈 마차", "wagon", { loaded = false } },
		{ "황금 기차", "wagon", { train = true } },
		{ "꽉 찬 수정", "rock", { loaded = true } },
		{ "빈 수정", "rock", { loaded = false } },
	}
	for _, case in cases do
		local s = visit(t, case[2], case[3])
		s.sim:run(0.6)
		local worst = 0
		for _ = 1, if case[2] == "wagon" and not case[3].train then 12 else 1 do
			local part, seen = covered(s, case[2])
			if s.FieldView.stats().shown > 0 then
				t.ok(seen > 40, case[1] .. ": 화면 안에 보인다 " .. seen)
				worst = math.max(worst, part)
			end
			s.sim:run(0.4)
		end
		print(string.format("        %s 가림: 가장 많을 때 %.1f%%", case[1], worst * 100))
		t.ok(worst < 0.1, string.format("%s 가림 %.1f%%", case[1], worst * 100))
	end
end)

test("앞마당의 작은 것은 섬마다 40개 안이고 걸음을 막지 않는다", function(t)
	local s = visit(t, "wagon")
	local names = {
		Bank = true,
		BankStep = true,
		DaisStep = true,
		Rut = true,
		FallenCoin = true,
		Nugget = true,
		Stone = true,
		LostWheel = true,
		Plank = true,
		Splinter = true,
		Vein = true,
		CartBody = true,
		CartRim = true,
		CartWheel = true,
		CartGem = true,
	}
	for place in s.Layout.Fields do
		local count = 0
		for _, item in s.workspace:FindFirstChild("Field_" .. place, true):GetDescendants() do
			if names[item.Name] or (place == "rock" and (item.Name == "Rail" or item.Name == "Sleeper")) then
				count += 1
				if not item.Name:find("Bank") and item.Name ~= "DaisStep" and item.Name ~= "LostWheel" then
					t.ok(not item.CanCollide, item.Name .. " 은 걸리지 않는다")
				end
			end
		end
		print(string.format("        %s 섬에 더한 파트 %d", place, count))
		t.ok(count > 15 and count <= 40, place .. " 더한 파트 " .. count)
	end
end)

test("마차: 서버가 아는 자리에 있고, 맞은 만큼 떨어지고, 지나가면 부서진 그대로 다시 온다", function(t)
	local s = visit(t, "wagon")
	strike(s, 5)
	t.eq(s.FieldView.stats().gone, 3, "세 조각이 떨어졌다")
	t.eq(s.fell.cells, 3, "떨어진 수를 알린다")
	s.sim:run(3)
	local box = named(s.FieldView.folder(), "HitBox")[1]
	t.near(box.Position.X, s.Layout.fieldX("wagon", s.target, now(s)), 0.1, "자리는 Layout.fieldX 그대로")
	t.ok(box.CanQuery, "화살이 눈으로 닿는다")
	local cross = s.Config.Field.wagon.crossSeconds
	s.sim:run(cross - (now(s) - s.target.bornAt) + 0.2)
	t.eq(s.FieldView.stats().shown, 0, "지나간 뒤에는 비어 있다")
	s.sim:run(0.8)
	t.ok(s.FieldView.stats().shown > 10, "다시 온다")
	t.eq(s.FieldView.stats().gone, 3, "부서진 그대로")
	strike(s, 0)
	t.eq(s.fell.wagon, 1, "쓰러졌다고 알린다")
	s.sim:run(1.2)
	t.eq(s.FieldView.stats().gone, 0, "새 마차가 온다")
end)

test("수정: 금이 가다가 한꺼번에 무너지고, 다음 수정이 솟는다", function(t)
	local s = visit(t, "rock")
	local before = s.FieldView.stats().shown
	strike(s, 12)
	s.sim:run(0.3)
	t.ok(s.FieldView.stats().shown >= before, "금만 가고 조각은 서 있다")
	t.eq(s.FieldView.stats().gone, 24, "금이 간 조각")
	local function tallest()
		local y = 0
		for _, item in named(s.FieldView.folder(), "Cell") do
			y = math.max(y, item.Position.Y)
		end
		return y - s.Layout.Fields.rock.top
	end
	t.ok(tallest() > 25, "키가 그대로다")
	strike(s, 0, { gap = 1.5 })
	s.sim:run(1.2)
	t.ok(tallest() < 8, "한꺼번에 무너졌다: " .. tallest())
	t.eq(s.fell.rock, 36, "무너졌다고 알린다")
	s.sim:run(1.4)
	t.ok(tallest() > 25, "다음 수정이 솟았다")
	t.eq(s.FieldView.stats().gone, 0, "새것이다")
end)

test("다른 곳으로 가면 아무것도 그리지 않고, 오래 부숴도 물건이 늘지 않는다", function(t)
	local s = visit(t, "wagon")
	for round = 1, 3 do
		strike(s, 0)
		s.sim:run(0.8)
		if round == 2 then
			s.FieldView.set("wagon", target(s, "wagon", { id = 50, train = true }))
			s.target = target(s, "wagon", { id = 50, train = true })
		end
	end
	s.sim:run(2)
	local made = s.FieldView.stats().made
	for n = 1, 20 do
		s.target = target(s, "wagon", { id = 100 + n, train = n % 5 == 0 })
		s.FieldView.set("wagon", s.target)
		s.sim:run(0.2)
		strike(s, 0)
		s.sim:run(0.6)
	end
	t.eq(s.FieldView.stats().made, made, "스무 대를 부숴도 새로 만드는 것이 없다")
	s.client.player:SetAttribute("Place", "castle")
	s.stand(1)
	s.FieldView.travel("castle")
	s.sim:run(1.2)
	t.eq(s.FieldView.stats().shown, 0, "성에서는 보이는 것이 없다")
	t.near(s.workspace.CurrentCamera.FieldOfView, 70, 0.01, "시야각이 제자리로 돌아온다")
end)

test("섬의 바위벽: 샌 화살에 구멍이 나고, 마차 뒤에 가린 칸은 고르지 않는다", function(t)
	for _, place in { "wagon", "rock" } do
		local s = visit(t, place, { bornAt = nil })
		s.state.session.fields = { wagon = if place == "wagon" then s.target else nil, rock = if place == "rock" then s.target else nil }
		local slot = s.Rubble.FIELDS[place]
		local standing, all = s.Rubble.count(slot)
		t.eq(all, s.Config.Wall.cells, place .. " 벽은 40칸")
		t.eq(standing, all, "처음에는 다 서 있다")
		for _ = 1, 30 do
			s.ArrowFx.volley(s.bow, s.FieldView.aimPoint(place, 1), 4, "default", 10, false, nil, 0, place)
			s.sim:run(0.2)
		end
		t.ok(s.Rubble.count(slot) < all, "벽에 구멍이 난다")
		strike(s, s.target.hp - 1, { finale = true })
		s.stand(1)
		s.sim:run(0.5)
		t.eq(select(2, s.Rubble.count(slot)), 0, "멀어지면 거둔다")
	end
end)

test("밤새 밀린 30초: 줄이 막혀 있고, 연달아 쓰러져도 모아 그리고, 끝나면 줄까지 튄다", function(t)
	for _, touch in { false, true } do
		local s = visit(t, "wagon", { jam = true }, touch)
		s.state.profile.load = { wagon = 100, rock = 2 }
		s.ClientState.set(s.state)
		s.FieldView.rush(now(s) + 4)
		s.sim:run(0.3)
		t.eq(s.FieldView.stats().waiting, 4, "앞뒤로 네 대가 막혀 있다")
		t.ok(s.FieldView.stats().shown <= 90, "줄까지 쳐도 90개 안")
		local calls = 0
		s.FieldView.broke:Connect(function(kind)
			calls += if kind == "wagon" then 1 else 0
		end)
		local most = 0
		for _ = 1, 16 do
			strike(s, 0, { gap = 0.05 })
			s.sim:run(0.15)
			most = math.max(most, s.DebrisPool.active())
		end
		t.eq(s.fell.wagon, 16, "쓰러진 수는 빠짐없이 알린다")
		t.ok(calls <= 10, "그림은 모아서: " .. calls)
		t.ok(most <= s.DebrisPool.limits().debris, "파편 한도 안: " .. most)
		strike(s, 0, { gap = 0.05, load = 2 })
		s.sim:run(0.4)
		t.eq(s.FieldView.stats().waiting, 1, "남은 짐이 둘이면 뒤에는 한 대만")
		s.sim:run(2)
		strike(s, 4, { finale = true })
		s.sim:run(0.1)
		t.eq(s.FieldView.stats().waiting, 0, "큰 한 방에 줄이 튄다")
		t.ok(s.DebrisPool.active() > 10, "동전이 솟는다")
	end
end)
