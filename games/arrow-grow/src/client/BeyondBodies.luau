--!strict
-- 달 너머 화살(11~20번)의 모양과 부서지는 모습. 그리고 모든 날아가는 것의 조각 형식.
-- 앞은 -Z, 지름 1 기준이다. 서서 나는 것은 쏜 사람 쪽(+Z)에 얼굴이 있다. 큰 몸통은 파트 8개, 작은 것은 2개까지.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Beyond = require(Shared:WaitForChild("Beyond"))

local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))

local BeyondBodies = {}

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
	keep: boolean?, -- 재질을 입혀도 제 색을 지킨다(블랙홀의 까만 속, 선글라스)
}

export type Shape = {
	pieces: { Piece },
	length: number, -- 지름의 몇 배 길이인가
	upright: boolean, -- true 면 날아가면서도 똑바로 서 있다(성, 화산, 달)
	spin: number, -- 날아가며 도는 빠르기(라디안/초)
	light: Color3?,
	spark: Color3?, -- 날아가며 흩날리는 것(재질이 있는 몸통만)
	lean: CFrame?, -- 서서 나는 것을 이만큼 기울인다
	roll: number?, -- 서서 나는 것이 바퀴처럼 도는 빠르기(라디안/초)
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local BLOCK, BALL, CYLINDER = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local M = Enum.Material
local PLASTIC, NEON, GLASS = M.SmoothPlastic, M.Neon, M.Glass

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

local function turn(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local function box(cf: CFrame, size: { number }, color: Color3, material: Enum.Material?, clear: number?): Piece
	return {
		shape = BLOCK,
		size = Vector3.new(size[1], size[2], size[3]),
		cf = cf,
		color = color,
		material = material or PLASTIC,
		clear = clear,
	}
end

local function egg(cf: CFrame, size: { number }, color: Color3, material: Enum.Material?, clear: number?): Piece
	local piece = box(cf, size, color, material, clear)
	piece.round = true
	return piece
end

local function ball(cf: CFrame, size: number, color: Color3, material: Enum.Material?, clear: number?): Piece
	return { shape = BALL, size = Vector3.one * size, cf = cf, color = color, material = material or PLASTIC, clear = clear }
end

-- 위로 선 원기둥(접시, 단, 고리)
local function drum(cf: CFrame, diameter: number, height: number, color: Color3, material: Enum.Material?, clear: number?): Piece
	return {
		shape = CYLINDER,
		size = Vector3.new(height, diameter, diameter),
		cf = cf * CFrame.Angles(0, 0, math.pi / 2),
		color = color,
		material = material or PLASTIC,
		clear = clear,
	}
end

-- 얼굴이 앞뒤를 보는 둥근 판(바퀴)
local function plate(cf: CFrame, diameter: number, deep: number, color: Color3, material: Enum.Material?, clear: number?): Piece
	return {
		shape = CYLINDER,
		size = Vector3.new(deep, diameter, diameter),
		cf = cf * CFrame.Angles(0, math.pi / 2, 0),
		color = color,
		material = material or PLASTIC,
		clear = clear,
	}
end

local function kept(piece: Piece): Piece
	piece.keep = true
	return piece
end

local function many(piece: Piece, colors: { Color3 }): Piece
	piece.colors = colors
	return piece
end

----------------------------------------------------------------------------------------------------
-- 큰 몸통

local LACQUER, IVORY = rgb(28, 26, 34), rgb(255, 250, 236)
local LID = at(-0.68, 0.16, -0.08) * turn(0, 0, 38)
local PIANO: Shape = {
	length = 1.2,
	upright = true,
	spin = 0.5,
	lean = turn(24, 16, 0),
	pieces = {
		box(at(0, 0, -0.08), { 1.36, 0.28, 0.9 }, LACQUER),
		box(LID * at(0.66, 0.03, 0), { 1.32, 0.06, 0.9 }, rgb(150, 42, 46)), -- 활짝 연 뚜껑. 안쪽은 붉은 나무
		box(at(0.02, 0.145, -0.1), { 1.2, 0.03, 0.72 }, rgb(244, 196, 84), M.Foil), -- 금빛 줄판
		box(at(0, 0.02, 0.5), { 1.24, 0.12, 0.34 }, IVORY),
		box(at(-0.4, 0.1, 0.43), { 0.26, 0.07, 0.2 }, LACQUER),
		box(at(0.02, 0.1, 0.43), { 0.34, 0.07, 0.2 }, LACQUER),
		box(at(0.44, 0.1, 0.43), { 0.26, 0.07, 0.2 }, LACQUER),
		box(at(0, -0.38, 0.18), { 1.08, 0.5, 0.12 }, LACQUER), -- 다리
	},
}

local CREAM, BERRY, COCOA = rgb(255, 248, 230), rgb(232, 44, 62), rgb(126, 72, 42)
local CAKE: Shape = {
	length = 1.3,
	upright = true,
	spin = 0.8,
	lean = turn(14, 0, 0),
	pieces = {
		drum(at(0, -0.36, 0), 1.08, 0.3, rgb(255, 150, 176)),
		drum(at(0, -0.17, 0), 1.14, 0.1, CREAM),
		drum(at(0, 0.02, 0), 0.78, 0.3, COCOA),
		drum(at(0, 0.2, 0), 0.84, 0.1, CREAM),
		drum(at(0, 0.36, 0), 0.48, 0.24, rgb(255, 150, 176)),
		egg(at(0, 0.5, 0), { 0.56, 0.2, 0.56 }, CREAM),
		drum(at(0, 0.68, 0), 0.1, 0.34, rgb(70, 170, 236)), -- 초
		egg(at(0, 0.94, 0), { 0.16, 0.28, 0.16 }, rgb(255, 206, 70), NEON), -- 촛불
	},
}

local GONDOLAS = { rgb(244, 66, 72), rgb(255, 206, 54), rgb(70, 184, 92), rgb(66, 140, 240) }
local function gondola(angle: number, color: Color3): Piece
	local a = math.rad(angle)
	return egg(at(math.cos(a) * 0.52, math.sin(a) * 0.52, 0.06), { 0.3, 0.3, 0.26 }, color)
end
local WHEEL: Shape = {
	length = 1.2,
	upright = true,
	spin = 0.4,
	lean = turn(0, 18, 0),
	roll = 3.2,
	pieces = {
		plate(CFrame.identity, 1.14, 0.04, rgb(255, 232, 130), NEON), -- 불 켜진 둘레
		plate(CFrame.identity, 0.98, 0.06, rgb(54, 88, 150)),
		box(CFrame.identity, { 1.04, 0.08, 0.1 }, IVORY),
		box(CFrame.identity, { 0.08, 1.04, 0.1 }, IVORY),
		gondola(0, GONDOLAS[1]),
		gondola(90, GONDOLAS[2]),
		gondola(180, GONDOLAS[3]),
		gondola(270, GONDOLAS[4]),
	},
}

local FROST, DEEP = rgb(226, 246, 255), rgb(72, 152, 214)
local BERG: Shape = {
	length = 1.2,
	upright = true,
	spin = 0.6,
	lean = turn(8, 0, 0),
	pieces = {
		box(at(0, -0.3, 0) * turn(0, 18, 0), { 1.1, 0.24, 0.84 }, DEEP, M.Ice),
		box(at(-0.1, 0, 0) * turn(4, 45, 7), { 0.5, 0.76, 0.5 }, rgb(150, 212, 244), M.Ice),
		box(at(-0.13, 0.36, 0) * turn(4, 45, 7), { 0.32, 0.36, 0.32 }, FROST, M.Snow),
		box(at(0.32, -0.08, 0.06) * turn(0, 30, -16), { 0.34, 0.54, 0.34 }, rgb(120, 194, 238), M.Ice),
		box(at(-0.44, -0.1, 0.1) * turn(0, 20, 20), { 0.28, 0.42, 0.28 }, rgb(190, 230, 250), M.Ice),
		kept(egg(at(0.36, 0.36, 0.1), { 0.2, 0.34, 0.18 }, rgb(30, 34, 48))), -- 펭귄
		kept(egg(at(0.36, 0.33, 0.16), { 0.14, 0.24, 0.1 }, rgb(255, 255, 255))),
		kept(egg(at(0.36, 0.44, 0.22), { 0.08, 0.05, 0.12 }, rgb(255, 160, 40))),
	},
}

local SAND = rgb(232, 194, 120)
local function step(y: number, wide: number, dark: number): Piece
	return box(at(0, y, 0), { wide, 0.155, wide }, SAND:Lerp(rgb(160, 104, 54), dark), M.Sandstone)
end
local PYRAMID: Shape = {
	length = 1.3,
	upright = true,
	spin = 0.7,
	lean = turn(10, 38, 0),
	pieces = {
		step(-0.36, 1.22, 0.2),
		step(-0.205, 1, 0),
		step(-0.05, 0.78, 0.2),
		step(0.105, 0.56, 0),
		step(0.26, 0.34, 0.2),
		box(at(0, 0.42, 0) * turn(0, 0, 0), { 0.19, 0.2, 0.19 }, rgb(255, 226, 110), NEON),
		box(at(0, -0.3, 0.6), { 0.26, 0.26, 0.05 }, rgb(54, 36, 26)),
		box(at(0.6, -0.3, 0), { 0.05, 0.26, 0.26 }, rgb(54, 36, 26)),
	},
}

local ROCK, TEAL = rgb(72, 66, 84), rgb(70, 246, 214)
local function rock(x: number, y: number, z: number, size: number): Piece
	return box(at(x, y, z) * turn(35, 30, 20), { size, size * 0.9, size }, ROCK, M.Basalt)
end
local function blaze(x: number, y: number, z: number, size: number, long: number): Piece
	return egg(at(x, y, z + long * 0.36), { size, size, long }, TEAL, NEON, 0.35)
end
local METEORS: Shape = {
	length = 2.4,
	upright = false,
	spin = 1.4,
	light = TEAL,
	pieces = {
		rock(0, 0.3, -0.7, 0.62),
		blaze(0, 0.3, -0.7, 0.5, 2),
		rock(-0.5, -0.28, 0, 0.46),
		blaze(-0.5, -0.28, 0, 0.36, 1.5),
		rock(0.5, -0.38, 0.3, 0.38),
		blaze(0.5, -0.38, 0.3, 0.3, 1.3),
		rock(0.1, -0.05, 0.9, 0.26),
		blaze(0.1, -0.05, 0.9, 0.2, 0.9),
	},
}

local SATURN: Shape = {
	length = 1,
	upright = true,
	spin = 0.5,
	light = rgb(255, 230, 180),
	lean = turn(24, 0, -16),
	pieces = {
		ball(CFrame.identity, 0.84, rgb(250, 212, 150)),
		drum(at(0, 0.14, 0), 0.8, 0.09, rgb(222, 150, 92)),
		drum(at(0, -0.2, 0), 0.76, 0.1, rgb(232, 168, 110)),
		drum(CFrame.identity, 1.62, 0.02, rgb(190, 156, 232), PLASTIC, 0.15),
		drum(CFrame.identity, 1.36, 0.03, rgb(255, 238, 196), PLASTIC),
		drum(CFrame.identity, 1.08, 0.04, rgb(120, 92, 176), PLASTIC),
		ball(at(0.72, 0.36, 0.2), 0.14, rgb(236, 240, 255), NEON),
	},
}

local GLARE = rgb(255, 150, 20)
local function ray(angle: number): Piece
	return box(at(0, 0, -0.12) * turn(0, 0, angle), { 1.4, 0.15, 0.06 }, GLARE, NEON)
end
local SUN: Shape = {
	length = 1,
	upright = true,
	spin = 0.5,
	light = rgb(255, 214, 90),
	pieces = {
		ball(CFrame.identity, 0.86, rgb(255, 206, 52)),
		ray(0),
		ray(45),
		ray(90),
		ray(135),
		kept(box(at(-0.17, 0.1, 0.4) * turn(0, -12, 0), { 0.3, 0.2, 0.08 }, rgb(26, 22, 34))), -- 선글라스
		kept(box(at(0.17, 0.1, 0.4) * turn(0, 12, 0), { 0.3, 0.2, 0.08 }, rgb(26, 22, 34))),
		kept(egg(at(0, -0.18, 0.375), { 0.26, 0.055, 0.1 }, rgb(150, 50, 24))), -- 웃는 입
	},
}

local function captive(angle: number, far: number, size: number, color: Color3): Piece
	local a = math.rad(angle)
	return box(at(math.cos(a) * far, 0.05, math.sin(a) * far) * turn(40, 30, 20), { size, size, size }, color, NEON)
end
local HOLE: Shape = {
	length = 1,
	upright = true,
	spin = 5,
	light = rgb(255, 170, 90),
	lean = turn(22, 0, 12),
	pieces = {
		kept(ball(CFrame.identity, 0.6, rgb(4, 3, 8))),
		plate(at(0, 0, -0.02) * turn(-22, 0, 0), 0.76, 0.02, rgb(255, 222, 160), NEON), -- 공 둘레로 휘어 보이는 빛
		drum(CFrame.identity, 1.56, 0.02, rgb(214, 74, 60), NEON, 0.35),
		drum(CFrame.identity, 1.22, 0.03, rgb(255, 150, 60), NEON, 0.1),
		drum(CFrame.identity, 0.88, 0.04, rgb(255, 238, 190), NEON),
		captive(20, 0.84, 0.13, rgb(130, 200, 255)),
		captive(150, 0.76, 0.1, rgb(255, 246, 196)),
		captive(265, 0.86, 0.15, rgb(206, 140, 255)),
	},
}

local function arm(side: number, angle: number, far: number, long: number, thick: number, color: Color3): Piece
	local a = math.rad(angle) + (if side < 0 then math.pi else 0)
	return egg(at(math.cos(a) * far, math.sin(a) * far, 0) * CFrame.Angles(0, 0, a + math.rad(62)), { long, thick, 0.1 }, color, NEON, 0.12)
end
local PINK, VIOLET, BLUE = rgb(255, 176, 236), rgb(170, 96, 255), rgb(92, 150, 255)
local SWIRL: Shape = {
	length = 1,
	upright = true,
	spin = 0.4,
	light = rgb(226, 170, 255),
	lean = turn(-24, 16, 0),
	roll = 2.4,
	pieces = {
		egg(CFrame.identity, { 0.34, 0.34, 0.24 }, rgb(255, 250, 220), NEON),
		arm(1, 20, 0.24, 0.5, 0.2, PINK),
		arm(-1, 20, 0.24, 0.5, 0.2, PINK),
		arm(1, 84, 0.42, 0.64, 0.2, VIOLET),
		arm(-1, 84, 0.42, 0.64, 0.2, VIOLET),
		arm(1, 138, 0.58, 0.66, 0.14, BLUE),
		arm(-1, 138, 0.58, 0.66, 0.14, BLUE),
		plate(at(0, 0, -0.03), 1.24, 0.03, rgb(62, 36, 140), NEON, 0.6),
	},
}

BeyondBodies.Big = { PIANO, CAKE, WHEEL, BERG, PYRAMID, METEORS, SATURN, SUN, HOLE, SWIRL } :: { Shape }

----------------------------------------------------------------------------------------------------
-- 작은 것(파트 2개). 쏟아지는 것마다 다르다.

BeyondBodies.Small = {
	-- 건반: 흰 것 위에 검은 것
	{
		box(CFrame.identity, { 0.95, 0.5, 3.6 }, IVORY),
		box(at(0.45, 0.35, -0.5), { 0.5, 0.5, 2.3 }, LACQUER),
	},
	-- 딸기 얹은 케이크 조각
	{
		many(box(CFrame.identity, { 1.7, 1.2, 2.2 }, CREAM), { CREAM, rgb(255, 170, 190), rgb(150, 92, 58), rgb(255, 226, 140) }),
		egg(at(0, 0.95, -0.2), { 1, 1.1, 1 }, BERRY),
	},
	-- 곤돌라
	{
		many(egg(CFrame.identity, { 1.9, 1.9, 1.9 }, GONDOLAS[1]), GONDOLAS),
		box(at(0, 0.2, 0), { 2.05, 0.35, 1.5 }, IVORY),
	},
	-- 얼음 결정
	{
		box(turn(0, 0, 45), { 0.8, 0.8, 3.4 }, rgb(170, 224, 250), M.Ice),
		box(at(0.3, 0.3, 0.8) * turn(20, 20, 45), { 0.6, 0.6, 2 }, FROST, GLASS, 0.1),
	},
	-- 금 박힌 벽돌
	{
		many(box(CFrame.identity, { 1.9, 1.2, 2.3 }, SAND, M.Sandstone), { SAND, rgb(206, 156, 88), rgb(246, 216, 150) }),
		box(at(0, 0, -0.2), { 2, 0.4, 1.2 }, rgb(255, 214, 84), M.Foil),
	},
	-- 청록 별똥
	{
		box(turn(35, 30, 20), { 1.4, 1.3, 1.4 }, ROCK, M.Basalt),
		egg(at(0, 0, 1.9), { 1.1, 1.1, 5 }, TEAL, NEON, 0.35),
	},
	-- 고리 두른 작은 별
	{
		many(
			ball(CFrame.identity, 1.5, rgb(250, 212, 150)),
			{ rgb(250, 212, 150), rgb(150, 206, 255), rgb(255, 150, 130), rgb(176, 232, 160) }
		),
		drum(turn(25, 0, 20), 2.9, 0.14, rgb(206, 176, 244)),
	},
	-- 햇살 방울
	{
		ball(CFrame.identity, 1.3, rgb(255, 236, 130), NEON),
		box(at(0, 0, 1.9) * turn(0, 0, 45), { 0.7, 0.7, 4 }, GLARE, NEON, 0.35),
	},
	-- 작은 어둠: 까만 공과 주황 고리
	{
		kept(ball(CFrame.identity, 1.3, rgb(6, 4, 12))),
		drum(turn(30, 0, 24), 2.6, 0.12, rgb(255, 150, 64), NEON, 0.15),
	},
	-- 꼬리 단 별
	{
		many(box(turn(45, 0, 45), { 1.3, 1.3, 1.3 }, PINK, NEON), { PINK, rgb(170, 200, 255), rgb(255, 244, 190) }),
		many(box(at(0, 0, 3.4) * turn(0, 0, 45), { 0.45, 0.45, 6.4 }, VIOLET, NEON, 0.35), { VIOLET, BLUE, PINK }),
	},
} :: { { Piece } }

-- 재질을 입힐 때 밝기를 이만큼 올린다(까만 것은 그대로 두면 재질이 안 보인다).
BeyondBodies.Lift = { 0.3, -0.05, 0, 0, 0.02, 0.2, 0, 0, 0, 0 } :: { number }

----------------------------------------------------------------------------------------------------
-- 부서지는 모습

-- 조각 하나: 모양, 크기(기준 크기의 몇 배), 색, 재질
type Chip = { shape: Enum.PartType, size: { number }, color: Color3, material: Enum.Material }

local function chip(shape: Enum.PartType, size: { number }, color: Color3, material: Enum.Material?): Chip
	return { shape = shape, size = size, color = color, material = material or PLASTIC }
end

local CHIPS: { { Chip } } = {
	{ chip(BLOCK, { 0.5, 0.3, 2 }, IVORY), chip(BLOCK, { 0.5, 0.3, 2 }, IVORY), chip(BLOCK, { 0.4, 0.4, 1.3 }, LACQUER) },
	{ chip(BALL, { 1, 1, 1 }, CREAM), chip(BALL, { 0.8, 0.8, 0.8 }, BERRY), chip(BLOCK, { 1.1, 0.6, 1 }, rgb(150, 92, 58)) },
	{
		chip(CYLINDER, { 0.7, 1.3, 1.3 }, GONDOLAS[1]),
		chip(CYLINDER, { 0.7, 1.3, 1.3 }, GONDOLAS[2]),
		chip(CYLINDER, { 0.7, 1.3, 1.3 }, GONDOLAS[3]),
		chip(CYLINDER, { 0.7, 1.3, 1.3 }, GONDOLAS[4]),
	},
	{ chip(BLOCK, { 0.9, 0.5, 1.6 }, rgb(160, 218, 248), M.Ice), chip(BLOCK, { 0.6, 0.4, 1.1 }, FROST, GLASS) },
	{
		chip(BLOCK, { 1.1, 0.7, 1 }, SAND, M.Sandstone),
		chip(BLOCK, { 1.1, 0.7, 1 }, rgb(206, 156, 88), M.Sandstone),
		chip(BLOCK, { 0.7, 0.7, 0.7 }, rgb(255, 218, 90), M.Foil),
	},
	{ chip(BLOCK, { 1, 0.9, 1 }, ROCK, M.Basalt), chip(BALL, { 0.8, 0.8, 0.8 }, TEAL, NEON) },
	{ chip(BLOCK, { 1.5, 0.16, 0.6 }, rgb(206, 176, 244)), chip(BLOCK, { 1.5, 0.16, 0.6 }, rgb(255, 238, 196)) },
	{ chip(BLOCK, { 0.35, 0.35, 2.2 }, rgb(255, 222, 90), NEON), chip(BALL, { 0.7, 0.7, 0.7 }, GLARE, NEON) },
	{ chip(BLOCK, { 0.8, 0.8, 0.8 }, rgb(24, 16, 34)), chip(BLOCK, { 0.6, 0.6, 0.6 }, rgb(255, 160, 74), NEON) },
	{ chip(BLOCK, { 0.6, 0.6, 0.6 }, PINK, NEON), chip(BLOCK, { 0.6, 0.6, 0.6 }, BLUE, NEON), chip(BALL, { 0.5, 0.5, 0.5 }, VIOLET, NEON) },
}

-- index 번째(모두 count 개) 조각이 나서는 자리와 속도. 부딪힌 자리 기준이고, 세기 1 이 보통이다.
-- 앞은 쏜 사람 쪽(+Z). 돌려주는 자리는 기준 크기(size)의 배수, 속도는 초속.
type Throw = (index: number, count: number, wild: number) -> (Vector3, Vector3)

local THROWS: { Throw } = {
	-- 부챗살: 왼쪽에서 오른쪽까지 차례로 튀어 오른다
	function(index, count, wild)
		local a = math.pi * (0.12 + 0.76 * (index - 0.5) / count)
		return Vector3.new(math.cos(a), 0, 0), Vector3.new(math.cos(a) * 26, 14 + math.sin(a) * 24, 6 + wild * 5)
	end,
	-- 철퍽: 낮고 넓게
	function(index, count, wild)
		local a = index / count * math.pi * 2
		return Vector3.new(math.cos(a), 0.2, 0), Vector3.new(math.cos(a) * (26 + wild * 10), 4 + wild * 5, 10 + math.sin(a) * 15)
	end,
	-- 데굴데굴: 양옆으로 갈라져 굴러간다
	function(index, _count, wild)
		local side = if index % 2 == 0 then 1 else -1
		return Vector3.new(side * 0.8, 0, 0), Vector3.new(side * (22 + index * 2.5 + wild * 6), 7 + wild * 5, 4 + wild * 6)
	end,
	-- 미끄러짐: 땅에 붙어 쏜 사람 쪽으로 쭉
	function(index, count, wild)
		local fan = (index - 0.5) / count * 2 - 1
		return Vector3.new(fan, -0.6, 0.5), Vector3.new(fan * 24, 1 + wild * 2, 26 + (1 - math.abs(fan)) * 14 + wild * 5)
	end,
	-- 무너짐: 층층이 쌓였다가 양옆으로 허물어진다. 그 자리에 그대로 쌓이면 보스를 반 초 넘게 가린다
	function(index, count, wild)
		local up = (index - 1) / math.max(1, count - 1)
		return Vector3.new((wild - 0.5) * 2.4 * (1 - up), up * 2.6 - 0.6, 0.6), Vector3.new((wild - 0.5) * 30, 1, 5 + wild * 4)
	end,
	-- 세 군데에서 높이 솟음
	function(index, _count, wild)
		local spot = index % 3 - 1
		return Vector3.new(spot * 2.2, -0.4, 0), Vector3.new(spot * 5 + (wild - 0.5) * 8, 24 + spot * 4 + wild * 14, 7 + wild * 4)
	end,
	-- 고리: 납작한 원으로 고르게
	function(index, count)
		local a = index / count * math.pi * 2
		return Vector3.new(math.cos(a), 0.3, math.sin(a)), Vector3.new(math.cos(a) * 30, 9, math.sin(a) * 30)
	end,
	-- 빛살: 여덟 갈래로 곧게
	function(index, _count, wild)
		local a = (index % 8) * math.pi / 4
		local speed = 24 + index // 8 * 9 + wild * 3
		return Vector3.new(math.cos(a), math.sin(a), 0.3), Vector3.new(math.cos(a) * speed, 10 + math.sin(a) * speed, 7)
	end,
	-- 빨려 듦: 둘레에서 나서 가운데를 지나 반대쪽으로
	function(index, count, wild)
		local a = index / count * math.pi * 2
		return Vector3.new(math.cos(a) * 4, 0.6 + math.sin(a) * 2.2, 1), Vector3.new(-math.cos(a) * 34, 8 - math.sin(a) * 10, 2 + wild * 5)
	end,
	-- 나선: 두 팔을 따라 감기며
	function(index, count)
		local t = index / count
		local a = t * math.pi * 1.5 + (if index % 2 == 0 then math.pi else 0)
		local out = 12 + t * 22
		return Vector3.new(math.cos(a) * (0.5 + t * 2), math.sin(a) * (0.5 + t * 2), 0.4),
			Vector3.new(math.cos(a + 0.9) * out, 12 + math.sin(a + 0.9) * out * 0.7, 6 + t * 8)
	end,
}

-- 그 몸통의 부서지는 모습이 따로 있는가.
function BeyondBodies.breaks(body: number): boolean
	return CHIPS[body - Beyond.FIRST + 1] ~= nil
end

-- 부딪힌 자리에서 조각을 튀긴다. size 는 조각의 기준 크기, force 는 세기.
-- tint 가 있으면(21번부터) 그 재질의 색과 결을 입는다.
-- 조각은 맞은 자리에서 이만큼까지만 앞으로 온다. 더 오면 카메라 바로 앞에 누워 보스를 몇 초씩 가린다.
local REACH = 38
local function nearer(from: Vector3, velocity: Vector3): Vector3
	local _, land, hop = DebrisPool.arc(from.Y, velocity.Y, 1)
	return Vector3.new(velocity.X, velocity.Y, math.min(velocity.Z, REACH / (land + hop)))
end

function BeyondBodies.shatter(body: number, point: Vector3, count: number, size: number, force: number, tint: Color3?, skin: Enum.Material?)
	local index = body - Beyond.FIRST + 1
	local chips, throw = CHIPS[index], THROWS[index]
	if not chips then
		return
	end
	for n = 1, count do
		local piece = chips[(n - 1) % #chips + 1]
		local spot, speed = throw(n, count, math.random())
		local grow = size * (0.85 + math.random() * 0.3)
		local from = point + spot * size
		local velocity = nearer(from, speed * force)
		-- 길쭉한 조각은 날아가는 쪽을 보고 나선다.
		local cf = if velocity.Magnitude > 0.1 and piece.size[3] > piece.size[1] * 1.5
			then CFrame.lookAt(from, from + velocity)
			else CFrame.new(from)
		DebrisPool.spawn(
			cf,
			Vector3.new(piece.size[1], piece.size[2], piece.size[3]) * grow,
			if tint then piece.color:Lerp(tint, 0.65) else piece.color,
			if skin and piece.material ~= NEON then skin else piece.material,
			velocity,
			piece.shape
		)
	end
end

return BeyondBodies
