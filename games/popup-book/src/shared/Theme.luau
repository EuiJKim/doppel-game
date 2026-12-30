--!strict
-- 색. 종이 팔레트(조각과 같은 색)와 화면(UI)의 색을 한곳에서 정한다.

local Theme = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

Theme.Paper = {
	cream = rgb(244, 236, 216),
	forest = rgb(46, 125, 90),
	darkGreen = rgb(30, 90, 70),
	teal = rgb(38, 150, 160),
	coral = rgb(232, 90, 70),
	mustard = rgb(240, 185, 60),
	navy = rgb(34, 48, 92),
	white = rgb(252, 248, 240),
	wood = rgb(150, 100, 60),
	stone = rgb(150, 150, 160),
}

-- 쪽 바닥에 그리는 것.
Theme.Ground = {
	water = rgb(70, 170, 190),
	gap = rgb(86, 70, 60),
	grass = rgb(150, 196, 120),
	night = rgb(120, 130, 170),
	sand = rgb(232, 214, 170),
}

-- 화면: 크림색 종이 위의 남색 글씨.
Theme.Ui = {
	panel = rgb(250, 244, 228),
	panelLight = rgb(255, 252, 244),
	stroke = rgb(34, 48, 92),
	text = rgb(34, 48, 92),
	textDim = rgb(110, 116, 140),
	accent = rgb(232, 90, 70),
	good = rgb(46, 125, 90),
	bad = rgb(200, 60, 50),
	gold = rgb(240, 185, 60),
	buttonOff = rgb(214, 206, 190),
	onAccent = rgb(255, 252, 244),
}

return Theme
