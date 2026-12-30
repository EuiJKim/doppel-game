--!strict
-- 1쪽 "숲의 문". 배우는 것: 당김 탭.
-- 강(x -30~-10)이 서쪽 둑과 가운데 숲을 가르고, 소나무 울타리(x 32)가 가운데 숲과 문 너머를 가른다.
-- 탭을 당기면 통나무 다리가 강 위로 눕는다. 들춤 뒤의 열쇠를 주우면 문이 열린다.

local Types = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Types"))

local function p(piece: string, x: number, z: number, yaw: number?, scale: number?): Types.PieceDef
	return { piece = piece, at = { x, 0, z }, yaw = yaw, scale = scale }
end

local pieces: { Types.PieceDef } = {
	-- 서쪽 둑
	p("PineL", -74, -48),
	p("PineS", -62, -50),
	p("RoundTree", -50, -44),
	p("PineL", -38, -50),
	p("Bush", -72, -40),
	p("PineS", -76, -18),
	p("Rock", -58, -12),
	p("Flower", -64, 14),
	p("Flower", -48, 30),
	p("Signpost", -58, 30),
	p("Bush", -74, 50),
	p("RoundTree", -40, 46),
	p("Flower", -36, -20),
	-- 강 위의 다리: 서쪽 둑 끝에 서 있다가 강 위로 눕는다
	{
		id = "bridge",
		piece = "LogBridge",
		at = { -20, 0, 0 },
		yaw = 90,
		drive = { mech = "tab", kind = "hinge", pivot = { -31, 0, 0 }, axis = "z", a0 = 85, a1 = 0 },
	},
	-- 가운데 숲
	p("PineL", -4, -50),
	p("RoundTree", 10, -46),
	p("PineS", 22, -50),
	p("Bush", 16, -34),
	p("Rock", -2, -12),
	p("PineS", 2, 20),
	p("Flower", 14, 8),
	p("Flower", 24, -6),
	p("Bush", 22, 44),
	p("RoundTree", 4, 48),
	p("Flower", -4, 34),
	-- 소나무 울타리와 문
	p("PineL", 32, -50),
	p("PineL", 33, -40),
	p("PineL", 31, -30),
	p("PineL", 33, -20),
	p("PineS", 32, -13),
	{ piece = "Gate", at = { 32, 0, 0 }, yaw = 90 },
	{ piece = "GateDoor", at = { 32, 0, 0 }, yaw = 90, drive = { mech = "key", kind = "fold", a0 = 0, a1 = 88 } },
	p("PineS", 32, 13),
	p("PineL", 33, 20),
	p("PineL", 31, 30),
	p("PineL", 33, 40),
	p("PineL", 32, 50),
	-- 문 너머
	p("RoundTree", 72, -46),
	p("PineL", 56, -50),
	p("PineS", 44, -44),
	p("Bush", 60, -30),
	p("Flower", 50, -8),
	p("Rock", 74, -10),
	p("Flower", 56, 16),
	p("Bush", 46, 40),
	p("Signpost", 56, 40),
}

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
