--!strict
-- 5쪽 "종이 용". 지금까지 배운 것을 모두 쓴다.
-- 용이 공격한 뒤 쉬는 동안에만 몸의 탭이 내려온다. 탭 세 개를 차례로 당기면 용이 접힌다.
-- 넘김 탭은 없다. 용을 접으면 책이 덮인다. 용의 몸은 DragonView 가 따로 만든다(자리: Config.Dragon.at).

local Types = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Types"))

local function p(piece: string, x: number, z: number, yaw: number?, scale: number?): Types.PieceDef
	return { piece = piece, at = { x, 0, z }, yaw = yaw, scale = scale }
end

local pieces: { Types.PieceDef } = {
	-- 무너진 성터
	p("CastleWall", -56, -48),
	p("CastleWall", 56, -48),
	p("CastleTower", -76, -46),
	p("CastleTower", 76, -46),
	p("Banner", -40, -46),
	p("Banner", 40, -46),
	p("Rock", -44, 12),
	p("Rock", 44, 12),
	p("Rock", 0, 36),
	p("Rock", -70, -10),
	p("Rock", 70, -10),
	p("Bush", -72, 48),
	p("Bush", 70, 44),
	p("Signpost", -52, 36),
	p("Lantern", -30, -40),
	p("Lantern", 30, -40),
	{ piece = "Cloud", at = { -50, 30, -53 } },
	{ piece = "Cloud", at = { 48, 32, -53 }, scale = 0.8 },
}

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
	solution = {
		{ sticker = 1 },
		{ sticker = 2 },
	},
}

return page
