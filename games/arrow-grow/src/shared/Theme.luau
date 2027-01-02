--!strict
-- 색과 재질. 화살, 성, 보스, 스킨, 화면의 색을 한곳에서 정한다.

local BeyondLook = require(script.Parent:WaitForChild("BeyondLook"))
local Formulas = require(script.Parent:WaitForChild("Formulas"))

local Theme = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

export type ArrowLook = {
	shaft: Color3,
	head: Color3,
	feather: Color3,
	material: Enum.Material,
	glow: boolean,
}

Theme.Arrows = {
	{ shaft = rgb(166, 118, 70), head = rgb(120, 120, 126), feather = rgb(235, 235, 225), material = Enum.Material.Wood, glow = false },
	{ shaft = rgb(150, 156, 168), head = rgb(205, 210, 220), feather = rgb(70, 110, 200), material = Enum.Material.Metal, glow = false },
	{ shaft = rgb(245, 200, 50), head = rgb(255, 232, 120), feather = rgb(200, 60, 50), material = Enum.Material.Foil, glow = true },
	{ shaft = rgb(110, 215, 250), head = rgb(205, 245, 255), feather = rgb(255, 255, 255), material = Enum.Material.Glass, glow = true },
	{ shaft = rgb(124, 88, 56), head = rgb(96, 96, 106), feather = rgb(70, 140, 70), material = Enum.Material.Wood, glow = false },
	{ shaft = rgb(196, 52, 44), head = rgb(54, 58, 66), feather = rgb(240, 200, 90), material = Enum.Material.Metal, glow = false },
	{
		shaft = rgb(64, 120, 186),
		head = rgb(226, 236, 244),
		feather = rgb(96, 190, 220),
		material = Enum.Material.SmoothPlastic,
		glow = false,
	},
	{ shaft = rgb(206, 198, 184), head = rgb(206, 72, 62), feather = rgb(250, 214, 96), material = Enum.Material.Brick, glow = false },
	{ shaft = rgb(255, 120, 36), head = rgb(58, 48, 50), feather = rgb(255, 196, 70), material = Enum.Material.Basalt, glow = true },
	{
		shaft = rgb(255, 240, 180),
		head = rgb(214, 200, 150),
		feather = rgb(170, 200, 255),
		material = Enum.Material.SmoothPlastic,
		glow = true,
	},
} :: { ArrowLook }

-- 재료 조각의 색(화면의 재료 표시와 떨어지는 조각에 쓴다).
Theme.Mats = {
	rgb(176, 128, 78),
	rgb(170, 178, 192),
	rgb(250, 208, 60),
	rgb(120, 222, 255),
	rgb(96, 160, 84),
	rgb(206, 84, 64),
	rgb(236, 240, 250),
	rgb(214, 204, 184),
	rgb(255, 128, 48),
	rgb(255, 238, 170),
} :: { Color3 }

Theme.Gold = rgb(255, 205, 60)

export type StageLook = {
	wall: Color3,
	wallMaterial: Enum.Material,
	dark: Color3, -- 성문 안쪽 통로
	trim: Color3,
	roof: Color3,
	flag: Color3,
	plaza: Color3,
	door: Color3,
	doorMaterial: Enum.Material,
	band: Color3,
	body: Color3,
	bodyMaterial: Enum.Material,
	accent: Color3,
	eye: Color3,
	bodyTransparency: number,
}

Theme.Stages = {
	{
		wall = rgb(176, 172, 164),
		wallMaterial = Enum.Material.Brick,
		dark = rgb(44, 40, 38),
		trim = rgb(120, 112, 104),
		roof = rgb(170, 70, 58),
		flag = rgb(210, 60, 50),
		plaza = rgb(150, 146, 138),
		door = rgb(132, 94, 62),
		doorMaterial = Enum.Material.WoodPlanks,
		band = rgb(62, 62, 68),
		body = rgb(170, 120, 72),
		bodyMaterial = Enum.Material.Wood,
		accent = rgb(84, 160, 78),
		eye = rgb(255, 230, 90),
		bodyTransparency = 0,
	},
	{
		wall = rgb(128, 130, 140),
		wallMaterial = Enum.Material.Slate,
		dark = rgb(34, 36, 42),
		trim = rgb(84, 88, 100),
		roof = rgb(64, 90, 140),
		flag = rgb(50, 100, 210),
		plaza = rgb(118, 120, 128),
		door = rgb(152, 158, 170),
		doorMaterial = Enum.Material.DiamondPlate,
		band = rgb(54, 56, 64),
		body = rgb(146, 152, 164),
		bodyMaterial = Enum.Material.Metal,
		accent = rgb(44, 96, 210),
		eye = rgb(255, 80, 70),
		bodyTransparency = 0,
	},
	{
		wall = rgb(218, 194, 134),
		wallMaterial = Enum.Material.Sandstone,
		dark = rgb(58, 46, 28),
		trim = rgb(170, 130, 60),
		roof = rgb(176, 66, 60),
		flag = rgb(245, 200, 50),
		plaza = rgb(196, 176, 128),
		door = rgb(240, 190, 58),
		doorMaterial = Enum.Material.Foil,
		band = rgb(150, 104, 28),
		body = rgb(246, 206, 56),
		bodyMaterial = Enum.Material.Foil,
		accent = rgb(255, 246, 180),
		eye = rgb(120, 255, 250),
		bodyTransparency = 0,
	},
	{
		wall = rgb(176, 196, 220),
		wallMaterial = Enum.Material.Marble,
		dark = rgb(30, 40, 62),
		trim = rgb(90, 130, 180),
		roof = rgb(62, 66, 150),
		flag = rgb(110, 215, 250),
		plaza = rgb(160, 176, 200),
		door = rgb(96, 204, 238),
		doorMaterial = Enum.Material.Ice,
		band = rgb(56, 108, 160),
		body = rgb(124, 222, 255),
		bodyMaterial = Enum.Material.Glass,
		accent = rgb(230, 250, 255),
		eye = rgb(255, 255, 255),
		bodyTransparency = 0.2,
	},
	{
		wall = rgb(78, 72, 84),
		wallMaterial = Enum.Material.Basalt,
		dark = rgb(18, 14, 20),
		trim = rgb(48, 42, 54),
		roof = rgb(46, 32, 56),
		flag = rgb(200, 40, 50),
		plaza = rgb(70, 66, 76),
		door = rgb(96, 44, 48),
		doorMaterial = Enum.Material.Metal,
		band = rgb(28, 26, 30),
		body = rgb(66, 54, 78),
		bodyMaterial = Enum.Material.Metal,
		accent = rgb(255, 200, 60),
		eye = rgb(255, 50, 50),
		bodyTransparency = 0,
	},
	{
		wall = rgb(160, 78, 60),
		wallMaterial = Enum.Material.Brick,
		dark = rgb(30, 28, 30),
		trim = rgb(232, 214, 178),
		roof = rgb(52, 70, 66),
		flag = rgb(240, 190, 60),
		plaza = rgb(140, 134, 130),
		door = rgb(58, 92, 84),
		doorMaterial = Enum.Material.DiamondPlate,
		band = rgb(214, 164, 66),
		body = rgb(50, 62, 70),
		bodyMaterial = Enum.Material.Metal,
		accent = rgb(190, 44, 42),
		eye = rgb(255, 226, 120),
		bodyTransparency = 0,
	},
	{
		wall = rgb(44, 142, 150),
		wallMaterial = Enum.Material.Cobblestone,
		dark = rgb(8, 34, 52),
		trim = rgb(244, 214, 196),
		roof = rgb(255, 122, 112),
		flag = rgb(255, 168, 120),
		plaza = rgb(228, 208, 160),
		door = rgb(30, 104, 128),
		doorMaterial = Enum.Material.SmoothPlastic,
		band = rgb(238, 200, 130),
		body = rgb(112, 62, 150),
		bodyMaterial = Enum.Material.SmoothPlastic,
		accent = rgb(255, 138, 120),
		eye = rgb(140, 255, 232),
		bodyTransparency = 0,
	},
	{
		wall = rgb(164, 198, 238),
		wallMaterial = Enum.Material.Marble,
		dark = rgb(66, 86, 146),
		trim = rgb(255, 214, 110),
		roof = rgb(255, 158, 118),
		flag = rgb(255, 214, 70),
		plaza = rgb(166, 194, 224),
		door = rgb(250, 216, 120),
		doorMaterial = Enum.Material.Foil,
		band = rgb(70, 92, 150),
		body = rgb(92, 104, 150),
		bodyMaterial = Enum.Material.SmoothPlastic,
		accent = rgb(255, 212, 60),
		eye = rgb(255, 250, 150),
		bodyTransparency = 0,
	},
	{
		wall = rgb(58, 46, 48),
		wallMaterial = Enum.Material.Basalt,
		dark = rgb(24, 10, 8),
		trim = rgb(92, 62, 54),
		roof = rgb(40, 30, 34),
		flag = rgb(255, 110, 30),
		plaza = rgb(66, 54, 54),
		door = rgb(84, 48, 40),
		doorMaterial = Enum.Material.CrackedLava,
		band = rgb(30, 24, 26),
		body = rgb(64, 50, 52),
		bodyMaterial = Enum.Material.Basalt,
		accent = rgb(255, 104, 24),
		eye = rgb(255, 214, 80),
		bodyTransparency = 0,
	},
	{
		wall = rgb(52, 54, 110),
		wallMaterial = Enum.Material.Slate,
		dark = rgb(12, 12, 34),
		trim = rgb(196, 190, 236),
		roof = rgb(88, 72, 168),
		flag = rgb(255, 236, 160),
		plaza = rgb(66, 68, 120),
		door = rgb(36, 38, 92),
		doorMaterial = Enum.Material.Marble,
		band = rgb(226, 206, 130),
		body = rgb(40, 42, 100),
		bodyMaterial = Enum.Material.SmoothPlastic,
		accent = rgb(240, 216, 140),
		eye = rgb(255, 250, 214),
		bodyTransparency = 0,
	},
} :: { StageLook }

-- 성 앞에 서면 내 화면의 하늘만 이렇게 바뀐다(서버와 남의 화면은 그대로). 없으면 맑은 낮.
export type SkyLook = {
	clock: number?, -- 시각. 없으면 서버가 정한 낮 그대로
	ambient: Color3,
	outdoor: Color3,
	brightness: number,
	haze: Color3,
	density: number,
}

Theme.Day =
	{ ambient = rgb(92, 96, 110), outdoor = rgb(150, 156, 170), brightness = 2.4, haze = rgb(206, 220, 236), density = 0.26 } :: SkyLook
Theme.Sky = {
	-- 맑은 아침, 흐린 낮, 노을, 서리 낀 파랑, 숲의 옅은 초록
	[1] = { ambient = rgb(104, 104, 104), outdoor = rgb(164, 162, 156), brightness = 2.5, haze = rgb(214, 232, 240), density = 0.24 },
	[2] = { ambient = rgb(98, 102, 114), outdoor = rgb(150, 156, 168), brightness = 2.1, haze = rgb(176, 186, 200), density = 0.33 },
	[3] = { ambient = rgb(122, 98, 92), outdoor = rgb(182, 148, 132), brightness = 2.3, haze = rgb(250, 186, 132), density = 0.32 },
	[4] = { ambient = rgb(92, 106, 132), outdoor = rgb(150, 172, 204), brightness = 2.3, haze = rgb(182, 218, 250), density = 0.34 },
	[5] = { ambient = rgb(94, 108, 92), outdoor = rgb(152, 170, 146), brightness = 2.2, haze = rgb(190, 220, 180), density = 0.32 },
	[6] = { ambient = rgb(112, 98, 88), outdoor = rgb(176, 156, 136), brightness = 2.2, haze = rgb(236, 206, 168), density = 0.32 },
	[7] = { ambient = rgb(70, 116, 130), outdoor = rgb(110, 176, 190), brightness = 2.0, haze = rgb(96, 190, 206), density = 0.4 },
	[8] = { ambient = rgb(112, 120, 146), outdoor = rgb(170, 184, 214), brightness = 2.4, haze = rgb(206, 224, 250), density = 0.25 },
	[9] = { ambient = rgb(116, 74, 62), outdoor = rgb(160, 96, 76), brightness = 1.7, haze = rgb(214, 104, 62), density = 0.4 },
	[10] = {
		clock = 0.5,
		ambient = rgb(104, 106, 168),
		outdoor = rgb(120, 126, 196),
		brightness = 1.6,
		haze = rgb(70, 68, 140),
		density = 0.24,
	},
} :: { [number]: SkyLook }

export type SkinLook = {
	trail: ColorSequence,
	burst: Color3,
	width: number,
}

Theme.Skins = {
	default = {
		trail = ColorSequence.new(rgb(255, 255, 255)),
		burst = rgb(255, 255, 255),
		width = 0.25,
	},
	ember = {
		trail = ColorSequence.new(rgb(255, 235, 120), rgb(255, 90, 30)),
		burst = rgb(255, 150, 50),
		width = 0.5,
	},
	meteor = {
		trail = ColorSequence.new(rgb(255, 250, 214), rgb(120, 130, 255)),
		burst = rgb(214, 220, 255),
		width = 0.7,
	},
	sky = {
		trail = ColorSequence.new(rgb(230, 250, 255), rgb(70, 170, 255)),
		burst = rgb(120, 200, 255),
		width = 0.5,
	},
	rose = {
		trail = ColorSequence.new(rgb(255, 225, 235), rgb(255, 90, 150)),
		burst = rgb(255, 130, 175),
		width = 0.5,
	},
	rainbow = {
		trail = ColorSequence.new({
			-- 색동저고리의 부드러운 빛깔. 놀이로 얻는 무지개 빛(빛의 단계 7, 무지개 화살)보다 옅다.
			ColorSequenceKeypoint.new(0, rgb(240, 138, 138)),
			ColorSequenceKeypoint.new(0.25, rgb(250, 222, 158)),
			ColorSequenceKeypoint.new(0.5, rgb(150, 206, 168)),
			ColorSequenceKeypoint.new(0.75, rgb(146, 186, 232)),
			ColorSequenceKeypoint.new(1, rgb(232, 168, 206)),
		}),
		burst = rgb(255, 255, 255),
		width = 0.6,
	},
} :: { [string]: SkinLook }

function Theme.skin(id: string): SkinLook
	return Theme.Skins[id] or Theme.Skins.default
end

----------------------------------------------------------------------------------------------------
-- 끝없는 성(21번부터)의 재질. 몸통 모양은 그대로 두고 재질과 색을 갈아입힌다.

export type Finish = {
	id: string,
	dark: Color3, -- 어두운 조각이 되는 색
	base: Color3,
	light: Color3, -- 밝은 조각이 되는 색
	glow: Color3, -- 빛나는 조각, 부딪힐 때의 빛
	material: Enum.Material,
	darkMaterial: Enum.Material,
	lightMaterial: Enum.Material,
	clear: number, -- 비치는 정도
	spark: Color3, -- 몸통에서 흩날리는 것
	walls: { Color3 }, -- 성벽 색 여섯. 같은 재질이라도 번호마다 다르다
	wallMaterial: Enum.Material,
	sky: { SkyLook },
}

local GLASS, ICE, NEON, FOIL = Enum.Material.Glass, Enum.Material.Ice, Enum.Material.Neon, Enum.Material.Foil

local function sky(clock: number?, ambient: Color3, outdoor: Color3, brightness: number, haze: Color3, density: number): SkyLook
	return { clock = clock, ambient = ambient, outdoor = outdoor, brightness = brightness, haze = haze, density = density }
end

Theme.finishes = {
	{ -- 얼음
		id = "ice",
		dark = rgb(54, 122, 190),
		base = rgb(126, 200, 242),
		light = rgb(236, 250, 255),
		glow = rgb(170, 240, 255),
		material = ICE,
		darkMaterial = ICE,
		lightMaterial = GLASS,
		clear = 0.12,
		spark = rgb(226, 248, 255),
		walls = {
			rgb(150, 206, 236),
			rgb(104, 196, 204),
			rgb(214, 232, 246),
			rgb(126, 150, 222),
			rgb(150, 226, 204),
			rgb(78, 118, 190),
		},
		wallMaterial = ICE,
		sky = {
			sky(nil, rgb(112, 134, 160), rgb(166, 192, 220), 2.3, rgb(206, 232, 250), 0.38),
			sky(0.5, rgb(72, 118, 140), rgb(84, 156, 172), 1.6, rgb(36, 92, 116), 0.3),
		},
	},
	{ -- 불
		id = "fire",
		dark = rgb(66, 34, 32),
		base = rgb(232, 74, 24),
		light = rgb(255, 208, 74),
		glow = rgb(255, 236, 140),
		material = NEON,
		darkMaterial = Enum.Material.Basalt,
		lightMaterial = NEON,
		clear = 0,
		spark = rgb(255, 150, 40),
		walls = {
			rgb(126, 42, 32),
			rgb(150, 76, 34),
			rgb(92, 34, 56),
			rgb(70, 62, 66),
			rgb(168, 104, 44),
			rgb(54, 30, 34),
		},
		wallMaterial = Enum.Material.Basalt,
		sky = {
			sky(nil, rgb(132, 84, 66), rgb(188, 112, 78), 1.9, rgb(240, 146, 84), 0.4),
			sky(0.5, rgb(122, 62, 58), rgb(150, 72, 62), 1.5, rgb(112, 30, 30), 0.36),
		},
	},
	{ -- 수정
		id = "crystal",
		dark = rgb(104, 50, 176),
		base = rgb(190, 96, 240),
		light = rgb(255, 196, 250),
		glow = rgb(255, 156, 246),
		material = GLASS,
		darkMaterial = GLASS,
		lightMaterial = GLASS,
		clear = 0.08,
		spark = rgb(255, 206, 255),
		walls = {
			rgb(156, 108, 214),
			rgb(226, 128, 190),
			rgb(70, 160, 128),
			rgb(78, 104, 206),
			rgb(214, 170, 96),
			rgb(96, 58, 146),
		},
		wallMaterial = GLASS,
		sky = {
			sky(nil, rgb(132, 108, 156), rgb(190, 158, 214), 2.2, rgb(240, 206, 244), 0.34),
			sky(0.5, rgb(112, 78, 156), rgb(134, 92, 184), 1.6, rgb(72, 34, 110), 0.3),
		},
	},
	{ -- 황금
		id = "gold",
		dark = rgb(168, 104, 20),
		base = rgb(250, 192, 44),
		light = rgb(255, 242, 170),
		glow = rgb(255, 250, 206),
		material = FOIL,
		darkMaterial = Enum.Material.Metal,
		lightMaterial = FOIL,
		clear = 0,
		spark = rgb(255, 236, 140),
		walls = {
			rgb(226, 178, 74),
			rgb(196, 132, 60),
			rgb(244, 226, 170),
			rgb(168, 126, 46),
			rgb(214, 196, 132),
			rgb(124, 84, 40),
		},
		wallMaterial = FOIL,
		sky = { sky(nil, rgb(140, 120, 82), rgb(206, 180, 120), 2.5, rgb(255, 228, 160), 0.34) },
	},
	{ -- 무지개
		id = "rainbow",
		dark = rgb(84, 84, 200),
		base = rgb(255, 120, 160),
		light = rgb(255, 255, 255),
		glow = rgb(255, 255, 255),
		material = Enum.Material.SmoothPlastic,
		darkMaterial = Enum.Material.SmoothPlastic,
		lightMaterial = Enum.Material.SmoothPlastic,
		clear = 0,
		spark = rgb(255, 255, 255),
		walls = {
			rgb(246, 128, 128),
			rgb(250, 184, 104),
			rgb(244, 228, 120),
			rgb(128, 214, 142),
			rgb(120, 176, 246),
			rgb(190, 140, 240),
		},
		wallMaterial = Enum.Material.SmoothPlastic,
		sky = { sky(nil, rgb(132, 134, 150), rgb(196, 200, 220), 2.6, rgb(250, 232, 246), 0.28) },
	},
	{ -- 은하
		id = "galaxy",
		dark = rgb(26, 20, 64),
		base = rgb(76, 54, 158),
		light = rgb(176, 150, 255),
		glow = rgb(214, 232, 255),
		material = Enum.Material.SmoothPlastic,
		darkMaterial = Enum.Material.SmoothPlastic,
		lightMaterial = NEON,
		clear = 0,
		spark = rgb(206, 220, 255),
		walls = {
			rgb(44, 36, 96),
			rgb(30, 58, 110),
			rgb(84, 38, 104),
			rgb(24, 24, 60),
			rgb(54, 70, 140),
			rgb(104, 62, 130),
		},
		wallMaterial = Enum.Material.Slate,
		sky = { sky(0.5, rgb(96, 88, 170), rgb(104, 96, 186), 1.5, rgb(38, 22, 84), 0.22) },
	},
} :: { Finish }

-- 무지개 재질은 조각마다 이 색을 차례로 입는다.
Theme.Rainbow = {
	rgb(255, 84, 84),
	rgb(255, 164, 56),
	rgb(250, 226, 74),
	rgb(86, 212, 116),
	rgb(74, 160, 255),
	rgb(176, 104, 246),
} :: { Color3 }

local function mix(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, t)
end

-- n번 성이 어떤 몸통(1~20)과 어떤 재질(없으면 nil)인지, 같은 재질 안에서 몇 번째 색(1~6)인지.
function Theme.lookOf(n: number): (number, Finish?, number)
	local body, finish = Formulas.look(n)
	return body, Theme.finishes[finish], math.max(0, body - 5) % 6 + 1
end

-- 11번부터의 성이 입는 빛: 달 모양을 정하는 이름, 바탕색, 빛나는 색. 1~10번은 nil.
function Theme.glowOf(n: number): (string?, Color3, Color3)
	local body, finish = Theme.lookOf(n)
	local look = finish or (BeyondLook.Castles[body] :: any)
	if not look then
		return nil, Theme.Gold, Theme.Gold
	end
	return look.id, look.base, look.glow
end

local stageLooks: { [number]: StageLook } = {}

-- n번 성과 보스의 색. 11~20번은 BeyondLook, 21번부터는 재질과 몸통 번호로 만들어 낸다.
function Theme.stageLook(n: number): StageLook
	if Theme.Stages[n] then
		return Theme.Stages[n]
	end
	if BeyondLook.Castles[n] then
		return BeyondLook.Castles[n].stage
	end
	local ready = stageLooks[n]
	if ready then
		return ready
	end
	local body, finish, turn = Theme.lookOf(n)
	local f = finish or Theme.finishes[1]
	local wall = f.walls[turn]
	-- 한 재질을 입는 몸통은 열여섯인데 벽의 색은 여섯이다. 색이 되풀이될 때마다 다른 색을 섞어 똑같아 보이지 않게 한다.
	local lap = (body - 5) // 6 + math.max(0, n - 21) // 96 * 3
	if lap > 0 then
		wall = mix(wall, Theme.Rainbow[(lap - 1 + turn) % 6 + 1], 0.3)
	end
	local white, black = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
	local other = f.walls[(turn + 2) % 6 + 1]
	local look: StageLook = {
		wall = wall,
		wallMaterial = f.wallMaterial,
		dark = mix(wall, black, 0.8),
		trim = mix(f.light, wall, 0.25),
		roof = mix(other, black, 0.15),
		flag = f.glow,
		plaza = mix(wall, rgb(150, 150, 156), 0.35),
		door = mix(f.base, black, 0.25),
		doorMaterial = if f.material == NEON then Enum.Material.CrackedLava else f.material,
		band = mix(f.light, black, 0.2),
		body = mix(f.base, mix(other, black, 0.2), 0.5),
		bodyMaterial = if f.material == NEON then Enum.Material.Basalt else f.material,
		accent = f.glow,
		eye = mix(f.glow, white, 0.5),
		bodyTransparency = 0,
	}
	stageLooks[n] = look
	return look
end

-- n번 성의 하늘.
function Theme.skyLook(n: number): SkyLook?
	if n <= 10 then
		return Theme.Sky[n]
	elseif BeyondLook.Castles[n] then
		return BeyondLook.Castles[n].sky
	end
	local _, finish, turn = Theme.lookOf(n)
	local skies = (finish or Theme.finishes[1]).sky
	return skies[(turn - 1) % #skies + 1]
end

----------------------------------------------------------------------------------------------------
-- 빛의 단계. 한 단계에 굵은 것 하나만 바뀐다. 옛 그림은 빼고 바꾼다(docs/v3/numbers.md 4-6).

export type LightLook = {
	color: Color3, -- 단계가 오를 때의 빛
	trail: ColorSequence?, -- 꼬리 띠
	wide: number, -- 꼬리 폭(화살 굵기의 몇 배)
	many: boolean?, -- 화살마다 꼬리 색이 다르다(무지개)
	mark: string?, -- 맞은 자국: "scorch" 그을음, "bolt" 번개, "frost" 얼음 가시, "meteor" 별똥 줄
	feet: string?, -- 발밑: "petals" 도는 꽃잎, "halo" 얇은 고리(8, 9단계는 하나, 그 뒤는 둘)
	sky: string?, -- 폭풍 때의 하늘: "aurora" 장막, "galaxy" 발밑에서 도는 은하, "dawn" 금빛 장막과 성이 무너질 때 뜨는 해
	spark: Color3?, -- 꼬리와 자국에서 흩날리는 것
}

local EMBER = ColorSequence.new(rgb(255, 240, 170), rgb(255, 196, 70)) -- 가는 금빛
local BLAZE = ColorSequence.new(rgb(255, 64, 28), rgb(168, 0, 18)) -- 굵고 진한 빨강
local SPARK = ColorSequence.new(rgb(255, 255, 220), rgb(255, 232, 40))
local BLOOM = ColorSequence.new(rgb(255, 226, 240), rgb(255, 104, 170))
local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, rgb(255, 70, 70)),
	ColorSequenceKeypoint.new(0.2, rgb(255, 170, 50)),
	ColorSequenceKeypoint.new(0.4, rgb(250, 235, 70)),
	ColorSequenceKeypoint.new(0.6, rgb(80, 210, 110)),
	ColorSequenceKeypoint.new(0.8, rgb(70, 150, 255)),
	ColorSequenceKeypoint.new(1, rgb(170, 90, 240)),
})
local SILVER = ColorSequence.new(rgb(255, 255, 255), rgb(150, 172, 226))
local DAWN = ColorSequence.new(rgb(255, 250, 214), rgb(255, 186, 40))
local AURORA = ColorSequence.new(rgb(90, 255, 160), rgb(150, 70, 255)) -- 초록에서 보라로
local STARFALL = ColorSequence.new(rgb(214, 230, 255), rgb(44, 74, 255)) -- 짙은 파랑
local GALAXY = ColorSequence.new(rgb(255, 170, 250), rgb(126, 40, 255)) -- 분홍에서 보라로
local FROST = ColorSequence.new(rgb(232, 252, 255), rgb(70, 176, 255))

Theme.Light = {
	{ color = rgb(255, 255, 255), wide = 0 },
	{ color = rgb(255, 210, 90), trail = EMBER, wide = 1.2, spark = rgb(255, 222, 110) },
	{ color = rgb(255, 48, 24), trail = BLAZE, wide = 4.2, mark = "scorch", spark = rgb(255, 72, 30) },
	{ color = rgb(255, 240, 90), trail = SPARK, wide = 2, mark = "bolt", spark = rgb(255, 250, 170) },
	{ color = rgb(130, 220, 255), trail = FROST, wide = 2.8, mark = "frost", spark = rgb(226, 250, 255) },
	{ color = rgb(255, 140, 190), trail = BLOOM, wide = 2.8, feet = "petals", spark = rgb(255, 176, 210) },
	{ color = rgb(255, 255, 255), trail = RAINBOW, many = true, wide = 3, feet = "petals", spark = rgb(255, 255, 255) },
	{ color = rgb(90, 255, 170), trail = AURORA, wide = 3.2, feet = "halo", sky = "aurora", spark = rgb(170, 255, 214) },
	{ color = rgb(84, 140, 255), trail = STARFALL, wide = 3.2, mark = "meteor", feet = "halo", sky = "aurora", spark = rgb(170, 200, 255) },
	{ color = rgb(226, 234, 255), trail = SILVER, wide = 3.2, mark = "meteor", feet = "halo", sky = "aurora", spark = rgb(236, 242, 255) },
	{ color = rgb(190, 110, 255), trail = GALAXY, wide = 3.4, mark = "meteor", feet = "halo", sky = "galaxy", spark = rgb(232, 180, 255) },
	{ color = rgb(255, 196, 60), trail = DAWN, wide = 3.8, mark = "meteor", feet = "halo", sky = "dawn", spark = rgb(255, 232, 150) },
} :: { LightLook }

function Theme.light(level: number): LightLook
	return Theme.Light[math.clamp(level, 1, #Theme.Light)]
end

-- 화면(UI) 색
Theme.Ui = {
	panel = rgb(24, 28, 38),
	panelLight = rgb(38, 44, 58),
	stroke = rgb(70, 80, 104),
	text = rgb(240, 242, 248),
	textDim = rgb(160, 168, 186),
	accent = rgb(255, 196, 64),
	good = rgb(92, 200, 120),
	bad = rgb(232, 92, 92),
	hpGate = rgb(214, 150, 70),
	hpBoss = rgb(228, 70, 70),
	crit = rgb(255, 214, 64),
	buttonOff = rgb(70, 76, 92),
}

----------------------------------------------------------------------------------------------------
-- 마차 길과 채석장

-- 마차 길은 해 질 녘의 금빛, 채석장은 수정이 빛나 보이게 어스름.
Theme.FieldSky = {
	wagon = sky(nil, rgb(132, 110, 84), rgb(196, 160, 116), 2.5, rgb(255, 214, 150), 0.3),
	rock = sky(0.5, rgb(104, 96, 150), rgb(122, 112, 176), 1.7, rgb(74, 62, 128), 0.24),
} :: { [string]: SkyLook }

-- 채석장 수정의 색. 화살 번호를 따라 돌아가며 바뀐다.
Theme.Gems = {
	rgb(96, 214, 255),
	rgb(196, 120, 255),
	rgb(104, 240, 170),
	rgb(255, 130, 190),
	rgb(255, 196, 84),
	rgb(120, 150, 255),
} :: { Color3 }

return Theme
