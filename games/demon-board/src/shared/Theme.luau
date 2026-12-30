--!strict
-- 색. 그림(모자이크)과 어울리게 어두운 보라 바탕에 금빛·붉은빛을 쓴다.

local Theme = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

Theme.Ui = {
	panel = rgb(30, 22, 44),
	panelLight = rgb(48, 38, 68),
	stroke = rgb(12, 8, 20),
	text = rgb(244, 236, 216),
	textDim = rgb(170, 160, 190),
	accent = rgb(196, 38, 58),
	good = rgb(96, 190, 120),
	bad = rgb(230, 80, 70),
	gold = rgb(242, 179, 61),
	buttonOff = rgb(70, 62, 88),
	onAccent = rgb(255, 250, 240),
	shard = rgb(120, 200, 230),
}

-- 판 위의 대역 색(그림 자료가 없을 때)과 바닥.
Theme.Board = {
	ground = rgb(46, 40, 60),
	groundAlt = rgb(52, 45, 68),
	path = rgb(88, 74, 70),
	range = rgb(242, 179, 61),
	good = rgb(96, 190, 120),
	bad = rgb(230, 80, 70),
	hint = rgb(242, 179, 61),
	hpBack = rgb(20, 14, 30),
	hp = rgb(96, 190, 120),
	hpBoss = rgb(196, 38, 58),
}

Theme.Rarity = {
	common = rgb(170, 160, 190),
	rare = rgb(90, 150, 240),
	epic = rgb(180, 100, 240),
}

-- 자리(사람)마다의 색.
Theme.Seats = { rgb(242, 179, 61), rgb(90, 190, 240), rgb(120, 220, 130), rgb(240, 120, 200) }

-- 대역 색: 그림 이름의 첫머리로 고른다.
Theme.StandIn = {
	Tower = rgb(120, 130, 200),
	Enemy = rgb(196, 38, 58),
	Wall = rgb(110, 104, 120),
	Gate = rgb(120, 40, 60),
	Castle = rgb(90, 150, 240),
	Icon = rgb(242, 179, 61),
	Demon = rgb(120, 30, 50),
	Card = rgb(70, 62, 88),
	Shot = rgb(250, 240, 200),
	Tile = rgb(46, 40, 60),
	other = rgb(200, 200, 210),
}

return Theme
