--!strict
-- 성벽과 탑의 잔손질, 1~5번 성의 저마다 다른 꼭대기와 안채, 길가의 볼거리, 바닥의 결.
-- WorldBuilder 가 큰 덩어리를 세운 뒤에 부른다.
--   Detail 표시가 붙은 것은 작은 장식이다. 부딪히지도 겨눠지지도 않고, 성이 무너질 때 덩이가 되지 않고 사라진다.
--   벽에 붙은 장식은 그 자리의 벽 칸이 떨어질 때 같이 사라진다(Rubble 이 표시를 보고 한다).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Theme = require(Shared:WaitForChild("Theme"))

local CastleDetail = {}

local WALL_Z = Layout.WALL_Z
local PLASTIC, NEON, WOOD = Enum.Material.SmoothPlastic, Enum.Material.Neon, Enum.Material.Wood
local METAL, GRASS, SLATE = Enum.Material.Metal, Enum.Material.Grass, Enum.Material.Slate
local BLACK, WHITE = Color3.new(0, 0, 0), Color3.new(1, 1, 1)

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local STRAW, STRAW_DARK = rgb(226, 184, 92), rgb(188, 142, 66)
local LOG, LOG_DARK = rgb(146, 102, 62), rgb(98, 68, 44)
local BARK, BARK_DARK = rgb(118, 82, 56), rgb(84, 58, 42)
local MOSS = rgb(86, 134, 62)
local STEEL, STEEL_DARK = rgb(168, 176, 192), rgb(70, 76, 92)
local GOLD, GOLD_LIGHT = rgb(250, 196, 52), rgb(255, 232, 140)
local ICE, ICE_LIGHT = rgb(120, 214, 250), rgb(214, 246, 255)
local LEAF, LEAF_LIGHT = rgb(62, 128, 60), rgb(104, 168, 74)

-- 탑 몸통의 색과 재질. 없으면 벽과 같다. round 는 둥근 기둥.
export type TowerLook = { color: Color3, material: Enum.Material, round: boolean?, cap: Color3 }
CastleDetail.Towers = {
	[1] = { color = LOG, material = Enum.Material.WoodPlanks, cap = LOG_DARK },
	[2] = { color = rgb(112, 118, 132), material = METAL, cap = STEEL_DARK },
	[3] = { color = rgb(244, 224, 172), material = Enum.Material.Sandstone, cap = GOLD },
	[4] = { color = rgb(190, 214, 240), material = Enum.Material.Marble, cap = ICE },
	[5] = { color = BARK, material = WOOD, round = true, cap = BARK_DARK },
} :: { [number]: TowerLook }

----------------------------------------------------------------------------------------------------
-- 조각 만들기

local function make(parent: Instance, name: string, cf: CFrame, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanTouch = false
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

local function egg(parent: Instance, name: string, cf: CFrame, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = make(parent, name, cf, size, color, material)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

-- 위로 선 원기둥. cf 의 위쪽(Y)이 기둥의 길이 방향이다.
local function post(
	parent: Instance,
	name: string,
	cf: CFrame,
	diameter: number,
	height: number,
	color: Color3,
	material: Enum.Material
): Part
	local part = make(parent, name, cf * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(height, diameter, diameter), color, material)
	part.Shape = Enum.PartType.Cylinder
	return part
end

-- 앞(+Z)에서 보면 세모꼴인 지붕이나 뾰족한 끝. 쐐기 둘을 등을 맞대어 세운다. cf 는 밑변의 가운데.
-- 쐐기는 뒤(+Z) 쪽이 높다. 그래서 왼쪽 것은 뒤를 오른쪽으로, 오른쪽 것은 뒤를 왼쪽으로 돌린다.
local function gable(
	parent: Instance,
	name: string,
	cf: CFrame,
	width: number,
	height: number,
	depth: number,
	color: Color3,
	material: Enum.Material
)
	for _, side in { -1, 1 } do
		local part = make(
			parent,
			name,
			cf * CFrame.new(side * width / 4, height / 2, 0) * CFrame.Angles(0, -side * math.pi / 2, 0),
			Vector3.new(depth, height, width / 2),
			color,
			material
		)
		part.Shape = Enum.PartType.Wedge
	end
end

local function detail(part: Part): Part
	part.CanCollide = false
	part.CanQuery = false
	part:SetAttribute("Detail", true)
	return part
end

local function flat(part: Part): Part
	part.CastShadow = false
	return detail(part)
end

local function pole(parent: Instance, x: number, y: number, z: number, color: Color3)
	make(parent, "FlagPole", at(x, y + 4.5, z), Vector3.new(0.5, 9, 0.5), rgb(60, 60, 64), METAL)
	make(parent, "Flag", at(x + 2.75, y + 7, z), Vector3.new(5, 3, 0.3), color, Enum.Material.Fabric)
end

-- 수정 기둥 하나: 몸통과 뾰족한 끝
local function crystal(parent: Instance, name: string, cf: CFrame, width: number, height: number, color: Color3, clear: number)
	local body =
		make(parent, name, cf * CFrame.new(0, height * 0.35, 0), Vector3.new(width, height * 0.7, width), color, Enum.Material.Glass)
	body.Transparency = clear
	gable(parent, name, cf * CFrame.new(0, height * 0.7, 0), width, height * 0.3, width, color:Lerp(WHITE, 0.35), Enum.Material.Ice)
end

----------------------------------------------------------------------------------------------------
-- 탑 꼭대기. side 는 왼쪽 -1, 오른쪽 1. y 는 탑 머리의 윗면.

export type Top = (parent: Instance, look: Theme.StageLook, cx: number, cz: number, w: number, y: number, side: number) -> ()

CastleDetail.Tops = {
	-- 1. 숲의 나무 망루: 기둥 넷 위에 짚 지붕
	function(parent, look, cx, cz, w, y, _side)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				post(parent, "LookoutPost", at(cx + sx * (w / 2 - 0.6), y + 3.5, cz + sz * (w / 2 - 0.4)), 1.3, 7, LOG_DARK, WOOD)
			end
		end
		gable(parent, "Thatch", at(cx, y + 6.4, cz), w + 7, 9, w + 6, STRAW, Enum.Material.Grass)
		pole(parent, cx, y + 15, cz, look.flag)
	end,
	-- 2. 쇠 성채: 눈 틈이 붉게 빛나는 투구와 양옆의 창끝
	function(parent, _look, cx, cz, w, y, _side)
		egg(parent, "Helmet", at(cx, y + 3, cz), Vector3.new(w + 2, 25, w + 3), STEEL, METAL)
		make(parent, "HelmetRim", at(cx, y + 0.9, cz), Vector3.new(w + 3.4, 1.8, w + 4.4), STEEL_DARK, METAL)
		local slit = make(parent, "HelmetSlit", at(cx, y + 6, cz + w / 2 + 0.4), Vector3.new(w * 0.6, 1.5, 2), rgb(255, 74, 50), NEON)
		slit.CastShadow = false
		make(parent, "Crest", at(cx, y + 14.5, cz + 1), Vector3.new(1.6, 7, w * 0.8), rgb(44, 96, 210), Enum.Material.Fabric)
		for _, sx in { -1, 1 } do
			gable(parent, "SpearTip", at(cx + sx * (w / 2 + 1.5), y + 1, cz + w / 2 + 1), 2.6, 11, 1.4, rgb(206, 212, 224), METAL)
		end
	end,
	-- 3. 금 궁전: 양파 모양 금 지붕
	function(parent, _look, cx, cz, w, y, _side)
		post(parent, "Drum", at(cx, y + 2, cz), w * 0.82, 4, rgb(255, 244, 214), Enum.Material.Marble)
		egg(parent, "Onion", at(cx, y + 9.5, cz), Vector3.new(w + 1.5, 15, w + 1.5), GOLD, Enum.Material.Foil)
		egg(parent, "OnionNeck", at(cx, y + 17, cz), Vector3.new(w * 0.36, 11, w * 0.36), GOLD, Enum.Material.Foil)
		post(parent, "OnionSpire", at(cx, y + 24, cz), 0.8, 9, GOLD_LIGHT, METAL)
		local bead = egg(parent, "OnionBead", at(cx, y + 25, cz), Vector3.new(2.6, 2.6, 2.6), rgb(226, 54, 66), PLASTIC)
		bead.CastShadow = false
		make(parent, "Flag", at(cx + 2.9, y + 27.3, cz), Vector3.new(5, 2.6, 0.3), rgb(214, 58, 58), Enum.Material.Fabric)
	end,
	-- 4. 수정 성: 저마다 다르게 기운 수정 셋
	function(parent, _look, cx, cz, w, y, side)
		crystal(parent, "Crystal", at(cx, y - 1, cz) * CFrame.Angles(0, 0.3, -side * 0.06), w * 0.5, 30, ICE, 0.12)
		crystal(
			parent,
			"Crystal",
			at(cx + side * w * 0.3, y - 1, cz + 3) * CFrame.Angles(0, -0.3, -side * 0.34),
			w * 0.32,
			19,
			ICE_LIGHT,
			0.08
		)
		gable(
			parent,
			"Crystal",
			at(cx - side * w * 0.34, y - 0.5, cz + 4) * CFrame.Angles(0, 0, side * 0.3),
			w * 0.3,
			13,
			w * 0.28,
			rgb(150, 150, 246),
			Enum.Material.Glass
		)
	end,
	-- 5. 거대한 나무: 둥치 위에 우거진 잎
	function(parent, _look, cx, cz, w, y, side)
		egg(parent, "Canopy", at(cx, y + 5, cz + 1), Vector3.new(w + 15, 20, w + 12), LEAF, GRASS)
		egg(parent, "Canopy", at(cx + side * 9, y + 13, cz + 3), Vector3.new(w + 2, 15, w), LEAF_LIGHT, GRASS)
		egg(parent, "Canopy", at(cx - side * 6, y + 15, cz - 1), Vector3.new(w + 1, 17, w), rgb(80, 148, 66), GRASS)
		post(parent, "Branch", at(cx - side * (w / 2 + 3), y - 11, cz + 4) * CFrame.Angles(0, 0, side * 0.95), 3.2, 13, BARK_DARK, WOOD)
		egg(parent, "Canopy", at(cx - side * (w / 2 + 8), y - 6, cz + 4), Vector3.new(13, 9, 12), LEAF_LIGHT, GRASS)
	end,
} :: { Top }

----------------------------------------------------------------------------------------------------
-- 성벽 너머로 솟은 안채. 멀리서도 몇 번 성인지 안다.

type Keep = (parent: Instance, look: Theme.StageLook, x: number, def: any) -> ()

local KEEPS: { Keep } = {
	-- 1. 문 위의 나무 누각
	function(parent, _look, x, def)
		local w = def.gateW + 8
		make(parent, "Loft", at(x, def.wallH + 5, WALL_Z - 5), Vector3.new(w, 7, 9), LOG, Enum.Material.WoodPlanks)
		gable(parent, "Thatch", at(x, def.wallH + 8.2, WALL_Z - 5), w + 6, 8, 14, STRAW, GRASS)
		flat(make(parent, "LoftWindow", at(x, def.wallH + 5.2, WALL_Z - 0.4), Vector3.new(w * 0.62, 2.6, 0.4), rgb(255, 196, 96), NEON))
		flat(make(parent, "LoftBeam", at(x, def.wallH + 1.9, WALL_Z - 0.1), Vector3.new(w + 1.6, 1.2, 1.2), LOG_DARK, WOOD))
	end,
	-- 2. 창끝을 두른 네모난 쇠 본성
	function(parent, _look, x, def)
		local y = def.wallH + 16
		make(parent, "IronKeep", at(x, def.wallH + 4, WALL_Z - 18), Vector3.new(26, 24, 14), rgb(96, 102, 116), METAL)
		make(parent, "IronBelt", at(x, y - 3, WALL_Z - 18), Vector3.new(28, 2.4, 16), STEEL_DARK, METAL)
		for n = -1, 1 do
			gable(parent, "SpearTip", at(x + n * 10.5, y, WALL_Z - 12), 4.4, if n == 0 then 19 else 12, 2, rgb(206, 212, 224), METAL)
		end
	end,
	-- 3. 한가운데의 큰 금 지붕과 붉은 보석
	function(parent, _look, x, def)
		local y = def.wallH
		post(parent, "Drum", at(x, y + 3, WALL_Z - 20), 27, 10, rgb(255, 244, 214), Enum.Material.Marble)
		egg(parent, "Onion", at(x, y + 16, WALL_Z - 20), Vector3.new(33, 28, 30), GOLD, Enum.Material.Foil)
		egg(parent, "OnionNeck", at(x, y + 31, WALL_Z - 20), Vector3.new(11, 17, 11), GOLD, Enum.Material.Foil)
		post(parent, "OnionSpire", at(x, y + 41, WALL_Z - 20), 1, 8, GOLD_LIGHT, METAL)
		egg(parent, "OnionBead", at(x, y + 45, WALL_Z - 20), Vector3.new(4, 4, 4), rgb(226, 54, 66), PLASTIC)
	end,
	-- 4. 부채처럼 솟은 큰 수정
	function(parent, _look, x, def)
		local y = def.wallH - 4
		crystal(parent, "Crystal", at(x, y, WALL_Z - 20) * CFrame.Angles(0, 0.4, 0), 13, 54, ICE, 0.12)
		for _, side in { -1, 1 } do
			gable(
				parent,
				"Crystal",
				at(x + side * 11, y, WALL_Z - 18) * CFrame.Angles(0, 0, -side * 0.34),
				9,
				40,
				7,
				if side < 0 then rgb(150, 150, 246) else ICE_LIGHT,
				Enum.Material.Glass
			)
		end
	end,
	-- 5. 성을 품은 거대한 나무
	function(parent, _look, x, def)
		local y = def.wallH
		post(parent, "GiantTrunk", at(x, y + 12, WALL_Z - 24), 20, 44, BARK, WOOD)
		egg(parent, "Canopy", at(x, y + 46, WALL_Z - 24), Vector3.new(74, 36, 34), LEAF, GRASS)
		egg(parent, "Canopy", at(x - 26, y + 36, WALL_Z - 20), Vector3.new(40, 24, 28), rgb(80, 148, 66), GRASS)
		egg(parent, "Canopy", at(x + 27, y + 38, WALL_Z - 20), Vector3.new(42, 25, 28), LEAF_LIGHT, GRASS)
		egg(parent, "Canopy", at(x + 6, y + 60, WALL_Z - 24), Vector3.new(46, 26, 28), LEAF_LIGHT, GRASS)
	end,
}

----------------------------------------------------------------------------------------------------
-- 성벽의 결

-- 벽 날개 안의 자리(가로 0~1, 세로 0~1)와 크기. 횃불과 안내판 자리는 비워 둔다.
local STONES = {
	{ 0.72, 0.2, 4.4, 2 },
	{ 0.3, 0.46, 3.4, 1.8 },
	{ 0.84, 0.62, 3, 1.9 },
	{ 0.46, 0.84, 4, 1.7 },
}

-- 튀어나온 돌
local function stones(parent: Instance, index: number, look: Theme.StageLook, count: number)
	local def = Config.Stages[index]
	local x = Layout.stageX(index)
	local from = def.gateW / 2 + 2
	local wide = def.castleW / 2 - def.towerW - from
	local big = math.clamp(def.wallH / 30, 1, 1.5)
	for _, side in { -1, 1 } do
		for n = 1, count do
			local spot = STONES[n]
			local u = if side < 0 then (spot[1] + 0.13) % 0.9 else spot[1]
			local w = math.min(spot[3] * big, wide * 0.5)
			local shade = if index == 10
				then look.wall -- 끝없는 성의 색을 갈아입을 수 있게 벽과 똑같은 색으로 둔다
				elseif (n + (if side < 0 then 1 else 0)) % 2 == 0 then look.wall:Lerp(WHITE, 0.16)
				else look.wall:Lerp(BLACK, 0.14)
			detail(
				make(
					parent,
					"Stone",
					at(x + side * (from + math.clamp(u * wide, w / 2, wide - w / 2)), def.wallH * spot[2], WALL_Z + 0.1),
					Vector3.new(w, spot[4] * big, 1.1),
					shade,
					look.wallMaterial
				)
			)
		end
	end
end

-- 벽 아래 받침, 위의 돌띠, 화살 구멍
local function courses(parent: Instance, index: number, look: Theme.StageLook)
	local def = Config.Stages[index]
	local x = Layout.stageX(index)
	local from = def.gateW / 2 + 2
	local wide = def.castleW / 2 - def.towerW - from
	for _, side in { -1, 1 } do
		local cx = x + side * (from + wide / 2)
		detail(make(parent, "Plinth", at(cx, 1.3, WALL_Z + 0.3), Vector3.new(wide, 2.6, 1.6), look.trim, look.wallMaterial))
		detail(make(parent, "Course", at(cx, def.wallH - 0.9, WALL_Z + 0.2), Vector3.new(wide, 1.3, 1.5), look.trim, look.wallMaterial))
		local hole = x + side * (from + wide * 0.56)
		local y = def.wallH * 0.66
		flat(make(parent, "SlitFrame", at(hole, y, WALL_Z + 0.12), Vector3.new(2.6, 6, 0.8), look.trim, look.wallMaterial))
		flat(make(parent, "Slit", at(hole, y, WALL_Z + 0.4), Vector3.new(0.8, 4.6, 0.5), rgb(22, 20, 24), PLASTIC))
	end
end

-- 탑의 모서리 돌, 받침, 창틀과 창턱
local function towers(parent: Instance, index: number, look: Theme.StageLook)
	local def = Config.Stages[index]
	local x = Layout.stageX(index)
	local tower = CastleDetail.Towers[index]
	local front = WALL_Z + 3
	for _, side in { -1, 1 } do
		local cx = x + side * (def.castleW / 2 - def.towerW / 2)
		if not tower.round then
			detail(
				make(
					parent,
					"TowerFoot",
					at(cx, 1.8, front - def.towerW / 2),
					Vector3.new(def.towerW + 1.8, 3.6, def.towerW + 2.6),
					look.trim,
					look.wallMaterial
				)
			)
			-- 모서리 돌은 길고 짧은 것이 번갈아 놓인다.
			for n = 0, 3 do
				local edge = if n % 2 == 0 then -1 else 1
				local long = if n < 2 then 4.4 else 3.2
				detail(
					make(
						parent,
						"Quoin",
						at(cx + edge * (def.towerW / 2 + 0.3 - long / 2), def.towerH * (0.3 + n * 0.19), front - 0.9),
						Vector3.new(long, if index == 2 then 1.6 else 2.8, 2.6),
						tower.cap,
						if index == 1 then WOOD else look.wallMaterial
					)
				)
			end
		end
		for _, ratio in { 0.45, 0.72 } do
			local y = def.towerH * ratio
			flat(make(parent, "WindowFrame", at(cx, y + 0.3, front + 0.02), Vector3.new(3.8, 6.4, 0.3), tower.cap, look.wallMaterial))
			detail(make(parent, "WindowSill", at(cx, y - 2.8, front + 0.5), Vector3.new(5, 0.8, 1.4), look.trim, look.wallMaterial))
		end
	end
end

-- 성마다 하나씩 더 있는 것
local EXTRAS: { (parent: Instance, look: Theme.StageLook, x: number, def: any) -> () } = {
	-- 이끼
	function(parent, _look, x, def)
		local half = def.gateW / 2
		for n, spot in { { -half - 9, 4, 5, 3.6 }, { half + 7.5, 3.4, 6.4, 2.6 }, { half + 11, 9, 3.4, 4.4 } } do
			local patch = egg(
				parent,
				"Moss",
				at(x + spot[1], spot[2], WALL_Z + 0.2) * CFrame.Angles(0, 0, n * 0.3 - 0.7),
				Vector3.new(spot[3], spot[4], 0.9),
				MOSS:Lerp(LEAF_LIGHT, n % 2 * 0.4),
				GRASS
			)
			flat(patch)
		end
	end,
	-- 못이 박힌 쇠띠
	function(parent, _look, x, def)
		for _, side in { -1, 1 } do
			local cx = x + side * (def.castleW / 2 - def.towerW / 2)
			detail(
				make(parent, "TowerBand", at(cx, def.towerH * 0.58, WALL_Z - 4.4), Vector3.new(def.towerW + 1, 1.8, 16), STEEL_DARK, METAL)
			)
		end
	end,
	-- 금 마름모
	function(parent, _look, x, def)
		for _, side in { -1, 1 } do
			local cx = x + side * (def.gateW / 2 + 9.5)
			local gem = make(
				parent,
				"Lozenge",
				at(cx, def.wallH * 0.36, WALL_Z + 0.25) * CFrame.Angles(0, 0, math.pi / 4),
				Vector3.new(3.4, 3.4, 0.8),
				GOLD,
				Enum.Material.Foil
			)
			flat(gem)
		end
	end,
	-- 벽에서 자라난 얼음 조각
	function(parent, _look, x, def)
		for _, side in { -1, 1 } do
			local shard = make(
				parent,
				"Shard",
				at(x + side * (def.gateW / 2 + 15), 4, WALL_Z + 1) * CFrame.Angles(0.2, side * math.pi / 2, side * 0.2),
				Vector3.new(3, 11, 4),
				ICE,
				Enum.Material.Ice
			)
			shard.Shape = Enum.PartType.Wedge
			detail(shard)
		end
	end,
	-- 벽을 타고 내려온 뿌리와 탑 밑동의 뿌리, 덩굴
	function(parent, _look, x, def)
		for _, side in { -1, 1 } do
			local cx = x + side * (def.castleW / 2 - def.towerW / 2)
			for n = -1, 1 do
				detail(
					post(
						parent,
						"Root",
						at(cx + n * 8.5, 3.4, WALL_Z + 3.2 - math.abs(n)) * CFrame.Angles(0.5, 0, -n * 0.62),
						4.6 - math.abs(n) * 0.6,
						14,
						BARK_DARK,
						WOOD
					)
				)
			end
			local wing = x + side * (def.gateW / 2 + 14)
			for n = 0, 2 do
				flat(
					egg(
						parent,
						"Vine",
						at(wing + side * (n * 3.6 - 1), def.wallH - 5 - n * 3, WALL_Z + 0.4) * CFrame.Angles(0, 0, side * (n - 1) * 0.12),
						Vector3.new(3.4, 15 + n * 6, 1),
						if n == 1 then LEAF_LIGHT else LEAF,
						GRASS
					)
				)
			end
		end
	end,
}

-- 성 하나를 꾸민다. 1~5번은 모두, 6~10번은 튀어나온 돌만(이미 저마다의 모습이 있다).
function CastleDetail.castle(parent: Instance, index: number)
	local look = Theme.Stages[index]
	if index > 5 then
		stones(parent, index, look, 3)
		return
	end
	local def = Config.Stages[index]
	local x = Layout.stageX(index)
	stones(parent, index, look, if index == 1 or index == 3 then 4 else 3)
	courses(parent, index, look)
	towers(parent, index, look)
	KEEPS[index](parent, look, x, def)
	EXTRAS[index](parent, look, x, def)
end

----------------------------------------------------------------------------------------------------
-- 길가의 볼거리. 모두 길 남쪽에 있어 쏘는 선을 가리지 않는다.

type Sight = { x: number, z: number, r: number, build: (parent: Instance, x: number, z: number) -> () }

local function disc(parent: Instance, name: string, x: number, y: number, z: number, diameter: number, thick: number, color: Color3)
	local part = make(parent, name, at(x, y, z) * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(thick, diameter, diameter), color, PLASTIC)
	part.Shape = Enum.PartType.Cylinder
end

CastleDetail.Sights = {
	-- 과녁 허수아비: 짚 몸통에 과녁을 달고 밀짚모자를 썼다
	{
		x = Layout.stageX(1) - 20,
		z = 36,
		r = 9,
		build = function(parent, x, z)
			post(parent, "DummyPole", at(x, 3.5, z), 0.8, 7, LOG_DARK, WOOD)
			make(parent, "DummyArms", at(x, 6, z) * CFrame.Angles(0, 0, 0.08), Vector3.new(8, 0.8, 0.8), LOG, WOOD)
			disc(parent, "DummyRing", x, 5.4, z - 0.9, 5, 1, rgb(244, 240, 228))
			disc(parent, "DummyRing", x, 5.4, z - 1.1, 3.4, 1, rgb(214, 58, 50))
			disc(parent, "DummyRing", x, 5.4, z - 1.3, 1.5, 1, rgb(255, 212, 70))
			egg(parent, "DummyHead", at(x, 9.2, z), Vector3.new(3, 3.2, 3), STRAW, GRASS)
			egg(parent, "DummyHat", at(x, 10.5, z), Vector3.new(6.4, 1.4, 6.4), STRAW_DARK, GRASS)
		end,
	},
	-- 짐수레
	{
		x = Layout.stageX(2) - 14,
		z = 36.5,
		r = 11,
		build = function(parent, x, z)
			make(parent, "CartBed", at(x, 3, z) * CFrame.Angles(0, 0, 0.07), Vector3.new(11, 1, 6), LOG, Enum.Material.WoodPlanks)
			make(parent, "CartShaft", at(x - 8.5, 2, z) * CFrame.Angles(0, 0, 0.32), Vector3.new(8, 0.6, 0.6), LOG_DARK, WOOD)
			for _, side in { -1, 1 } do
				disc(parent, "CartWheel", x + 1, 2.4, z + side * 3.5, 4.8, 0.7, LOG_DARK)
				disc(parent, "CartHub", x + 1, 2.4, z + side * 3.9, 1.5, 0.7, rgb(190, 150, 84))
			end
			egg(parent, "CartHay", at(x + 1, 4.4, z), Vector3.new(9, 4.6, 6), STRAW, GRASS)
			post(parent, "CartBarrel", at(x + 9, 1.6, z + 1), 2.8, 3.2, rgb(160, 92, 52), WOOD)
		end,
	},
	-- 풍차(날개는 화면 쪽 Life 가 돌린다)
	{
		x = (Layout.stageX(2) + Layout.stageX(3)) / 2 + 6,
		z = 54,
		r = 15,
		build = function(parent, x, z)
			post(parent, "MillTower", at(x, 11, z), 11, 22, rgb(244, 234, 212), Enum.Material.Plaster)
			egg(parent, "MillRoof", at(x, 22, z), Vector3.new(13, 11, 13), rgb(196, 78, 60), SLATE)
			make(parent, "MillDoor", at(x, 3, z - 5.3), Vector3.new(3.4, 6, 1), LOG_DARK, WOOD)
			make(parent, "MillHub", at(x, 20, z - 7.5), Vector3.new(1.8, 1.8, 4), LOG_DARK, WOOD)
		end,
	},
	-- 우물
	{
		x = Layout.stageX(3) + 18,
		z = 36,
		r = 9,
		build = function(parent, x, z)
			post(parent, "WellRing", at(x, 1.5, z), 7, 3, rgb(160, 154, 146), Enum.Material.Cobblestone)
			post(parent, "WellWater", at(x, 1.6, z), 5.4, 3, rgb(66, 150, 214), PLASTIC)
			for _, side in { -1, 1 } do
				make(parent, "WellPost", at(x + side * 3, 5, z), Vector3.new(0.7, 7, 0.7), LOG_DARK, WOOD)
			end
			gable(parent, "WellRoof", at(x, 8, z), 10, 4, 7, rgb(190, 72, 58), Enum.Material.WoodPlanks)
		end,
	},
	-- 모닥불(불꽃은 화면 쪽 Life 가 흔든다)과 앉을 통나무
	{
		x = Layout.stageX(4) - 24,
		z = 36,
		r = 11,
		build = function(parent, x, z)
			post(parent, "FireRing", at(x, 0.4, z), 6, 0.8, rgb(112, 108, 106), SLATE)
			for _, turn in { 0.4, 1.9 } do
				make(parent, "FireLog", at(x, 1.1, z) * CFrame.Angles(0, turn, 0.16), Vector3.new(4.6, 1, 1), LOG_DARK, WOOD)
			end
			for _, side in { -1, 1 } do
				local seat = post(parent, "FireSeat", at(x + side * 6.5, 1, z + 1) * CFrame.Angles(math.pi / 2, 0, 0), 2, 6, LOG, WOOD)
				seat.CFrame *= CFrame.Angles(0, side * 0.2, 0)
			end
		end,
	},
	-- 길을 가로질러 간 거인의 발자국 둘
	{
		x = Layout.stageX(5) - 44,
		z = 30,
		r = 12,
		build = function(parent, x, z)
			for n = 0, 1 do
				local cx, cz = x + n * 19, z - n * 13
				local mud = if n == 0 then rgb(66, 104, 54) else rgb(112, 90, 62)
				flat(
					egg(
						parent,
						"Footprint",
						at(cx, 0.16, cz) * CFrame.Angles(0, -0.6, 0),
						Vector3.new(8, 0.5, 13),
						mud,
						Enum.Material.Ground
					)
				)
				for toe = -1, 1 do
					local cf = at(cx, 0.18, cz) * CFrame.Angles(0, -0.6, 0) * CFrame.new(toe * 3, 0, -8 + math.abs(toe) * 0.9)
					flat(egg(parent, "Footprint", cf, Vector3.new(2.7, 0.5, 3.4), mud, Enum.Material.Ground))
				end
			end
		end,
	},
	-- 부러진 대포와 포탄
	{
		x = Layout.stageX(5) + 26,
		z = 36.5,
		r = 11,
		build = function(parent, x, z)
			post(parent, "Cannon", at(x, 3.4, z) * CFrame.Angles(-0.25, 0.5, 1.25), 3.2, 11, rgb(58, 60, 70), METAL)
			disc(parent, "CannonWheel", x + 1, 2.4, z - 2.4, 5, 0.8, LOG_DARK)
			make(parent, "CannonBlock", at(x + 3.5, 1, z + 1) * CFrame.Angles(0, 0.4, 0.12), Vector3.new(6, 1.6, 3), LOG, WOOD)
			for n = 0, 2 do
				egg(parent, "CannonBall", at(x - 7 + n * 2.3, 1.1, z + n % 2 * 1.6), Vector3.new(2.2, 2.2, 2.2), rgb(46, 48, 56), METAL)
			end
		end,
	},
} :: { Sight }

-- 볼거리가 선 자리인가(나무와 바위는 비켜 선다).
function CastleDetail.taken(x: number, z: number): boolean
	for _, sight in CastleDetail.Sights do
		if
			(z < 68 and z > 38 and math.abs(x - Layout.stageX(1) - 40) < 26)
			or math.abs(x - sight.x) < sight.r and z < sight.z + sight.r
		then
			return true
		end
	end
	return false
end

-- 바닥의 결: 바퀴 자국, 풀밭의 얼룩, 길가의 돌, 성 앞마당의 길과 가장자리 돌
local function ground(parent: Instance)
	local minX, maxX = Layout.ISLAND_MIN_X + 15, Layout.ISLAND_MAX_X - 15
	local rng = Random.new(77)
	for _, side in { -1, 1 } do
		flat(
			make(
				parent,
				"Rut",
				at((minX + maxX) / 2, 0.12, Layout.ROAD_Z + side * 3),
				Vector3.new(maxX - minX, 0.24, 1.7),
				rgb(132, 106, 74),
				Enum.Material.Ground
			)
		)
	end
	for n = 1, 16 do
		-- 진하고 옅은 풀 얼룩
		local x = minX + (maxX - minX) * (n - rng:NextNumber(0.2, 0.8)) / 16
		local wide = rng:NextNumber(16, 34)
		flat(
			egg(
				parent,
				"Meadow",
				at(x, 0, rng:NextNumber(42, 66)),
				Vector3.new(wide, 0.5, wide * 0.5),
				if n % 2 == 0 then rgb(116, 172, 84) else rgb(78, 134, 66),
				GRASS
			)
		)
	end
	for n = 1, 6 do
		-- 길가의 꽃덤불
		local x = minX + (maxX - minX) * 0.62 * (n - rng:NextNumber(0.2, 0.8)) / 6
		local z = rng:NextNumber(33, 36)
		if not CastleDetail.taken(x, z) then
			local wide = rng:NextNumber(5, 7)
			local petal = ({ rgb(250, 212, 92), rgb(246, 142, 168), rgb(244, 246, 255) })[n % 3 + 1]
			flat(egg(parent, "Bush", at(x, 1, z), Vector3.new(wide, 3.6, wide * 0.8), LEAF_LIGHT, GRASS))
			flat(egg(parent, "Blossom", at(x - wide * 0.16, 1.8, z - 0.5), Vector3.new(wide * 0.5, 2.6, wide * 0.5), petal, GRASS))
			flat(egg(parent, "Blossom", at(x + wide * 0.26, 1.4, z - 0.9), Vector3.new(wide * 0.36, 2, wide * 0.4), petal, GRASS))
		end
	end
	-- 양을 가둔 울타리
	local pen = Layout.stageX(1) + 40
	for _, z in { 40, 66 } do
		make(parent, "Fence", at(pen, 2.4, z), Vector3.new(44, 0.6, 0.5), LOG, WOOD)
		for n = -1, 1 do
			make(parent, "FencePost", at(pen + n * 21, 1.7, z), Vector3.new(0.9, 3.4, 0.9), LOG_DARK, WOOD)
		end
	end
	for n = 1, 12 do
		local x = minX + (maxX - minX) * (n - rng:NextNumber(0.1, 0.9)) / 12
		local size = rng:NextNumber(1.2, 2.4)
		local stone = egg(
			parent,
			"Pebble",
			at(x, 0.2, Layout.ROAD_Z + (if n % 2 == 0 then 9 else 8.6) + rng:NextNumber(-0.4, 0.8)),
			Vector3.new(size * 1.5, size, size),
			rgb(150, 148, 144),
			SLATE
		)
		flat(stone)
	end
	for index = 1, 5 do
		local def = Config.Stages[index]
		local look = Theme.Stages[index]
		local x = Layout.stageX(index)
		local length = Layout.PLAZA_Z - WALL_Z
		-- 문에서 길까지 이어진 밝은 길과 그 양옆의 돌
		flat(
			make(
				parent,
				"Walk",
				at(x, 0.14, WALL_Z + length / 2),
				Vector3.new(def.gateW * 0.9, 0.3, length),
				look.plaza:Lerp(WHITE, 0.22),
				Enum.Material.Cobblestone
			)
		)
		for _, side in { -1, 1 } do
			flat(
				make(
					parent,
					"Curb",
					at(x + side * (def.castleW / 2 - 0.6), 0.3, WALL_Z + 3 + (length - 3) / 2),
					Vector3.new(1.2, 0.9, length - 3),
					look.trim,
					look.wallMaterial
				)
			)
		end
	end
end

function CastleDetail.island(world: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Sights"
	folder.Parent = world
	for _, sight in CastleDetail.Sights do
		sight.build(folder, sight.x, sight.z)
	end
	ground(folder)
	for _, item in folder:GetDescendants() do
		if item:IsA("BasePart") then
			item.CanQuery = false -- 화살은 지나간다
		end
	end
end

-- 산 하나: 앞에서 보면 세모. 높은 산은 눈을 이고 있다.
function CastleDetail.mountain(parent: Instance, x: number, z: number, height: number, stone: Color3)
	gable(parent, "Mountain", at(x, 0, z), height * 0.95, height, 24, stone, SLATE)
	if height > 84 then
		-- 눈은 같은 비탈을 조금 더 앞뒤로 내민다.
		gable(parent, "Snow", at(x, height * 0.68, z), height * 0.95 * 0.33, height * 0.335, 25.5, rgb(238, 242, 248), Enum.Material.Snow)
	end
end

return CastleDetail
