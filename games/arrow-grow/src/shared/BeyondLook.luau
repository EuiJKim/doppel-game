--!strict
-- 달 너머(11~20번)의 색: 성, 하늘, 화살을 나타내는 색, 보스가 쓰는 물감.

local BeyondLook = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local M = Enum.Material

-- 한 번호의 성. 모양은 10번 성 그대로이고 색과 재질만 갈아입힌다(SlotSkin).
export type Castle = {
	id: string, -- 성 뒤의 큰 달을 어떤 모양으로 그릴지(SlotSkin). "ice" 는 마름모
	armor: Color3, -- 보스의 갑옷 조각
	arrow: Color3, -- 화면에서 그 화살을 나타내는 색
	base: Color3, -- 큰 달의 둘레
	glow: Color3, -- 빛나는 장식과 큰 달
	stage: {
		wall: Color3,
		wallMaterial: Enum.Material,
		dark: Color3,
		trim: Color3,
		roof: Color3,
		flag: Color3,
		plaza: Color3,
		door: Color3,
		doorMaterial: Enum.Material,
		band: Color3,
		body: Color3,
		bodyMaterial: Enum.Material,
		accent: Color3,
		eye: Color3,
		bodyTransparency: number,
	},
	sky: { clock: number?, ambient: Color3, outdoor: Color3, brightness: number, haze: Color3, density: number },
}

local function castle(
	id: string,
	armor: Color3,
	arrow: Color3,
	moon: { Color3 }, -- 둘레, 빛
	walls: { Color3 }, -- 벽, 벽 장식, 지붕, 깃발, 광장
	wallMaterial: Enum.Material,
	door: { Color3 }, -- 문, 쇠띠
	doorMaterial: Enum.Material,
	boss: { Color3 }, -- 몸, 장식, 눈
	bossMaterial: Enum.Material,
	clock: number?,
	air: { Color3 }, -- 그늘, 바깥, 안개
	brightness: number,
	density: number
): Castle
	return {
		id = id,
		armor = armor,
		arrow = arrow,
		base = moon[1],
		glow = moon[2],
		stage = {
			wall = walls[1],
			wallMaterial = wallMaterial,
			dark = walls[1]:Lerp(Color3.new(0, 0, 0), 0.8),
			trim = walls[2],
			roof = walls[3],
			flag = walls[4],
			plaza = walls[5],
			door = door[1],
			doorMaterial = doorMaterial,
			band = door[2],
			body = boss[1],
			bodyMaterial = bossMaterial,
			accent = boss[2],
			eye = boss[3],
			bodyTransparency = 0,
		},
		sky = { clock = clock, ambient = air[1], outdoor = air[2], brightness = brightness, haze = air[3], density = density },
	}
end

local NIGHT = 0.5

BeyondLook.Castles = {
	[11] = castle( -- 검은 옻칠과 상아 건반, 붉은 벨벳
		"piano",
		rgb(222, 168, 66),
		rgb(232, 226, 210),
		{ rgb(190, 60, 62), rgb(255, 232, 180) },
		{ rgb(58, 52, 62), rgb(244, 238, 222), rgb(150, 34, 46), rgb(232, 186, 84), rgb(122, 92, 74) },
		M.Marble,
		{ rgb(240, 234, 220), rgb(30, 28, 34) },
		M.SmoothPlastic,
		{ rgb(150, 84, 48), rgb(238, 190, 80), rgb(44, 28, 26) },
		M.Wood,
		nil,
		{ rgb(124, 104, 92), rgb(186, 156, 132), rgb(240, 208, 168) },
		2.2,
		0.3
	),
	[12] = castle( -- 딸기 크림과 비스킷
		"cake",
		rgb(214, 148, 82),
		rgb(255, 150, 176),
		{ rgb(255, 170, 190), rgb(255, 244, 214) },
		{ rgb(252, 190, 206), rgb(255, 250, 236), rgb(150, 88, 62), rgb(232, 62, 78), rgb(236, 206, 160) },
		M.SmoothPlastic,
		{ rgb(176, 112, 70), rgb(255, 246, 226) },
		M.SmoothPlastic,
		{ rgb(255, 222, 130), rgb(156, 78, 34), rgb(60, 34, 30) },
		M.SmoothPlastic,
		nil,
		{ rgb(136, 118, 124), rgb(206, 176, 184), rgb(255, 222, 230) },
		2.4,
		0.28
	),
	[13] = castle( -- 놀이동산: 하늘색 벽에 빨강과 노랑 천막
		"wheel",
		rgb(255, 206, 64),
		rgb(255, 96, 92),
		{ rgb(255, 196, 70), rgb(255, 250, 200) },
		{ rgb(86, 190, 214), rgb(255, 250, 236), rgb(236, 70, 74), rgb(255, 212, 64), rgb(226, 196, 150) },
		M.SmoothPlastic,
		{ rgb(250, 206, 70), rgb(226, 62, 72) },
		M.SmoothPlastic,
		{ rgb(250, 246, 238), rgb(240, 84, 120), rgb(58, 62, 120) },
		M.SmoothPlastic,
		nil,
		{ rgb(120, 122, 140), rgb(186, 188, 206), rgb(214, 236, 250) },
		2.6,
		0.24
	),
	[14] = castle( -- 빙하
		"ice",
		rgb(64, 122, 190),
		rgb(150, 216, 246),
		{ rgb(120, 190, 240), rgb(232, 250, 255) },
		{ rgb(176, 218, 240), rgb(250, 253, 255), rgb(62, 120, 184), rgb(255, 128, 92), rgb(214, 232, 242) },
		M.Ice,
		{ rgb(92, 158, 212), rgb(240, 250, 255) },
		M.Ice,
		{ rgb(140, 94, 72), rgb(232, 88, 76), rgb(36, 30, 40) },
		M.SmoothPlastic,
		nil,
		{ rgb(108, 128, 156), rgb(164, 190, 220), rgb(208, 232, 250) },
		2.4,
		0.38
	),
	[15] = castle( -- 사막의 저녁
		"pyramid",
		rgb(32, 142, 152),
		rgb(240, 200, 110),
		{ rgb(255, 190, 90), rgb(255, 244, 196) },
		{ rgb(226, 190, 126), rgb(40, 132, 140), rgb(196, 118, 62), rgb(40, 168, 176), rgb(232, 206, 150) },
		M.Sandstone,
		{ rgb(50, 132, 140), rgb(244, 196, 70) },
		M.Metal,
		{ rgb(244, 190, 52), rgb(36, 150, 158), rgb(120, 255, 236) },
		M.Foil,
		nil,
		{ rgb(132, 108, 84), rgb(200, 160, 116), rgb(255, 206, 140) },
		2.5,
		0.34
	),
	[16] = castle( -- 운석 구덩이: 검은 바위에 청록 불
		"meteor",
		rgb(64, 200, 182),
		rgb(70, 230, 206),
		{ rgb(60, 190, 186), rgb(190, 255, 240) },
		{ rgb(74, 78, 92), rgb(70, 214, 196), rgb(46, 48, 62), rgb(96, 255, 224), rgb(88, 90, 102) },
		M.Basalt,
		{ rgb(50, 58, 72), rgb(84, 232, 208) },
		M.Basalt,
		{ rgb(150, 142, 178), rgb(74, 236, 210), rgb(18, 60, 66) },
		M.Basalt,
		NIGHT,
		{ rgb(74, 118, 130), rgb(86, 148, 156), rgb(30, 76, 92) },
		1.6,
		0.28
	),
	[17] = castle( -- 토성: 살구빛 줄무늬와 보랏빛 고리
		"saturn",
		rgb(255, 232, 180),
		rgb(240, 198, 140),
		{ rgb(196, 160, 226), rgb(255, 232, 190) },
		{ rgb(232, 190, 140), rgb(150, 116, 190), rgb(112, 82, 160), rgb(255, 236, 180), rgb(190, 160, 140) },
		M.Sandstone,
		{ rgb(132, 100, 178), rgb(250, 222, 160) },
		M.Metal,
		{ rgb(236, 120, 72), rgb(96, 78, 176), rgb(40, 30, 70) },
		M.SmoothPlastic,
		NIGHT,
		{ rgb(122, 104, 140), rgb(148, 126, 168), rgb(92, 66, 116) },
		1.7,
		0.24
	),
	[18] = castle( -- 태양: 하얀 벽과 샛노란 지붕
		"sun",
		rgb(228, 118, 58),
		rgb(255, 196, 40),
		{ rgb(255, 170, 40), rgb(255, 250, 190) },
		{ rgb(255, 236, 190), rgb(255, 170, 46), rgb(255, 150, 36), rgb(255, 90, 50), rgb(244, 216, 150) },
		M.Marble,
		{ rgb(255, 186, 44), rgb(214, 96, 32) },
		M.Foil,
		{ rgb(92, 176, 72), rgb(255, 204, 40), rgb(44, 28, 22) },
		M.SmoothPlastic,
		nil,
		{ rgb(148, 128, 88), rgb(214, 186, 126), rgb(255, 236, 170) },
		2.7,
		0.28
	),
	[19] = castle( -- 그림자: 먹빛에 주황 고리
		"hole",
		rgb(240, 140, 66),
		rgb(255, 146, 60),
		{ rgb(20, 16, 30), rgb(255, 176, 90) },
		{ rgb(50, 40, 66), rgb(255, 150, 70), rgb(28, 22, 42), rgb(255, 176, 80), rgb(62, 54, 80) },
		M.Slate,
		{ rgb(30, 24, 44), rgb(255, 156, 74) },
		M.Basalt,
		{ rgb(122, 98, 172), rgb(255, 150, 64), rgb(40, 24, 52) },
		M.SmoothPlastic,
		NIGHT,
		{ rgb(104, 84, 126), rgb(126, 100, 146), rgb(70, 36, 66) },
		1.5,
		0.26
	),
	[20] = castle( -- 별빛: 남보라에 분홍 은하
		"swirl",
		rgb(250, 178, 236),
		rgb(206, 130, 255),
		{ rgb(130, 90, 230), rgb(255, 214, 250) },
		{ rgb(70, 52, 142), rgb(246, 176, 240), rgb(40, 110, 176), rgb(255, 200, 250), rgb(78, 66, 140) },
		M.Marble,
		{ rgb(52, 92, 176), rgb(250, 200, 246) },
		M.Marble,
		{ rgb(58, 120, 214), rgb(255, 176, 236), rgb(255, 250, 214) },
		M.SmoothPlastic,
		NIGHT,
		{ rgb(108, 94, 176), rgb(124, 108, 196), rgb(54, 28, 104) },
		1.6,
		0.22
	),
} :: { [number]: Castle }

-- 새 보스만 쓰는 물감. 조각의 색 종류에 이 이름을 적는다.
export type Paint = { color: Color3, material: Enum.Material, clear: number? }
local function dye(r: number, g: number, b: number, material: Enum.Material?, clear: number?): Paint
	return { color = rgb(r, g, b), material = material or M.SmoothPlastic, clear = clear }
end

BeyondLook.Paints = {
	cream = dye(255, 250, 236),
	caramel = dye(166, 84, 34),
	cherry = dye(226, 36, 54),
	blush = dye(255, 140, 150),
	leaf = dye(70, 150, 62),
	rose = dye(246, 92, 140),
	sky = dye(74, 170, 232),
	sun = dye(255, 204, 48),
	terra = dye(196, 98, 62),
	cocoa = dye(104, 60, 36),
	ivory = dye(250, 240, 214),
	fur = dye(192, 142, 106),
	scarf = dye(232, 74, 66, M.Fabric),
	teal = dye(40, 156, 164, M.Metal),
	rock = dye(104, 98, 130, M.Basalt),
	flame = dye(86, 250, 222, M.Neon, 0.25),
	web = dye(238, 234, 250, M.SmoothPlastic, 0.3),
	silk = dye(62, 50, 92),
	ember = dye(255, 160, 74, M.Neon),
	glint = dye(226, 228, 244, M.Neon), -- 밤의 성에서도 읽히는 흰자
	star = dye(255, 244, 196, M.Neon),
	pearl = dye(255, 206, 246, M.Neon),
	belly = dye(170, 224, 250),
} :: { [string]: Paint }

return BeyondLook
