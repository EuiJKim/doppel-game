-- 미리보기용: 흉내 엔진에서 실제 게임 코드로 장면을 만들고, 보이는 파트를 JSON 으로 뽑는다.
--   게임 폴더에서: rojo build default.project.json -o <장소 파일>
--                  lune run docs/preview/src/dump.luau <장소 파일> <결과 폴더> [장면 이름]
-- 뽑은 것은 render.py 가 그린다. 꼬리 띠는 지나온 자리를 적어 두었다가 얇은 판으로 바꾼다.
-- 빛 조각(파티클)은 여기 나오지 않는다.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Sim = require("../../../tests/harness/Sim")
local R = Sim.R
local Vector3, CFrame = R.Vector3, R.CFrame

local PLACE, OUT, ONLY = process.args[1], process.args[2], process.args[3]

local function world(stage, options)
	options = options or {}
	local sim = Sim.new({ place = PLACE })
	local server = sim.engine:createWorld("server", sim.placeBytes)
	sim.server = server
	sim.engine:requirePath(server, "ServerScriptService.Server.WorldBuilder").build()
	sim.engine:requirePath(server, "ServerScriptService.Server.BowTool").start()
	local client = sim:addClient({ scripts = false, position = Vector3.new(0, 3, 0) })
	-- 흉내 캐릭터에는 몸통이 없다. 덧붙이는 옷(Gear)이 붙을 몸통을 넣는다.
	local torso = R.Instance.new("Part")
	torso.Name = "UpperTorso"
	torso.Size = Vector3.new(2, 1.9, 1)
	torso.Transparency = 1
	torso.Parent = client.character
	local m = {}
	for _, name in
		{
			"ArrowFx",
			"StageView",
			"ClientState",
			"Rubble",
			"DebrisPool",
			"Bodies",
			"Aura",
			"Rebirth",
			"FieldView",
			"GiantView",
			"Gear",
			"BowPose",
			"ShopFx",
		}
	do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	for _, name in { "Config", "Layout", "Formulas", "Theme", "Rules" } do
		m[name] = client:require("ReplicatedStorage.Shared." .. name)
	end
	local slot = m.Layout.slot(stage)
	local def = m.Formulas.stageDef(stage)
	local x = m.Layout.stageX(stage)
	client:moveTo(x + (options.dx or 4), options.z or 8)
	local camera = client.world.dm:GetService("Workspace").CurrentCamera
	local eye = Vector3.new(x + (options.ex or 15), options.ey or 9, options.ez or 30)
	local look = Vector3.new(x + (options.lx or 0), options.ly or def.bossH * 0.62, m.Layout.WALL_Z)
	if options.start then
		-- 게임을 시작할 때의 진짜 자리와 카메라
		local _, z = m.Layout.startPoint(stage)
		local pitch = m.Layout.startPitch(stage)
		local y, far = m.Layout.startCamera(z, pitch)
		client:moveTo(x, z)
		eye = Vector3.new(x + (options.ex or 0), y, far)
		look = Vector3.new(x, eye.Y + math.tan(pitch) * (far - m.Layout.WALL_Z), m.Layout.WALL_Z)
	end
	camera.CFrame = CFrame.lookAt(eye, look)

	local gates, gateHp, bossHp, golden = {}, {}, {}, {}
	for i, def in m.Config.Stages do
		gates[i] = i <= slot and not options.gate
		gateHp[i], bossHp[i], golden[i] = def.gateHp, def.bossHp, 0
	end
	if options.golden then
		golden[slot] = 1e12
	end
	gateHp[slot], bossHp[slot] = def.gateHp, m.Formulas.bossHp(stage, options.golden == true)
	-- 그림에 쓰는 상태에는 저장 내용이 다 들어 있지 않다. 금 간 문은 환생한 장면에서 지금 성에만 있는 것으로 친다.
	m.Rules.gateCrack = function(profile, number)
		return if profile.rebirths > 0 and number == stage then 2 else 1
	end
	m.StageView.setSlotStage(slot, stage)
	m.ClientState.set({
		profile = { equipped = options.tier or stage, gates = gates, skin = options.skin or "default", rebirths = options.rebirths or 0 },
		session = { gateHp = gateHp, bossHp = bossHp, goldenEnd = golden, charge = 0, stormEnd = 0, deep = math.max(10, stage) },
	})
	m.StageView.start()
	m.ArrowFx.start()
	m.Aura.start()
	m.Aura.set(options.light or 1)
	m.BowPose.start()
	m.Gear.start()
	m.ShopFx.start()
	client.world.running = true
	sim:run(if stage > 10 then 3 else 0.3)
	m.sim, m.client, m.stage, m.x, m.eye, m.look = sim, client, stage, x, eye, look
	m.trails = {}
	m.bow = client:position() + Vector3.new(1, 1.5, -1.5)
	return m
end

-- 시간을 보내면서 꼬리 띠가 지나간 자리를 적는다.
local function run(m, seconds)
	for _ = 1, math.max(1, math.floor(seconds * 60 + 0.5)) do
		m.sim:run(1 / 60)
		m.now = (m.now or 0) + 1 / 60
		for _, trail in m.ArrowFx.folder():GetDescendants() do
			if trail.ClassName == "Trail" and trail.Enabled then
				local a, b = trail.Attachment0, trail.Attachment1
				local cf = trail.Parent.CFrame
				local list = m.trails[trail] or {}
				m.trails[trail] = list
				table.insert(list, 1, { at = cf.Position, wide = (a.Position - b.Position).Magnitude, age = m.now, color = trail.Color })
			end
		end
		for trail, list in m.trails do
			-- 꺼진 꼬리도 사라질 때까지는 그 자리에 남는다.
			while #list > 0 and m.now - list[#list].age > 0.6 do
				table.remove(list)
			end
			if #list == 0 then
				m.trails[trail] = nil
			end
		end
	end
end

-- 적어 둔 자리를 카메라를 보는 얇은 판으로 바꾼다.
local function ribbons(m, parts, eye)
	for trail, list in m.trails do
		for n = 2, #list do
			local a, b = list[n - 1], list[n]
			local share = (m.now - b.age) / trail.Lifetime
			local way = a.at - b.at
			if share < 1 and way.Magnitude > 0.05 and way.Magnitude < 25 and a.age - b.age < 0.03 then
				local middle = (a.at + b.at) / 2
				local side = way:Cross(eye - middle)
				if side.Magnitude > 1e-4 then
					local cf = CFrame.fromMatrix(middle, side.Unit, way.Unit)
					local keys = a.color.Keypoints
					local color = keys[#keys].Value
					for k = 2, #keys do
						if share <= keys[k].Time then
							local from, to = keys[k - 1], keys[k]
							color = from.Value:Lerp(to.Value, (share - from.Time) / math.max(1e-6, to.Time - from.Time))
							break
						end
					end
					table.insert(parts, {
						n = "Trail",
						cf = { cf:GetComponents() },
						s = { b.wide * (1 - 0.8 * share), way.Magnitude * 1.05, 0.02 },
						c = { color.R, color.G, color.B },
						m = "Neon",
						t = 0.4 + 0.6 * share,
						k = "Block",
					})
				end
			end
		end
	end
end

-- 서버 없이 결과를 꾸며 넣는다.
local function hit(m, point, share, extra)
	local def = m.Formulas.stageDef(m.stage)
	local gate = not m.ClientState.get().profile.gates[m.Layout.slot(m.stage)]
	local maxHp = if gate then def.gateHp else def.bossHp
	local result = {
		kind = if gate then 1 else 2,
		stage = m.stage,
		cells = 0,
		hp = maxHp * share,
		maxHp = maxHp,
		flag = false,
		finale = false,
		golden = m.ClientState.golden(m.stage),
		damage = def.bossHp / 30,
		crit = false,
	}
	for key, value in extra or {} do
		result[key] = value
	end
	m.StageView.onHit(result, point)
	m.ArrowFx.showHit(point, result.damage, false, false, "default")
end

-- seconds 동안 rate 로 쏟아붓는다.
local function pour(m, seconds, rate, forks, storm, from, to)
	local shots = math.floor(seconds * rate)
	for n = 1, shots do
		local aim = m.StageView.aimPoint(m.stage, 1)
		m.ArrowFx.volley(m.bow, aim, m.ClientState.get().profile.equipped, "default", forks, storm, m.stage)
		run(m, 1 / rate)
		hit(m, aim, from + (to - from) * n / shots)
	end
end

-- 빛줄기(Beam)를 카메라를 보는 얇은 판 여럿으로 바꾼다. 휘는 법은 공식 문서의 베지에 곡선을 따랐다.
local function beams(m, parts, eye, from)
	for _, beam in (from or m.client.world.dm:GetService("Workspace")):GetDescendants() do
		if beam.ClassName ~= "Beam" or not beam.Enabled then
			continue
		end
		local anchor = beam.Parent.CFrame
		local a, b = anchor * beam.Attachment0.CFrame, anchor * beam.Attachment1.CFrame
		if a.Position.Y < -30 then
			continue
		end
		local p0, p3 = a.Position, b.Position
		local p1 = p0 + a.XVector * beam.CurveSize0
		local p2 = p3 - b.XVector * beam.CurveSize1
		local function spot(t)
			local u = 1 - t
			return p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t)
		end
		local function key(list, t)
			for k = 2, #list do
				if t <= list[k].Time then
					local from, to = list[k - 1], list[k]
					return from.Value, to.Value, (t - from.Time) / math.max(1e-6, to.Time - from.Time)
				end
			end
			return list[#list].Value, list[#list].Value, 0
		end
		-- 곧은 빛줄기도 끝으로 갈수록 가늘어지는 것이 보이게 잘게 나눈다
		local pieces = if beam.Width0 ~= beam.Width1 then math.max(8, beam.Segments) else beam.Segments
		for n = 1, pieces do
			local from, to = spot((n - 1) / pieces), spot(n / pieces)
			local t = (n - 0.5) / pieces
			local way, middle = to - from, (from + to) / 2
			local side = way:Cross(eye - middle)
			local c0, c1, cs = key(beam.Color.Keypoints, t)
			local t0, t1, ts = key(beam.Transparency.Keypoints, t)
			local color = c0:Lerp(c1, cs)
			local clear = t0 + (t1 - t0) * ts
			if clear < 0.99 and side.Magnitude > 1e-4 then
				table.insert(parts, {
					n = "Beam",
					cf = { CFrame.fromMatrix(middle, side.Unit, way.Unit):GetComponents() },
					s = { beam.Width0 + (beam.Width1 - beam.Width0) * t, way.Magnitude, 0.02 },
					c = { color.R, color.G, color.B },
					m = "Neon",
					t = clear,
					k = "Block",
				})
			end
		end
	end
end

-- 흉내 엔진은 이어 붙인 것(Weld)을 옮겨 주지 않는다. 활과 덧붙인 옷의 자리를 직접 셈한다.
-- 캐릭터는 성 쪽(-Z)을 보고 선 것으로 친다. 몸은 그린 사람이 넣은 블록이다.
local FIGURE = {
	{ 0, 0, 0, 2, 2, 1, { 0.16, 0.5, 0.85 } },
	{ 0, 1.6, 0, 1.2, 1.2, 1.2, { 0.96, 0.8, 0.62 } },
	{ -0.5, -2, 0, 0.95, 2, 1, { 0.2, 0.25, 0.35 } },
	{ 0.5, -2, 0, 0.95, 2, 1, { 0.2, 0.25, 0.35 } },
	{ -1.45, 0, 0, 0.9, 2, 1, { 0.96, 0.8, 0.62 } },
	{ 1.45, 0.6, -0.8, 0.9, 0.9, 2, { 0.96, 0.8, 0.62 } },
}
local function posed(m, base)
	local character = m.client.character
	local torso, tool = character:FindFirstChild("UpperTorso"), character:FindFirstChildOfClass("Tool")
	torso.CFrame = base
	if tool then
		tool.Handle.CFrame = base * CFrame.new(1.45, 0.6, -2)
	end
	for _, weld in character:GetDescendants() do
		if weld.ClassName == "Weld" and weld.Part0 and weld.Part1 then
			weld.Part1.CFrame = weld.Part0.CFrame * weld.C0
		end
	end
	local out = {}
	for _, item in FIGURE do
		table.insert(out, {
			n = "Body",
			cf = { (base * CFrame.new(item[1], item[2], item[3])):GetComponents() },
			s = { item[4], item[5], item[6] },
			c = item[7],
			m = "Plastic",
			t = 0,
			k = "Block",
		})
	end
	return out
end

local function dump(m, name, extra)
	local parts = if m.place or (extra and extra.crowd) then {} else posed(m, CFrame.new(m.client:position()))
	local drawn = #parts > 0
	local workspace = m.client.world.dm:GetService("Workspace")
	for _, item in workspace:GetDescendants() do
		if item:IsA("BasePart") and item.Transparency < 1 and item.Name ~= "RightHand" then
			local cf = item.CFrame
			local p = cf.Position
			if p.Y > -30 and math.abs(p.X - m.x) < 420 + item.Size.X / 2 then
				local light = item:FindFirstChildOfClass("PointLight")
				table.insert(parts, {
					n = item.Name,
					cf = { cf:GetComponents() },
					s = { item.Size.X, item.Size.Y, item.Size.Z },
					c = { item.Color.R, item.Color.G, item.Color.B },
					m = item.Material.Name,
					t = item.Transparency,
					k = if item:FindFirstChildOfClass("SpecialMesh")
						then "Egg"
						elseif item.ClassName == "Part" then item.Shape.Name
						else "Block",
					l = light and light.Enabled and { light.Color.R, light.Color.G, light.Color.B, light.Range } or nil,
				})
			end
		end
	end
	local camera = workspace.CurrentCamera.CFrame
	if m.live then
		m.eye, m.look = camera.Position, camera.Position + camera.LookVector * 30
	end
	ribbons(m, parts, m.eye)
	beams(m, parts, m.eye)
	local sky = if m.place then m.Theme.FieldSky[m.place] else m.Theme.skyLook(m.stage) or m.Theme.Day
	local out = {
		parts = parts,
		eye = { m.eye.X, m.eye.Y, m.eye.Z },
		look = { m.look.X, m.look.Y, m.look.Z },
		root = if drawn then nil else { m.client:position().X, 3, m.client:position().Z },
		night = sky.clock ~= nil,
		haze = { sky.haze.R, sky.haze.G, sky.haze.B },
		density = sky.density,
		outdoor = { sky.outdoor.R, sky.outdoor.G, sky.outdoor.B },
		stage = m.stage,
		fov = 70,
	}
	for key, value in extra or {} do
		out[key] = value
	end
	fs.writeFile(OUT .. "/" .. name .. ".json", serde.encode("json", out))
	print(name, #parts .. " parts")
end

local scenes = {}

-- 환생 0, 10, 20, 40, 80번의 큰 한 방, 같은 순간
function scenes.might()
	for _, count in { 0, 10, 20, 40, 80 } do
		local m = world(8, { start = true, ex = -8, light = 8, tier = 8, rebirths = count })
		pour(m, 1.2, 6, 6, true, 0.8, 0.55)
		hit(m, m.StageView.aimPoint(8, 0), 0.4, { finale = true })
		run(m, 0.42)
		dump(m, "might" .. count)
		run(m, 0.5)
		dump(m, "mightb" .. count)
		m.client.world.running = false
	end
end

-- 성의 장치(docs/toy-contract.md). 조짐, 터지는 순간, 0.7초 뒤, 쌓인 뒤
--   환경 변수 TOY(성 번호), ROUND(몇 번째 모습, 0부터), REBIRTHS, FINALE, SIDE(맞는 쪽 -1, 1), TIMES(쉼표로 나눈 때),
--   STAGE(10번 자리에 설 깊은 성의 번호), WIDE(멀리서 본 모습. 카메라까지의 거리)
function scenes.toys()
	local slot = tonumber(process.env.TOY) or 1
	local round = tonumber(process.env.ROUND) or 0
	local stage = tonumber(process.env.STAGE) or slot
	local m = world(stage, {
		start = true,
		ex = tonumber(process.env.EX) or 0,
		tier = stage,
		light = 3,
		rebirths = tonumber(process.env.REBIRTHS) or 1,
	})
	local Toy = m.client:require("ReplicatedStorage.Client.CastleToy")
	if not Toy.has(slot) then
		error(slot .. "번 장치의 파일이 비어 있다")
	end
	local side = tonumber(process.env.SIDE) or 1
	local boxes = m.Layout.toyBoxes(slot)
	local box = boxes[1]
	local point = Vector3.new(m.x - side * 2, (box.minY + box.maxY) / 2, box.maxZ)
	if slot ~= 1 and slot ~= 3 and slot ~= 5 then
		box = boxes[if side < 0 then 1 else 2]
		point = Vector3.new((box.minX + box.maxX) / 2, (box.minY + box.maxY) / 2, box.maxZ)
	end
	if slot == 1 then
		point = m.StageView.aimPoint(1, 0)
	end
	if process.env.WIDE then
		-- 멀리서 본 모습
		local wall = m.Config.Stages[slot].wallH
		m.eye = Vector3.new(m.x - 6, 9, m.Layout.WALL_Z + (tonumber(process.env.WIDE) or 80))
		m.look = Vector3.new(m.x + 3, wall * 0.78, m.Layout.WALL_Z)
		m.client.world.dm:GetService("Workspace").CurrentCamera.CFrame = CFrame.lookAt(m.eye, m.look)
	end
	run(m, 1.2)
	for _ = 1, round do
		hit(m, point, 0.8, { toy = 1 })
		run(m, 36)
	end
	if process.env.ROUND == nil then
		dump(m, "toy" .. slot .. "_stand")
	end
	hit(m, point, 0.6, { toy = 0.7 })
	run(m, 0.3)
	hit(m, point, 0.5, { toy = 1, finale = process.env.FINALE ~= nil })
	local name = "toy" .. slot .. "_" .. round .. "_"
	local past = 0
	for index, word in string.split(process.env.TIMES or "0.3,0.8,1.5,4.5", ",") do
		local at = tonumber(word) or 0
		run(m, at - past)
		past = at
		print(word, "옮긴 파트", Toy.moved)
		dump(m, name .. index)
	end
end

-- 환생한 뒤의 첫 성문
function scenes.weak()
	for _, count in { 0, 3 } do
		local m = world(6, { start = true, ex = 4, gate = true, tier = 6, rebirths = count })
		run(m, 0.4)
		dump(m, "weak" .. count)
	end
end

-- 탑과 마차 길
function scenes.plain()
	local m = world(8, {})
	local def = m.Config.Stages[8]
	m.eye = Vector3.new(m.x + def.castleW * 0.16, def.wallH * 0.5, m.Layout.WALL_Z + def.castleW * 0.98)
	m.look = Vector3.new(m.x, def.towerH * 0.58, m.Layout.WALL_Z)
	dump(m, "plain8")
end

-- 빛의 단계 열둘에서 활과 몸: 윗줄은 등, 아랫줄은 앞
function scenes.gear()
	local m = world(1, {})
	local parts, labels = {}, {}
	for level = 1, 12 do
		m.Aura.set(level, true)
		run(m, 0.7)
		local column = ((level - 1) % 6 - 2.5) * 8.4
		local row = (level - 1) // 6
		for view = 1, 2 do
			local y = 14 - row * 19.5 - (view - 1) * 9.4
			local base = CFrame.new(column, y, 0) * CFrame.Angles(0, if view == 1 then -0.35 else math.pi - 0.45, 0)
			for _, part in posed(m, base) do
				table.insert(parts, part)
			end
			for _, item in m.client.character:GetDescendants() do
				if item:IsA("BasePart") and item.Transparency < 1 and item.Name ~= "RightHand" then
					table.insert(parts, {
						n = item.Name,
						cf = { item.CFrame:GetComponents() },
						s = { item.Size.X, item.Size.Y, item.Size.Z },
						c = { item.Color.R, item.Color.G, item.Color.B },
						m = item.Material.Name,
						t = item.Transparency,
						k = if item:FindFirstChildOfClass("SpecialMesh") then "Egg" else item.Shape.Name,
					})
				end
			end
		end
		table.insert(labels, { x = column + 2.6, y = 14 - row * 19.5 + 4.2, text = level .. " " .. m.Config.Light[level].name })
	end
	local out = { parts = parts, labels = labels, eye = { 0, 0, 56 }, look = { 0, 0, 0 }, board = true, fov = 39, stage = 0 }
	fs.writeFile(OUT .. "/gear.json", serde.encode("json", out))
	print("gear", #parts)
end

-- 꾸미기 상점: 몸에 입는 것을 기본과 나란히. 윗줄은 망토가 없는 빛 2단계, 가운데는 8단계, 아랫줄은 끝 단계
local function wearShop(m, slot, value)
	local me = m.client.world.dm:GetService("Players").LocalPlayer
	for _, name in { "LookBow", "LookCape", "LookFloor", "LookStand" } do
		me:SetAttribute(name, nil)
	end
	if slot then
		me:SetAttribute(slot, value)
	end
end
local SHOP = {
	{ "기본" },
	{ "날개 활", "LookBow", "bow_wing" },
	{ "초승달 활", "LookBow", "bow_moon" },
	{ "물결 망토", "LookCape", "cape_wave" },
	{ "별자리 망토", "LookCape", "cape_star" },
	{ "보물 진열대", "LookStand", "4r0,3r0,2r0" },
}
local STANDS = { "4r0,3r0,2r0", "4r2,7r1,8r0", "10r3,7r2,4r1" }
function scenes.shop()
	local m = world(1, {})
	local parts, labels = {}, {}
	local eye = Vector3.new(0, 0, 50)
	for row, level in { 2, 8, 12 } do
		m.Aura.set(level, true)
		for index, item in SHOP do
			wearShop(m, item[2], if item[2] == "LookStand" then STANDS[row] else item[3])
			run(m, 1)
			local x, y = (index - 3.5) * 8.6, 9.4 - (row - 1) * 10
			for _, part in posed(m, CFrame.new(x, y, 0) * CFrame.Angles(0, -0.3, 0)) do
				table.insert(parts, part)
			end
			for _, one in m.client.character:GetDescendants() do
				if one:IsA("BasePart") and one.Transparency < 1 and one.Name ~= "RightHand" then
					table.insert(parts, {
						n = one.Name,
						cf = { one.CFrame:GetComponents() },
						s = { one.Size.X, one.Size.Y, one.Size.Z },
						c = { one.Color.R, one.Color.G, one.Color.B },
						m = one.Material.Name,
						t = one.Transparency,
						k = if one:FindFirstChildOfClass("SpecialMesh") then "Egg" else one.Shape.Name,
					})
				end
			end
			beams(m, parts, eye, m.client.character)
			table.insert(labels, { x = x, y = y + 5.1, text = "빛 " .. level .. " " .. item[1] })
		end
	end
	local out = { parts = parts, labels = labels, eye = { 0, 0, 50 }, look = { 0, 0, 0 }, board = true, fov = 35.5, stage = 0 }
	fs.writeFile(OUT .. "/shop.json", serde.encode("json", out))
	print("shop", #parts)
end

-- 상점의 세상에 놓이는 것: 발자국과 큰 한 방의 불꽃
function scenes.shopworld()
	for _, kind in { "floor0", "floor1", "blast0", "blast_flower", "blast_star", "blast_color" } do
		local m = world(5, { start = true, light = if kind == "floor0" or kind == "floor1" then 2 else 5, tier = 5 })
		if string.find(kind, "floor") then
			wearShop(m, if kind == "floor1" then "LookFloor" else nil, "floor_petal")
			local from = m.client:position()
			run(m, 0.4)
			for n = 1, 40 do
				m.client:moveTo(from.X - 8 + n * 0.42, from.Z + math.sin(n * 0.15) * 2)
				run(m, 1 / 20)
			end
			m.look = m.client:position() + Vector3.new(-4, 0, 0)
			m.eye = m.look + Vector3.new(0, 11, 15)
			dump(m, "shop_" .. kind)
		else
			local point = m.StageView.aimPoint(5, 0)
			if kind ~= "blast0" then
				local flame = kind == "blast_color"
				m.ShopFx.blast(
					point,
					if flame then "blast_flower" else kind,
					if flame then R.Color3.fromRGB(70, 150, 255) else R.Color3.fromRGB(236, 232, 220),
					if flame then R.Color3.fromRGB(200, 244, 255) else R.Color3.new(1, 1, 1),
					30
				)
			end
			hit(m, point, 0.1, { finale = true })
			run(m, 0.3)
			dump(m, "shop_" .. kind)
		end
		m.client.world.running = false
	end
end

-- 파는 꼬리 셋과 기본
function scenes.shoptails()
	for _, skin in { "default", "sky", "rose", "rainbow" } do
		local m = world(5, { ex = 13, ey = 8, ez = 27, ly = 17, lx = -2, light = 1, tier = 3, skin = skin })
		for _ = 1, 8 do
			m.ArrowFx.volley(m.bow, m.StageView.aimPoint(5, 1), 3, skin, 6, false, 5)
			run(m, 0.1)
		end
		dump(m, "shop_tail_" .. skin)
		m.client.world.running = false
	end
end

-- 시작할 때의 화면에서 본 몸: 빛 1, 6, 10, 12
function scenes.gearview()
	for _, light in { 9, 10, 11, 12 } do
		local m = world(5, { start = true, light = light, tier = 5 })
		run(m, 0.5)
		dump(m, "gearview" .. light)
		m.client.world.running = false
	end
end

-- 화살 열 가지를 나란히: 큰 몸통과 쏟아지는 것
function scenes.arrows()
	local m = world(1, {})
	local parts = {}
	local function put(piece, base, scale, turn)
		local cf = m.Bodies.place(base, piece, scale, 0.1)
		local color = if piece.colors then piece.colors[turn % #piece.colors + 1] else piece.color
		local s = piece.size * scale
		table.insert(parts, {
			n = "Show",
			cf = { cf:GetComponents() },
			s = { s.X, s.Y, s.Z },
			c = { color.R, color.G, color.B },
			m = piece.material.Name,
			t = piece.clear or 0,
			k = if piece.round then "Egg" else piece.shape.Name,
		})
	end
	for tier = 1, 10 do
		local shape = m.Bodies.shape(tier)
		local column, row = (tier - 1) % 5, (tier - 1) // 5
		local center = CFrame.new((column - 2) * 11, 7 - row * 12, 0)
		local turn = if shape.upright then CFrame.Angles(0.12, 0.3, 0) else CFrame.Angles(0.12, -1.0, 0)
		local size = if tier < 5 then 0.5 else math.min(5.4, 8.6 / shape.length)
		for index, piece in shape.pieces do
			put(piece, center * turn * CFrame.new(0, 0, (piece.lag or 0) * size - (if tier == 6 then 1.6 * size else 0)), size, index)
		end
		for n = 1, 4 do
			local base = center * CFrame.new((n - 2.5) * 2.3, -4.4 + (n % 2) * 0.5, 2) * CFrame.Angles(0.15, -1.0, 0)
			for _, piece in m.Bodies.small(tier) do
				put(piece, base, 0.5, n + tier)
			end
		end
	end
	local out = { parts = parts, eye = { 0, 1, 46 }, look = { 0, 0.3, 0 }, board = true, fov = 40, stage = 0 }
	fs.writeFile(OUT .. "/arrows.json", serde.encode("json", out))
	print("arrows", #parts)
end

-- 달 너머의 화살 열 가지(11~20번)와 쏟아지는 작은 것. 맨 아래는 사람, 달과 견준 진짜 크기다.
function scenes.beyond()
	local m = world(1, {})
	local parts, labels = {}, {}
	local function put(piece, base, scale, n)
		local color = if piece.colors then piece.colors[n % #piece.colors + 1] else piece.color
		local s = piece.size * scale
		table.insert(parts, {
			n = "Show",
			cf = { m.Bodies.place(base, piece, scale, 0.1):GetComponents() },
			s = { s.X, s.Y, s.Z },
			c = { color.R, color.G, color.B },
			m = piece.material.Name,
			t = piece.clear or 0,
			k = if piece.round then "Egg" else piece.shape.Name,
		})
	end
	local function stand(shape, center, size)
		local turn = if shape.upright then CFrame.Angles(0.1, 0.25, 0) else CFrame.Angles(0.12, -1.0, 0)
		turn *= shape.lean or CFrame.identity
		turn *= if shape.roll then CFrame.Angles(0, 0, 0.35) else CFrame.identity
		for n, piece in shape.pieces do
			put(piece, center * turn, size, n)
		end
	end
	for index = 0, 9 do
		local tier = 11 + index
		local x, y = (index % 5 - 2) * 11, 12 - index // 5 * 12.6
		stand(m.Bodies.shape(tier), CFrame.new(x, y, 0), if tier == 16 then 4.4 else 5.8)
		for n = 1, 4 do
			local base = CFrame.new(x + (n - 2.5) * 2.4, y - 5 + (n % 2) * 0.4, 2) * CFrame.Angles(0.2, -0.8, 0)
			for _, piece in m.Bodies.small(tier) do
				put(piece, base, 0.5, n)
			end
		end
		table.insert(labels, { x = x, y = y - 6.3, text = tier .. ". " .. m.Formulas.arrowDef(tier).name })
	end
	local unit = 0.24
	local x = -33
	for _, size in { { 2, 2, 1, 0, 2.9 }, { 1.1, 1.1, 1.1, 0, 4.6 }, { 2, 2, 1, 0, 1 } } do -- 사람(키 5)
		table.insert(parts, {
			n = "Show",
			cf = { CFrame.new(x, -19.5 + size[5] * unit, 0):GetComponents() },
			s = { size[1] * unit, size[2] * unit, size[3] * unit },
			c = { 0.95, 0.75, 0.45 },
			m = "SmoothPlastic",
			t = 0,
			k = "Block",
		})
	end
	table.insert(labels, { x = x, y = -20.4, text = "사람" })
	x += 5
	for tier = 10, 20 do
		local size = m.Bodies.diameter(tier) * unit
		stand(m.Bodies.shape(tier), CFrame.new(x, -19.5 + size * 0.6, 0), size)
		table.insert(labels, { x = x, y = -20.4, text = if tier == 10 then "10 달" else tostring(tier) })
		x += 5.9
	end
	local out = { parts = parts, labels = labels, eye = { 0, -1.5, 62 }, look = { 0, -1.5, 0 }, board = true, fov = 40, stage = 0 }
	fs.writeFile(OUT .. "/beyond.json", serde.encode("json", out))
	print("beyond", #parts)
end

-- 달 너머의 보스 열(11~20번)
function scenes.beyondbosses()
	for stage = 11, 20 do
		local m = world(stage, {})
		local h = m.Formulas.stageDef(stage).bossH
		m.eye = Vector3.new(m.x + h * 0.32, h * 0.72, m.Layout.WALL_Z + 10 + h * 1.5)
		m.look = Vector3.new(m.x, h * 0.56, m.Layout.WALL_Z + 8)
		dump(m, "new" .. stage)
	end
end

-- 나오는 모습과 쓰러지는 모습. 하나에 둘씩.
function scenes.beyondmoves()
	for stage = 11, 20 do
		for _, shot in { { "enter", 0.16 }, { "fall", 0.36 } } do
			local m = world(stage, {})
			local h = m.Formulas.stageDef(stage).bossH
			m.eye = Vector3.new(m.x + h * 0.5, h * 0.8, m.Layout.WALL_Z + 12 + h * 2.1)
			m.look = Vector3.new(m.x, h * 0.6, m.Layout.WALL_Z + 8)
			if shot[1] == "fall" then
				run(m, 3.2)
			end
			m.StageView.onHit({
				stage = stage,
				kind = m.Rules.KIND_BOSS,
				hp = 0,
				maxHp = 1,
				flag = true,
				cells = 0,
				crushed = 0,
				crit = false,
				finale = false,
				golden = false,
			}, m.StageView.aimPoint(stage, 0))
			run(m, shot[2])
			dump(m, shot[1] .. stage)
		end
	end
end

-- 부서지는 모습: 큰 한 방이 닿은 바로 뒤
function scenes.beyondbreaks()
	for tier = 11, 20 do
		local m = world(tier, { ex = 20, ey = 18, ez = 52, ly = 20, tier = tier })
		m.ArrowFx.finale(m.bow, m.StageView.aimPoint(tier, 0), tier, "default", tier, 0.6)
		run(m, 0.6 + 0.3)
		dump(m, "break" .. tier)
	end
end

function scenes.pour()
	local m = world(5, { start = true, ex = 7, light = 2 })
	pour(m, 2.4, 6, 3, false, 1, 0.62)
	pour(m, 1.9, 8, 6, true, 0.62, 0.35)
	m.ArrowFx.volley(m.bow, m.StageView.aimPoint(5, 1), 5, "default", 6, true, 5)
	run(m, 0.16)
	dump(m, "pour")
end

function scenes.finale()
	local m = world(7, { start = true, ex = -8, light = 3 })
	pour(m, 1.6, 8, 8, true, 0.8, 0.55)
	local aim = m.StageView.aimPoint(7, 0)
	m.ArrowFx.finale(m.bow, aim, 7, "default", 7)
	run(m, 0.2 + 0.3)
	dump(m, "finale_fall")
	run(m, 0.2)
	hit(m, aim, 0.2, { finale = true })
	run(m, 0.2)
	dump(m, "finale")
end

function scenes.moon()
	local m = world(10, { start = true, ex = 10, light = 4 })
	pour(m, 2.2, 8, 12, true, 0.9, 0.5)
	run(m, 0.8)
	m.ArrowFx.volley(m.bow, m.StageView.aimPoint(10, 1), 10, "default", 12, true, 10)
	run(m, 0.1)
	m.ArrowFx.volley(m.bow, m.StageView.aimPoint(10, 1), 10, "default", 12, true, 10)
	run(m, 0.24)
	dump(m, "moon")
end

function scenes.collapse()
	local m = world(6, { start = true, ex = 12 })
	pour(m, 1, 6, 4, false, 1, 0.5)
	m.StageView.collapse(6)
	run(m, 0.72)
	dump(m, "collapse")
	run(m, 3)
	dump(m, "ruin")
end

function scenes.castles()
	for stage = 6, 10 do
		local m = world(stage, { start = true, ex = 9, gate = stage % 2 == 0 })
		dump(m, "castle" .. stage)
		m.client.world.running = false
	end
end

function scenes.bosses()
	for stage = 1, 10 do
		local m = world(stage, { ex = 8, ey = 0, ez = 0, golden = stage == 3 })
		local h = m.Config.Stages[stage].bossH
		m.eye = Vector3.new(m.x + h * 0.35, h * 0.62, m.Layout.WALL_Z + 12 + h * 1.15)
		m.look = Vector3.new(m.x, h * 0.55, m.Layout.WALL_Z + 8)
		dump(m, "boss" .. stage)
	end
end

-- 깊은 성의 보스: 왕(몸통 5)이 재질 여섯을 입은 것과, 다른 몸 여섯
function scenes.garbs()
	for _, stage in { 11, 17, 23, 29, 35, 41, 12, 18, 24, 13, 14, 16 } do
		local m = world(stage, {})
		local h = m.Formulas.stageDef(stage).bossH
		m.eye = Vector3.new(m.x + h * 0.3, h * 0.66, m.Layout.WALL_Z + 12 + h * 1.45)
		m.look = Vector3.new(m.x, h * 0.6, m.Layout.WALL_Z + 8)
		dump(m, "garb" .. stage)
	end
end

-- 11번부터의 화살: 몸통 여섯에 재질을 입힌 것. from 번부터 재질 셋(열여덟 개).
local function finishes(name, from)
	local m = world(1, {})
	local parts, labels = {}, {}
	for index = 0, 17 do
		local tier = from + index
		local shape = m.Bodies.shape(tier)
		local column, row = index % 6, index // 6
		local center = CFrame.new((column - 2.5) * 10.9, 11.5 - row * 12, 0)
		local turn = if shape.upright then CFrame.Angles(0.12, 0.3, 0) else CFrame.Angles(0.12, -1.0, 0)
		local size = math.min(if tier % 6 == 2 then 3.9 else 4.9, 7.6 / shape.length)
		local body = m.Formulas.look(tier)
		local function put(piece, base, scale, n)
			local color = if piece.colors then piece.colors[n % #piece.colors + 1] else piece.color
			local s = piece.size * scale
			table.insert(parts, {
				n = "Show",
				cf = { m.Bodies.place(base, piece, scale, 0.1):GetComponents() },
				s = { s.X, s.Y, s.Z },
				c = { color.R, color.G, color.B },
				m = piece.material.Name,
				t = piece.clear or 0,
				k = if piece.round then "Egg" else piece.shape.Name,
			})
		end
		for n, piece in shape.pieces do
			put(piece, center * turn * CFrame.new(0, 0, (piece.lag or 0) * size - (if body == 6 then 1.6 * size else 0)), size, n)
		end
		for n = 1, 3 do
			local base = center * CFrame.new((n - 2) * 2.3, -4.2 + (n % 2) * 0.5, 2) * CFrame.Angles(0.15, -1.0, 0)
			for _, piece in m.Bodies.small(tier) do
				put(piece, base, 0.5, n + tier)
			end
		end
		table.insert(
			labels,
			{ x = (column - 2.5) * 10.9, y = 11.5 - row * 12 - 5.6, text = tier .. ". " .. m.Formulas.arrowDef(tier).name }
		)
	end
	local out = { parts = parts, labels = labels, eye = { 0, 0, 52 }, look = { 0, -0.5, 0 }, board = true, fov = 40, stage = 0 }
	fs.writeFile(OUT .. "/" .. name .. ".json", serde.encode("json", out))
	print(name, #parts)
end

function scenes.finishes()
	finishes("finishes1", 11)
	finishes("finishes2", 29)
end

-- 빛의 단계 일곱: 같은 성, 같은 화살에서 빛만 바꾼다.
function scenes.lights()
	for light = 1, 7 do
		local m = world(5, { ex = 13, ey = 8, ez = 27, ly = 17, lx = -2, light = light, tier = 3 })
		pour(m, 2, 9, 6, false, 1, 0.7)
		for _ = 1, 6 do
			m.ArrowFx.volley(m.bow, m.StageView.aimPoint(5, 1), 3, "default", 6, false, 5)
			run(m, 0.1)
		end
		m.Aura.mark(Vector3.new(m.x + 2, 12, m.StageView.aimPoint(5, 0).Z), 5, true)
		run(m, 0.07)
		dump(m, "light" .. light)
	end
end

function scenes.levelup()
	local m = world(5, { ex = 13, ey = 8, ez = 27, ly = 17, lx = -2, light = 3, tier = 3 })
	pour(m, 1, 6, 4, false, 1, 0.7)
	m.Aura.levelUp(4)
	run(m, 0.85)
	dump(m, "levelup")
end

function scenes.deep()
	for _, stage in { 11, 12, 13, 17, 23, 29, 35, 41, 47 } do
		dump(world(stage, { ex = 20, ey = 60, ez = 72, ly = 36 }), "deep" .. stage)
	end
end

function scenes.deepfight()
	for _, stage in { 13, 18, 28 } do
		local m = world(stage, { ex = 30, ey = 8, ez = 33, ly = 46, lx = -2, light = 6 })
		pour(m, 1.6, 8, 12, true, 0.9, 0.5)
		run(m, 0.14)
		dump(m, "deepfight" .. stage)
	end
end

-- 환생: 시위가 끊어지고, 화살이 올라가고, 별자리가 서고, 새 시위가 감긴다.
function scenes.rebirth()
	local m = world(1, { start = true, tier = 1 })
	m.live = true
	m.StageView.rebirth(function() end, 28)
	local at = 0
	for _, shot in
		{ { "rebirth0", 0.95 }, { "rebirth1", 1.38 }, { "rebirth2", 3.3 }, { "rebirth3", 6.6 }, { "rebirth4", 9.8 }, { "rebirth5", 11.3 } }
	do
		run(m, shot[2] - at)
		at = shot[2]
		local clock = m.client.world.dm:GetService("Lighting").ClockTime
		dump(m, shot[1], { night = clock < 5 or clock > 19, haze = if clock < 5 or clock > 19 then { 0.16, 0.16, 0.36 } else nil })
	end
end

-- 1~5번 성 전체. 조금 떨어져서 본다.
function scenes.front()
	for stage = 1, 5 do
		local m = world(stage, { ex = 0, ey = 0, ez = 0, gate = true })
		local def = m.Config.Stages[stage]
		m.eye = Vector3.new(m.x + def.castleW * 0.16, def.wallH * 0.5, m.Layout.WALL_Z + def.castleW * 0.98)
		m.look = Vector3.new(m.x, def.towerH * 0.58, m.Layout.WALL_Z)
		dump(m, "front" .. stage)
		m.client.world.running = false
	end
end

-- 보스의 얼굴 가까이.
function scenes.faces()
	for stage = 1, 10 do
		local m = world(stage, {})
		local h = m.Config.Stages[stage].bossH
		m.eye = Vector3.new(m.x + h * 0.3, h * 0.72, m.Layout.WALL_Z + 5 + h * 1.35)
		m.look = Vector3.new(m.x, h * 0.62, m.Layout.WALL_Z + 8)
		dump(m, "face" .. stage)
	end
end

-- 오래 버틴 1~5번 보스가 쓰러지는 순간.
function scenes.falls()
	for stage = 1, 5 do
		local m = world(stage, {})
		local h = m.Config.Stages[stage].bossH
		m.eye = Vector3.new(m.x + h * 0.3, h * 0.72, m.Layout.WALL_Z + 5 + h * 1.5)
		m.look = Vector3.new(m.x, h * 0.5, m.Layout.WALL_Z + 8)
		run(m, 3.5)
		hit(m, m.StageView.aimPoint(stage, 0), 0.1, { crushed = 0 })
		run(m, 1)
		hit(m, m.StageView.aimPoint(stage, 0), 1, { flag = true, crushed = 0 })
		run(m, if stage % 2 == 0 then 0.47 else 0.37)
		dump(m, "fall" .. stage)
	end
end

-- 닫힌 성문의 가까이.
function scenes.gates()
	for stage = 1, 5, 4 do
		local m = world(stage, { gate = true })
		local def = m.Config.Stages[stage]
		m.eye = Vector3.new(m.x + def.gateW * 0.5, def.gateH * 0.55, m.Layout.WALL_Z + def.gateH * 1.35)
		m.look = Vector3.new(m.x + def.gateW * 0.1, def.gateH * 0.6, m.Layout.WALL_Z)
		dump(m, "gate" .. stage)
	end
end

-- 길을 걸으며 본 섬.
function scenes.walk()
	for n, spot in { { 40, 20, 1, 9 }, { 150, 21, 2, 13 }, { 330, 20, 4, 9 }, { 405, 22, 5, 9 } } do
		local m = world(spot[3], {})
		m.client:moveTo(spot[1], spot[2])
		m.eye = Vector3.new(spot[1] - 14, 11, spot[2] + 4)
		m.look = Vector3.new(spot[1] + 40, 12, spot[2] - 8)
		run(m, spot[4])
		dump(m, "walk" .. n)
	end
end

-- 6~10번 앞마당: 시작할 때의 화면(a)과 길에서 비스듬히 본 모습(b, c), 길 남쪽 풀밭
function scenes.yards()
	for stage = 6, 10 do
		local m = world(stage, { start = true })
		dump(m, "yard" .. stage .. "a")
		for _, side in { -1, 1 } do
			m.eye = Vector3.new(m.x - side * 6, 10, 20)
			m.look = Vector3.new(m.x + side * 42, 5, -20)
			dump(m, "yard" .. stage .. (if side < 0 then "b" else "c"))
		end
	end
end

function scenes.meadow()
	for n, x in { 769, 913, 1207 } do
		local m = world(n * 2 + 4, {})
		m.client:moveTo(x - 10, 24)
		m.eye = Vector3.new(x - 30, 13, 14)
		m.look = Vector3.new(x + 8, 3, 50)
		dump(m, "meadow" .. n)
	end
end

-- 부서진 벽의 가까이.
function scenes.wall()
	for stage = 1, 5 do
		local m = world(stage, {})
		local def = m.Config.Stages[stage]
		local at = Vector3.new(m.x + def.gateW / 2 + 7, def.wallH * 0.52, m.Layout.WALL_Z)
		m.Rubble.strike(stage, at, Vector3.new(0, 0, -1), 4)
		run(m, 4.5)
		m.eye = at + Vector3.new(7, 2, 26)
		m.look = at + Vector3.new(1, 0, 0)
		dump(m, "wall" .. stage)
	end
end

-- 마차 길과 채석장
local function field(place, options)
	options = options or {}
	local m = world(options.stage or 5, { light = options.light or 1, tier = options.tier or 4 })
	local sx, sz = m.Layout.fieldStart(place)
	local area = m.Layout.Fields[place]
	m.place, m.x = place, area.x
	m.client:moveTo(sx, sz)
	m.client.player:SetAttribute("Place", place)
	local y, far = m.Layout.startCamera(sz, m.Layout.fieldPitch(place))
	m.eye = options.eye and Vector3.new(table.unpack(options.eye)) + Vector3.new(area.x, 0, 0) or Vector3.new(sx, y, far)
	m.look = options.look and Vector3.new(table.unpack(options.look)) + Vector3.new(area.x, 0, 0)
		or Vector3.new(sx, y + math.tan(m.Layout.fieldPitch(place)) * (far - area.targetZ), area.targetZ)
	m.client.world.dm:GetService("Workspace").CurrentCamera.CFrame = CFrame.lookAt(m.eye, m.look)
	m.bow = m.client:position() + Vector3.new(1, 1.5, -1.5)
	local cells = if place == "rock" then 36 elseif options.train then 20 else 8
	m.target = {
		id = 1,
		stage = options.tier or 4,
		train = options.train == true,
		loaded = not options.empty,
		jam = options.jam == true,
		hp = cells,
		maxHp = cells,
		cells = cells,
		gold = 1,
		mats = 1,
		crystals = 1,
		frag = 0,
		bornAt = (1798500000 + m.sim.engine.sched.now) - (options.age or 0),
	}
	m.FieldView.start()
	m.FieldView.set(place, m.target)
	run(m, 1.2)
	return m
end

-- 대상의 체력을 left 칸까지 깎는다.
local function strike(m, left, extra)
	local aim = m.FieldView.aimPoint(m.place, 1)
	m.ArrowFx.volley(m.bow, aim, m.ClientState.get().profile.equipped, "default", 6, m.storm == true, nil, 0, m.place)
	run(m, 0.12)
	local flag = left <= 0
	local was = m.target
	m.target = table.clone(was)
	m.target.hp = math.max(0, left)
	if flag then
		m.target = table.clone(was)
		m.target.id += 1
		m.target.hp = was.maxHp
		m.target.bornAt = (1798500000 + m.sim.engine.sched.now) + (extra and extra.gap or 1.5)
	end
	m.FieldView.onHit({
		kind = if m.place == "wagon" then 4 else 5,
		stage = was.stage,
		cells = 1,
		hp = math.max(0, left),
		maxHp = was.maxHp,
		flag = flag,
		finale = extra ~= nil and extra.finale == true,
		golden = false,
		damage = 10,
		crit = false,
		field = { place = m.place, id = was.id, train = was.train, loaded = was.loaded, load = 50, target = m.target },
	}, aim)
end

function scenes.fields()
	dump(field("wagon", { age = 5 }), "wagon")
	dump(field("rock"), "rock")
	dump(field("wagon", { age = 5, eye = { 60, 50, 60 }, look = { -5, 6, -30 } }), "wagonisland")
	dump(field("rock", { eye = { 60, 50, 60 }, look = { -5, 10, -30 } }), "rockisland")
	dump(field("wagon", { age = 7, empty = true }), "wagonempty")
	dump(field("rock", { empty = true }), "rockempty")
	dump(field("wagon", { train = true }), "train")
end

function scenes.fieldfight()
	local m = field("wagon", { age = 4 })
	for left = 7, 3, -1 do
		strike(m, left)
		run(m, 0.05)
	end
	dump(m, "wagonhit")
	strike(m, 0)
	run(m, 0.28)
	dump(m, "wagondown")
	m = field("wagon", { train = true })
	strike(m, 0)
	run(m, 0.42)
	dump(m, "traindown")
	m = field("rock", { tier = 2 })
	for left = 34, 8, -2 do
		strike(m, left)
	end
	run(m, 0.05)
	dump(m, "rockhit")
	strike(m, 0)
	run(m, 0.3)
	dump(m, "rockdown")
end

function scenes.rush()
	local m = field("wagon", { jam = true })
	m.ClientState.get().profile.load = { wagon = 50, rock = 2 }
	m.FieldView.rush((1798500000 + m.sim.engine.sched.now) + 30)
	run(m, 0.3)
	dump(m, "rush1")
	m.storm = true
	for _ = 1, 6 do
		strike(m, 0, { gap = 0.1 })
		run(m, 0.16)
	end
	dump(m, "rush2")
	m.FieldView.rush((1798500000 + m.sim.engine.sched.now) + 0.5)
	run(m, 0.1)
	m.ArrowFx.finale(m.bow, m.FieldView.aimPoint("wagon", 0), 6, "default", nil, 0.6, "wagon")
	run(m, 0.6)
	strike(m, 0, { finale = true })
	run(m, 0.28)
	dump(m, "rush3")
end

-- 빛 8~12: 폭풍 때의 하늘
function scenes.storms()
	for light = 8, 12 do
		local m = world(5, { start = true, light = light, tier = 3 })
		m.ClientState.get().session.stormEnd = 1e12
		m.ClientState.set(m.ClientState.get())
		pour(m, 2, 9, 8, true, 1, 0.7)
		m.Aura.mark(Vector3.new(m.x + 2, 12, m.StageView.aimPoint(5, 0).Z), 5, true)
		run(m, 0.12)
		dump(m, "light" .. light)
	end
	-- 폭풍이 아닌 보통 때: 꼬리와 발밑 고리만으로 갈린다
	for light = 8, 12 do
		local m = world(5, { start = true, light = light, tier = 3 })
		pour(m, 2, 9, 6, false, 1, 0.7)
		for _ = 1, 5 do
			m.ArrowFx.volley(m.bow, m.StageView.aimPoint(5, 1), 3, "default", 5, false, 5)
			run(m, 0.1)
		end
		dump(m, "calm" .. light)
	end
	local m = world(5, { start = true, light = 12, tier = 3 })
	m.StageView.collapse(5)
	run(m, 1.3)
	dump(m, "sunrise")
end

-- 함께 잡는 거인. 사람 스무 명이 함께 쏘는 것으로 꾸민다. 다른 사람은 그린 사람이 넣은 블록이다.
local function giant(options)
	local m = world(1, { light = options.light or 1, tier = options.tier or 7 })
	m.place = "giant"
	m.Theme.FieldSky.giant = m.Theme.Day
	m.sim.engine:requirePath(m.sim.server, "ServerScriptService.Server.GiantWorld").build(m.client.world.dm:GetService("Workspace"))
	local x, z = m.Layout.giantStart(1)
	m.client:moveTo(x, z)
	m.x = x
	local pitch = m.Layout.giantPitch()
	local y, far = m.Layout.startCamera(z, pitch)
	m.eye = Vector3.new(x + (options.ex or 0), y + (options.ey or 0), far + (options.ez or 0))
	m.look = m.eye + Vector3.new(0, math.sin(pitch), -math.cos(pitch)) * 100
	if options.look then
		m.look = options.look + Vector3.new(x, 0, 0)
	end
	m.client.world.dm:GetService("Workspace").CurrentCamera.CFrame = CFrame.lookAt(m.eye, m.look)
	m.bow = m.client:position() + Vector3.new(1, 1.5, -1.5)
	m.giant = { id = 1, startsAt = 0, folks = 20, gone = options.gone or 0, storm = options.storm == true, result = "fight", resultAt = 0 }
	m.giant.startsAt = 1798500000 + m.sim.engine.sched.now - (options.at or 20)
	m.GiantView.start()
	m.GiantView.set(m.giant)
	m.crowd = {}
	for n = 2, 20 do
		local cx, cz = m.Layout.giantStart(n)
		table.insert(m.crowd, { cx, 3, cz })
	end
	return m
end

-- seconds 동안 모두가 쏘아 조각이 each 개씩 떨어진다.
local function rally(m, seconds, each)
	for _ = 1, math.floor(seconds * 4) do
		m.giant = table.clone(m.giant)
		m.giant.gone += each
		m.GiantView.set(m.giant)
		m.GiantView.pulse(40)
		for _ = 1, 2 do
			local aim = m.GiantView.aimPoint(1)
			m.ArrowFx.volley(m.bow, aim, 7, "default", 6, m.giant.storm, nil, nil, "giant")
			run(m, 0.125)
			m.GiantView.hit(aim)
		end
	end
end

local function giantDump(m, name)
	local sky = m.GiantView.sky() or m.Theme.Day
	dump(m, name, { crowd = m.crowd, haze = { sky.haze.R, sky.haze.G, sky.haze.B }, density = sky.density, far = true })
	local s = m.GiantView.stats()
	print(string.format("  층 %d 바깥 %d 몸 %d 조각 %d 화살 %d 비 %d", s.layer, s.outer, s.body, s.fly, s.bolts, s.rain))
end

function scenes.giantrise()
	local m = giant({ at = -6.2 })
	run(m, 0.2)
	giantDump(m, "giant_rise0")
	run(m, 2.1)
	giantDump(m, "giant_rise")
end

function scenes.giantfight()
	local m = giant({ gone = 12 })
	rally(m, 1, 1)
	giantDump(m, "giant_first")
	m = giant({ gone = 76 })
	rally(m, 1, 1)
	run(m, 0.5)
	giantDump(m, "giant_peel")
	m = giant({ gone = 133 })
	rally(m, 3, 1)
	giantDump(m, "giant_mid")
end

function scenes.giantlayers()
	for n = 1, 6 do
		local m = giant({ gone = (n - 1) * 40 })
		run(m, 0.5)
		giantDump(m, "giant_layer" .. n)
	end
end

function scenes.giantlast()
	local m = giant({ gone = 208, storm = true })
	run(m, 1)
	rally(m, 3, 1)
	giantDump(m, "giant_last")
end

function scenes.giantdown()
	local m = giant({ gone = 230, storm = true })
	run(m, 0.5)
	m.giant = table.clone(m.giant)
	m.giant.result, m.giant.resultAt, m.giant.gone = "down", 1798500000 + m.sim.engine.sched.now, 240
	m.GiantView.set(m.giant)
	run(m, 0.8)
	giantDump(m, "giant_swell")
	run(m, 0.7)
	giantDump(m, "giant_smile")
	run(m, 0.65)
	giantDump(m, "giant_down")
	run(m, 1.5)
	giantDump(m, "giant_rain")
end

function scenes.giantleave()
	local m = giant({ gone = 96 })
	m.giant = table.clone(m.giant)
	m.giant.result, m.giant.resultAt = "leave", 1798500000 + m.sim.engine.sched.now
	m.GiantView.set(m.giant)
	run(m, 1.8)
	giantDump(m, "giant_wave")
	run(m, 4.6)
	giantDump(m, "giant_leave")
end

-- 성에서 쏘는 사람의 시작 화면. 성벽 너머로 거인의 머리가 올라온다.
function scenes.giantpeek()
	for _, shot in { { 3, 44, "a" }, { 3, 17.5, "b" }, { 3, 12.6, "c" }, { 3, 12.6, "up" }, { 9, 12.6, "c" }, { 9, 43.6, "a" } } do
		local stage = shot[1]
		local m = world(stage, { start = true, light = 3, tier = stage })
		m.GiantView.start()
		m.GiantView.set({
			id = 1,
			startsAt = 1798500000 + m.sim.engine.sched.now + shot[2] + 4,
			folks = 5,
			gone = 0,
			storm = false,
			result = "fight",
			resultAt = 0,
		})
		run(m, 3)
		pour(m, 1, 6, 3, false, 1, 0.8)
		if shot[3] == "up" then
			-- 플레이어가 고개를 든 모습
			m.look = m.eye + Vector3.new(0, 0.52, -1) * 100
			m.client.world.dm:GetService("Workspace").CurrentCamera.CFrame = CFrame.lookAt(m.eye, m.look)
			run(m, 0.05)
		end
		dump(m, "giant_peek" .. stage .. shot[3], { far = true })
	end
end

-- 서버까지 모두 돌린 진짜 화면에서 대박의 순간을 뽑는다.
--   환경 변수 SHOW(무엇), TOY(성 번호), TIMES(그 순간부터의 때), TOUCH=1, SKILLS=연사,폭풍,파괴,행운의 점수, CHARGE
function scenes.luck()
	local Bot = require("../../../tests/harness/Bot")
	local slot, what = tonumber(process.env.TOY) or 3, process.env.SHOW or "leap3"
	local touch = process.env.TOUCH ~= nil
	local t = {
		ok = function() end,
		sim = function(options)
			options.place = PLACE
			return Sim.new(options)
		end,
	}
	local sim, client = Bot.start(t, {
		client = { touch = touch, viewport = if touch then R.Vector2.new(568, 320) else R.Vector2.new(1280, 720) },
	})
	local other = nil
	if process.env.OTHER then
		other = sim:addClient({})
		sim:runUntil(function()
			return other:state() ~= nil
		end, 20)
	end
	local torso = R.Instance.new("Part")
	torso.Name = "UpperTorso"
	torso.Size = Vector3.new(2, 1.9, 1)
	torso.Transparency = 1
	torso.Parent = client.character
	local function dress(who, tier)
		local entry = Bot.entryOf(sim, who)
		for n = 1, tier do
			if n <= 10 then
				entry.profile.owned[n] = true
				entry.profile.gates[n] = true
			end
		end
		entry.profile.best, entry.profile.tier, entry.profile.equipped = tier, tier, tier
		local points = string.split(process.env.SKILLS or "0,0,0,0", ",")
		entry.profile.level = 61
		entry.profile.skills =
			{ fire = tonumber(points[1]), storm = tonumber(points[2]), crush = tonumber(points[3]), luck = tonumber(points[4]) }
		local rules = sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared.Rules")
		for key, value in rules.newSession(entry.profile) do
			entry.session[key] = value
		end
		return entry, rules
	end
	local function sync(entry)
		sim.sched:spawn(function()
			Bot.serverModule(sim, "PlayerService").changed(entry)
		end)
		sim:run(0.4)
	end
	local entry, rules = dress(client, slot)
	local m = { sim = sim, client = client, stage = slot, trails = {}, live = true }
	for _, name in { "ArrowFx", "LeapFx", "SkillFx", "StormFx", "LevelFx", "Banner" } do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	for _, name in { "Config", "Layout", "Formulas", "Theme" } do
		m[name] = client:require("ReplicatedStorage.Shared." .. name)
	end
	local x, z = m.Layout.startPoint(slot)
	m.x = m.Layout.stageX(slot)
	entry.session.bossHp[slot] = 1e15
	entry.session.charge = tonumber(process.env.CHARGE) or 0
	sync(entry)
	client:moveTo(x, z)
	client:aimAt(Vector3.new(m.Layout.targetCenter(slot, true)))
	local camera = client.world.dm:GetService("Workspace").CurrentCamera
	local function shoot()
		camera.CFrame = m.Layout.startView(client:position())
	end
	shoot()
	run(m, 1)
	shoot()
	local at = 0
	local function pierced()
		client:keyPress(R.Enum.KeyCode.T)
		local began = false
		local play = m.LeapFx.play
		m.LeapFx.play = function(...)
			began = true
			return play(...)
		end
		for _ = 1, 600 do
			run(m, 1 / 60)
			if began then
				break
			end
		end
	end
	if what == "leap3" or what == "leap2" then
		entry.profile.leapWait = { 0, 0 }
		entry.profile.leapWait[if what == "leap3" then 2 else 1] = 9999
		entry.session.bossHp[slot] = 1
		rules.nextIsSure(entry.profile)
		sync(entry)
		pierced()
	elseif what == "other" then
		local friend = dress(other, slot + 1)
		other:moveTo(m.Layout.startPoint(slot + 1))
		friend.profile.leapWait[2] = 450
		friend.session.bossHp[slot + 1] = 1
		rules.nextIsSure(friend.profile)
		sync(friend)
		other:aimAt(Vector3.new(m.Layout.targetCenter(slot + 1, true)))
		other:keyPress(R.Enum.KeyCode.T)
		local began = false
		local play = m.LeapFx.beacon
		m.LeapFx.beacon = function(...)
			began = true
			return play(...)
		end
		for _ = 1, 600 do
			run(m, 1 / 60)
			if began then
				break
			end
		end
	elseif what == "call" then
		-- SHOW=call CALL=파일의 함수. 운이 있어야 나오는 것을 바로 부른다
		client:keyPress(R.Enum.KeyCode.T)
		run(m, 0.6)
		local names = string.split(process.env.CALL, ".")
		local task = R.task or { delay = function(...)
			return sim.sched:delay(...)
		end }
		sim.sched:spawn(function()
			local point = Vector3.new(m.Layout.targetCenter(slot, true))
			if names[2] == "finale" then
				m.ArrowFx.finale(client:position(), point, slot, "default", slot, 0.7)
				task.delay(0.7, function()
					m.SkillFx.finale(point, true)
					m.ArrowFx.finale(client:position(), point, slot, "default", slot, 0.7)
				end)
				task.delay(1.4, function()
					m.SkillFx.finale(point, false)
				end)
			elseif names[2] == "domino" then
				client:require("ReplicatedStorage.Client.Rubble").topple(slot, 1)
				m.SkillFx.domino(slot, 1)
			elseif names[2] == "chain" then
				m.StormFx.chain()
				entry.session.charge = 1
			else
				m[names[1]][names[2]](slot)
			end
		end)
	elseif what == "level" then
		client:keyPress(R.Enum.KeyCode.T)
		run(m, 0.6)
		entry.profile.level += 1
		sync(entry)
		at = 0.4
	elseif what == "shoot" then
		client:keyPress(R.Enum.KeyCode.T)
	end
	local most = 0
	for index, word in string.split(process.env.TIMES or "0.5", ",") do
		local goal = tonumber(word)
		while at < goal - 1e-6 do
			client.world.stats.bulkMoved = 0
			run(m, 1 / 60)
			most = math.max(most, client.world.stats.bulkMoved or 0)
			at += 1 / 60
		end
		shoot()
		dump(m, "luck_" .. index)
	end
	print("한 프레임에 옮긴 파트", most, "오류", #sim:errors(), sim:errors()[1] or "")
end

for name, play in scenes do
	if not ONLY or ONLY == name then
		play()
	end
end
