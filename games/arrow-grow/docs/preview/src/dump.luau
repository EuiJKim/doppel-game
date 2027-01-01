-- 미리보기용: 흉내 엔진에서 실제 게임 코드로 장면을 만들고, 보이는 파트를 JSON 으로 뽑는다.
--   게임 폴더에서: rojo build default.project.json -o <장소 파일>
--                  lune run docs/preview/src/dump.luau <장소 파일> <결과 폴더> [장면 이름]
-- 뽑은 것은 render.py 가 그린다. 빛 조각(파티클)은 여기 나오지 않는다.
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
	local client = sim:addClient({ scripts = false, position = Vector3.new(0, 3, 0) })
	local m = {}
	for _, name in { "ArrowFx", "StageView", "ClientState", "Rubble", "DebrisPool", "Bodies" } do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	for _, name in { "Config", "Layout", "Formulas", "Theme" } do
		m[name] = client:require("ReplicatedStorage.Shared." .. name)
	end
	local x = m.Layout.stageX(stage)
	client:moveTo(x + (options.dx or 4), options.z or 8)
	local camera = client.world.dm:GetService("Workspace").CurrentCamera
	local eye = Vector3.new(x + (options.ex or 15), options.ey or 9, options.ez or 30)
	local look = Vector3.new(x + (options.lx or 0), options.ly or m.Config.Stages[stage].bossH * 0.62, m.Layout.WALL_Z)
	camera.CFrame = CFrame.lookAt(eye, look)

	local gates, gateHp, bossHp, golden = {}, {}, {}, {}
	for i, def in m.Config.Stages do
		gates[i] = i <= stage and not options.gate
		gateHp[i], bossHp[i], golden[i] = def.gateHp, def.bossHp, 0
	end
	if options.golden then
		golden[stage] = 1e12
	end
	m.ClientState.set({
		profile = { equipped = options.tier or stage, gates = gates, skin = options.skin or "default" },
		session = { gateHp = gateHp, bossHp = bossHp, goldenEnd = golden, charge = 0, stormEnd = 0 },
	})
	m.StageView.start()
	m.ArrowFx.start()
	client.world.running = true
	sim:run(0.3)
	m.sim, m.client, m.stage, m.x, m.eye, m.look = sim, client, stage, x, eye, look
	m.bow = client:position() + Vector3.new(1, 1.5, -1.5)
	return m
end

-- 서버 없이 결과를 꾸며 넣는다.
local function hit(m, point, share, extra)
	local def = m.Config.Stages[m.stage]
	local gate = not m.ClientState.get().profile.gates[m.stage]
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
		m.sim:run(1 / rate)
		hit(m, aim, from + (to - from) * n / shots)
	end
end

local function dump(m, name, extra)
	local parts, trails = {}, {}
	local workspace = m.client.world.dm:GetService("Workspace")
	for _, item in workspace:GetDescendants() do
		if item:IsA("BasePart") and item.Transparency < 1 and item.Name ~= "RightHand" then
			local cf = item.CFrame
			local p = cf.Position
			if p.Y > -30 and math.abs(p.X - m.x) < 420 then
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
	local sky = m.Theme.Sky[m.stage] or m.Theme.Day
	local out = {
		parts = parts,
		trails = trails,
		eye = { m.eye.X, m.eye.Y, m.eye.Z },
		look = { m.look.X, m.look.Y, m.look.Z },
		root = { m.client:position().X, 3, m.client:position().Z },
		night = sky.clock ~= nil,
		haze = { sky.haze.R, sky.haze.G, sky.haze.B },
		density = sky.density,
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

function scenes.pour()
	local m = world(5, { ex = 20, ey = 11, ez = 24, ly = 20, lx = -3 })
	pour(m, 2.4, 6, 3, false, 1, 0.62)
	pour(m, 1.9, 8, 6, true, 0.62, 0.35)
	m.ArrowFx.volley(m.bow, m.StageView.aimPoint(5, 1), 5, "default", 6, true, 5)
	m.sim:run(0.16)
	dump(m, "pour")
end

function scenes.finale()
	local m = world(7, { ex = -14, ey = 9, ez = 34, ly = 40, lx = 14 })
	pour(m, 1.6, 8, 8, true, 0.8, 0.55)
	local aim = m.StageView.aimPoint(7, 0)
	m.ArrowFx.finale(m.bow, aim, 7, "default", 7)
	m.sim:run(0.2 + 0.3)
	dump(m, "finale_fall")
	m.sim:run(0.2)
	hit(m, aim, 0.2, { finale = true })
	m.sim:run(0.2)
	dump(m, "finale")
end

function scenes.moon()
	local m = world(10, { ex = 30, ey = 8, ez = 33, ly = 46, lx = -2 })
	pour(m, 2.2, 8, 12, true, 0.9, 0.5)
	m.sim:run(0.8)
	m.ArrowFx.volley(m.bow, m.StageView.aimPoint(10, 1), 10, "default", 12, true, 10)
	m.sim:run(0.1)
	m.ArrowFx.volley(m.bow, m.StageView.aimPoint(10, 1), 10, "default", 12, true, 10)
	m.sim:run(0.24)
	dump(m, "moon")
end

function scenes.collapse()
	local m = world(6, { ex = 34, ey = 16, ez = 52, ly = 30, lx = 0 })
	pour(m, 1, 6, 4, false, 1, 0.5)
	m.StageView.collapse(6)
	m.sim:run(0.72)
	dump(m, "collapse")
	m.sim:run(3)
	dump(m, "ruin")
end

function scenes.castles()
	for stage = 6, 10 do
		local m = world(stage, { ex = 20, ey = 22, ez = 82, ly = 46, gate = stage % 2 == 0 })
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

for name, run in scenes do
	if not ONLY or ONLY == name then
		run()
	end
end
