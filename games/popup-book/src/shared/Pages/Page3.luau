--!strict
-- 3쪽 "등대 바다". 배우는 것: 탭 두 개의 순서.
-- 바다(x -40~50)를 배로 건넌다. 배 위의 밧줄 탭을 당기는 동안 배가 동쪽으로 간다.
-- 뱃길을 파도 띠가 막고 있어서, 서쪽 바닷가의 파도 탭을 끝까지 당겨 두지 않으면 배가 바위섬 옆에서 멈춘다.
-- 배(Boat)와 부두(Pier)는 딛는 면의 높이가 3, 바위섬(RockIsland)은 아래 단 4, 위 단 8 이다.

local Types = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Types"))

local Ground = require(script.Parent:WaitForChild("Ground"))

local function p(piece: string, x: number, z: number, yaw: number?, scale: number?): Types.PieceDef
	return { piece = piece, at = { x, 0, z }, yaw = yaw, scale = scale }
end

local BOAT_SLIDE: Types.Drive = { mech = "rope", kind = "slide", from = { 0, 0, 0 }, to = { 56, 0, 0 } }

local pieces: { Types.PieceDef } = {
	-- 하늘
	{ piece = "Sun", at = { 0, 38, -54 }, scale = 1.8 },
	{ piece = "Cloud", at = { -62, 26, -53 }, scale = 1.3 },
	{ piece = "Cloud", at = { -26, 32, -53 }, scale = 1.4 },
	{ piece = "Cloud", at = { 30, 30, -53 }, scale = 1.2 },
	-- 서쪽 바닷가
	p("Rock", -72, -46, nil, 1.4),
	p("Bush", -61, -50, nil, 1.4),
	p("RoundTree", -50, -50, nil, 1.3),
	p("PineS", -76, -28, nil, 1.2),
	p("Rock", -48, -30, nil, 0.8),
	p("Signpost", -58, 30),
	p("Rock", -54, 46),
	p("Flower", -70, 10),
	p("Bush", -77, 22, nil, 1.1),
	p("Rock", -64, -32),
	p("PalmTree", -68, -14, nil, 1.2),
	p("PalmTree", -44, 40, nil, 0.9),
	p("Starfish", -54, -10),
	p("Starfish", -46, 16, nil, 0.8),
	p("Starfish", -62, 46),
	p("Seagull", -56, -40, nil, 1.2),
	p("Rock", -45, 9, nil, 0.6),
	p("Bush", -78, -6),
	p("Bush", -74, 48, nil, 1.3),
	{ piece = "Pier", at = { -31, 0, 0 } },
	-- 바다
	p("WaveStrip", 6, -53, nil, 1.1),
	p("WaveStrip", -16, -44),
	p("WaveStrip", 28, -48),
	p("WaveStrip", 6, -30, nil, 0.8),
	p("WaveStrip", -14, 34),
	p("WaveStrip", 30, 42),
	p("WaveStrip", 8, 50, nil, 0.8),
	p("WaveStrip", -18, 16, nil, 0.6),
	{
		id = "wave",
		piece = "WaveStrip",
		at = { 20, 0, 0 },
		yaw = 90,
		drive = { mech = "wave", kind = "slide", from = { 0, 0, 0 }, to = { 0, 0, -33 } },
	},
	{ piece = "RockIsland", at = { 12, 0, 14 } },
	{ id = "boat", piece = "Boat", at = { -14, 0, 0 }, drive = BOAT_SLIDE },
	{ piece = "Seagull", at = { -4, 16, -36 } },
	{ piece = "Seagull", at = { 34, 20, -40 } },
	{ piece = "Seagull", at = { 16, 12, 16 } },
	{ piece = "Seagull", at = { 54, 30, -30 } },
	-- 동쪽 바닷가. 등대는 이 쪽의 얼굴이다.
	p("Lighthouse", 66, -24, nil, 1.5),
	p("Rock", 55, -46, nil, 1.3),
	p("Rock", 77, -48, nil, 1.4),
	p("Bush", 77, -8, nil, 1.2),
	p("Bush", 60, 6),
	p("Flower", 70, 20),
	p("Rock", 54, 34),
	p("Signpost", 58, 46),
	p("PalmTree", 75, 32, nil, 1.1),
	p("PalmTree", 56, -30, nil, 0.9),
	p("Starfish", 62, -6),
	p("Starfish", 72, 14, nil, 0.8),
	p("Starfish", 55, 26),
	p("Seagull", 70, 0, nil, 1.2),
	p("Rock", 76, -30),
}

-- 바닥 색종이(보이기만 한다).
local g = Ground.new()
g:blob("sand", 0, -73, -49, -40, 49, 5, "nsw")
g:blob("sand", 0, 50, -49, 73, 49, 5, "nse")
g:discs("grass", 1, { { -69, -43, 8 }, { -72, 2, 5 }, { -69, 44, 8 }, { 71, -44, 7 }, { 73, 8, 5 } })
g:discs("sandDark", 1, { { -44, -40, 5 }, { -45, -18, 6 }, { -44, 22, 6 }, { -45, 42, 5 }, { 54, -42, 5 }, { 55, -8, 6 }, { 54, 24, 6 } })
g:discs("stone", 1, { { 66, -24, 11 } })
g:discs("waterDeep", 2, { { -8, -28, 14 }, { 26, 28, 16 }, { 34, -20, 12 }, { -22, 38, 10 } })
g:bars("waterLight", 3, 1.4, {
	{ -28, -38, 9 },
	{ -2, -14, 8 },
	{ -28, 24, 10 },
	{ 38, 6, 9 },
	{ 40, -38, 8 },
	{ -4, 44, 9 },
	{ 36, 50, 8 },
	{ -30, -12, 6 },
	{ 2, 28, 7 },
})
g:discs("foam", 3, { { 2, 12, 2.2 }, { 22, 20, 2.2 }, { 12, 25, 2.4 }, { 4, 22, 1.8 } })
g:path("plank", 3, 5, { { -66, 36 }, { -60, 20 }, { -52, 6 }, { -42, 0 } })
g:path("plank", 3, 5, { { 52, 0 }, { 60, 18 }, { 68, 42 } })

local page: Types.Page = {
	index = 3,
	name = "등대 바다",
	hint = "배에 올라 밧줄 탭을 당기세요. 파도가 길을 막으면 바닷가의 탭을 먼저 당겨야 합니다.",
	start = { -66, 36 },
	tab = { 62, 43, 78, 55 },
	night = false,
	pieces = pieces,
	platforms = {
		{ id = "west", rect = { -80, -55, -40, 55 }, y = 0, ground = true },
		{ id = "east", rect = { 50, -55, 80, 55 }, y = 0, ground = true },
		{ id = "pier", rect = { -40, -4, -22, 4 }, y = 3, base = 0 },
		{ id = "boat", rect = { -20, -4, -8, 4 }, y = 3, base = 0, drive = BOAT_SLIDE },
		{ id = "rockLow", rect = { 4, 6, 20, 22 }, y = 4, base = 0 },
		{ id = "rockTop", rect = { 6, 6, 16, 15 }, y = 8, base = 0 },
	},
	barriers = {},
	hazards = {
		{ rect = { -40, -55, 50, 55 }, kind = "water" },
	},
	mechs = {
		{ id = "wave", kind = "pull", at = { -60, 0, 18 }, yaw = -90, label = "파도 탭", rise = 2, fall = 5, latch = 25 },
		{
			id = "rope",
			kind = "pull",
			at = { -14, 3, 0 },
			on = "boat",
			yaw = 90,
			scale = 0.6,
			label = "밧줄 탭",
			rise = 5,
			fall = 25,
			grace = 4,
			cap = 0.46,
			gate = { min = { wave = 0.9 } },
		},
	},
	stickers = {
		{ at = { -72, 1, -40 } },
		{ at = { 11, 9, 10 }, from = "rockTop" },
		{ at = { 72, 1, -40 } },
	},
	ground = g.list,
	solution = {
		{ sticker = 1 },
		{ hold = "wave" },
		{ go = "boat" },
		{ hold = "rope", untilValue = 0.46 },
		{ go = "rockTop" },
		{ sticker = 2 },
		{ go = "boat" },
		{ hold = "rope" },
		{ go = "east" },
		{ sticker = 3 },
	},
}

return page
