--!strict
-- 2쪽 "풍차 언덕". 배우는 것: 돌림판(낮과 밤).
-- 낮에는 언덕 위 풍차의 날개가 돌고, 꼭대기에서 더 갈 곳이 없다. 밤에는 날개가 눕고 구름 다리(cloud1)가 내려온다.
-- 구름 섬의 둘째 돌림판으로 다시 낮을 만들면 햇살 구름 다리(cloud2)가 골짜기 너머로 놓인다.
-- 언덕(Hill)은 세 단(높이 4, 8, 12)이고 뒤쪽이 맞춰져 있다. -90도 돌려 놓아서 서쪽에서 올라 동쪽 끝이 꼭대기다.

local Types = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Types"))

local function p(piece: string, x: number, z: number, yaw: number?, scale: number?): Types.PieceDef
	return { piece = piece, at = { x, 0, z }, yaw = yaw, scale = scale }
end

local DAY: Types.Cond = { night = false }
local NIGHT: Types.Cond = { night = true }

local pieces: { Types.PieceDef } = {
	{ id = "hill", piece = "Hill", at = { 28, 0, -4 }, yaw = -90 },
	{ piece = "WindmillBody", at = { 33, 12, -10 } },
	{ piece = "WindmillBlades", at = { 33, 33.5, -9 }, when = DAY, spin = 50, spinWhen = DAY },
	-- 하늘
	{ piece = "Sun", at = { -44, 30, -52 }, when = DAY },
	{ piece = "Moon", at = { -44, 30, -52 }, when = NIGHT },
	{ piece = "Cloud", at = { -66, 22, -50 } },
	{ piece = "Cloud", at = { -14, 26, -52 }, scale = 0.8 },
	{ piece = "Cloud", at = { 70, 3, -6 }, scale = 0.9 },
	-- 구름 다리
	{ id = "cloud1", piece = "CloudBridge", at = { 50, 10, -4 }, when = NIGHT },
	{ id = "isle", piece = "CloudBridge", at = { 70, 10, -4 } },
	{ id = "cloud2", piece = "CloudBridge", at = { 70, 10, 10 }, yaw = 90, when = DAY },
	-- 들판
	p("Fence", -70, -30),
	p("Fence", -58, -30),
	p("Sheep", -66, -22),
	p("Sheep", -54, -16),
	p("Sheep", -72, -10),
	p("Bush", -30, -44),
	p("RoundTree", -74, -48),
	p("PineS", -16, -46),
	p("Flower", -40, 4),
	p("Flower", -24, 30),
	p("Flower", -62, 8),
	p("Signpost", -58, 34),
	p("Bush", -6, 40),
	p("Rock", 8, 34),
	p("Fence", 30, 46),
	p("Bush", 60, -44),
	p("RoundTree", 48, -48),
	p("Flower", 66, -30),
	p("Fence", 68, 26),
	p("Flower", 74, 34),
}

local page: Types.Page = {
	index = 2,
	name = "풍차 언덕",
	hint = "해와 달이 그려진 돌림판을 돌려 보세요. 낮과 밤에 서 있는 종이가 다릅니다.",
	start = { -66, 38 },
	tab = { 62, 43, 78, 55 },
	night = false,
	pieces = pieces,
	platforms = {
		{ id = "field", rect = { -80, -55, 44, 55 }, y = 0, ground = true },
		{ id = "north", rect = { 44, -55, 80, 5 }, y = 0, ground = true },
		{ id = "corner", rect = { 58, 19, 80, 55 }, y = 0, ground = true },
		{ id = "step1", rect = { 16, -26, 40, 18 }, y = 4, base = 0 },
		{ id = "step2", rect = { 21, -19, 40, 11 }, y = 8, base = 0 },
		{ id = "top", rect = { 26, -12, 40, 4 }, y = 12, base = 0 },
		{ id = "cloud1", rect = { 40, -8, 60, 0 }, y = 12, base = 10, when = NIGHT },
		{ id = "isle", rect = { 60, -8, 80, 0 }, y = 12, base = 10 },
		{ id = "cloud2", rect = { 66, 0, 74, 20 }, y = 12, base = 10, when = DAY },
	},
	barriers = {},
	hazards = {
		{ rect = { 44, 5, 58, 55 }, kind = "gap" },
		{ rect = { 58, 5, 80, 19 }, kind = "gap" },
	},
	mechs = {
		{ id = "wheel", kind = "wheel", at = { -48, 0, 22 }, label = "돌림판" },
		{ id = "wheel2", kind = "wheel", at = { 76, 12, -4 }, on = "isle", label = "돌림판", scale = 0.4 },
	},
	stickers = {
		{ at = { 28, 1, -32 } },
		{ at = { 63, 13, -4 }, from = "isle" },
		{ at = { -40, 1, -36 }, when = NIGHT },
	},
	solution = {
		{ sticker = 1 },
		{ press = "wheel" },
		{ sticker = 3 },
		{ go = "isle" },
		{ sticker = 2 },
		{ press = "wheel2" },
		{ go = "cloud2" },
		{ go = "corner" },
	},
}

return page
