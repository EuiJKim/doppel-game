--!strict
-- 색과 재질. 화살, 성, 보스, 스킨, 화면의 색을 한곳에서 정한다.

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
		wall = rgb(240, 244, 252),
		wallMaterial = Enum.Material.Marble,
		dark = rgb(92, 118, 166),
		trim = rgb(250, 210, 96),
		roof = rgb(104, 176, 244),
		flag = rgb(255, 214, 70),
		plaza = rgb(220, 232, 248),
		door = rgb(250, 216, 120),
		doorMaterial = Enum.Material.Foil,
		band = rgb(120, 160, 220),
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
	[6] = { ambient = rgb(112, 98, 88), outdoor = rgb(176, 156, 136), brightness = 2.2, haze = rgb(236, 206, 168), density = 0.32 },
	[7] = { ambient = rgb(70, 116, 130), outdoor = rgb(110, 176, 190), brightness = 2.0, haze = rgb(96, 190, 206), density = 0.4 },
	[8] = { ambient = rgb(120, 130, 154), outdoor = rgb(186, 200, 226), brightness = 2.7, haze = rgb(236, 244, 255), density = 0.3 },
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
			ColorSequenceKeypoint.new(0, rgb(255, 70, 70)),
			ColorSequenceKeypoint.new(0.2, rgb(255, 170, 50)),
			ColorSequenceKeypoint.new(0.4, rgb(250, 235, 70)),
			ColorSequenceKeypoint.new(0.6, rgb(80, 210, 110)),
			ColorSequenceKeypoint.new(0.8, rgb(70, 150, 255)),
			ColorSequenceKeypoint.new(1, rgb(170, 90, 240)),
		}),
		burst = rgb(255, 255, 255),
		width = 0.6,
	},
} :: { [string]: SkinLook }

function Theme.skin(id: string): SkinLook
	return Theme.Skins[id] or Theme.Skins.default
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

return Theme
