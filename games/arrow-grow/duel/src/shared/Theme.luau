--!strict
-- 화살과 화면의 색. 본 게임 src/shared/Theme.luau 에서 이 시험판이 쓰는 것만 옮긴 대역이다.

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
	{
		shaft = rgb(166, 118, 70),
		head = rgb(120, 120, 126),
		feather = rgb(235, 235, 225),
		material = Enum.Material.Wood,
		glow = false,
	},
	{
		shaft = rgb(150, 156, 168),
		head = rgb(205, 210, 220),
		feather = rgb(70, 110, 200),
		material = Enum.Material.Metal,
		glow = false,
	},
	{
		shaft = rgb(245, 200, 50),
		head = rgb(255, 232, 120),
		feather = rgb(200, 60, 50),
		material = Enum.Material.Foil,
		glow = true,
	},
	{
		shaft = rgb(110, 215, 250),
		head = rgb(205, 245, 255),
		feather = rgb(255, 255, 255),
		material = Enum.Material.Glass,
		glow = true,
	},
	{
		shaft = rgb(124, 88, 56),
		head = rgb(96, 96, 106),
		feather = rgb(70, 140, 70),
		material = Enum.Material.Wood,
		glow = false,
	},
	{
		shaft = rgb(196, 52, 44),
		head = rgb(54, 58, 66),
		feather = rgb(240, 200, 90),
		material = Enum.Material.Metal,
		glow = false,
	},
	{
		shaft = rgb(64, 120, 186),
		head = rgb(226, 236, 244),
		feather = rgb(96, 190, 220),
		material = Enum.Material.SmoothPlastic,
		glow = false,
	},
	{
		shaft = rgb(206, 198, 184),
		head = rgb(206, 72, 62),
		feather = rgb(250, 214, 96),
		material = Enum.Material.Brick,
		glow = false,
	},
	{
		shaft = rgb(255, 120, 36),
		head = rgb(58, 48, 50),
		feather = rgb(255, 196, 70),
		material = Enum.Material.Basalt,
		glow = true,
	},
	{
		shaft = rgb(255, 240, 180),
		head = rgb(214, 200, 150),
		feather = rgb(170, 200, 255),
		material = Enum.Material.SmoothPlastic,
		glow = true,
	},
} :: { ArrowLook }

-- 결투장의 색. 공격마다 색이 다르다(색을 못 가려도 모양과 소리로 안다).
Theme.Duel = {
	train = rgb(255, 58, 44),
	boulder = rgb(255, 150, 40),
	arm = rgb(255, 214, 60),
	steam = rgb(236, 246, 255),
	gold = rgb(255, 205, 60),
	iron = rgb(52, 56, 66),
	steel = rgb(112, 120, 136),
	red = rgb(200, 48, 42),
	brass = rgb(236, 184, 72),
	fire = rgb(255, 132, 36),
	floor = rgb(74, 72, 78),
	tie = rgb(58, 48, 44),
	rail = rgb(128, 132, 144),
	wall = rgb(66, 58, 66),
	dark = rgb(20, 18, 24),
	coal = rgb(40, 38, 44),
}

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
