--!strict
-- 1쪽 "숲의 문". 배우는 것: 당김 탭.
-- 강(x -30~-10)이 서쪽 둑과 가운데 숲을 가르고, 소나무 울타리(x 32)가 가운데 숲과 문 너머를 가른다.
-- 탭을 당기면 통나무 다리가 강 위로 눕는다. 들춤 뒤의 열쇠를 주우면 문이 열린다.

local Types = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Types"))

local Ground = require(script.Parent:WaitForChild("Ground"))

local function p(piece: string, x: number, z: number, yaw: number?, scale: number?): Types.PieceDef
	return { piece = piece, at = { x, 0, z }, yaw = yaw, scale = scale }
end

-- 문이 선 방향(도). 90 이면 길을 정면으로 막고 카메라에서는 모서리만 보인다.
local GATE_YAW = 45

local pieces: { Types.PieceDef } = {
	-- 배경막: 쪽 뒤에 세운 언덕
	p("HillBack", -54, -54, nil, 1.4),
	p("HillBack", 0, -54.5, nil, 1.4),
	p("HillBack", 54, -54, nil, 1.4),
	-- 서쪽 둑
	p("PineL", -74, -48, nil, 1.5),
	p("PineS", -63, -50, nil, 1.4),
	p("RoundTree", -51, -45, nil, 1.5),
	p("PineL", -38, -50, nil, 1.3),
	p("Bush", -72, -38, nil, 1.4),
	p("PineS", -77, -16, nil, 1.3),
	p("Rock", -58, -12),
	p("Flower", -64, 14),
	p("Flower", -48, 30),
	p("Signpost", -58, 30),
	p("Bush", -75, 50, nil, 1.3),
	p("RoundTree", -40, 46, nil, 1.2),
	-- 강 위의 다리: 서쪽 둑 끝에 서 있다가 강 위로 눕는다
	{
		id = "bridge",
		piece = "LogBridge",
		at = { -20, 0, 0 },
		yaw = 90,
		drive = { mech = "tab", kind = "hinge", pivot = { -31, 0, 0 }, axis = "z", a0 = 85, a1 = 0 },
	},
	-- 가운데 숲
	p("PineL", -4, -50, nil, 1.4),
	p("RoundTree", 10, -47, nil, 1.5),
	p("PineS", 22, -50, nil, 1.4),
	p("Bush", 17, -37, nil, 1.2),
	p("Rock", -2, -12),
	p("PineS", 2, 20),
	p("Flower", 14, 8),
	p("Flower", 24, -6),
	p("Bush", 22, 44, nil, 1.2),
	p("RoundTree", 4, 48, nil, 1.1),
	-- 소나무 울타리와 문. 문은 카메라 쪽으로 조금 돌려 세워 얼굴이 보이게 한다.
	p("PineL", 32, -50, nil, 1.2),
	p("PineL", 33, -40),
	p("PineL", 31, -30),
	p("PineL", 33, -20),
	p("PineS", 32, -13),
	{ piece = "Gate", at = { 32, 0, 0 }, yaw = GATE_YAW },
	{ piece = "GateDoor", at = { 32, 0, 0 }, yaw = GATE_YAW, drive = { mech = "key", kind = "fold", a0 = 0, a1 = 88 } },
	p("PineS", 32, 13),
	p("PineL", 33, 20),
	p("PineL", 31, 30),
	p("PineL", 33, 40),
	p("PineL", 32, 50),
	-- 문 너머
	p("RoundTree", 72, -47, nil, 1.5),
	p("PineL", 56, -50, nil, 1.4),
	p("PineS", 44, -45, nil, 1.3),
	p("PineL", 78, -28, nil, 1.2),
	p("Bush", 60, -30),
	p("Flower", 50, -8),
	p("Rock", 74, -10),
	p("Flower", 56, 16),
	p("Bush", 46, 40),
	p("Signpost", 56, 40),
}

-- 바닥 색종이(보이기만 한다).
local g = Ground.new()
g:blob("grass", 0, -73, -49, 73, 49, 5)
g:discs(
	"grassDark",
	1,
	{ { -60, -30, 9 }, { -52, 44, 6 }, { 4, -34, 8 }, { 20, 22, 8 }, { 1, 44, 6 }, { 62, -22, 9 }, { 48, 30, 8 }, { 72, 12, 6 } }
)
g:rect("sand", 1, -33, -52, -30, 52)
g:rect("sand", 1, -10, -52, -7, 52)
g:bars("waterLight", 2, 1.2, { { -22, -40, 8 }, { -17, -24, 6 }, { -24, -10, 7 }, { -16, 14, 8 }, { -23, 30, 6 }, { -18, 44, 7 } })
g:path("path", 3, 5, { { -66, 36 }, { -52, 28 }, { -44, 12 }, { -34, 0 } })
g:path("path", 3, 5, { { -6, 0 }, { 30, 0 } })
g:path("path", 3, 4, { { 8, 0 }, { 8, -26 } })
g:path("path", 3, 4, { { 14, 0 }, { 20, 32 } })
g:path("path", 3, 5, { { 34, 0 }, { 52, 8 }, { 66, 40 } })
g:discs("stone", 3, {
	{ 58, -4, 2 },
	{ 63, -14, 2.2 },
	{ 68, -25, 2 },
	{ 71, -34, 2.2 },
	{ -69, 22, 2 },
	{ -71, 8, 2.2 },
	{ -71, -8, 2 },
	{ -72, -24, 2.2 },
	{ -72, -36, 2 },
})

local page: Types.Page = {
	index = 1,
	name = "숲의 문",
	hint = "빨간 탭을 당겨 다리를 놓고, 덮개 뒤에서 열쇠를 찾아보세요.",
	start = { -66, 36 },
	tab = { 62, 43, 78, 55 },
	night = false,
	pieces = pieces,
	platforms = {
		{ id = "west", rect = { -80, -55, -30, 55 }, y = 0, ground = true },
		{ id = "mid", rect = { -10, -55, 32, 55 }, y = 0, ground = true },
		{ id = "east", rect = { 32, -55, 80, 55 }, y = 0, ground = true },
		{ id = "bridge", rect = { -31, -4, -9, 4 }, y = 1, base = 0, when = { min = { tab = 0.9 } } },
	},
	barriers = {
		{ rect = { 31, -55, 33, -4 } },
		{ rect = { 31, 4, 33, 55 } },
		{ rect = { 31, -4, 33, 4 }, when = { max = { key = 0.9 } } },
	},
	hazards = {
		{ rect = { -30, -55, -10, 55 }, kind = "water" },
	},
	mechs = {
		{ id = "tab", kind = "pull", at = { -44, 0, 6 }, yaw = -90, label = "빨간 탭", rise = 1.8, fall = 4, latch = 7 },
		{ id = "flap", kind = "flap", at = { 8, 0, -30 }, label = "덮개" },
		{ id = "key", kind = "pickup", at = { 8, 0, -35 }, label = "열쇠", when = { min = { flap = 0.9 } } },
		{ id = "flap2", kind = "flap", at = { 20, 0, 36 }, label = "덮개" },
	},
	stickers = {
		{ at = { -72, 1, -44 } },
		{ at = { 20, 1, 32 }, when = { min = { flap2 = 0.9 } } },
		{ at = { 72, 1, -40 } },
	},
	ground = g.list,
	solution = {
		{ sticker = 1 },
		{ hold = "tab" },
		{ go = "bridge" },
		{ go = "mid" },
		{ press = "flap" },
		{ press = "key" },
		{ press = "flap2" },
		{ sticker = 2 },
		{ go = "east" },
		{ sticker = 3 },
	},
}

return page
