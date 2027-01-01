--!strict
-- 날아가는 것들의 모양. 앞은 -Z 이고, 모든 치수는 지름 1을 기준으로 적는다.
--   작은 것(small): 파트 2개. 쏟아지는 화살, 장작, 객차 조각, 물고기, 벽돌, 불덩이, 별똥별.
--   큰 몸통(body): 파트 8개 안. 1~4번은 깃까지 달린 제대로 된 화살, 5번부터 통나무·기차·고래·성·화산·달.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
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
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local BLOCK, BALL, CYLINDER = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local PLASTIC, NEON, WOOD, METAL = Enum.Material.SmoothPlastic, Enum.Material.Neon, Enum.Material.Wood, Enum.Material.Metal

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
	return {
		shape = BLOCK,
		round = true,
		size = Vector3.new(sx, sy, sz),
		cf = at(x, y, z),
		color = color,
		material = PLASTIC,
	}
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
		{
			shape = BALL,
			size = Vector3.new(1.8, 1.8, 1.8),
			cf = CFrame.identity,
			color = rgb(255, 176, 60),
			material = NEON,
		},
		{
			shape = BLOCK,
			size = Vector3.new(1.0, 1.0, 4.4),
			cf = at(0, 0, 2.3) * CFrame.Angles(0, 0, math.pi / 4),
			color = LAVA_TAIL,
			material = NEON,
			clear = 0.45,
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
		{
			shape = BALL,
			size = Vector3.one * 0.5,
			cf = at(0.05, 0.82, -0.3),
			color = rgb(88, 170, 76),
			material = Enum.Material.Grass,
		},
	},
}

local function car(lag: number, color: Color3): Piece
	return {
		shape = BLOCK,
		size = Vector3.new(0.86, 0.8, 0.96),
		cf = at(0, 0.06, 0),
		color = color,
		material = PLASTIC,
		lag = lag,
	}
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
		{
			shape = CYLINDER,
			size = Vector3.new(0.99, 0.13, 0.13),
			cf = at(0, 0.06, -0.72),
			color = rgb(18, 22, 32),
			material = PLASTIC,
		}, -- 두 눈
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
		{
			shape = BALL,
			size = Vector3.one * 1.16,
			cf = CFrame.identity,
			color = rgb(255, 236, 170),
			material = NEON,
			clear = 0.82,
		},
		crater(-0.5, -0.45, 0.3),
		crater(0.35, -0.12, 0.2),
		crater(-0.15, 0.5, 0.24),
		crater(0.75, 0.42, 0.15),
		crater(-0.9, 0.2, 0.17),
		crater(0.5, -0.75, 0.13),
	},
}

local BODY: { Shape } = { fullArrow(1), fullArrow(2), fullArrow(3), fullArrow(4), LOG, TRAIN, WHALE, CASTLE, VOLCANO, MOON }

function Bodies.small(tier: number): { Piece }
	return SMALL[tier] or SMALL[1]
end

-- 작은 것을 그리는 배율. 큰 몸통이 있는 화살은 상대도 커서 조각도 키운다.
function Bodies.smallScale(tier: number): number
	return if tier >= 5 then 1.6 else 1
end

function Bodies.shape(tier: number): Shape
	return BODY[tier] or BODY[1]
end

-- 평소 날아가는 큰 몸통의 지름(스터드).
function Bodies.diameter(tier: number): number
	local def = Config.Arrows[tier] or Config.Arrows[1]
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
