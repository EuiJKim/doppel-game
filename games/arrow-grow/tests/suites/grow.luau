-- 자라는 모습의 시험: 빛의 단계마다 달라지는 활과 몸(Gear, BowPose), 깊은 성의 보스 여섯(BossGarb),
-- 환생을 거듭할수록 커지는 부서짐(Might, Rubble), 환생한 뒤의 금 간 첫 성문(StageView).

local process = require("@lune/process")

local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local Toys = require("../harness/Toys")

local R = Sim.R
local Vector3, CFrame, Enum = R.Vector3, R.CFrame, R.Enum
local test = Check.test

Check.group("그림: 자라는 모습")

local function setup(t, stage, options)
	options = options or {}
	local sim = t.sim()
	local server = sim.engine:createWorld("server", sim.placeBytes)
	sim.server = server
	sim.engine:requirePath(server, "ServerScriptService.Server.WorldBuilder").build()
	sim.engine:requirePath(server, "ServerScriptService.Server.BowTool").start()
	local client = sim:addClient({ scripts = false, position = Vector3.new(0, 3, 0), touch = options.touch })
	local s = { sim = sim, client = client, stage = stage }
	for _, name in
		{ "ArrowFx", "StageView", "ClientState", "Rubble", "DebrisPool", "Aura", "Gear", "BowPose", "Might", "BossBuilder", "BossGarb" }
	do
		s[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	for _, name in { "Config", "Layout", "Formulas", "Rules", "Theme", "Skills" } do
		s[name] = client:require("ReplicatedStorage.Shared." .. name)
	end
	s.workspace = client.world.dm:GetService("Workspace")
	local torso = R.Instance.new("Part")
	torso.Name = "UpperTorso"
	torso.Size = Vector3.new(2, 1.9, 1)
	torso.Parent = client.character
	s.torso = torso
	function s.stand(at)
		client:moveTo(s.Layout.stageX(at), 8)
		s.workspace.CurrentCamera.CFrame =
			CFrame.lookAt(Vector3.new(s.Layout.stageX(at) + 5, 9, 24), Vector3.new(s.Layout.stageX(at), 12, s.Layout.WALL_Z))
	end
	s.stand(stage)
	local gates, gateHp, bossHp, golden = {}, {}, {}, {}
	for i, def in s.Config.Stages do
		gates[i] = not options.gate
		gateHp[i], bossHp[i], golden[i] = def.gateHp, def.bossHp, 0
	end
	s.Rules.gateCrack = function(_profile, number)
		return if number == stage then 3 else 1
	end
	s.state = {
		profile = { equipped = stage, gates = gates, skin = "default", rebirths = options.rebirths or 0 },
		session = { gateHp = gateHp, bossHp = bossHp, goldenEnd = golden, charge = 0, stormEnd = 0, deep = 10 },
	}
	s.ClientState.set(s.state)
	s.StageView.start()
	s.ArrowFx.start()
	s.Aura.start()
	s.BowPose.start()
	s.Gear.start()
	client.world.running = true
	sim:run(0.5)
	return s
end

local function gearOf(character)
	local folder = character:FindFirstChild("ArrowGear")
	return if folder then folder:GetChildren() else {}
end

-- 활과 함께 덧붙은 것 모두(활 끝 장식까지)
local function added(s, character)
	local crests = 0
	for _, item in character:FindFirstChildOfClass("Tool"):GetDescendants() do
		if item.Name == "CrestTip" or item.Name == "BowCloth" then
			crests += 1
		end
	end
	local prints = 0
	for _, item in s.Aura.folder():GetChildren() do
		prints += if item.Name == "Footprint" then 1 else 0
	end
	local worn = #gearOf(character) + prints
	return worn + crests
end

test(
	"빛의 단계가 오르면 활과 몸이 자란다: 파트 14개 안, 부딪히지 않고, 아바타의 것은 그대로다",
	function(t)
		local s = setup(t, 5)
		local character = s.client.character
		local shirt = R.Instance.new("Part")
		shirt.Name = "MyHat"
		shirt.Parent = character
		local looks, last, long, thick = {}, 0, 0, 0
		for level = 1, 12 do
			s.Aura.set(level, true)
			s.sim:run(0.8)
			local parts = gearOf(character)
			local count = added(s, character)
			t.ok(count <= s.Gear.PARTS, level .. "단계 파트 " .. count)
			t.ok(count >= last, level .. "단계가 앞 단계보다 줄지 않는다: " .. count .. " < " .. last)
			last = count
			local sign = {}
			for _, part in parts do
				t.eq(part.CanCollide or part.CanQuery or part.CanTouch, false, part.Name .. " 은 부딪히지 않는다")
				t.ok(part.Massless, part.Name .. " 은 몸을 무겁게 하지 않는다")
				local _, _, z = (part:FindFirstChildOfClass("Weld").C0).Position.X, 0, part:FindFirstChildOfClass("Weld").C0.Position.Z
				t.ok(z >= 0, part.Name .. " 은 앞을 가리지 않는다")
				table.insert(sign, part.Name .. tostring(part.Size) .. tostring(part.Color))
			end
			local limb = character:FindFirstChildOfClass("Tool").UpperLimb
			t.ok(limb.Size.Y >= long and limb.Size.X >= thick, "활이 줄지 않는다")
			long, thick = limb.Size.Y, limb.Size.X
			table.insert(sign, tostring(limb.Color) .. limb.Material.Name .. count)
			local look = table.concat(sign, "|")
			t.ok(not looks[look], level .. "단계의 모습이 새롭다")
			looks[look] = true
			t.eq(shirt.Parent, character, "입은 옷은 그대로 있다")
		end
		t.eq(last, s.Gear.PARTS, "끝 단계는 상한을 꽉 채운다")
		t.eq(s.Gear.bow(1).material, Enum.Material.Wood, "처음은 나무 활")
		t.eq(s.Gear.bow(12).name, "별", "끝은 별 활")
		-- 단계가 내려가도 남는 것이 없다.
		s.Aura.set(1, true)
		s.sim:run(0.8)
		t.eq(added(s, character), 0, "1단계는 아무것도 안 붙는다")
		t.ok(math.abs(character:FindFirstChildOfClass("Tool").UpperLimb.Size.X - 0.26) < 0.01, "활도 나무 활로 돌아온다")
	end
)

test(
	"걸으면 발자국이 남고 스러진다. 도감의 재질 활을 들면 색은 도감을 따르고 모양은 자란다",
	function(t)
		local s = setup(t, 5)
		s.Aura.set(12, true)
		s.sim:run(0.8)
		local function prints()
			local n = 0
			for _, item in s.Aura.folder():GetChildren() do
				if item.Name == "Footprint" and item.CFrame.Position.Y > -30 then
					n += 1
				end
			end
			return n
		end
		t.eq(prints(), 0, "서 있으면 없다")
		local x = s.Layout.stageX(5)
		for step = 1, 12 do
			s.client:moveTo(x + step * 1.2, 8)
			s.sim:run(0.07)
		end
		t.ok(prints() >= 2 and prints() <= 3, "발자국 " .. prints())
		s.sim:run(1.6)
		t.eq(prints(), 0, "스러진다")

		local tool = s.client.character:FindFirstChildOfClass("Tool")
		local before = tool.UpperLimb.Color
		-- 재질 활을 든 동안에는 여기서 색을 입히지 않는다: 다른 색을 칠해 두어도 그대로 남는다.
		s.client.world.dm:GetService("Players").LocalPlayer:SetAttribute("BowFinish", 3)
		s.sim:run(0.6)
		tool.UpperLimb.Color = s.Theme.finishes[3].base
		before = tool.UpperLimb.Color
		s.sim:run(0.6)
		t.eq(tool.UpperLimb.Color, before, "색은 이 파일이 아니라 RareFx 가 바꾼다")
		t.ok(tool.UpperLimb.Size.X > 0.45, "굵기는 별 활 그대로")
	end
)

test("남에게도 보인다: 옆 사람의 단계대로 입고, 몇 사람까지만 그린다", function(t)
	local s = setup(t, 5)
	local other = s.sim:addClient({ scripts = false, position = Vector3.new(s.Layout.stageX(5) + 9, 3, 8) })
	s.sim:run(0.5)
	local seen
	for _, player in s.client.world.dm:GetService("Players"):GetChildren() do
		if player:IsA("Player") and player.UserId == other.userId then
			seen = player
		end
	end
	t.ok(seen and seen.Character, "친구가 보인다")
	local torso = R.Instance.new("Part")
	torso.Name = "UpperTorso"
	torso.Size = Vector3.new(2, 1.9, 1)
	torso.Parent = seen.Character
	seen:SetAttribute("LightLevel", 12)
	s.sim:run(1)
	t.ok(#gearOf(seen.Character) >= 8, "친구의 날개와 망토 " .. #gearOf(seen.Character))
	t.eq(#gearOf(s.client.character), 0, "나는 1단계 그대로")
	seen:SetAttribute("LightLevel", 1)
	s.sim:run(1)
	t.eq(#gearOf(seen.Character), 0, "단계가 바뀌면 바로 바뀐다")
end)

-- 시작 화면에서 보스 몸(키의 0.1~1.05배, 폭 0.7배)의 몇 %가 내 몸과 덧붙인 것에 가려지는가. 활은 늘 들고 있으므로 같이 센다.
local function hidden(s)
	local stage = s.stage
	local def = s.Formulas.stageDef(stage)
	local startX, startZ = s.Layout.startPoint(stage)
	local eyeY, eyeZ = s.Layout.startCamera(startZ, s.Layout.startPitch(stage))
	local eye = Vector3.new(startX, eyeY, eyeZ)
	local base = CFrame.new(startX, 3, startZ)
	s.torso.CFrame = base
	local tool = s.client.character:FindFirstChildOfClass("Tool")
	tool.Handle.CFrame = base * CFrame.new(1.45, 0.6, -2)
	local blocks = {
		{ cf = base, half = Vector3.new(1.95, 1, 0.5) }, -- 몸통과 두 팔
		{ cf = base * CFrame.new(0, 1.6, 0), half = Vector3.one * 0.6 },
		{ cf = base * CFrame.new(1.45, 0.6, -0.8), half = Vector3.new(0.45, 0.45, 1) }, -- 활을 든 팔
		{ cf = base * CFrame.new(0, -2, 0), half = Vector3.new(1, 1, 0.5) },
	}
	for _, weld in s.client.character:GetDescendants() do
		if weld:IsA("Weld") and weld.Part1 and weld.Part1.Transparency < 1 then
			table.insert(blocks, {
				cf = weld.Part0.CFrame * weld.C0,
				half = weld.Part1.Size / 2,
				round = weld.Part1:FindFirstChildOfClass("SpecialMesh") ~= nil,
			})
		end
	end
	local _, _, z = s.Layout.bossFeet(stage)
	local hits, total = 0, 0
	for row = 0, 40 do
		for column = -20, 20 do
			local target = Vector3.new(startX + column / 20 * def.bossH * 0.35, def.bossH * (0.1 + 0.95 * row / 40), z)
			total += 1
			for _, block in blocks do
				local from = block.cf:PointToObjectSpace(eye)
				local way = block.cf:VectorToObjectSpace(target - eye)
				if block.round then
					-- 공 모양은 반지름 1의 공으로 눌러서 잰다.
					local o, d = from / block.half, way / block.half
					local near = math.clamp(-o:Dot(d) / d:Dot(d), 0, 1)
					if (o + d * near).Magnitude <= 1 then
						hits += 1
						break
					end
					continue
				end
				local low, high = 0, 1
				for _, axis in { "X", "Y", "Z" } do
					local a = (-block.half[axis] - from[axis]) / way[axis]
					local b = (block.half[axis] - from[axis]) / way[axis]
					low, high = math.max(low, math.min(a, b)), math.min(high, math.max(a, b))
				end
				if low <= high then
					hits += 1
					break
				end
			end
		end
	end
	return hits / total * 100
end

test("자란 모습이 보스를 더 가리지 않는다(5%p 안)", function(t)
	for _, stage in { 1, 5, 10 } do
		local s = setup(t, stage)
		s.client:moveTo(s.Layout.startPoint(stage))
		s.Aura.set(1, true)
		s.sim:run(0.8)
		local plain = hidden(s)
		local most = 0
		for _, level in { 4, 8, 9, 11, 12 } do
			s.Aura.set(level, true)
			s.sim:run(0.8)
			local now = hidden(s)
			if process.env.ARROW_COVER then
				print("", stage, level, now - plain)
			end
			most = math.max(most, now)
		end
		print(string.format("        %d번 성: 가림 %.1f%% -> 가장 많을 때 %.1f%%", stage, plain, most))
		t.ok(most - plain <= 5, string.format("%d번 성에서 %.1f%%p 더 가린다", stage, most - plain))
	end
end)

test("깊은 성의 보스 여섯은 윤곽이 다르고, 얼굴을 가리지 않고, 파트가 크게 늘지 않는다", function(t)
	local s = setup(t, 5)
	local function outline(number)
		-- 앞에서 본 윤곽을 칸에 찍는다(H 의 1/20 칸).
		local _, _, rig = s.BossBuilder.build(number, false)
		local H = s.Formulas.stageDef(number).bossH
		local cells, parts = {}, 0
		local eyes, widest, highest = {}, 0, 0
		for _, item in rig.parts do
			parts += 1
			local cf, size = item.cf, item.part.Size
			if string.find(item.part.Name, "Eye") then
				table.insert(eyes, cf.Position)
			end
			for a = -3, 3 do
				for b = -3, 3 do
					local p = cf * Vector3.new(a / 6 * size.X, b / 6 * size.Y, 0)
					widest, highest = math.max(widest, math.abs(p.X) / H), math.max(highest, p.Y / H)
					cells[math.floor(p.X / H * 20) .. "," .. math.floor(p.Y / H * 20)] = true
				end
			end
		end
		for _, item in rig.parts do
			local name = item.part.Name
			for _, garb in s.BossGarb.All do
				for _, spec in garb.specs do
					if spec.n == name then
						for _, eye in eyes do
							local d = item.cf:PointToObjectSpace(Vector3.new(eye.X, eye.Y, item.cf.Position.Z))
							local front = item.cf.Position.Z > eye.Z
							t.ok(
								not front or math.abs(d.X) > item.part.Size.X / 2 or math.abs(d.Y) > item.part.Size.Y / 2,
								number .. "번 보스의 " .. name .. " 이 눈을 가린다"
							)
						end
					end
				end
			end
		end
		return cells, parts, widest, highest
	end
	local _, plain = outline(5)
	local all = {}
	for _, number in { 21, 69, 37, 85, 53, 101 } do
		local cells, parts, widest, highest = outline(number)
		t.ok(parts <= plain + s.BossGarb.MORE, number .. "번 보스 파트 " .. parts .. " (5번은 " .. plain .. ")")
		t.ok(widest < 0.95 and highest < 1.5, string.format("%d번 보스의 크기 %.2f, %.2f", number, widest, highest))
		for other, theirs in all do
			local same, either = 0, 0
			for key in cells do
				either += 1
				same += if theirs[key] then 1 else 0
			end
			for key in theirs do
				either += if cells[key] then 0 else 1
			end
			t.ok(same / either < 0.8, string.format("%d번과 %d번의 윤곽이 %.0f%% 겹친다", number, other, same / either * 100))
		end
		all[number] = cells
	end
end)

test("깊은 성의 얼굴: 같은 재질에서도, 같은 몸통에서도, 잇달은 성에서도 되풀이되지 않는다", function(t)
	local s = setup(t, 5)
	local function face(number)
		local body, finish = s.Formulas.look(number)
		return s.BossGarb.faceOf(finish, body), body, finish
	end
	local pairsSeen = {}
	for number = 21, 116 do
		local now, body, finish = face(number)
		if body > 10 then
			continue -- 11~20번의 새 보스는 제 얼굴을 지킨다(beyond)
		end
		t.ok(body == 10 or now ~= face(number + 1), number .. "번과 다음 성의 얼굴이 다르다")
		for _, key in { "몸" .. body .. "/" .. now, "재질" .. finish .. "/" .. now } do
			t.ok(not pairsSeen[key], number .. "번: " .. key .. " 이 또 나왔다")
			pairsSeen[key] = true
		end
		local _, _, rig = s.BossBuilder.build(number, false)
		local plain = select(3, s.BossBuilder.build(body, false))
		t.ok(#rig.parts <= #plain.parts + s.BossGarb.MORE, number .. "번 파트 " .. #rig.parts .. " / " .. #plain.parts)
		local eyes = 0
		for _, item in rig.parts do
			t.ok(not string.find(item.part.Name, "Beard") and item.part.Name ~= "Nose", number .. "번에 옛 얼굴이 남았다")
			if string.find(item.part.Name, "^Eye") then
				eyes += 1
				for _, plate in rig.armor do
					local d = plate.CFrame:PointToObjectSpace(item.part.CFrame.Position)
					t.ok(
						math.abs(d.X) > plate.Size.X / 2 or math.abs(d.Y) > plate.Size.Y / 2,
						number .. "번의 갑옷이 눈을 가린다"
					)
				end
			end
		end
		t.ok(eyes >= 1, number .. "번에 눈이 있다")
	end
end)

local function standing(s)
	return (s.Rubble.count(s.stage))
end

test(
	"환생을 거듭할수록 큰 한 방이 커진다: 줄째 날아가고 탑이 넘어진다. 파편 수의 한도는 그대로다",
	function(t)
		local gone, falling = {}, {}
		for index, rebirths in { 0, 10, 20, 40, 80 } do
			local s = setup(t, 8, { rebirths = rebirths })
			t.eq(s.Might.levelAt(rebirths), index - 1, "환생 " .. rebirths .. "번의 단계")
			local before = standing(s)
			local point = s.StageView.aimPoint(8, 0)
			local pool = #s.workspace.ArrowRubble:GetChildren()
			s.Rubble.strike(8, point, Vector3.new(0, 0, -1), s.Config.Wall.finaleCells)
			local most = s.DebrisPool.active()
			gone[index] = before - standing(s)
			s.sim:run(0.1)
			if rebirths == 80 then
				-- 칸이 다 날아간 벽 뒤에 네모난 판이 남지 않는다.
				for _, part in s.workspace.ArrowRubble:GetChildren() do
					local at, size = part.CFrame.Position, part.Size
					local flat = math.abs(part.CFrame.YVector.Y) > 0.98 or math.abs(part.CFrame.XVector.Y) > 0.98
					if flat and at.Y > -30 and math.abs(at.X - s.Layout.stageX(8)) < 36 then
						t.ok(at.Y + size.Y / 2 < 30, string.format("높이 %.0f 에 판이 남았다", at.Y + size.Y / 2))
					end
				end
			end
			falling[index] = #s.workspace.ArrowRubble:GetChildren() - pool
			s.sim:run(0.5)
			t.ok(most <= s.Config.Draw.desktop.debris, "파편 " .. most)
			t.ok(index == 1 or gone[index] >= gone[index - 1], "앞 단계보다 많이 무너진다: " .. gone[index])
			t.ok(s.Rubble.isRuined(8) == false, "성은 아직 서 있다")
			-- 다 돌아온다: 벽도 탑도.
			s.sim:run(45)
			t.eq(standing(s), before, "벽이 다시 찬다")
			for _, item in s.workspace.ArrowWorld.Castle8:GetChildren() do
				if item.Name == "Tower" then
					t.eq(item.Transparency, 0, "탑이 돌아왔다")
				end
			end
		end
		print("        무너진 칸 " .. table.concat(gone, ", "))
		t.ok(gone[2] > gone[1], "10번부터 한 줄이 통째로 날아간다")
		t.ok(gone[4] > gone[2], "40번에는 두 줄")
		t.ok(gone[5] >= 38, "80번에는 벽 전체")
	end
)

test(
	"넘어진 탑: 성을 떠나거나 성이 무너져도 서버의 탑을 그대로 돌려놓는다. 움직임을 줄이면 넘어지지 않는다",
	function(t)
		local s = setup(t, 8, { rebirths = 80 })
		local castle = s.workspace.ArrowWorld.Castle8
		local was = {}
		for _, item in castle:GetDescendants() do
			if item:IsA("BasePart") then
				was[item] = item.Transparency
			end
		end
		s.Rubble.release(8)
		s.Rubble.ensure(8)
		s.ClientState.setCalm(true)
		s.Rubble.strike(8, s.StageView.aimPoint(8, 0), Vector3.new(0, 0, -1), 5)
		t.eq(castle:FindFirstChild("Tower").Transparency, 0, "움직임을 줄이면 탑은 서 있다")
		t.ok(standing(s) < 5, "벽은 그래도 무너진다")
		s.ClientState.setCalm(false)
		s.Rubble.release(8)
		local clear, hides = {}, Toys.hides(s.client, 8)
		for item in was do
			-- 장치가 감춘 횃불은 성이 무너지면 본래 모습으로 돌아온다
			clear[item] = if hides(item) then 0 else item.Transparency
		end
		s.Rubble.ensure(8)
		t.ok(s.Rubble.topple(8, 1), "오른쪽 탑이 넘어진다")
		t.ok(s.Rubble.topple(8, 1), "이미 넘어졌으면 왼쪽")
		t.eq(s.Rubble.topple(8, 1), false, "둘 다 넘어졌다")
		s.sim:run(0.8)
		local tower = castle:FindFirstChild("Tower")
		t.eq(tower.Transparency, 1, "서버의 탑은 숨었다")
		s.Rubble.collapse(8)
		s.sim:run(2)
		s.Rubble.release(8)
		for item, value in clear do
			if item.Transparency ~= value then
				t.eq(item.Transparency, value, item.Name .. " 이 돌아왔다")
			end
		end
		t.eq(tower.Transparency, 0, "탑이 보인다")
		for _, part in s.workspace.ArrowRubble:GetChildren() do
			assert(part.CFrame.Position.Y < -30 or math.abs(part.CFrame.Position.X - s.Layout.stageX(8)) > 60, "남은 조각이 없다")
		end
	end
)

test("환생한 뒤의 첫 성문은 금이 가 있고, 금은 칸과 함께 사라진다", function(t)
	for _, rebirths in { 0, 2 } do
		local s = setup(t, 6, { rebirths = rebirths, gate = true })
		local function cracks()
			local n = 0
			for _, item in s.StageView.folder():GetDescendants() do
				if item.Name == "Weak" then
					n += 1
				end
			end
			return n
		end
		if rebirths == 0 then
			t.eq(cracks(), 0, "처음 하는 사람의 문은 멀쩡하다")
		else
			t.ok(cracks() >= 12, "금 " .. cracks())
			s.state.profile.gates[6] = true
			s.ClientState.set(s.state)
			s.sim:run(0.2)
			t.eq(cracks(), 0, "문이 없어지면 금도 없다")
		end
	end
end)
