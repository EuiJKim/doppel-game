-- 장면 내보내기: 쪽마다 주요 상태의 조각 배치를 장면 JSON 으로 쓴다(docs/scenes/<이름>.json).
-- 게임과 같은 모듈(Pages, Pose, Fold, Rules)로 계산하므로, 그림은 게임이 놓는 자리 그대로다.
--   실행(게임 폴더에서):  rojo build default.project.json -o build/PopupBook.rbxl && lune run tools/dump_scenes.luau
--   그리기(저장소 뿌리에서): asset-studio/.venv/bin/python games/popup-book/art/render_scene.py games/popup-book/docs/scenes

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Sim = require("../tests/harness/Sim")
local Solver = require("../tests/harness/Solver")

local sim = Sim.new({})
local world = sim.engine:createWorld("server", sim.placeBytes)
local function load(name)
	return sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
end
local Config, Pages, Pose, Fold, Rules = load("Config"), load("Pages"), load("Pose"), load("Fold"), load("Rules")
local PieceFactory, DragonClips, Theme = load("PieceFactory"), load("DragonClips"), load("Theme")
local R = Sim.R
local CFrame = R.CFrame

local function round(value)
	return math.floor(value * 10000 + 0.5) / 10000
end

local function components(cf)
	local list = { cf:GetComponents() }
	for index, value in list do
		list[index] = round(value)
	end
	return list
end

local IDENTITY = CFrame.new()

-- 책상, 표지, 쪽 종이, 등불(서버의 WorldBuilder 가 놓는 자리와 같다).
local function environment(items)
	for _, name in { "Desk", "BookCover", "PageSheet" } do
		table.insert(items, { piece = name, cf = components(IDENTITY), scale = 1 })
	end
	table.insert(items, { piece = "DeskLamp", cf = components(CFrame.new(-150, -3, -105) * CFrame.Angles(0, math.rad(35), 0)), scale = 1 })
end

local function box(name, x0, y0, z0, x1, y1, z1, color, transparency)
	return {
		name = name,
		shape = "Block",
		size = { round(x1 - x0), round(y1 - y0), round(z1 - z0) },
		cframe = { round((x0 + x1) / 2), round((y0 + y1) / 2), round((z0 + z1) / 2), 1, 0, 0, 0, 1, 0, 0, 0, 1 },
		color = color,
		material = "SmoothPlastic",
		transparency = transparency,
		canCollide = false,
	}
end

local function rgb(color)
	return { math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5) }
end

-- 사람 대역(키 5): 몸통과 머리.
local function person(parts, x, y, z, color)
	table.insert(parts, box("Body", x - 1, y, z - 0.5, x + 1, y + 3.6, z + 0.5, color))
	table.insert(parts, box("Head", x - 0.7, y + 3.6, z - 0.6, x + 0.7, y + 5, z + 0.6, { 252, 248, 240 }))
end

-- 한 쪽의 조각을 주어진 상태로 놓는다. angleOf(def) 는 접힌 각도(도).
local function pageItems(page, snap, angleOf, found)
	local items = {}
	environment(items)
	for _, def in page.pieces do
		local standing = Rules.holds(def.when, snap)
		if def.sticker and found and found[def.sticker] then
			standing = false
		end
		local flat = Pages.isFlat(def)
		local angle = if flat then 0 else angleOf(def)
		if not standing then
			angle = 90
		end
		local floating = def.at[2] > 0.5 or def.vanish == true
		if angle >= 89.9 and floating then
			continue -- 게임에서도 감춘다
		end
		local cf = Pose.cframe(def, snap, angle, 0) * PieceFactory.originOffset(def.piece, def.scale)
		table.insert(items, { piece = def.piece, cf = components(cf), scale = def.scale or 1 })
	end
	return items
end

local function pageParts(page, snap, people)
	local parts = {}
	for _, hazard in page.hazards do
		local r = hazard.rect
		local color = if hazard.kind == "water" then rgb(Theme.Ground.water) else rgb(Theme.Ground.gap)
		table.insert(parts, box("Hazard", r[1], 0, r[2], r[3], 0.1, r[4], color))
	end
	for number, shape in Pages.groundParts(page.index) do
		local rot = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
		if shape.disc then
			rot = { 0, -1, 0, 1, 0, 0, 0, 0, 1 }
		elseif shape.yaw ~= 0 then
			local c, s = math.cos(math.rad(shape.yaw)), math.sin(math.rad(shape.yaw))
			rot = { round(c), 0, round(s), 0, 1, 0, round(-s), 0, round(c) }
		end
		table.insert(parts, {
			name = "Paper" .. number,
			shape = if shape.disc then "Cylinder" else "Block",
			size = { round(shape.size[1]), round(shape.size[2]), round(shape.size[3]) },
			cframe = {
				round(shape.at[1]),
				round(shape.at[2]),
				round(shape.at[3]),
				rot[1],
				rot[2],
				rot[3],
				rot[4],
				rot[5],
				rot[6],
				rot[7],
				rot[8],
				rot[9],
			},
			color = shape.color,
			material = "SmoothPlastic",
			canCollide = false,
		})
	end
	for _, spot in people or {} do
		person(parts, spot[1], spot[2], spot[3], spot[4] or { 232, 90, 70 })
	end
	local _ = snap
	return parts
end

local CAMERA = { pos = { 0, 102, 142 }, look = { 0, 6, -7 }, fov = 40 }

local written = {}
local function write(name, items, parts, camera)
	local scene = { name = name, items = items, parts = parts, camera = camera or CAMERA }
	fs.writeFile("docs/scenes/" .. name .. ".json", serde.encode("json", scene, false))
	table.insert(written, string.format("%-22s 조각 %3d개, 그 밖의 파트 %2d개", name, #items, #parts))
end

-- 종이 용: 골격의 쉬는 자세 그대로(동작 자료는 넣지 않는다).
local function dragonItems(items)
	local rig = DragonClips.rig()
	if not rig then
		return
	end
	local home = CFrame.new(Config.Dragon.at[1], Config.Dragon.at[2], Config.Dragon.at[3])
	local worlds = {}
	for _, joint in rig.joints do
		local rest = CFrame.new(joint.offset[1], joint.offset[2], joint.offset[3])
		if joint.rot then
			rest = CFrame.new(joint.offset[1], joint.offset[2], joint.offset[3], joint.rot[1], joint.rot[2], joint.rot[3], joint.rot[4])
		end
		local parent = if joint.parent then worlds[joint.parent] else home
		local worldCf = parent * rest
		worlds[joint.name] = worldCf
		if joint.piece then
			local c = joint.pieceCFrame
			local offset = CFrame.new(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[12])
			table.insert(items, { piece = joint.piece, cf = components(worldCf * offset), scale = joint.pieceScale or 1 })
		end
	end
end

if not fs.isDir("docs/scenes") then
	fs.writeDir("docs/scenes")
end

for index = 1, Config.PAGES do
	local page = Pages.get(index)
	local startSnap = Rules.staticSnap(page, {}, page.night)
	local start = { page.start[1], 0, page.start[2] }
	local function upright()
		return 0
	end

	-- 1) 처음 모습
	local items = pageItems(page, startSnap, upright)
	if index == Config.PAGES then
		dragonItems(items)
	end
	write("page" .. index .. "_start", items, pageParts(page, startSnap, { start }))

	if page.tab then
		-- 2) 풀이를 따라간 뒤: 장치가 모두 움직인 모습. 낮밤은 풀이가 끝났을 때의 것.
		local solver = Solver.new({ Rules = Rules, Pages = Pages, Config = Config }, index, {})
		local ok, why = solver:run()
		assert(ok, "풀이가 통하지 않는다: " .. tostring(why))
		local values = {}
		for _, def in page.mechs do
			values[def.id] = 1
		end
		local solved = Rules.staticSnap(page, values, solver.book.night)
		local tab = page.tab
		local people = { { (tab[1] + tab[3]) / 2, 0, (tab[2] + tab[4]) / 2 } }
		write("page" .. index .. "_solved", pageItems(page, solved, upright, { true, true, true }), pageParts(page, solved, people))

		-- 3) 접히는 중: 바깥쪽 조각은 이미 눕고, 안쪽 조각은 아직 움찔한 채 기다린다.
		local moment = Fold.antiHold() + 0.45
		local folding = pageItems(page, startSnap, function(def)
			return Fold.fallAngle(Pages.pieceHeight(def), Pages.pieceU(def), moment)
		end)
		write("page" .. index .. "_folding", folding, pageParts(page, startSnap, {}))
	end

	-- 4) 솟는 중: 안쪽 조각은 서는 자리를 지나쳐 흔들리고, 바깥쪽 조각은 아직 누워 있다.
	if index == 1 or index == 4 then
		local rising = pageItems(page, startSnap, function(def)
			return Fold.riseAngle(Pages.pieceHeight(def), Pages.pieceU(def), 0.55)
		end)
		write("page" .. index .. "_rising", rising, pageParts(page, startSnap, {}))
	end
end

-- 5쪽: 용이 쉬는 동안(첫 탭이 내려온 모습)과 내려찍기 예고.
do
	local page = Pages.get(Config.PAGES)
	local rest = Rules.staticSnap(page, {}, page.night, 1, 0)
	local items = pageItems(page, rest, function()
		return 0
	end)
	dragonItems(items)
	local people = { { -16, 0, -2 }, { 30, 0, 20, { 38, 150, 160 } } }
	write("page5_dragon_rest", items, pageParts(page, rest, people))

	local warn = Rules.staticSnap(page, {}, page.night, 0, 0)
	items = pageItems(page, warn, function()
		return 0
	end)
	dragonItems(items)
	local reach = DragonClips.slamReach()
	local tx, tz = Config.Dragon.at[1], Config.Dragon.at[3] + reach
	local scale = Config.Dragon.slamRadius * 2 / 14
	table.insert(
		items,
		{ piece = "SlamShadow", cf = components(CFrame.new(tx, 0.24, tz) * PieceFactory.originOffset("SlamShadow", scale)), scale = scale }
	)
	write("page5_dragon_slam", items, pageParts(page, warn, { { tx + 12, 0, tz + 4 } }))
end

table.sort(written)
for _, line in written do
	print(line)
end
print(#written .. "개 장면을 docs/scenes 에 썼다")
