--!strict
-- 4쪽 "밤의 성". 배우는 것: 줄과 들춤.
-- 해자(x 20~40)가 성을 두른다. 창문 덮개 셋을 들춰 등불을 모두 켜면 해자 앞에 줄이 나타난다.
-- 줄을 당기고 있으면 해자에 빠져 있던 도개교가 올라온다. 놓으면 잠시 뒤 다시 내려간다.

local Types = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Types"))

local Ground = require(script.Parent:WaitForChild("Ground"))

local function p(piece: string, x: number, z: number, yaw: number?, scale: number?): Types.PieceDef
	return { piece = piece, at = { x, 0, z }, yaw = yaw, scale = scale }
end

local LIT: Types.Cond = { min = { lamp1 = 0.9, lamp2 = 0.9, lamp3 = 0.9 } }

-- 문루가 선 방향(도). 문·탑·담이 같은 방향으로 선다.
local GATE_YAW = 40

local pieces: { Types.PieceDef } = {
	-- 하늘
	{ piece = "Moon", at = { -30, 38, -54 }, scale = 1.8 },
	{ piece = "Cloud", at = { 6, 32, -53 }, scale = 1.1 },
	{ piece = "Cloud", at = { -66, 30, -53 }, scale = 0.9 },
	{ piece = "HangingStar", at = { -62, 22, -36 } },
	{ piece = "HangingStar", at = { -20, 24, -46 } },
	{ piece = "HangingStar", at = { -46, 40, -50 }, scale = 1.3 },
	{ piece = "HangingStar", at = { 22, 26, -52 }, scale = 1.2 },
	{ piece = "HangingStar", at = { 44, 44, -52 } },
	{ piece = "HangingStar", at = { 76, 46, -52 }, scale = 1.2 },
	-- 성 앞마당의 무너진 담: 탑이 담과 담을 잇는다
	p("CastleWall", -62, -34),
	p("CastleTower", -43, -39, nil, 1.1),
	p("CastleWall", -24, -44),
	p("CastleTower", -5, -46),
	p("CastleWall", 2, 36, nil, 0.7),
	p("Banner", -74, -20),
	p("Banner", -8, -38),
	p("Rock", -50, 8),
	p("Bush", -72, 48, nil, 1.2),
	p("Signpost", -58, 30),
	p("Lantern", -30, 44),
	p("Lantern", -76, 6),
	-- 도개교: 서쪽 끝(x 19)을 축으로 해자 속에서 올라온다
	{
		id = "draw",
		piece = "Drawbridge",
		at = { 30, 0, 0 },
		yaw = 90,
		drive = { mech = "string", kind = "hinge", pivot = { 19, 0, 0 }, axis = "z", a0 = -75, a1 = 0 },
	},
	-- 성: 뒤쪽에 본채(큰 탑과 담), 다리 끝에 문루(문과 두 탑). 모두 정면을 보게 세운다.
	p("CastleTower", 60, -54, nil, 1.7),
	p("CastleWall", 60, -51, nil, 1.3),
	p("CastleTower", 42, -49, nil, 1.3),
	p("CastleTower", 78, -49, nil, 1.3),
	p("Banner", 52, -47, nil, 1.3),
	p("Banner", 68, -47, nil, 1.3),
	-- 문루: 문과 양옆의 탑, 안쪽 담이 한 줄로 선다(모두 GATE_YAW 방향). 다리에서 온 길이 문을 지난다.
	{ piece = "CastleGate", at = { 52, 0, 0 }, yaw = GATE_YAW, scale = 1.2 },
	{ piece = "CastleTower", at = { 43.6, 0, 7.1 }, yaw = GATE_YAW, scale = 0.9 },
	{ piece = "CastleTower", at = { 60.4, 0, -7.1 }, yaw = GATE_YAW, scale = 0.9 },
	{ piece = "CastleWall", at = { 69.6, 0, -14.8 }, yaw = GATE_YAW, scale = 0.5 },
	p("Banner", 44, 14),
	p("Bush", 76, 30, nil, 1.2),
	p("Lantern", 45, -8),
	p("Lantern", 60, 9),
	p("Lantern", 77, -26),
	p("CrenelStep", 68, -30),
	p("Rock", 72, 12),
}

-- 바닥 색종이(보이기만 한다).
local g = Ground.new()
g:blob("night", 0, -73, -49, 20, 49, 5, "nsw")
g:blob("night", 0, 40, -49, 73, 49, 5, "nse")
g:discs("nightDark", 1, { { -66, 10, 9 }, { -14, 30, 10 }, { -44, -14, 9 }, { 4, -24, 8 }, { -62, 46, 6 } })
g:rect("nightLight", 1, 46, -44, 74, 14)
g:discs("nightLight", 1, { { -62, -27, 7 }, { -24, -37, 7 }, { 2, 43, 6 }, { -30, 45, 5 } })
g:rect("stoneDark", 1, 17.5, -52, 20, 52)
g:rect("stoneDark", 1, 40, -52, 42.5, 52)
g:bars("waterLight", 2, 1.2, { { 26, -42, 7 }, { 33, -28, 6 }, { 25, -14, 7 }, { 34, 16, 6 }, { 26, 30, 7 }, { 33, 44, 6 } })
g:path("cobble", 3, 5, { { -66, 36 }, { -42, 26 }, { -18, 10 }, { 10, 3 }, { 19, 0 } })
g:path("cobble", 3, 5, { { 42, 0 }, { 56, 0 }, { 64, 24 }, { 68, 42 } })
g:path("cobble", 3, 4, { { 56, 0 }, { 62, -20 }, { 70, -34 } })
g:discs("cobble", 3, {
	{ -50, 14, 2 },
	{ -56, 2, 2.2 },
	{ -60, -10, 2 },
	{ -61, -20, 2.2 },
	{ -20, -2, 2 },
	{ -22, -14, 2.2 },
	{ -23, -26, 2 },
	{ -2, 20, 2 },
	{ 1, 31, 2.2 },
})

local page: Types.Page = {
	index = 4,
	name = "밤의 성",
	hint = "창문 덮개를 들춰 등불 세 개를 켜면 줄이 나타납니다. 줄을 당겨 다리를 올리세요.",
	start = { -66, 36 },
	tab = { 62, 43, 78, 55 },
	night = true,
	pieces = pieces,
	platforms = {
		{ id = "yard", rect = { -80, -55, 20, 55 }, y = 0, ground = true },
		{ id = "castle", rect = { 40, -55, 80, 55 }, y = 0, ground = true },
		{ id = "draw", rect = { 19, -4, 41, 4 }, y = 1, base = 0, when = { min = { string = 0.6 } } },
	},
	barriers = {},
	hazards = {
		{ rect = { 20, -55, 40, 55 }, kind = "water" },
	},
	mechs = {
		{ id = "lamp1", kind = "lamp", at = { -62, 0, -30 }, label = "창문 덮개" },
		{ id = "lamp2", kind = "lamp", at = { -24, 0, -40 }, label = "창문 덮개" },
		{ id = "lamp3", kind = "lamp", at = { 2, 0, 40 }, label = "창문 덮개" },
		{ id = "nook", kind = "flap", at = { -40, 0, 22 }, label = "덮개" },
		{ id = "string", kind = "string", at = { 12, 0, 8 }, label = "줄", when = LIT, rise = 2.2, fall = 8, grace = 2 },
	},
	stickers = {
		{ at = { -40, 1, 18 }, when = { min = { nook = 0.9 } } },
		{ at = { 72, 1, -38 } },
		{ at = { 30, 4, 7 }, from = "draw" },
	},
	ground = g.list,
	solution = {
		{ press = "nook" },
		{ sticker = 1 },
		{ press = "lamp1" },
		{ press = "lamp2" },
		{ press = "lamp3" },
		{ hold = "string" },
		{ go = "draw" },
		{ sticker = 3 },
		{ go = "castle" },
		{ sticker = 2 },
	},
}

return page
