--!strict
-- 날아가는 것들의 모양. 앞은 -Z 이고, 모든 치수는 지름 1을 기준으로 적는다.
--   작은 것(small): 파트 2개. 쏟아지는 화살, 장작, 객차 조각, 물고기, 벽돌, 불덩이, 별똥별.
--   큰 몸통(body): 파트 8개 안. 1~4번은 깃까지 달린 제대로 된 화살, 5번부터 통나무·기차·고래·성·화산·달.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Theme = require(Shared:WaitForChild("Theme"))

local Bodies = {}

Bodies.MAX_PARTS = 8

export type Piece = {
	shape: Enum.PartType,
	round: boolean?, -- true 면 크기에 맞춰 늘어나는 둥근 모양(고래 몸처럼)
	size: Vector3,
	cf: CFrame,
	color: Color3,
	colors: { Color3 }?, -- 있으면 하나씩 돌아가며 쓴다
	material: Enum.Material,
	clear: number?, -- 투명한 정도
	lag: number?, -- 앞머리에서 이만큼 뒤를 따라간다(기차 칸). 길이는 지름 단위
	flap: Vector3?, -- 이 자리를 축으로 위아래로 흔든다(꼬리, 지느러미)
	flapAmount: number?,
}

export type Shape = {
	pieces: { Piece },
	length: number, -- 지름의 몇 배 길이인가
	upright: boolean, -- true 면 날아가면서도 똑바로 서 있다(성, 화산, 달)
	spin: number, -- 날아가며 도는 빠르기(라디안/초)
	light: Color3?,
	spark: Color3?, -- 날아가며 흩날리는 것(재질이 있는 몸통만)
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local BLOCK, BALL, CYLINDER = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local PLASTIC, NEON, WOOD, METAL = Enum.Material.SmoothPlastic, Enum.Material.Neon, Enum.Material.Wood, Enum.Material.Metal
local GLASS = Enum.Material.Glass

-- 원기둥은 X축으로 누워 있다. 앞뒤(Z)나 위아래(Y)로 돌려 놓는다.
local ALONG_Z = CFrame.Angles(0, math.pi / 2, 0)
local ALONG_Y = CFrame.Angles(0, 0, math.pi / 2)

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

local function block(x: number, y: number, z: number, sx: number, sy: number, sz: number, color: Color3, material: Enum.Material): Piece
	return { shape = BLOCK, size = Vector3.new(sx, sy, sz), cf = at(x, y, z), color = color, material = material }
end

local function egg(x: number, y: number, z: number, sx: number, sy: number, sz: number, color: Color3): Piece
	return { shape = BLOCK, round = true, size = Vector3.new(sx, sy, sz), cf = at(x, y, z), color = color, material = PLASTIC }
end

-- 앞뒤로 누운 원기둥
local function rod(x: number, y: number, z: number, diameter: number, length: number, color: Color3, material: Enum.Material): Piece
	return {
		shape = CYLINDER,
		size = Vector3.new(length, diameter, diameter),
		cf = at(x, y, z) * ALONG_Z,
		color = color,
		material = material,
	}
end

-- 위로 선 원기둥
local function post(x: number, y: number, z: number, diameter: number, height: number, color: Color3, material: Enum.Material): Piece
	return {
		shape = CYLINDER,
		size = Vector3.new(height, diameter, diameter),
		cf = at(x, y, z) * ALONG_Y,
		color = color,
		material = material,
	}
end

----------------------------------------------------------------------------------------------------
-- 작은 것

local function smallArrow(tier: number): { Piece }
	local def, look = Config.Arrows[tier], Theme.Arrows[tier]
	local t, length = def.thickness * 1.25, def.length
	return {
		block(0, 0, 0, t, t, length, look.shaft, look.material),
		{
			shape = BLOCK,
			size = Vector3.new(t * 2, t * 2, t * 4.4),
			cf = at(0, 0, -length / 2),
			round = true, -- 길쭉한 촉: 어느 쪽에서 봐도 앞이 뾰족하다
			color = look.head,
			material = if look.glow then NEON else METAL,
		},
	}
end

local LAVA_TAIL = rgb(255, 84, 20)
local SMALL: { { Piece } } = {
	smallArrow(1),
	smallArrow(2),
	smallArrow(3),
	smallArrow(4),
	-- 장작: 껍질과 밝은 속살
	{
		rod(0, 0, 0, 0.95, 3.2, rgb(104, 70, 44), WOOD),
		rod(0, 0, 0, 0.72, 3.3, rgb(226, 180, 116), WOOD),
	},
	-- 객차 조각: 알록달록한 상자와 검은 바퀴 틀
	{
		{
			shape = BLOCK,
			size = Vector3.new(1.7, 1.5, 2.9),
			cf = at(0, 0.25, 0),
			color = rgb(200, 54, 46),
			colors = { rgb(200, 54, 46), rgb(244, 220, 168), rgb(44, 110, 96), rgb(236, 168, 52) },
			material = PLASTIC,
		},
		block(0, -0.75, 0, 1.3, 0.6, 2.4, rgb(36, 36, 42), METAL),
	},
	-- 물고기
	{
		{
			shape = BLOCK,
			round = true,
			size = Vector3.new(0.9, 1.5, 2.9),
			cf = CFrame.identity,
			color = rgb(255, 150, 60),
			colors = { rgb(255, 150, 60), rgb(110, 206, 236), rgb(255, 222, 92), rgb(240, 110, 140) },
			material = PLASTIC,
		},
		{
			shape = BLOCK,
			size = Vector3.new(0.18, 1.1, 1.1),
			cf = at(0, 0, 1.55) * CFrame.Angles(math.pi / 4, 0, 0),
			color = rgb(250, 244, 226),
			material = PLASTIC,
			flap = Vector3.new(0, 0, 1),
			flapAmount = 0.6,
		},
	},
	-- 벽돌 두 장
	{
		{
			shape = BLOCK,
			size = Vector3.new(2.3, 1.1, 1.4),
			cf = at(0, 0.45, 0),
			color = rgb(206, 198, 184),
			colors = { rgb(206, 198, 184), rgb(190, 92, 70), rgb(160, 156, 152) },
			material = Enum.Material.Brick,
		},
		block(0.5, -0.6, 0.2, 1.5, 1.0, 1.3, rgb(176, 84, 64), Enum.Material.Brick),
	},
	-- 불덩이
	{
		{ shape = BALL, size = Vector3.new(1.8, 1.8, 1.8), cf = CFrame.identity, color = rgb(255, 176, 60), material = NEON },
		{
			shape = BLOCK,
			size = Vector3.new(1.0, 1.0, 4.4),
			cf = at(0, 0, 2.3) * CFrame.Angles(0, 0, math.pi / 4),
			color = LAVA_TAIL,
			material = NEON,
			clear = 0.6,
		},
	},
	-- 별똥별
	{
		{
			shape = BLOCK,
			size = Vector3.new(1.25, 1.25, 1.25),
			cf = CFrame.Angles(math.pi / 4, 0, math.pi / 4),
			color = rgb(255, 246, 196),
			material = NEON,
		},
		{
			shape = BLOCK,
			size = Vector3.new(0.5, 0.5, 8),
			cf = at(0, 0, 4.2) * CFrame.Angles(0, 0, math.pi / 4),
			color = rgb(150, 180, 255),
			colors = { rgb(150, 180, 255), rgb(210, 170, 255), rgb(140, 236, 255) },
			material = NEON,
			clear = 0.4,
		},
	},
}

----------------------------------------------------------------------------------------------------
-- 큰 몸통(지름 1 기준)

-- 깃까지 달린 화살. 지름 1 = 화살 굵기
local function fullArrow(tier: number): Shape
	local def, look = Config.Arrows[tier], Theme.Arrows[tier]
	local length = def.length / def.thickness
	return {
		length = length,
		upright = false,
		spin = 0,
		pieces = {
			block(0, 0, 0, 1, 1, length, look.shaft, look.material),
			{
				shape = BLOCK,
				size = Vector3.new(2, 2, 4.4),
				cf = at(0, 0, -length / 2),
				round = true,
				color = look.head,
				material = if look.glow then NEON else METAL,
			},
			block(0, 0, length / 2 - length * 0.1, 3, 0.4, length * 0.18, look.feather, Enum.Material.Fabric),
			block(0, 0, length / 2 - length * 0.1, 0.4, 3, length * 0.18, look.feather, Enum.Material.Fabric),
		},
	}
end

local BARK, HEARTWOOD = rgb(104, 70, 44), rgb(232, 190, 128)
local LOG: Shape = {
	length = 4,
	upright = false,
	spin = 3,
	pieces = {
		rod(0, 0, 0, 1, 4, BARK, WOOD),
		rod(0, 0, 0, 0.84, 4.06, HEARTWOOD, WOOD),
		rod(0, 0, 0, 0.5, 4.1, rgb(188, 136, 82), WOOD),
		rod(0, 0, -1.2, 1.1, 0.3, rgb(96, 98, 108), METAL),
		rod(0, 0, 1.2, 1.1, 0.3, rgb(96, 98, 108), METAL),
		post(0, 0.55, -0.35, 0.28, 0.4, BARK, WOOD),
		{ shape = BALL, size = Vector3.one * 0.5, cf = at(0.05, 0.82, -0.3), color = rgb(88, 170, 76), material = Enum.Material.Grass },
	},
}

local function car(lag: number, color: Color3): Piece
	return { shape = BLOCK, size = Vector3.new(0.86, 0.8, 0.96), cf = at(0, 0.06, 0), color = color, material = PLASTIC, lag = lag }
end
local IRON = rgb(44, 48, 56)
local TRAIN: Shape = {
	length = 4.6,
	upright = false,
	spin = 0,
	pieces = {
		rod(0, 0.08, -0.25, 0.8, 1.1, IRON, METAL), -- 보일러
		block(0, 0.22, 0.5, 0.96, 1.06, 0.6, rgb(200, 48, 42), PLASTIC), -- 운전실
		post(0, 0.68, -0.55, 0.3, 0.55, rgb(236, 184, 72), METAL), -- 굴뚝
		block(0, -0.42, -0.1, 0.9, 0.26, 1.6, rgb(200, 48, 42), METAL), -- 바퀴 틀
		rod(0, 0.12, -0.84, 0.42, 0.14, rgb(255, 236, 150), NEON), -- 앞 등
		car(1.45, rgb(246, 222, 168)),
		car(2.5, rgb(44, 120, 104)),
		car(3.55, rgb(240, 176, 56)),
	},
}

local SEA, BELLY = rgb(58, 112, 178), rgb(232, 240, 246)
local FLUKE: Vector3 = Vector3.new(0, 0, 0.95)
local function tailPiece(piece: Piece, turn: CFrame): Piece
	piece.cf *= turn
	piece.flap = FLUKE
	piece.flapAmount = 0.5
	return piece
end
local WHALE: Shape = {
	length = 2.7,
	upright = false,
	spin = 0,
	pieces = {
		egg(0, 0, -0.15, 1.06, 1, 2.1, SEA),
		egg(0, -0.16, -0.3, 0.92, 0.8, 1.8, BELLY),
		tailPiece(egg(0, 0.06, 1.05, 0.34, 0.3, 1.1, SEA), CFrame.Angles(0.12, 0, 0)),
		tailPiece(egg(-0.4, 0.14, 1.6, 0.95, 0.12, 0.46, SEA), CFrame.Angles(0, 0.5, 0)),
		tailPiece(egg(0.4, 0.14, 1.6, 0.95, 0.12, 0.46, SEA), CFrame.Angles(0, -0.5, 0)),
		egg(-0.72, -0.25, -0.2, 0.8, 0.1, 0.4, SEA),
		egg(0.72, -0.25, -0.2, 0.8, 0.1, 0.4, SEA),
		{ shape = CYLINDER, size = Vector3.new(0.99, 0.13, 0.13), cf = at(0, 0.06, -0.72), color = rgb(18, 22, 32), material = PLASTIC }, -- 두 눈
	},
}

local STONE, ROOF = rgb(214, 206, 192), rgb(206, 66, 58)
local CASTLE: Shape = {
	length = 1.3,
	upright = true,
	spin = 0.6,
	pieces = {
		block(0, -0.2, 0, 0.86, 0.5, 0.7, STONE, Enum.Material.Brick),
		post(0, 0.1, 0, 0.44, 0.9, STONE, Enum.Material.Brick),
		egg(0, 0.56, 0, 0.56, 0.95, 0.56, ROOF),
		post(-0.42, 0, 0.2, 0.3, 0.9, STONE, Enum.Material.Brick),
		post(0.42, 0, 0.2, 0.3, 0.9, STONE, Enum.Material.Brick),
		egg(-0.42, 0.44, 0.2, 0.4, 0.72, 0.4, ROOF),
		egg(0.42, 0.44, 0.2, 0.4, 0.72, 0.4, ROOF),
		block(0, -0.26, 0.34, 0.26, 0.36, 0.06, rgb(60, 42, 34), WOOD),
	},
}

local ROCK, LAVA = rgb(62, 48, 48), rgb(255, 116, 28)
local function lavaRun(angle: number): Piece
	return {
		shape = BLOCK,
		size = Vector3.new(0.13, 0.86, 0.06),
		cf = CFrame.Angles(0, angle, 0) * at(0, 0, 0.345) * CFrame.Angles(-0.46, 0, 0),
		color = LAVA,
		material = NEON,
	}
end
local VOLCANO: Shape = {
	length = 1.3,
	upright = true,
	spin = 0.5,
	pieces = {
		post(0, -0.36, 0, 1.08, 0.24, ROCK, Enum.Material.Basalt),
		post(0, -0.13, 0, 0.84, 0.24, ROCK, Enum.Material.Basalt),
		post(0, 0.1, 0, 0.62, 0.24, ROCK, Enum.Material.Basalt),
		post(0, 0.31, 0, 0.42, 0.2, ROCK, Enum.Material.Basalt),
		{ shape = BALL, size = Vector3.one * 0.36, cf = at(0, 0.44, 0), color = rgb(255, 190, 70), material = NEON },
		lavaRun(0),
		lavaRun(1.9),
		lavaRun(-1.9),
	},
}

local CRATER = rgb(206, 190, 142)
local function crater(yaw: number, pitch: number, size: number): Piece
	return {
		shape = CYLINDER,
		size = Vector3.new(0.05, size, size),
		cf = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0) * at(0, 0, math.sqrt(0.25 - size * size / 4) + 0.002) * ALONG_Z,
		color = CRATER,
		material = PLASTIC,
	}
end
local MOON: Shape = {
	length = 1,
	upright = true,
	spin = 0.5,
	light = rgb(255, 240, 190),
	pieces = {
		{ shape = BALL, size = Vector3.one, cf = CFrame.identity, color = rgb(255, 242, 196), material = PLASTIC },
		{ shape = BALL, size = Vector3.one * 1.16, cf = CFrame.identity, color = rgb(255, 236, 170), material = NEON, clear = 0.82 },
		crater(-0.5, -0.45, 0.3),
		crater(0.35, -0.12, 0.2),
		crater(-0.15, 0.5, 0.24),
		crater(0.75, 0.42, 0.15),
		crater(-0.9, 0.2, 0.17),
		crater(0.5, -0.75, 0.13),
	},
}

local BODY: { Shape } = { fullArrow(1), fullArrow(2), fullArrow(3), fullArrow(4), LOG, TRAIN, WHALE, CASTLE, VOLCANO, MOON }

----------------------------------------------------------------------------------------------------
-- 재질(11번 화살부터): 같은 모양에 얼음, 불, 수정, 황금, 무지개, 은하를 입힌다.

-- 재질을 나타내는 덧조각(얼음 가시, 불꽃, 수정 기둥)의 자리. 파트 수가 늘지 않게 drop 의 조각과 바꾼다.
--   spots: { x, y, z, 앞뒤 기울기, 좌우 기울기, 크기 }
--   lift: 몸통 전체가 어두운 것(통나무, 화산)은 밝게 올려야 재질이 보인다.
type Trim = { drop: { number }, spots: { { number } }, lift: number }
local TRIMS: { [number]: Trim } = {
	[5] = {
		drop = { 4, 5 },
		spots = { { 0.1, 0.5, -1.35, -0.3, -0.25, 0.8 }, { -0.3, 0.42, 0.5, 0.2, 0.6, 0.7 }, { 0.22, 0.46, 1.4, 0.4, -0.45, 1 } },
		lift = 0.28,
	},
	[6] = { drop = { 8 }, spots = { { 0, 1.1, -0.5, 0.35, 0, 0.9 } }, lift = 0.06 },
	[7] = { drop = { 2 }, spots = { { 0, 0.62, 0.05, 0.5, 0, 0.85 } }, lift = 0.02 },
	[8] = { drop = { 8 }, spots = { { 0, 1.15, 0, 0, 0, 0.75 } }, lift = -0.06 },
	[9] = { drop = { 7, 8 }, spots = { { -0.2, 0.68, 0, 0, 0.45, 0.8 }, { 0.2, 0.68, 0, 0, -0.45, 0.8 } }, lift = 0.3 },
	[10] = {
		drop = { 6, 7, 8 },
		spots = { { 0.42, 0.42, 0, 0, -0.8, 0.6 }, { -0.5, 0.3, 0, 0, 1.05, 0.5 }, { -0.05, 0.58, -0.1, -0.2, 0.05, 0.7 } },
		lift = -0.05,
	},
}

local function shade(color: Color3): number
	return color.R * 0.3 + color.G * 0.59 + color.B * 0.11
end

-- 본래 색의 밝기에 따라 재질의 어두운 색, 가운데 색, 밝은 색을 입힌다. 그래서 무엇인지 여전히 보인다.
local function dip(color: Color3, finish: Theme.Finish, glowing: boolean, lift: number, index: number): (Color3, Enum.Material)
	local t = math.clamp(shade(color) + lift, 0, 1)
	local hue = Theme.Rainbow[(index - 1) % #Theme.Rainbow + 1]
	if glowing then
		if finish.id == "rainbow" then
			return hue:Lerp(finish.glow, 0.25), NEON
		end
		return finish.glow:Lerp(finish.base, 0.3), NEON
	end
	if finish.id == "rainbow" then
		return hue:Lerp(Color3.new(1, 1, 1), math.max(0, t - 0.6) * 0.8), finish.material
	end
	if t < 0.5 then
		return finish.dark:Lerp(finish.base, t * 2), if t < 0.3 then finish.darkMaterial else finish.material
	end
	return finish.base:Lerp(finish.light, t * 2 - 1), if t > 0.72 then finish.lightMaterial else finish.material
end

local function redress(piece: Piece, finish: Theme.Finish, lift: number, index: number): Piece
	local glowing = piece.material == NEON
	local out = table.clone(piece)
	out.color, out.material = dip(piece.color, finish, glowing, lift, index)
	local colors = piece.colors
	if colors then
		local dipped = {}
		for n, color in colors do
			dipped[n] = dip(color, finish, glowing, lift, n)
		end
		out.colors = dipped
	end
	if not glowing and finish.clear > 0 then
		out.clear = math.max(piece.clear or 0, finish.clear)
	end
	return out
end

local function trimPiece(finish: Theme.Finish, spot: { number }, index: number, body: number): Piece
	if finish.id == "rainbow" and body == 5 then
		-- 통나무는 한 덩어리라 한 색으로만 보인다. 무지개일 때는 가시 대신 굵은 띠를 두른다.
		return {
			shape = CYLINDER,
			size = Vector3.new(0.62, 1.03, 1.03),
			cf = at(0, 0, spot[3]) * ALONG_Z,
			color = Theme.Rainbow[index * 2],
			material = finish.material,
		}
	end
	local size = spot[6]
	local stand = at(spot[1], spot[2], spot[3]) * CFrame.Angles(spot[4], 0, spot[5])
	if finish.id == "fire" then
		-- 불꽃: 길쭉한 불길이 너울거린다.
		return {
			shape = BLOCK,
			round = true,
			size = Vector3.new(0.42, 1.25, 0.42) * size,
			cf = stand,
			color = if index % 2 == 0 then finish.light else rgb(255, 160, 40),
			material = NEON,
			clear = 0.15,
			flap = Vector3.new(spot[1], spot[2] - size * 0.4, spot[3]),
			flapAmount = 0.22,
		}
	elseif finish.id == "ice" then
		return {
			shape = BLOCK,
			size = Vector3.new(0.2, 1.05, 0.2) * size,
			cf = stand * CFrame.Angles(0, math.pi / 4, 0),
			color = finish.light,
			material = GLASS,
			clear = 0.1,
		}
	elseif finish.id == "gold" then
		-- 몸통에 박힌 큰 금화
		return {
			shape = CYLINDER,
			size = Vector3.new(0.16, 0.85, 0.85) * size,
			cf = stand * CFrame.Angles(0, 0.7 + index * 0.9, 0),
			color = rgb(255, 222, 96),
			material = Enum.Material.Foil,
		}
	elseif finish.id == "galaxy" then
		if index == 1 then
			-- 토성처럼 몸통을 두른 비치는 고리
			return {
				shape = CYLINDER,
				size = Vector3.new(0.05, 1.9, 1.9),
				cf = at(0, 0, 0) * CFrame.Angles(0.35, 0, 0.3) * ALONG_Y,
				color = rgb(170, 196, 255),
				material = NEON,
				clear = 0.6,
			}
		end
		-- 별 조각
		return {
			shape = BLOCK,
			size = Vector3.one * 0.3 * size,
			cf = stand * CFrame.Angles(math.pi / 4, 0, math.pi / 4),
			color = finish.glow,
			material = NEON,
		}
	end
	return {
		shape = BLOCK,
		size = Vector3.new(0.34, 0.95, 0.34) * size,
		cf = stand * CFrame.Angles(0, math.pi / 4, 0),
		color = if finish.id == "rainbow" then Theme.Rainbow[index % 6 + 1] else finish.glow,
		material = if finish.id == "crystal" then GLASS else finish.lightMaterial,
	}
end

-- 번호 → 모양. 한 번 만든 것은 다시 쓴다(몸통 10 x 재질 7 이 전부다).
local shapes: { [number]: Shape } = {}
local littles: { [number]: { Piece } } = {}

local function key(n: number): (number, number, Theme.Finish?)
	local body, finish = Theme.lookOf(n)
	local index = if finish then table.find(Theme.finishes, finish) or 0 else 0
	return body * 10 + index, body, finish
end

-- n번 화살의 작은 것(파트 2개).
function Bodies.small(n: number): { Piece }
	if n <= #SMALL then
		return SMALL[n] or SMALL[1]
	end
	local id, body, finish = key(n)
	local ready = littles[id]
	if ready then
		return ready
	end
	local out: { Piece } = {}
	local lift = if TRIMS[body] then TRIMS[body].lift else 0
	for index, piece in SMALL[body] do
		local worn = if finish then redress(piece, finish, lift, index) else piece
		if finish and finish.id == "rainbow" then
			worn.colors = Theme.Rainbow -- 쏟아지는 것은 하나하나 색이 다르다
		end
		out[index] = worn
	end
	littles[id] = out
	return out
end

-- 작은 것을 그리는 배율. 큰 몸통이 있는 화살은 상대도 커서 조각도 키운다.
function Bodies.smallScale(n: number): number
	return if n >= 5 then 1.6 else 1
end

-- n번 화살의 큰 몸통(파트 8개 안).
function Bodies.shape(n: number): Shape
	if n <= #BODY then
		return BODY[n] or BODY[1]
	end
	local id, body, finish = key(n)
	local ready = shapes[id]
	if ready then
		return ready
	end
	local from = BODY[body]
	if not finish then
		return from
	end
	local trim = TRIMS[body]
	local pieces: { Piece } = {}
	for index, piece in from.pieces do
		if not (trim and table.find(trim.drop, index)) then
			table.insert(pieces, redress(piece, finish, if trim then trim.lift else 0, index))
		end
	end
	if trim then
		for index, spot in trim.spots do
			table.insert(pieces, trimPiece(finish, spot, index, body))
		end
	end
	local made: Shape = {
		pieces = pieces,
		length = from.length,
		upright = from.upright,
		spin = from.spin,
		light = if from.light or finish.id == "fire" then finish.glow else nil,
		spark = finish.spark,
	}
	shapes[id] = made
	return made
end

-- 평소 날아가는 큰 몸통의 지름(스터드).
function Bodies.diameter(n: number): number
	local def = Config.Arrows[(Formulas.look(n))]
	return if def.body > 0 then def.body else def.thickness
end

-- 폭풍 끝의 큰 한 방의 지름. 긴 것은 화면 밖까지 이어지지 않게 지름을 줄인다.
function Bodies.finaleDiameter(tier: number, bossHeight: number): number
	local shape = Bodies.shape(tier)
	return math.min(bossHeight * 0.8, bossHeight * 2.2 / shape.length)
end

-- 파트 하나를 모양 표대로 꾸민다. 이미 맞는 값은 건드리지 않는다.
function Bodies.paint(part: Part, piece: Piece, scale: number, turn: number)
	if part.Shape ~= piece.shape then
		part.Shape = piece.shape
	end
	part.Size = piece.size * scale
	local colors = piece.colors
	part.Color = if colors then colors[turn % #colors + 1] else piece.color
	part.Material = piece.material
	part.Transparency = piece.clear or 0
	local mesh = part:FindFirstChildOfClass("SpecialMesh")
	if piece.round and not mesh then
		local made = Instance.new("SpecialMesh")
		made.MeshType = Enum.MeshType.Sphere
		made.Parent = part
	elseif mesh and not piece.round then
		mesh:Destroy()
	end
end

-- 몸통의 기준 자리에서 조각이 놓일 자리. time 은 꼬리 치는 시계.
function Bodies.place(base: CFrame, piece: Piece, scale: number, time: number): CFrame
	local cf = piece.cf
	local pivot = piece.flap
	if pivot then
		local swing = math.sin(time * 14) * (piece.flapAmount or 0.4)
		cf = CFrame.new(pivot) * CFrame.Angles(swing, 0, 0) * CFrame.new(-pivot) * cf
	end
	return base * CFrame.new(cf.Position * scale) * cf.Rotation
end

return Bodies
