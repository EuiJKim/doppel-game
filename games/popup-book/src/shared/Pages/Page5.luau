--!strict
-- 5쪽 "종이 용". 지금까지 배운 것을 모두 쓴다.
-- 용이 공격한 뒤 쉬는 동안에만 몸의 탭이 내려온다. 탭 세 개를 차례로 당기면 용이 접힌다.
-- 넘김 탭은 없다. 용을 접으면 책이 덮인다. 용의 몸은 DragonView 가 따로 만든다(자리: Config.Dragon.at).

local Types = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Types"))

local Ground = require(script.Parent:WaitForChild("Ground"))

local function p(piece: string, x: number, z: number, yaw: number?, scale: number?): Types.PieceDef
	return { piece = piece, at = { x, 0, z }, yaw = yaw, scale = scale }
end

local pieces: { Types.PieceDef } = {
	-- 배경막: 화산
	p("Volcano", -38, -54.5, nil, 1.5),
	p("Volcano", 40, -54, nil, 1.3),
	{ piece = "Cloud", at = { -66, 40, -54 }, scale = 0.9 },
	{ piece = "Cloud", at = { 6, 50, -54 }, scale = 1.1 },
	-- 무너진 성터
	p("CastleWall", -56, -48),
	p("CastleWall", 56, -48),
	p("CastleTower", -76, -46, nil, 1.2),
	p("CastleTower", 76, -46, nil, 1.2),
	p("Banner", -40, -46),
	p("Banner", 40, -46),
	p("Lantern", -30, -40),
	p("Lantern", 30, -40),
	-- 불꽃
	p("Flame", -66, -40, nil, 1.6),
	p("Flame", 66, -40, nil, 1.6),
	p("Flame", -24, -47, nil, 1.3),
	p("Flame", 24, -47, nil, 1.3),
	p("Flame", -77, -22),
	p("Flame", 77, -20),
	p("Flame", -78, 12, nil, 1.2),
	p("Flame", 78, 8, nil, 1.2),
	p("Flame", -46, 50, nil, 0.8),
	p("Flame", 50, 51, nil, 0.8),
	-- 바위
	p("Rock", -44, 12),
	p("Rock", 44, 12),
	p("Rock", 0, 36),
	p("Rock", -70, -8, nil, 1.3),
	p("Rock", 70, -8, nil, 1.3),
	p("Rock", -60, 50),
	p("Rock", 70, 44, nil, 1.2),
	p("Rock", -52, -38, nil, 0.8),
	p("Rock", 50, -36, nil, 0.8),
	p("Signpost", -52, 36),
}

-- 바닥 색종이(보이기만 한다).
local g = Ground.new()
g:blob("scorch", 0, -73, -49, 73, 49, 5)
g:discs("scorchDark", 1, { { -54, -22, 14 }, { 56, -20, 14 }, { -58, 34, 12 }, { 60, 32, 12 }, { 0, 46, 8 }, { 0, -30, 16 } })
g:discs("scorchLight", 2, { { 0, 10, 30 } })
g:bars("lava", 3, 1.2, {
	{ -14, -6, 18, 40 },
	{ 15, -5, 18, -42 },
	{ 0, 6, 16, 90 },
	{ -30, -20, 14, 14 },
	{ 30, -20, 14, -14 },
	{ -24, 20, 12, 62 },
	{ 25, 22, 12, -60 },
})
g:bars(
	"ember",
	4,
	0.7,
	{ { -22, 2, 8, 100 }, { 22, 4, 8, 80 }, { -6, 20, 7, 30 }, { 8, 22, 7, -34 }, { -40, -14, 8, 120 }, { 40, -12, 8, 62 } }
)
g:discs("ember", 4, {
	{ -34, 34, 1.4 },
	{ 36, 30, 1.2 },
	{ -12, 40, 1 },
	{ 20, 44, 1.3 },
	{ -60, 6, 1.2 },
	{ 62, 4, 1.4 },
	{ 46, -30, 1 },
	{ -44, -32, 1.2 },
})

local page: Types.Page = {
	index = 5,
	name = "종이 용",
	hint = "그림자와 바람을 피하세요. 용이 쉴 때 내려오는 탭을 당기면 용이 접힙니다.",
	start = { -60, 40 },
	tab = nil,
	night = false,
	pieces = pieces,
	platforms = {
		{ id = "arena", rect = { -80, -55, 80, 55 }, y = 0, ground = true },
	},
	barriers = {},
	hazards = {},
	mechs = {
		{
			id = "dtab1",
			kind = "pull",
			at = { -16, 0, -8 },
			piece = "DragonTab",
			label = "용의 탭",
			when = { rest = 1 },
			rise = 1.3,
			fall = 1.5,
		},
		{
			id = "dtab2",
			kind = "pull",
			at = { 0, 0, -2 },
			piece = "DragonTab",
			label = "용의 탭",
			when = { rest = 2 },
			rise = 1.3,
			fall = 1.5,
		},
		{
			id = "dtab3",
			kind = "pull",
			at = { 16, 0, -8 },
			piece = "DragonTab",
			label = "용의 탭",
			when = { rest = 3 },
			rise = 1.3,
			fall = 1.5,
		},
	},
	stickers = {
		{ at = { -72, 1, 44 } },
		{ at = { 72, 1, -38 } },
		{ at = { 0, 1, 16 }, when = { tabs = 2 } },
	},
	ground = g.list,
	solution = {
		{ sticker = 1 },
		{ sticker = 2 },
	},
}

return page
