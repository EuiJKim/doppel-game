-- 디테일 시험: 성벽의 결, 성마다 다른 윤곽, 보스의 표정과 마지막 숨, 살아 움직이는 섬.
-- 그림의 아름다움은 여기서 재지 못한다. 한도와 가림, 남는 것이 없는지를 본다.

local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local Toys = require("../harness/Toys")

local R = Sim.R
local Vector3, CFrame = R.Vector3, R.CFrame
local test = Check.test

Check.group("디테일: 성벽, 보스, 섬")

-- 손대기 전(3-1)의 파트 수
local BEFORE = { 49, 50, 51, 53, 56, 55, 63, 55, 49, 54 }
local ISLAND_BEFORE = 1107

local function setup(t, stage, gatesBroken)
	local sim = t.sim()
	local server = sim.engine:createWorld("server", sim.placeBytes)
	sim.server = server
	sim.engine:requirePath(server, "ServerScriptService.Server.WorldBuilder").build()
	local client = sim:addClient({ scripts = false, position = Vector3.new(0, 3, 0) })
	local s = { sim = sim, client = client, stage = stage }
	for _, name in { "ArrowFx", "StageView", "ClientState", "Rubble", "BossBuilder", "BossCast", "Life" } do
		s[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	for _, name in { "Config", "Layout", "Formulas", "Rules", "Theme", "Skills" } do
		s[name] = client:require("ReplicatedStorage.Shared." .. name)
	end
	s.workspace = client.world.dm:GetService("Workspace")
	s.x = s.Layout.stageX(stage)
	function s.stand(at)
		local x = s.Layout.stageX(at)
		client:moveTo(x, 8)
		s.workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(x + 5, 9, 24), Vector3.new(x, 12, s.Layout.WALL_Z))
	end
	s.stand(stage)
	local gates, gateHp, bossHp, golden = {}, {}, {}, {}
	for i, def in s.Config.Stages do
		gates[i] = gatesBroken
		gateHp[i], bossHp[i], golden[i] = def.gateHp, def.bossHp, 0
	end
	s.ClientState.set({
		profile = { equipped = stage, gates = gates, skin = "default", rebirths = 0 },
		session = { gateHp = gateHp, bossHp = bossHp, goldenEnd = golden, charge = 0, stormEnd = 0, deep = 10 },
	})
	s.StageView.start()
	s.ArrowFx.start()
	client.world.running = true
	sim:run(0.3)
	function s.hit(share, flag)
		local maxHp = s.Config.Stages[stage].bossHp
		s.StageView.onHit({
			kind = s.Rules.KIND_BOSS,
			stage = stage,
			cells = 0,
			hp = maxHp * share,
			maxHp = maxHp,
			flag = flag == true,
			finale = false,
			golden = false,
			damage = 1,
			crit = false,
			crushed = 0,
		}, s.StageView.aimPoint(stage, 0))
	end
	return s
end

local function partsOf(root)
	local found = {}
	for _, item in root:GetDescendants() do
		if item:IsA("BasePart") then
			table.insert(found, item)
		end
	end
	return found
end

test("더한 파트: 성마다 40까지, 섬 전체 260까지", function(t)
	local s = setup(t, 1, true)
	local world = s.workspace.ArrowWorld
	for index, before in BEFORE do
		local now = #partsOf(world["Castle" .. index])
		t.ok(now > before and now <= before + 40, index .. "번 성: " .. before .. " → " .. now)
	end
	local all = #partsOf(world)
	for _, place in world:GetChildren() do
		if string.find(place.Name, "^Field_") or string.find(place.Name, "Giant") then
			all -= #partsOf(place) -- 마차 길, 채석장, 거인의 섬은 따로 센다
		end
	end
	all -= #partsOf(world.Yards) -- 6~10번 앞마당과 풀밭도 따로 센다(yards 묶음)
	t.ok(all <= ISLAND_BEFORE + 260, "섬 전체: " .. ISLAND_BEFORE .. " → " .. all)
	print("        섬 전체 파트: " .. ISLAND_BEFORE .. " → " .. all)
end)

test("1~5번 성의 꼭대기는 이름부터 서로 다르고, 하늘도 다르다", function(t)
	local s = setup(t, 1, true)
	local crowns = {}
	for index = 1, 5 do
		local top = s.Config.Stages[index].towerH + 2.6
		local names = {}
		for _, part in partsOf(s.workspace.ArrowWorld["Castle" .. index]) do
			if part.CFrame.Position.Y > top and part.Name ~= "Flag" and part.Name ~= "FlagPole" then
				names[part.Name] = true
			end
		end
		for other, theirs in crowns do
			for name in names do
				t.ok(not theirs[name], index .. "번과 " .. other .. "번에 같은 꼭대기: " .. name)
			end
		end
		t.ok(next(names) ~= nil, index .. "번 꼭대기가 있다")
		crowns[index] = names
		for other = 1, index - 1 do
			t.ok(s.Theme.skyLook(index).haze ~= s.Theme.skyLook(other).haze, index .. "번과 " .. other .. "번 하늘")
		end
	end
end)

test("장식은 부딪히지도 겨눠지지도 않고, 문과 보스 앞을 막지 않는다", function(t)
	local s = setup(t, 1, true)
	local count = 0
	for index = 1, 10 do
		local def = s.Config.Stages[index]
		local x = s.Layout.stageX(index)
		for _, part in partsOf(s.workspace.ArrowWorld["Castle" .. index]) do
			if part:GetAttribute("Detail") then
				count += 1
				t.ok(not part.CanCollide and not part.CanQuery, index .. "번 " .. part.Name)
				local p = part.CFrame.Position
				if math.abs(p.X - x) - part.Size.X / 2 < def.gateW / 2 and p.Y - part.Size.Y / 2 < def.gateH then
					t.ok(false, index .. "번 문을 가리는 장식: " .. part.Name)
				end
			end
		end
	end
	t.ok(count > 150, "장식 수 " .. count)
	-- 길가의 볼거리는 모두 사람이 서는 자리보다 뒤(남쪽)에 있거나 바닥에 붙어 있다.
	for _, part in partsOf(s.workspace.ArrowWorld.Sights) do
		t.ok(part.CFrame.Position.Z > s.Layout.ROAD_Z + 6 or part.CFrame.Position.Y + part.Size.Y / 2 < 1.2, "쏘는 선: " .. part.Name)
		t.ok(not part.CanQuery, "화살이 지나간다: " .. part.Name)
	end
end)

test("무너질 때 덩이는 96까지, 장식은 모두 사라졌다가 돌아온다", function(t)
	for index = 1, 10 do
		local s = setup(t, index, true)
		local castle = s.workspace.ArrowWorld["Castle" .. index]
		local before = {}
		local hides = Toys.hides(s.client, index)
		for _, part in partsOf(castle) do
			-- 큰 지붕과 큰 나무는 장치(CastleToy)가 똑같은 것을 대신 세우고 감춰 둔다. 성을 떠나면 본래의 것이 다시 보여야 한다.
			local lent = index == 3 and string.sub(part.Name, 1, 5) == "Onion"
				or index == 5 and (part.Name == "GiantTrunk" or part.Name == "Canopy")
				or hides(part)
			before[part] = if lent then 0 else part.Transparency
		end
		s.sim:run(0.1)
		local pieces = 0
		s.Rubble.broke:Connect(function(kind, _stage, _point, amount)
			if kind == "collapse" then
				pieces = amount
			end
		end)
		s.StageView.collapse(index)
		t.ok(pieces > 50 and pieces <= 96, index .. "번 성의 덩이 " .. pieces)
		s.sim:run(2)
		for _, part in partsOf(castle) do
			if part:GetAttribute("Detail") and part.Transparency < 1 then
				t.ok(false, index .. "번에 남은 장식: " .. part.Name)
			end
		end
		s.Rubble.release(index)
		s.stand(if index > 5 then 1 else 10)
		s.sim:run(0.3)
		local wrong = 0
		for part, clear in before do
			wrong += if part.Transparency ~= clear and part.Name ~= "Wall" and part.Name ~= "Lintel" and part.Name ~= "Merlon" then 1 else 0
		end
		t.eq(wrong, 0, index .. "번 성이 처음 모습으로 돌아왔다")
		s.client.world.running = false
	end
end)

test("벽 칸이 떨어지면 거기 붙은 장식도 사라지고 벽 속이 보인다", function(t)
	local s = setup(t, 2, true)
	local def = s.Config.Stages[2]
	s.Rubble.ensure(2)
	local castle = s.workspace.ArrowWorld.Castle2
	local stone = castle:FindFirstChild("Stone")
	local function cells()
		local shown = 0
		for _, part in s.workspace.ArrowRubble:GetChildren() do
			shown += if part.CFrame.Position.Y > -20 then 1 else 0
		end
		return shown
	end
	local whole = cells()
	t.ok(stone.Transparency < 1, "처음에는 보인다")
	s.Rubble.strike(2, stone.CFrame.Position, Vector3.new(0, 0, -1), 4)
	t.eq(stone.Transparency, 1, "돌이 벽과 함께 떨어졌다")
	t.ok(cells() > whole, "빠진 칸보다 많은 벽 속 조각이 드러났다: " .. whole .. " → " .. cells())
	s.Rubble.strike(2, Vector3.new(s.x - def.gateW, 8, s.Layout.WALL_Z), Vector3.new(0, 0, -1), 20)
	t.ok(cells() < whole + 8 * 6, "벽 속 조각에도 한도가 있다: " .. cells())
	s.sim:run(s.Config.Wall.regrowSeconds + 12)
	t.eq(cells(), whole, "다시 쌓이면 벽 속 조각을 거둔다")
	t.ok(stone.Transparency < 1, "돌도 돌아왔다")
end)

test("보스: 모두 눈썹과 눈이 있고 51파트까지, 갑옷이 얼굴을 가리지 않는다", function(t)
	local s = setup(t, 1, true)
	for number = 1, 10 do
		local model, _, rig = s.BossBuilder.build(number, false)
		local h = s.Config.Stages[number].bossH
		local parts = partsOf(model)
		t.ok(#parts <= 51, number .. "번 보스 파트 " .. #parts)
		t.eq(#rig.armor, s.Config.Stages[number].armorCells, number .. "번 갑옷 수")
		t.ok(#rig.eyes >= 2, number .. "번 눈")
		local brows, eyes = 0, {}
		for _, item in rig.parts do
			brows += if item.face == "brow" then 1 else 0
			if item.face == "eye" then
				table.insert(eyes, item.cf.Position)
			end
			local p = item.cf.Position
			t.ok(math.abs(p.X) < h * 0.5 and p.Y < h * 1.25, number .. "번 " .. item.part.Name .. " 자리")
		end
		t.eq(brows, 2, number .. "번 눈썹")
		for _, plate in rig.armor do
			for _, eye in eyes do
				local inside = math.abs(plate.Position.X - eye.X) < plate.Size.X / 2
					and math.abs(plate.Position.Y - eye.Y) < plate.Size.Y / 2
				t.ok(not (inside and plate.Position.Z > eye.Z), number .. "번 갑옷이 눈을 가린다")
			end
		end
	end
end)

test("마지막 숨: 체력 26%까지는 그대로, 24%부터 숙이고 찌푸리고 눈이 흐려진다", function(t)
	local s = setup(t, 2, true)
	local function look()
		local boss = s.StageView.folder().Boss2
		return boss.Root.CFrame.LookVector.Y, boss.BrowR.CFrame.RightVector.Y
	end
	s.hit(0.26)
	s.sim:run(1)
	local lean, brow = look()
	t.near(lean, 0, 0.01, "26%에서는 숙이지 않는다")
	s.hit(0.24)
	s.sim:run(1)
	local leanNow, browNow = look()
	t.ok(math.abs(leanNow - lean) > 0.07, "앞으로 숙인다 " .. leanNow)
	t.ok(browNow - brow > 0.1, "눈썹이 더 기운다")
	local eye = s.StageView.folder().Boss2.EyeL
	local low, high, last, jump = 9, 0, nil, 0
	for _ = 1, 120 do
		s.sim:run(1 / 60)
		local bright = eye.Color.R + eye.Color.G + eye.Color.B
		low, high = math.min(low, bright), math.max(high, bright)
		jump = math.max(jump, if last then math.abs(bright - last) else 0)
		last = bright
	end
	t.ok(high - low > 0.5, "눈이 흐려졌다 돌아온다")
	t.ok(jump < (high - low) * 0.3, "껐다 켜듯 번쩍이지 않는다")
	s.ClientState.setCalm(true)
	s.sim:run(0.2)
	local first = s.StageView.folder().Boss2.Root.CFrame.RightVector
	s.sim:run(0.17)
	t.near(s.StageView.folder().Boss2.Root.CFrame.RightVector.Y, first.Y, 0.001, "움직임 줄이기: 흔들리지 않는다")
end)

test("한 발에 쓰러뜨리는 동안 보스가 앞에 서 있는 시간이 60%를 넘는다", function(t)
	for _, rate in { 1, 2, 4, 8 } do
		local s = setup(t, 3, true)
		s.sim:run(1)
		local _, _, standZ = s.Layout.bossFeet(3)
		local seen, frames = 0, 0
		local models = {}
		for _ = 1, math.floor(5 * rate) do
			s.hit(0, true)
			for _ = 1, math.floor(60 / rate) do
				s.sim:run(1 / 60)
				local boss = s.StageView.folder():FindFirstChild("Boss3")
				frames += 1
				if boss then
					models[boss] = true
					local p = boss.Root.Position
					seen += if math.abs(p.Z - standZ) < 1.5 and p.Y < 2 then 1 else 0
				end
			end
			t.eq(s.StageView.folder():FindFirstChild("Fallen"), nil, "잇달아 잡을 때는 굳지 않는다")
		end
		local count = 0
		for _ in models do
			count += 1
		end
		print(string.format("        1초에 %d발: 앞에 보이는 시간 %.0f%%, 모형 %d개", rate, seen / frames * 100, count))
		t.ok(seen / frames > 0.6, rate .. "발: " .. seen / frames)
		t.ok(count <= 2, "모형을 돌려 쓴다 " .. count)
		s.client.world.running = false
	end
end)

test("오래 버틴 보스는 굳었다가 저마다 다르게 쓰러지고, 남는 모형이 없다", function(t)
	local poses = {}
	for _, stage in { 1, 3, 4, 5 } do
		local s = setup(t, stage, true)
		s.sim:run(4)
		s.hit(0, true)
		s.sim:run(0.05)
		local fallen = s.StageView.folder():FindFirstChild("Fallen")
		t.ok(fallen, stage .. "번: 굳은 옛 보스")
		local held = fallen.Root.CFrame
		s.sim:run(0.3)
		local root = fallen.Root.CFrame
		t.ok(
			(root.Position - held.Position).Magnitude
					+ (root.UpVector - held.UpVector).Magnitude
					+ (root.LookVector - held.LookVector).Magnitude
				> 0.2,
			stage .. "번이 쓰러진다"
		)
		table.insert(poses, root.UpVector + root.LookVector * 0.5)
		s.sim:run(1.2)
		t.eq(s.StageView.folder():FindFirstChild("Fallen"), nil, "터지고 사라진다")
		local _, _, z = s.Layout.bossFeet(stage)
		t.near(s.StageView.folder()["Boss" .. stage].Root.Position.Z, z, 1.5, "새 보스가 나와 섰다")
		s.client.world.running = false
	end
	for a = 1, #poses do
		for b = a + 1, #poses do
			t.ok((poses[a] - poses[b]).Magnitude > 0.1, "쓰러지는 모습이 다르다")
		end
	end
end)

test("섬은 살아 있다: 파트 60까지, 깃발이 물결치고, 멀거나 움직임을 줄이면 멈춘다", function(t)
	local s = setup(t, 1, true)
	local folder = s.Life.folder()
	local all = partsOf(folder)
	t.ok(#all <= s.Life.MAX_PARTS, "파트 " .. #all)
	for _, part in all do
		t.ok(not part.CanCollide and not part.CanQuery and not part.CanTouch, "부딪히지 않는다")
	end
	local function shape(name)
		local out = {}
		for _, part in folder:GetChildren() do
			if part.Name == name then
				table.insert(out, part.CFrame)
			end
		end
		return out
	end
	local function moved(name, seconds)
		local from = shape(name)
		s.sim:run(seconds)
		for n, cf in shape(name) do
			if cf ~= from[n] then
				return true
			end
		end
		return false
	end
	s.sim:run(0.5)
	t.ok(shape("FlagStrip")[1].Position.Y > 0, "가까운 성의 깃발")
	t.ok(moved("FlagStrip", 0.2), "물결친다")
	s.ClientState.setCalm(true)
	s.sim:run(0.5)
	t.ok(not moved("FlagStrip", 0.6) and not moved("Sheep", 0.6) and not moved("Cloud", 0.6), "움직임 줄이기")
	s.ClientState.setCalm(false)
	s.stand(8)
	s.sim:run(0.5)
	t.ok(not moved("FlagStrip", 0.5) and not moved("Sheep", 0.5) and not moved("Sail", 0.5), "먼 것은 멈춘다")
	t.eq(s.workspace.ArrowWorld.Castle1.Flag.LocalTransparencyModifier, 0, "멀어진 깃발은 서버 것이 다시 보인다")
end)

test("새 떼는 40초에 한 번 지나가고, 성이 무너지면 놀라 날아오른다", function(t)
	local s = setup(t, 3, true)
	local function birds()
		local up = 0
		for _, part in s.Life.folder():GetChildren() do
			up += if part.Name == "Wing" and part.CFrame.Position.Y > 0 then 1 else 0
		end
		return up
	end
	t.eq(birds(), 0, "처음에는 쉰다")
	s.sim:run(9)
	t.eq(birds(), 16, "여덟 마리가 지나간다")
	s.sim:run(12)
	t.eq(birds(), 0, "지나갔다")
	s.StageView.collapse(3)
	s.sim:run(0.3)
	t.eq(birds(), 16, "놀라 날아오른다")
	local def = s.Config.Stages[3]
	for _, part in s.Life.folder():GetChildren() do
		if part.Name == "Wing" then
			t.ok(
				part.CFrame.Position.Y > def.wallH and part.CFrame.Position.Z < s.Layout.WALL_Z,
				"쏘는 선과 보스를 가리지 않는다"
			)
		end
	end
	s.sim:run(6)
	t.eq(birds(), 0, "흩어졌다")
end)
