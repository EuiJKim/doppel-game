-- 꾸미기 상점의 그림(ShopFx): 파트 수, 벗으면 흔적이 없는가, 놀이로 얻은 모습이 그대로인가, 남에게 보이는가,
-- 움직임 줄이기, 보스를 가리는 정도.

local Check = require("../harness/Check")
local Sim = require("../harness/Sim")

local R = Sim.R
local Vector3, CFrame, Color3 = R.Vector3, R.CFrame, R.Color3
local test = Check.test

Check.group("그림: 꾸미기")

local WEAR = {
	{ "LookBow", "bow_wing" },
	{ "LookBow", "bow_moon" },
	{ "LookCape", "cape_wave" },
	{ "LookCape", "cape_star" },
	{ "LookStand", "10r3,7r2,4r1" },
	{ "LookFloor", "floor_petal" },
}
local NAMES = { "LookBow", "LookCape", "LookStand", "LookFloor", "LookBlast" }

local function setup(t, stage, options)
	options = options or {}
	local sim = t.sim()
	local server = sim.engine:createWorld("server", sim.placeBytes)
	sim.server = server
	sim.engine:requirePath(server, "ServerScriptService.Server.WorldBuilder").build()
	sim.engine:requirePath(server, "ServerScriptService.Server.BowTool").start()
	local client = sim:addClient({ scripts = false, position = Vector3.new(0, 3, 0), touch = options.touch })
	local s = { sim = sim, client = client, stage = stage }
	for _, name in { "ClientState", "Aura", "Gear", "BowPose", "Look", "ShopFx", "RareFx" } do
		s[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	for _, name in { "Config", "Layout", "Formulas", "Theme" } do
		s[name] = client:require("ReplicatedStorage.Shared." .. name)
	end
	s.workspace = client.world.dm:GetService("Workspace")
	function s.torso(character)
		local torso = R.Instance.new("Part")
		torso.Name = "UpperTorso"
		torso.Size = Vector3.new(2, 1.9, 1)
		torso.Parent = character
		return torso
	end
	s.body = s.torso(client.character)
	s.x = s.Layout.stageX(stage)
	client:moveTo(s.x, 8)
	s.workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(s.x, 9, 24), Vector3.new(s.x, 12, s.Layout.WALL_Z))
	s.ClientState.set({
		profile = {
			equipped = stage,
			gates = {},
			skin = "default",
			rebirths = options.rebirths or 0,
			best = stage,
			shop = {},
			codex = { arrows = {}, bosses = {}, rare = {}, wear = {} },
		},
		session = { gateHp = {}, bossHp = {}, goldenEnd = {}, charge = 0, stormEnd = 0, deep = 10 },
	})
	s.me = client.world.dm:GetService("Players").LocalPlayer
	function s.wear(name, value)
		s.me:SetAttribute(name, value)
	end
	function s.bare()
		for _, name in NAMES do
			s.me:SetAttribute(name, nil)
		end
	end
	s.Aura.start()
	s.BowPose.start()
	s.Gear.start()
	s.Look.start()
	s.ShopFx.start()
	client.world.running = true
	sim:run(0.5)
	return s
end

local ADDED = { CrestTip = true, BowCloth = true, Trophy = true, Footprint = true }
local function partsOf(s, character)
	local folder = character:FindFirstChild("ArrowGear")
	local count = if folder then #folder:GetChildren() else 0
	for _, root in { character, s.Aura.folder() } do
		for _, item in root:GetDescendants() do
			if item:IsA("BasePart") and ADDED[item.Name] then
				count += 1
			end
		end
	end
	return count
end

local function shopThings(s)
	local beams, others = {}, 0
	for _, item in s.workspace:GetDescendants() do
		if item.Name == "ShopBeam" then
			table.insert(beams, item)
		elseif item.Name == "ShopA" or item.Name == "ShopB" or item.Name == "Trophy" then
			others += 1
		end
	end
	return beams, others
end

-- 놀이로 얻은 모습: 활대, 금띠, 활 끝 장식, 어깨와 날개의 색과 크기
local KEPT = { UpperLimb = true, LowerLimb = true, UpperTip = true, LowerTip = true, Handle = true }
for _, name in { "Band", "CrestTip", "BowCloth", "Shoulder", "Wing", "Nocked" } do
	KEPT[name] = true
end
local function earned(character)
	local list = {}
	for _, item in character:GetDescendants() do
		if item:IsA("BasePart") and KEPT[item.Name] then
			table.insert(list, item.Name .. tostring(item.Size) .. tostring(item.Color) .. item.Material.Name .. item.Transparency)
		end
	end
	table.sort(list)
	return table.concat(list, "|")
end

test("모든 단계에서 무엇을 입어도 파트 14개 안이고, 놀이로 얻은 모습은 그대로다", function(t)
	local s = setup(t, 5, { rebirths = 5 })
	local character = s.client.character
	for level = 1, 12 do
		s.Aura.set(level, true)
		s.bare()
		s.sim:run(0.8)
		local before, plain = earned(character), partsOf(s, character)
		for _, item in WEAR do
			s.bare()
			s.wear(item[1], item[2])
			s.sim:run(0.8)
			local beams = shopThings(s)
			t.ok(#beams > 0, level .. "단계에서 " .. item[2] .. " 이 보인다")
			t.ok(partsOf(s, character) <= s.Gear.PARTS, level .. "단계 " .. item[2] .. " 파트 " .. partsOf(s, character))
			t.ok(earned(character) == before, level .. "단계 " .. item[2] .. " 이 얻은 모습을 바꾸지 않는다")
		end
		for _, pick in { { 1, 3, 5, 6 }, { 2, 4, 5, 6 } } do
			s.bare()
			for _, index in pick do
				s.wear(WEAR[index][1], WEAR[index][2])
			end
			s.sim:run(0.8)
			t.ok(partsOf(s, character) <= s.Gear.PARTS, level .. "단계 다 입으면 파트 " .. partsOf(s, character))
			t.ok(earned(character) == before, level .. "단계 다 입어도 얻은 모습은 그대로")
		end
		s.bare()
		s.sim:run(0.8)
		local beams, others = shopThings(s)
		t.eq({ #beams, others, partsOf(s, character) }, { 0, 0, plain }, level .. "단계에서 벗으면 남는 것이 없다")
	end
end)

test("10초 입어 보기가 끝나면 남는 조각이 하나도 없다", function(t)
	local s = setup(t, 5)
	s.Aura.set(2, true)
	s.sim:run(0.8)
	local character = s.client.character
	local look, count = earned(character), #character:GetDescendants()
	for _, id in { "bow_wing", "bow_moon", "cape_wave", "cape_star", "floor_petal", "stand" } do
		t.eq(s.Look.try(id), true, id .. " 을 입어 본다")
		s.sim:run(1)
		t.ok(#(shopThings(s)) > 0, id .. " 이 보인다")
		s.sim:run(9.8)
		local beams, others = shopThings(s)
		t.eq({ #beams, others }, { 0, 0 }, id .. " 이 끝나면 깨끗하다")
		t.eq(#character:GetDescendants(), count, id .. " 뒤 몸에 달린 것의 수")
		t.ok(earned(character) == look, id .. " 뒤의 모습")
	end
end)

test("남에게도 보이고, 활은 그 사람의 재질 색을 입는다. 휴대전화는 남을 둘까지만 그린다", function(t)
	for _, touch in { false, true } do
		local s = setup(t, 5, { touch = touch })
		for index = 1, 3 do
			s.sim:addClient({ scripts = false, position = Vector3.new(s.x + 6 * index, 3, 8) })
		end
		s.sim:run(0.5)
		local shown, first = 0, nil
		local friends = {}
		for _, player in s.client.world.dm:GetService("Players"):GetChildren() do
			if player:IsA("Player") and player.UserId ~= s.client.userId then
				s.torso(player.Character)
				player:SetAttribute("LightLevel", 8)
				player:SetAttribute("LookBow", "bow_moon")
				player:SetAttribute("LookCape", "cape_wave")
				table.insert(friends, player)
			end
		end
		s.sim:run(1)
		for _, player in friends do
			local found = false
			for _, item in player.Character:GetDescendants() do
				if item.Name == "ShopBeam" and item.Parent.Name == "Handle" then
					found, first = true, first or { item, player }
				end
			end
			shown += if found then 1 else 0
		end
		t.eq(shown, if touch then 2 else 3, "그린 사람 수")
		local limb = first[2].Character:FindFirstChildOfClass("Tool").UpperLimb
		limb.Color = Color3.fromRGB(12, 34, 56)
		first[2]:SetAttribute("BowFinish", 3)
		limb.Color = Color3.fromRGB(12, 34, 56)
		s.sim:run(0.6)
		local same = false
		for _, beam in first[2].Character:FindFirstChildOfClass("Tool").Handle:GetChildren() do
			if beam.Name == "ShopBeam" then
				local keys = beam.Color.Keypoints
				same = same or keys[#keys].Value == limb.Color
			end
		end
		t.ok(same, "초승달은 활대의 색을 따라간다")
		for _, player in friends do
			player:SetAttribute("LookBow", nil)
			player:SetAttribute("LookCape", nil)
		end
		s.sim:run(1)
		t.eq(#(shopThings(s)), 0, "벗으면 사라진다")
	end
end)

test("불꽃: 받은 색만 쓰고, 한 번 퍼졌다 사라지고, 1초에 세 번을 넘지 않는다", function(t)
	local s = setup(t, 5)
	local outer, inner = Color3.fromRGB(10, 200, 90), Color3.fromRGB(200, 255, 220)
	local at = Vector3.new(s.x, 12, s.Layout.WALL_Z + 2)
	for _, id in { "blast_flower", "blast_star" } do
		s.sim:run(1)
		s.ShopFx.blast(at, id, outer, inner, 30)
		local last, rises = -1, 0
		for _ = 1, 50 do
			local beams = shopThings(s)
			if #beams == 0 then
				break
			end
			for _, beam in beams do
				for _, key in beam.Color.Keypoints do
					t.ok(key.Value == outer or key.Value == inner, "받은 색")
				end
				local p = beam.Attachment1.CFrame.Position
				t.ok((p - at).Magnitude <= 30 * 0.7 + 7, "크기 안에서 퍼진다")
			end
			local clear = beams[1].Transparency.Keypoints[1].Value
			rises += if last >= 0 and clear < last - 1e-4 then 1 else 0
			last = clear
			s.sim:run(1 / 30)
		end
		t.eq(rises, 0, id .. " 은 다시 밝아지지 않는다")
		t.eq(#(shopThings(s)), 0, id .. " 은 1초 남짓에 사라진다")
	end
	local made, before = 0, 0
	for _ = 1, 60 do
		s.ShopFx.blast(at, "blast_star", outer, inner, 30)
		local now = #(shopThings(s))
		made += if now > before then 1 else 0
		s.sim:run(1 / 60)
		before = #(shopThings(s))
	end
	t.ok(made >= 1 and made <= 3, "1초에 " .. made .. "번")
	s.sim:run(1.2)
	s.ShopFx.blast(at, "없는 것", outer, inner, 30)
	t.eq(#(shopThings(s)), 0, "모르는 모양은 그리지 않는다")
end)

test("움직임을 줄이면 무늬와 진열대가 가만히 있다. 발자국은 빛의 무늬 밖에 핀다", function(t)
	local s = setup(t, 5)
	s.Aura.set(8, true)
	s.wear("LookCape", "cape_wave")
	s.wear("LookStand", "4r0,3r0,2r0")
	local function pose()
		local list = {}
		for _, item in s.client.character:GetDescendants() do
			if item.Name == "ShopBeam" and item.Parent.Name == "Cape" then
				table.insert(list, tostring(item.Attachment0.CFrame))
			elseif item.Name == "Trophy" then
				table.insert(list, tostring(item:FindFirstChildOfClass("Weld").C0))
			end
		end
		return table.concat(list, "|")
	end
	s.sim:run(1)
	local one = pose()
	s.sim:run(0.5)
	t.ok(one ~= "" and pose() ~= one, "보통은 움직인다")
	local was = s.ClientState.reduced
	s.ClientState.reduced = function()
		return true
	end
	s.sim:run(0.5)
	one = pose()
	s.sim:run(0.5)
	t.eq(pose(), one, "줄이면 가만히 있다")
	s.ClientState.reduced = was

	s.bare()
	s.wear("LookFloor", "floor_petal")
	s.wear("FloorMark", 3)
	s.sim:run(4)
	local seen = 0
	for _, beam in (shopThings(s)) do
		if beam.Enabled then
			seen += 1
			local p = beam.Attachment0.CFrame.Position
			t.ok(Vector3.new(p.X - s.x, 0, p.Z - 8).Magnitude > 5, "빛의 무늬 밖")
			t.ok(p.Y < 0.5, "빛의 무늬보다 낮다")
		end
	end
	t.ok(seen > 0, "서 있어도 핀다")
end)

test("진열대: 셋이 같은 길이와 기울기로 머리 뒤에 가지런하고, 넓은 몸통도 눕지 않는다", function(t)
	local s = setup(t, 5)
	s.Aura.set(12, true)
	for body = 1, 10 do
		s.wear("LookStand", string.format("%dr0,%dr1,%dr3", body, body, body))
		s.sim:run(0.8)
		local tall, turns = {}, {}
		for _, part in s.client.character:GetChildren() do
			if part.Name == "Trophy" then
				local at = part:FindFirstChildOfClass("Weld").C0
				local x, y, z = at.XVector, at.YVector, at.ZVector
				local size = part.Size
				local high = math.abs(x.Y) * size.X + math.abs(y.Y) * size.Y + math.abs(z.Y) * size.Z
				local wide = math.abs(x.X) * size.X + math.abs(y.X) * size.Y + math.abs(z.X) * size.Z
				t.ok(high >= wide * 0.95, body .. "번 몸통이 옆으로 눕지 않는다 " .. high .. " " .. wide)
				t.ok(at.Position.Y - high / 2 > 0.45, body .. "번이 날개보다 위에 있다 " .. at.Position.Y - high / 2)
				table.insert(tall, size.Magnitude)
				table.insert(turns, at.Position.X)
			end
		end
		t.eq(#tall, 3, "셋")
		t.ok(math.abs(tall[1] - tall[2]) < 1e-4 and math.abs(tall[2] - tall[3]) < 1e-4, "같은 크기")
		table.sort(turns)
		t.ok(math.abs(turns[1] + turns[3]) < 1e-4 and math.abs(turns[2]) < 1e-4, "좌우가 같다")
	end
end)

test("진열대만 입었을 때도 몸통이 늦게 커지면 그 크기로 다시 입고, 겹쳐 입지 않는다", function(t)
	local s = setup(t, 5)
	s.wear("LookStand", "10r3,7r2,4r1")
	s.sim:run(0.8)
	local function trophies()
		local count, size, back = 0, 0, 0
		for _, part in s.client.character:GetChildren() do
			if part.Name == "Trophy" then
				count += 1
				size = math.max(size, part.Size.Magnitude)
				back = math.max(back, part:FindFirstChildOfClass("Weld").C0.Position.Z)
			end
		end
		return count, size, back
	end
	local count, size, back = trophies()
	t.eq(count, 3, "셋")
	s.body.Size = Vector3.new(3, 2.8, 1.5)
	s.sim:run(0.8)
	local after, bigger, further = trophies()
	t.eq(after, 3, "여전히 셋")
	t.near(bigger / size, 1.5, 0.05, "몸통만큼 커졌다")
	t.ok(further > back, "두꺼워진 등 뒤로 물러났다")
end)

-- 시작 화면에서 보스 몸(키의 0.1~1.05배, 폭 0.7배)의 몇 %를 산 것이 더 가리는가. 몸과 얻은 것이 이미 가린 곳은 뺀다.
local function cover(s)
	local def = s.Formulas.stageDef(s.stage)
	local startX, startZ = s.Layout.startPoint(s.stage)
	local eyeY, eyeZ = s.Layout.startCamera(startZ, s.Layout.startPitch(s.stage))
	local eye = Vector3.new(startX, eyeY, eyeZ)
	local base = CFrame.new(startX, 3, startZ)
	s.body.CFrame = base
	s.client.character:FindFirstChildOfClass("Tool").Handle.CFrame = base * CFrame.new(1.45, 0.6, -2)
	for _, weld in s.client.character:GetDescendants() do
		if weld:IsA("Weld") and weld.Part0 and weld.Part1 then
			weld.Part1.CFrame = weld.Part0.CFrame * weld.C0
		end
	end
	local boxes = {
		{ base, Vector3.new(1.95, 1, 0.5) }, -- 몸통과 두 팔
		{ base * CFrame.new(0, 1.6, 0), Vector3.one * 0.6 },
		{ base * CFrame.new(1.45, 0.6, -0.8), Vector3.new(0.45, 0.45, 1) }, -- 활을 든 팔
		{ base * CFrame.new(0, -2, 0), Vector3.new(1, 1, 0.5) },
	}
	for _, weld in s.client.character:GetDescendants() do
		if weld:IsA("Weld") and weld.Part1 and weld.Part1.Name ~= "Trophy" and not weld.Part1:FindFirstChildOfClass("SpecialMesh") then
			table.insert(boxes, { weld.Part1.CFrame, weld.Part1.Size / 2 })
		end
	end
	local function already(way)
		for _, box in boxes do
			local from, dir = box[1]:PointToObjectSpace(eye), box[1]:VectorToObjectSpace(way)
			local low, high = 0, 1
			for _, axis in { "X", "Y", "Z" } do
				local a, b = (-box[2][axis] - from[axis]) / dir[axis], (box[2][axis] - from[axis]) / dir[axis]
				low, high = math.max(low, math.min(a, b)), math.min(high, math.max(a, b))
			end
			if low <= high then
				return true
			end
		end
		return false
	end
	local balls = {}
	for _, item in s.client.character:GetDescendants() do
		if item.Name == "ShopBeam" then
			local host = item.Parent.CFrame
			local a, b = host * item.Attachment0.CFrame, host * item.Attachment1.CFrame
			local p0, p3 = a.Position, b.Position
			local p1, p2 = p0 + a.XVector * item.CurveSize0, p3 - b.XVector * item.CurveSize1
			for n = 0, 16 do
				local k = n / 16
				local u = 1 - k
				table.insert(balls, {
					at = p0 * (u * u * u) + p1 * (3 * u * u * k) + p2 * (3 * u * k * k) + p3 * (k * k * k),
					half = (item.Width0 + (item.Width1 - item.Width0) * k) / 2,
				})
			end
		elseif item.Name == "Trophy" then
			for n = -4, 4 do
				local size = item.Size
				local long = if size.X >= size.Y and size.X >= size.Z
					then Vector3.new(size.X, 0, 0)
					elseif size.Y >= size.Z then Vector3.new(0, size.Y, 0)
					else Vector3.new(0, 0, size.Z)
				table.insert(balls, { at = item.CFrame * (long * n / 8), half = (size.X + size.Y + size.Z - long.Magnitude) / 4 })
			end
		end
	end
	local _, _, z = s.Layout.bossFeet(s.stage)
	local hits, total = 0, 0
	for row = 0, 40 do
		for column = -20, 20 do
			local way = Vector3.new(startX + column / 20 * def.bossH * 0.35, def.bossH * (0.1 + 0.95 * row / 40), z) - eye
			total += 1
			if already(way) then
				continue
			end
			for _, ball in balls do
				local near = way * ((ball.at - eye):Dot(way) / way:Dot(way))
				if (ball.at - eye - near).Magnitude <= ball.half then
					hits += 1
					break
				end
			end
		end
	end
	return hits / total * 100
end

test("산 꾸미기는 시작 화면에서 보스를 하나에 5%, 다 입어도 8% 넘게 가리지 않는다", function(t)
	for _, stage in { 1, 5, 10 } do
		local s = setup(t, stage)
		s.Aura.set(12, true)
		for _, item in WEAR do
			s.bare()
			s.wear(item[1], item[2])
			s.sim:run(0.8)
			local share = cover(s)
			print(string.format("        %d번 성 %s: %.1f%%", stage, item[2], share))
			t.ok(share <= 5, item[2] .. " 이 보스를 가리는 정도 " .. share)
		end
		for _, item in { WEAR[2], WEAR[4], WEAR[5] } do
			s.wear(item[1], item[2])
		end
		s.sim:run(0.8)
		local share = cover(s)
		print(string.format("        %d번 성 초승달, 별자리, 진열대를 함께: %.1f%%", stage, share))
		t.ok(share <= 8, "다 입고 보스를 가리는 정도 " .. share)
	end
end)
