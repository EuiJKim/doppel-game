--!strict
-- 4쪽 "밤의 성". 배우는 것: 줄과 들춤.
-- 해자(x 20~40)가 성을 두른다. 창문 덮개 셋을 들춰 등불을 모두 켜면 해자 앞에 줄이 나타난다.
-- 줄을 당기고 있으면 해자에 빠져 있던 도개교가 올라온다. 놓으면 잠시 뒤 다시 내려간다.

local Types = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Types"))

local function p(piece: string, x: number, z: number, yaw: number?, scale: number?): Types.PieceDef
	return { piece = piece, at = { x, 0, z }, yaw = yaw, scale = scale }
end

local LIT: Types.Cond = { min = { lamp1 = 0.9, lamp2 = 0.9, lamp3 = 0.9 } }

local pieces: { Types.PieceDef } = {
	-- 성 앞마당의 무너진 담
	p("CastleWall", -62, -34),
	p("CastleWall", -24, -44),
	p("CastleWall", 2, 36, nil, 0.7),
	p("CastleTower", -44, -48),
	p("Banner", -74, -20),
	p("Banner", -8, -38),
	p("Rock", -50, 8),
	p("Bush", -70, 48),
	p("Signpost", -58, 30),
	p("Lantern", -30, 44),
	{ piece = "HangingStar", at = { -62, 20, -36 } },
	{ piece = "HangingStar", at = { -20, 22, -46 } },
	{ piece = "HangingStar", at = { 60, 26, -40 } },
	{ piece = "Moon", at = { -30, 34, -53 } },
	{ piece = "Cloud", at = { 10, 30, -52 }, scale = 0.8 },
	-- 도개교: 서쪽 끝(x 19)을 축으로 해자 속에서 올라온다
	{
		id = "draw",
		piece = "Drawbridge",
		at = { 30, 0, 0 },
		yaw = 90,
		drive = { mech = "string", kind = "hinge", pivot = { 19, 0, 0 }, axis = "z", a0 = -75, a1 = 0 },
	},
	-- 성
	{ piece = "CastleGate", at = { 44, 0, 0 }, yaw = 90 },
	{ piece = "CastleWall", at = { 44, 0, -24 }, yaw = 90 },
	{ piece = "CastleWall", at = { 44, 0, 24 }, yaw = 90 },
	{ piece = "CastleTower", at = { 46, 0, -44 } },
	{ piece = "CastleTower", at = { 46, 0, 40 }, scale = 0.8 },
	p("CastleWall", 62, -50),
	p("CastleTower", 76, -50),
	p("Banner", 54, -46),
	p("Banner", 70, -46),
	p("Lantern", 52, -10),
	p("Lantern", 52, 10),
	p("CrenelStep", 68, -30),
	p("Rock", 72, 12),
}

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
