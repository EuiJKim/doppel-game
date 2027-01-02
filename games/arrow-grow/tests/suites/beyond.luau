-- 달 너머 시험: 11~20번의 새 화살과 새 보스, 21번부터의 되풀이, 도감과 저장이 그대로인지.
-- 그림이 예쁜지는 여기서 재지 못한다. 한도와 가림, 서로 다름, 남는 것이 없는지를 본다.

local Check = require("../harness/Check")
local Sim = require("../harness/Sim")

local R = Sim.R
local Vector3, CFrame = R.Vector3, R.CFrame
local test = Check.test

Check.group("달 너머: 새 화살과 새 보스")

local FIRST, LAST = 11, 20

local function setup(t, number, options)
	options = options or {}
	local sim = t.sim()
	local server = sim.engine:createWorld("server", sim.placeBytes)
	sim.server = server
	sim.engine:requirePath(server, "ServerScriptService.Server.WorldBuilder").build()
	local client = sim:addClient({ scripts = false, position = Vector3.new(0, 3, 0), touch = options.touch })
	local s = { sim = sim, client = client, number = number }
	for _, name in
		{ "ArrowFx", "StageView", "ClientState", "DebrisPool", "Bodies", "BeyondBodies", "BeyondBoss", "BossBuilder", "BossGarb", "Ui" }
	do
		s[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	for _, name in { "Beyond", "BeyondLook", "Config", "Layout", "Formulas", "Rules", "Theme" } do
		s[name] = client:require("ReplicatedStorage.Shared." .. name)
	end
	s.workspace = client.world.dm:GetService("Workspace")
	s.x = s.Layout.stageX(number)
	client:moveTo(s.x, 8)
	s.workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(s.x + 5, 9, 24), Vector3.new(s.x, 12, s.Layout.WALL_Z))
	local gates, gateHp, bossHp, golden = {}, {}, {}, {}
	for i, def in s.Config.Stages do
		gates[i] = true
		gateHp[i], bossHp[i], golden[i] = def.gateHp, def.bossHp, 0
	end
	local def = s.Formulas.stageDef(number)
	if number > 10 then
		gateHp[10], bossHp[10] = def.gateHp, def.bossHp
		s.StageView.setSlotStage(10, number)
	end
	s.ClientState.set({
		profile = { equipped = number, gates = gates, skin = "default", rebirths = 0 },
		session = { gateHp = gateHp, bossHp = bossHp, goldenEnd = golden, charge = 0, stormEnd = 0, deep = math.max(10, number) },
	})
	s.StageView.start()
	s.ArrowFx.start()
	client.world.running = true
	sim:run(0.3)
	s.bow = client:position() + Vector3.new(1, 1.5, -1.5)
	function s.fell()
		s.StageView.onHit({
			kind = s.Rules.KIND_BOSS,
			stage = number,
			cells = 0,
			hp = 0,
			maxHp = def.bossHp,
			flag = true,
			finale = false,
			golden = false,
			damage = 1,
			crit = false,
			crushed = 0,
		}, s.StageView.aimPoint(number, 0))
	end
	return s
end

-- 앞에서 본 윤곽을 칸에 찍는다(키의 1/20 칸).
local function outline(s, number)
	local _, _, rig = s.BossBuilder.build(number, false)
	local H = s.Formulas.stageDef(number).bossH
	local cells, widest, highest = {}, 0, 0
	for index, item in rig.parts do
		if index > 1 and item.part.Name ~= "Armor" then
			for a = -3, 3 do
				for b = -3, 3 do
					for c = -1, 1, 2 do
						local size = item.part.Size
						local p = item.cf * Vector3.new(a / 6 * size.X, b / 6 * size.Y, c / 3 * size.Z)
						widest, highest = math.max(widest, math.abs(p.X) / H), math.max(highest, p.Y / H)
						cells[math.floor(p.X / H * 20) .. "," .. math.floor(p.Y / H * 20)] = true
					end
				end
			end
		end
	end
	return cells, rig, widest, highest
end

local function overlap(a, b)
	local same, either = 0, 0
	for key in a do
		either += 1
		same += if b[key] then 1 else 0
	end
	for key in b do
		either += if a[key] then 0 else 1
	end
	return same / either
end

test("11~20번은 저마다 처음 보는 이름과 모양이고, 힘과 체력은 옛 식 그대로다", function(t)
	local s = setup(t, 10)
	local F, Config = s.Formulas, s.Config
	local seen = {}
	for n = 1, LAST do
		local arrow, stage = F.arrowDef(n), F.stageDef(n)
		for _, name in { arrow.name, stage.gateName, stage.bossName } do
			t.ok(not seen[name], "되풀이된 이름 " .. name)
			seen[name] = true
		end
		t.eq({ F.look(n) }, { n, 0 }, n .. "번은 제 모양")
	end
	for n = FIRST, Config.MAX_STAGE do
		local over = n - 10
		t.near(F.arrowDef(n).damage, Config.Arrows[10].damage * 4 ^ over, F.arrowDef(n).damage * 1e-9, n .. "번 힘")
		t.near(F.stageDef(n).bossHp, Config.Stages[10].bossHp * 10 ^ over, F.stageDef(n).bossHp * 1e-9, n .. "번 체력")
		t.near(F.stageDef(n).gold, Config.Stages[10].gold * 4 ^ over, F.stageDef(n).gold * 1e-9, n .. "번 골드")
		t.eq({ F.stageDef(n).dropChance, F.stageDef(n).pity }, { Config.Deep.dropChance, Config.Deep.pity }, n .. "번 확률")
		t.eq(F.arrowDef(n).forks, Config.Arrows[10].forks, n .. "번 갈래")
	end
end)

test("21번부터: 몸통 열여섯이 돌고, 재질은 여덟 번호마다 바뀌고, 이름이 겹치지 않는다", function(t)
	local s = setup(t, 10)
	local pairsSeen, names, bodies = {}, {}, {}
	for n = LAST + 1, s.Config.MAX_STAGE do
		local body, finish = s.Formulas.look(n)
		t.ok(body >= 5 and body <= LAST and finish >= 1 and finish <= 6, n .. "번의 짝")
		bodies[body] = true
		if n <= LAST + s.Beyond.LAP then
			t.ok(not pairsSeen[body .. "/" .. finish], n .. "번: 이미 나온 짝")
			pairsSeen[body .. "/" .. finish] = true
		end
		local name = s.Formulas.arrowDef(n).name
		t.ok(not names[name], "되풀이된 이름 " .. name)
		names[name] = true
	end
	for body = 5, LAST do
		t.ok(bodies[body], body .. "번 몸통이 나온다")
	end
	t.eq(s.Formulas.arrowDef(21).name, "얼음 통나무", "21번")
	t.eq(s.Formulas.arrowDef(120).name, "수정 성 2", "끝 번호")
end)

test("새 화살: 파트 한도 안이고, 작은 것과 큰 것이 저마다 다르고, 앞보다 작아 보이지 않는다", function(t)
	local s = setup(t, 10)
	local looks = {}
	for n = FIRST, LAST do
		local shape, small = s.Bodies.shape(n), s.Bodies.small(n)
		t.ok(#shape.pieces >= 6 and #shape.pieces <= s.Bodies.MAX_PARTS, n .. "번 큰 몸통 파트 " .. #shape.pieces)
		t.eq(#small, 2, n .. "번 작은 것")
		local key = ""
		for _, piece in small do
			key ..= string.format("%s%.1f,%.1f,%.1f", piece.shape.Name, piece.size.X, piece.size.Y, piece.size.Z)
		end
		t.ok(not looks[key], n .. "번의 작은 것은 다른 모양")
		looks[key] = true
		local size = s.Bodies.diameter(n)
		t.ok(size >= 11 and size <= 16, n .. "번 지름 " .. size)
		t.ok(s.Ui.arrowColor(n) ~= s.Ui.arrowColor(n - 1), n .. "번의 색")
	end
	-- 블랙홀의 까만 속과 선글라스는 재질을 입어도 까맣다.
	for n = 21, 116 do
		local body = s.Formulas.look(n)
		if body == 18 or body == 19 then
			local black = 0
			for _, piece in s.Bodies.shape(n).pieces do
				black += if piece.color.R + piece.color.G + piece.color.B < 0.4 and piece.keep then 1 else 0
			end
			t.ok(black >= 1, n .. "번에 까만 것이 남아 있다")
		end
	end
end)

test("부서지는 모습이 저마다 다르다: 퍼지는 폭, 높이, 앞으로 나가는 정도", function(t)
	local s = setup(t, 10)
	local seen = {}
	for body = FIRST, LAST do
		t.ok(s.BeyondBodies.breaks(body), body .. "번의 부서지는 모습")
		local velocities = {}
		local spawn = s.DebrisPool.spawn
		s.DebrisPool.spawn = function(_cf, size, _color, _material, velocity)
			table.insert(velocities, velocity)
			t.ok(size.X > 0 and size.Y > 0 and size.Z > 0 and velocity == velocity, "유한하다")
		end
		s.BeyondBodies.shatter(body, Vector3.new(0, 20, 0), 24, 2, 1)
		t.eq(#velocities, 24, "달라는 만큼만")
		-- 큰 한 방만큼 세게 터져도 카메라 앞까지 오지 않는다(보스를 가린다).
		s.DebrisPool.spawn = function(cf, _size, _color, _material, velocity)
			local _, land, hop = s.DebrisPool.arc(cf.Position.Y, velocity.Y, 1)
			t.ok(velocity.Z * (land + hop) <= 38.1, body .. "번: 앞으로 " .. velocity.Z * (land + hop))
		end
		s.BeyondBodies.shatter(body, Vector3.new(0, 20, 0), 24, 4.8, 48 / 17)
		s.DebrisPool.spawn = spawn
		local wide, up, ahead = 0, 0, 0
		for _, v in velocities do
			wide += math.abs(v.X) / 24
			up += v.Y / 24
			ahead += v.Z / 24
		end
		for other, was in seen do
			local gap = math.abs(was[1] - wide) + math.abs(was[2] - up) + math.abs(was[3] - ahead)
			t.ok(gap > 3, string.format("%d번과 %d번의 튀는 모습이 %.1f 만큼 다르다", body, other, gap))
		end
		seen[body] = { wide, up, ahead }
	end
	t.ok(not s.BeyondBodies.breaks(10), "1~10번은 옛 모습 그대로")
end)

test("새 보스: 파트 한도, 갑옷 수, 눈과 눈썹, 얼굴을 가리지 않는 갑옷", function(t)
	local s = setup(t, 10)
	for n = FIRST, LAST do
		local model, _, rig = s.BossBuilder.build(n, false)
		local h = s.Formulas.stageDef(n).bossH
		t.ok(#rig.parts <= 52, n .. "번 보스 파트 " .. #rig.parts) -- 보이지 않는 기준 조각까지
		t.eq(rig.body, n, n .. "번의 몸")
		t.eq(#rig.armor, 10, n .. "번 갑옷 수")
		local brows, eyes = 0, {}
		for _, item in rig.parts do
			brows += if item.face == "brow" then 1 else 0
			if item.face == "eye" then
				table.insert(eyes, item.cf.Position)
			end
			local p = item.cf.Position
			t.ok(p == p and math.abs(p.X) <= h * 0.5 and p.Y < h * 1.2 and p.Y >= 0, n .. "번 " .. item.part.Name .. " 자리")
		end
		t.ok(#eyes >= 2 and brows == #eyes, n .. "번 눈 " .. #eyes .. " 눈썹 " .. brows)
		for _, plate in rig.armor do
			for _, eye in eyes do
				local at = plate.CFrame.Position
				local inside = math.abs(at.X - eye.X) < plate.Size.X / 2 and math.abs(at.Y - eye.Y) < plate.Size.Y / 2
				t.ok(not (inside and at.Z > eye.Z), n .. "번 갑옷이 눈을 가린다")
			end
		end
		model:Destroy()
	end
end)

test("새 보스 열은 윤곽부터 다르고, 재질을 입어도 얼굴과 한도를 지킨다", function(t)
	local s = setup(t, 10)
	local all = {}
	for n = FIRST, LAST do
		local cells, _, widest, highest = outline(s, n)
		t.ok(widest < 0.62 and highest < 1.3, string.format("%d번의 크기 %.2f, %.2f", n, widest, highest))
		for other, theirs in all do
			local same = overlap(cells, theirs)
			t.ok(same < 0.72, string.format("%d번과 %d번의 윤곽이 %.0f%% 겹친다", n, other, same * 100))
		end
		all[n] = cells
	end
	for n = 21, 116 do
		local body, finish = s.Formulas.look(n)
		if body >= FIRST then
			local _, _, plain = s.BossBuilder.build(body, false)
			local _, rig, widest = outline(s, n)
			t.ok(#rig.parts <= #plain.parts + s.BossGarb.MORE, n .. "번 파트 " .. #rig.parts)
			t.eq(#rig.eyes, #plain.eyes, n .. "번의 눈 수는 그대로")
			t.ok(widest < 0.95, n .. "번 폭 " .. widest)
			for _, spec in s.BossGarb.All[finish].specs do
				local found = false
				for _, item in rig.parts do
					found = found or item.part.Name == spec.n
				end
				t.eq(found, s.BossGarb.behind(spec), n .. "번: 등 장식만 단다 " .. spec.n)
			end
		end
	end
end)

test("나오는 모습: 저마다 다르게 나와 모두 같은 자리에 선다", function(t)
	for n = FIRST, LAST do
		local s = setup(t, n)
		local x, y, z = s.Layout.bossFeet(n)
		s.sim:run(3.2)
		s.fell()
		local _, walks = s.BeyondBoss.enter(n, 48, 0.5)
		local most = 0
		for _ = 1, 90 do
			s.sim:run(1 / 60)
			local boss = s.StageView.folder():FindFirstChild("Boss10")
			local root = boss and boss:FindFirstChild("Root")
			if root then
				local p = root.CFrame.Position
				t.ok(p == p and p.Y > -70 and p.Y < 130, n .. "번 높이 " .. p.Y)
				most = math.max(most, math.abs(p.Y - y))
			end
		end
		if not walks then
			t.ok(most > 20, n .. "번은 솟거나 내려온다: " .. most)
		end
		local p = s.StageView.folder().Boss10.Root.CFrame.Position
		t.ok(math.abs(p.X - x) < 1 and math.abs(p.Z - z) < 2 and p.Y - y < 4, n .. "번이 제자리에 섰다")
		t.eq(#s.StageView.folder():GetChildren(), 10, "쓰러진 보스가 남지 않는다")
	end
end)

test("움직임을 줄이면 걸어 나오고, 조각이 제 움직임을 하지 않는다", function(t)
	for _, n in { 11, 13, 16, 17, 20 } do
		local s = setup(t, n)
		s.client.world.reducedMotion = true
		local _, y = s.Layout.bossFeet(n)
		s.sim:run(3.2)
		local boss = s.StageView.folder().Boss10
		local function spot()
			for _, name in { "Needle", "Body1", "Pebble1", "Stud1", "Spine4" } do
				local part = boss:FindFirstChild(name)
				if part then
					return boss.Root.CFrame:PointToObjectSpace(part.CFrame.Position)
				end
			end
			return nil
		end
		local before = spot()
		t.ok(before, n .. "번의 움직이는 조각")
		s.sim:run(0.4)
		t.ok((spot() - before).Magnitude < 0.01, n .. "번의 조각이 가만히 있다")
		s.fell()
		for _ = 1, 70 do
			s.sim:run(1 / 60)
			local now = s.StageView.folder():FindFirstChild("Boss10")
			if now then
				t.ok(math.abs(now.Root.CFrame.Position.Y - y) < 4, n .. "번은 땅 위를 걸어 나온다")
			end
		end
	end
end)

test("회전목마 쌍둥이는 둘로 갈라져 넘어진다. 다른 보스는 갈라지지 않는다", function(t)
	local s = setup(t, 10)
	for body = 1, LAST do
		local left = s.BeyondBoss.split(body, CFrame.new(-12, 40, 0), 48, 1).Position
		local right = s.BeyondBoss.split(body, CFrame.new(12, 40, 0), 48, 1).Position
		if body == 13 then
			t.ok(left.X < -25 and right.X > 25 and left.Y < 30 and right.Y < 30, "양쪽으로 넘어간다")
		else
			t.eq({ left.X, right.X }, { -12, 12 }, body .. "번은 그대로")
		end
		t.near(s.BeyondBoss.split(body, CFrame.new(0, 3, 0), 48, 1).Position.Y, 3, 1e-6, "가운데 받침은 그대로")
	end
end)

test("터치에서 한 프레임에 옮기는 파트는 모두 겹쳐도 200 아래다", function(t)
	local worst = 0
	for n = FIRST, LAST do
		local s = setup(t, n, { touch = true })
		s.sim:run(3.2)
		local stats, most = s.client.world.stats, 0
		for frame = 1, 120 do
			if frame % 8 == 1 then
				s.ArrowFx.volley(s.bow, s.StageView.aimPoint(n, 1), n, "default", 6, true, n)
			end
			if frame == 10 then
				s.ArrowFx.finale(s.bow, s.StageView.aimPoint(n, 0), n, "default", n, 0.6)
			elseif frame == 46 then
				s.fell()
			end
			local before = stats.bulkMoved or 0
			s.sim:run(1 / 60)
			most = math.max(most, (stats.bulkMoved or 0) - before)
		end
		t.ok(most < 200, n .. "번: 한 프레임에 " .. most)
		worst = math.max(worst, most)
	end
	print("        한 프레임에 옮긴 파트, 가장 많을 때 " .. worst)
end)

test("도감: 줄의 수와 조건과 보너스는 그대로고, 새 보스와 별난 빛도 탈이 없다", function(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Formulas", "Profile", "Codex" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	local Codex, Profile = m.Codex, m.Profile
	-- 옛 저장: 새 칸이 없다
	local raw = {
		v = 4,
		best = 23,
		kills = { 3, 9, 60, 70, 80, 90, 100, 110, 120, 130 },
		codex = { deep = { 0, 0, 0, 0, 7 }, rare = { 1023, 5, 0 } },
	}
	local old = Profile.sanitize(raw)
	t.eq(old.codex.far, { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }, "없던 칸은 0")
	t.eq(old.codex.deep[5], 7, "적어 둔 것은 그대로")
	local lines = Codex.lines(old)
	local have, all = Codex.count(lines)
	t.eq({ #lines, all }, { 15, 102 }, "열다섯 줄, 백두 칸")
	t.ok(have > 0, "채운 칸이 있다")
	t.eq({ lines[1].have, lines[2].have, lines[3].have }, { 6, 6, 1 }, "16번, 22번을 얻었으면 첫 두 줄은 여전히 찼다")
	t.eq(lines[1].cells[1].name, "피아노", "칸 이름은 그 번호의 진짜 이름")
	t.eq(lines[2].title, "17~22번 화살", "줄 이름")
	t.eq(Codex.PER_LINE, 0.03, "줄마다의 보너스")
	-- 새 보스를 잡는다
	local function never()
		return 0.999999
	end
	for body = FIRST, LAST do
		local cell = body - 10
		local was = Codex.bossKills(old, cell)
		t.eq({ Codex.kill(old, body, true, true, never) }, { 0, 0 }, "별난 화살은 안 나왔다")
		t.eq(old.codex.far[body - 10], 1, body .. "번 보스를 적었다")
		t.eq(Codex.bossKills(old, cell), was + 1, body .. "번 보스는 " .. cell .. "번 칸에 센다")
	end
	t.eq(#old.codex.deep, 10, "옛 칸의 길이는 그대로다")
	-- 별난 빛은 짝의 칸을 함께 쓴다
	local fresh = Profile.new()
	local kind, body = Codex.kill(fresh, 13, true, true, function()
		return 0
	end)
	t.eq({ kind, body }, { 3, 3 }, "관람차의 성에서 얻으면 짝인 3번 칸")
	t.eq({ Codex.glowOf(fresh, 13), Codex.glowOf(fresh, 3), Codex.glowOf(fresh, 14) }, { 3, 3, 0 }, "그 빛이 관람차에도 붙는다")
	for _, mask in fresh.codex.rare do
		t.ok(mask <= 1023, "칸은 열 개를 넘지 않는다")
	end
	-- 저장했다 읽어도 그대로
	t.eq(Profile.sanitize(Profile.copy(old)).codex.far, old.codex.far, "저장과 읽기")
	t.eq(Profile.sanitize({ v = 4, codex = { far = { -3, "x", 1e99, 2.7 } } }).codex.far[1], 0, "망가진 값은 고친다")
end)

----------------------------------------------------------------------------------------------------
-- 겨눈 곳과 맞은 곳, 쓰러지는 자리

-- 내 화살을 뺀 광선이 처음 닿은 곳.
local function looking(s)
	return function(from, aim)
		local shots = s.workspace:FindFirstChild("ArrowFx")
		if shots then
			shots.Parent = nil
		end
		s.client.character.Parent = nil
		local hit = s.sim.engine:raycast(s.client.world, s.workspace, from, (aim - from).Unit * 260)
		s.client.character.Parent = s.workspace
		if shots then
			shots.Parent = s.workspace
		end
		return hit
	end
end

-- 조각이 튄 자리를 적는다.
local function watchPieces(s)
	local seen, spawn = {}, s.DebrisPool.spawn
	s.DebrisPool.spawn = function(cf, ...)
		table.insert(seen, cf.Position)
		return spawn(cf, ...)
	end
	return seen
end

test("자동 조준한 화살은 새 보스의 몸에 닿는다. 가운데가 빈 몸 사이로 새지 않는다", function(t)
	for _, n in { 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 29 } do
		local s = setup(t, n)
		s.sim:run(3.2)
		local cast = looking(s)
		local wall, leaks, all = s.Layout.WALL_Z, 0, 0
		for turn = 1, 10 do
			s.sim:run(0.17)
			for _, place in { { 0, 8 }, { -14, 4 }, { 14, -10 } } do
				for _ = 1, 6 do
					local from = Vector3.new(s.x + place[1], 4.5, place[2])
					local aim = s.StageView.aimPoint(10, 1)
					local hit = cast(from, aim)
					all += 1
					if not hit or hit.Position.Z < wall + 1 then
						leaks += 1
					end
					local slot = s.Layout.pickStage(from.X, from.Y, from.Z, aim.X, aim.Y, aim.Z, { [10] = true }, 260, 1.5)
					t.eq(slot, 10, n .. "번: 서버도 맞았다고 센다")
				end
			end
		end
		print(string.format("        %d번: 벽면 뒤로 샌 화살 %d/%d", n, leaks, all))
		t.ok(leaks <= all * 0.1, n .. "번: 벽면 뒤로 샌 화살 " .. leaks .. "/" .. all)
	end
end)

test("보이는 몸을 겨눈 화살은 맞는다: 팔, 주먹, 다리, 머리 꼭대기까지", function(t)
	local numbers = {}
	for n = FIRST, LAST do
		numbers[n] = true
	end
	local s0 = setup(t, 11)
	for n = 21, 116 do
		local body, kind = s0.Formulas.look(n)
		if body > 10 and kind == 4 then
			numbers[n] = true -- 옆으로 가장 넓은 차림(황금)
		end
	end
	local count = 0
	for n in numbers do
		count += 1
		local s = setup(t, n)
		s.sim:run(3.2)
		local cast = looking(s)
		local boss = s.StageView.folder().Boss10
		local H = s.Formulas.stageDef(n).bossH
		local missed, all, names = 0, 0, {}
		for _, part in boss:GetDescendants() do
			-- 상자에서 가장 멀리 나간 조각만 본다.
			local at = if part:IsA("BasePart") and part.Transparency < 1 then part.CFrame.Position else nil
			if at and (math.abs(at.X - s.x) > 0.27 * H or at.Y > 0.8 * H) then
				for _, off in { { 0, 0 }, { -0.35, 0 }, { 0.35, 0 }, { 0, 0.35 } } do
					local spot = (part.CFrame * CFrame.new(part.Size.X * off[1], part.Size.Y * off[2], 0)).Position
					for _, x in { -12, 12 } do
						local from = Vector3.new(s.x + x, 4.5, 6)
						local hit = cast(from, spot)
						if hit and hit.Instance:IsDescendantOf(boss) then
							all += 1
							local p = hit.Position
							if s.Layout.pickStage(from.X, from.Y, from.Z, p.X, p.Y, p.Z, { [10] = true }, 260, 1.5) ~= 10 then
								missed += 1
								names[hit.Instance.Name] = true
							end
						end
					end
				end
			end
		end
		local list = {}
		for name in names do
			table.insert(list, name)
		end
		t.ok(all > 15, n .. "번: 겨눈 곳이 넉넉하다 " .. all)
		t.eq(missed, 0, n .. "번: 몸에 닿았는데 빗나간 것 " .. missed .. "/" .. all .. " " .. table.concat(list, ","))
	end
	t.ok(count > 12, "재질을 입은 것도 보았다: " .. count)
	-- 다른 자리의 상자와, 겨누는 점은 그대로다.
	for stage = 1, 9 do
		t.eq(s0.Layout.hitBox(stage, true), s0.Layout.bossBox(stage), stage .. "번 자리는 그대로")
	end
	t.eq(s0.Layout.hitBox(10, false), s0.Layout.gateBox(10), "성문은 그대로")
	local box = s0.Layout.bossBox(10)
	t.near((box.maxX - box.minX) / (box.maxY - box.minY), 0.62, 1e-6, "겨누는 상자는 그대로")
end)

test("쓰러진 새 보스의 조각은 성벽 앞에서 터진다", function(t)
	for n = FIRST, LAST do
		local s = setup(t, n)
		s.sim:run(3.2)
		local seen = watchPieces(s)
		s.fell()
		s.sim:run(0.8)
		local behind, under = 0, 0
		for _, p in seen do
			behind += if p.Z < s.Layout.WALL_Z then 1 else 0
			under += if p.Y < -6 then 1 else 0
		end
		print(string.format("        %d번: 조각 %d, 벽면 뒤 %d, 땅 밑 %d", n, #seen, behind, under))
		t.ok(#seen >= 15, n .. "번: 터졌다 " .. #seen)
		t.ok(behind <= 4, n .. "번: 벽면 뒤의 조각 " .. behind)
	end
end)

test("새 화살을 준 보스도 마저 쓰러져 터진다. 환생이면 바로 치운다", function(t)
	for _, n in { 10, 13, 15, 18 } do
		local s = setup(t, n)
		s.sim:run(3.2)
		local seen = watchPieces(s)
		s.fell()
		s.StageView.collapse(n)
		s.sim:run(0.1)
		s.StageView.setSlotStage(10, n + 1)
		t.ok(s.StageView.folder():FindFirstChild("Fallen"), n .. "번: 성이 바뀌어도 쓰러지는 몸이 남는다")
		local before = #seen
		local burst = 0
		for _ = 1, 48 do
			local had = s.StageView.folder():FindFirstChild("Fallen")
			local was = #seen
			s.sim:run(1 / 60)
			if had and not s.StageView.folder():FindFirstChild("Fallen") then
				burst = #seen - was
			end
		end
		t.eq(s.StageView.folder():FindFirstChild("Fallen"), nil, n .. "번: 다 쓰러지고 사라졌다")
		t.ok(burst >= 15, n .. "번: 사라질 때 조각이 튄다 " .. burst .. " (앞서 " .. before .. ")")
		s.sim:run(4)
		t.eq(#s.StageView.folder():GetChildren(), 10, n .. "번: 다음 보스만 서 있다")
	end
	local s = setup(t, 13)
	s.sim:run(3.2)
	s.fell()
	s.sim:run(0.05)
	s.StageView.setSlotStage(10, 10)
	t.eq(s.StageView.folder():FindFirstChild("Fallen"), nil, "무너지지 않은 자리가 바뀌면 바로 치운다")
end)

test(
	"휴대전화: 새 화살을 얻는 순간, 무너지는 성과 쓰러지는 보스가 겹쳐도 옮기는 파트는 200 아래다",
	function(t)
		local worst = 0
		for _, n in { 10, 13, 16, 20 } do
			local s = setup(t, n, { touch = true })
			s.sim:run(3.2)
			local stats, most = s.client.world.stats, 0
			for frame = 1, 150 do
				if frame % 8 == 1 then
					s.ArrowFx.volley(s.bow, s.StageView.aimPoint(n, 1), n, "default", 6, true, n)
				end
				if frame == 20 then
					s.fell()
					s.StageView.collapse(n)
				elseif frame == 26 then
					s.StageView.setSlotStage(10, n + 1)
				end
				local before = stats.bulkMoved or 0
				s.sim:run(1 / 60)
				most = math.max(most, (stats.bulkMoved or 0) - before)
			end
			t.ok(most < 200, n .. "번: 한 프레임에 " .. most)
			worst = math.max(worst, most)
		end
		print("        한 프레임에 옮긴 파트, 가장 많을 때 " .. worst)
	end
)

test("팽이의 구슬은 기운 고리를 따라 돌고, 목마의 갑옷은 목마와 함께 오르내린다", function(t)
	local s = setup(t, 10)
	for _, n in { 17, 13 } do
		local _, _, rig = s.BossBuilder.build(n, false)
		local H = s.Formulas.stageDef(n).bossH
		local first = {}
		for clock = 0, 3, 0.13 do
			local at = {}
			for _, item in rig.parts do
				local cf = if item.move then s.BeyondBoss.move(item.move, item.cf, clock) else item.cf
				table.insert(at, { name = item.part.Name, cf = cf })
			end
			if n == 17 then
				local ring
				for _, one in at do
					ring = if one.name == "Ring" then one.cf else ring
				end
				for _, one in at do
					if string.sub(one.name, 1, 4) == "Stud" then
						local p = ring:PointToObjectSpace(one.cf.Position)
						t.ok(math.abs(p.Y) < 0.005 * H, "구슬이 고리의 면에 있다: " .. p.Y / H)
						t.near(math.sqrt(p.X * p.X + p.Z * p.Z) / H, 0.41, 0.005, "고리의 폭 안")
					end
				end
			else
				local bodies, plates = {}, 0
				for _, one in at do
					if one.name == "Body1" or one.name == "Body2" then
						bodies[if one.cf.Position.X < 0 then -1 else 1] = one.cf.Position.Y
					end
				end
				for index, one in at do
					if one.name == "Armor" and one.cf.Position.Y > 0.2 * H then
						plates += 1
						local gap = one.cf.Position.Y - bodies[if one.cf.Position.X < 0 then -1 else 1]
						first[index] = first[index] or gap
						t.near(gap, first[index], 1e-3, "갑옷이 목마에 붙어 있다")
					end
				end
				t.ok(plates >= 4, "목마의 갑옷 " .. plates)
			end
		end
	end
end)

test("11번부터의 별난 화살은 잡은 보스의 이름과 모양으로 나오고, 어느 칸이 찼는지 말한다", function(t)
	local s = setup(t, 10)
	local Profile = s.client:require("ReplicatedStorage.Shared.Profile")
	local RareFx = s.client:require("ReplicatedStorage.Client.RareFx")
	local Codex = s.client:require("ReplicatedStorage.Shared.Codex")
	for _, n in { 10, 11, 14, 20 } do
		local p = Profile.new()
		p.best, p.tier, p.equipped = n, n, n
		for tier = 1, 10 do
			p.owned[tier] = true
		end
		p.codex.left[1] = 1 -- 이번에 꼭 나온다
		local session = s.Rules.newSession(p)
		s.Rules.goStage(p, session, n)
		p.gates[10] = true
		session.bossHp[10] = 1
		t.eq(s.Rules.stageAt(session, 10), n, "그 성이 서 있다")
		local _, loot = s.Rules.resolveShot(p, session, 10, function()
			return 0.999999
		end, 1000)
		t.ok(loot, "잡았다")
		t.eq({ loot.rare, loot.rareBody }, { 1, n }, n .. "번의 화살로 보인다")
		t.ok(Codex.hasRare(p, 1, Codex.cellOf(n)), "칸은 짝의 것")
		t.ok(string.find(RareFx.name(1, n), s.Formulas.arrowDef(n).short, 1, true), "이름: " .. RareFx.name(1, n))
	end
	t.eq(RareFx.note(7), "도감에 새 칸이 찼습니다", "1~10번은 그대로")
	t.eq(RareFx.note(11), "도감의 나무 칸이 찼습니다 · 피아노도 함께 빛납니다", "11번부터는 짝을 말한다")
	-- 판 번호 5의 저장에 새 칸이 없거나 짧아도 옛 수가 남는다
	local old = Profile.sanitize({ v = 5, codex = { deep = { 0, 0, 0, 0, 7 }, far = { 4 } } })
	t.eq({ old.codex.deep[5], old.codex.far[1], old.codex.far[2], #old.codex.far }, { 7, 4, 0, 10 }, "빈 칸만 0으로 채운다")
	t.eq(Profile.sanitize({ v = 5, codex = { deep = { 0, 0, 0, 0, 7 } } }).codex.deep[5], 7, "far 가 없어도 읽는다")
end)

test("10번 성의 안내판은 다음 화살과 꼬리의 확률을 따로 적는다", function(t)
	local s = setup(t, 10)
	local world = s.sim.server.dm:GetService("Workspace").ArrowWorld
	local words = {}
	for _, item in world.Castle10.Sign.SignGui:GetChildren() do
		table.insert(words, item.Text)
	end
	local text = table.concat(words, " ")
	t.ok(string.find(text, "그랜드 피아노 5%", 1, true), text)
	t.ok(string.find(text, "꼬리 1%", 1, true), text)
end)

test("큰 나무의 보이는 잎을 겨눈 화살은 나무에 맞는다", function(t)
	local s = setup(t, 10)
	local L = s.Layout
	local workspace = s.sim.server.dm:GetService("Workspace")
	local castle = workspace.ArrowWorld.Castle5
	local leaves = {}
	for _, item in castle:GetDescendants() do
		if item.Name == "Canopy" and item:IsA("BasePart") and item.Size.X >= 40 then
			table.insert(leaves, item)
		end
	end
	t.eq(#leaves, 4, "큰 잎 덩이")
	local x0 = L.stageX(5)
	local missed, all = 0, 0
	for _, place in { { 0, 8 }, { -20, 0 }, { 20, 20 } } do
		local from = Vector3.new(x0 + place[1], 4.5, place[2])
		for _, leaf in leaves do
			for a = 0, 11 do
				for _, up in { -0.9, -0.5, 0, 0.4 } do
					local flat = math.sqrt(1 - up * up)
					local turn = a / 12 * math.pi * 2
					-- 둥근 잎의 겉. 이쪽을 보는 면만
					local way = Vector3.new(math.cos(turn) * flat, up, math.sin(turn) * flat)
					local at = leaf.CFrame.Position + Vector3.new(way.X * leaf.Size.X, way.Y * leaf.Size.Y, way.Z * leaf.Size.Z) * 0.49
					local hit = if way.Z > 0.05 then s.sim.engine:raycast(s.sim.server, workspace, from, (at - from).Unit * 260) else nil
					if hit and hit.Instance.Name == "Canopy" and hit.Instance.Size.X >= 40 then -- 탑 꼭대기의 작은 나무는 장치가 아니다
						all += 1
						local p = hit.Position
						if not L.hitsToy(from.X, from.Y, from.Z, p.X, p.Y, p.Z, 5, 260) then
							missed += 1
						end
					end
				end
			end
		end
	end
	print("        잎을 겨눈 " .. all .. "번 가운데 빗나감 " .. missed)
	t.ok(all > 60, "겨눈 곳이 넉넉하다 " .. all)
	t.ok(missed <= all * 0.02, "빗나감 " .. missed .. "/" .. all)
end)
