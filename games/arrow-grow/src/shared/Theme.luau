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
} :: { ArrowLook }

-- 재료 조각의 색(화면의 재료 표시와 떨어지는 조각에 쓴다).
Theme.Mats = {
	rgb(176, 128, 78),
	rgb(170, 178, 192),
	rgb(250, 208, 60),
	rgb(120, 222, 255),
	rgb(96, 160, 84),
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
} :: { StageLook }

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
