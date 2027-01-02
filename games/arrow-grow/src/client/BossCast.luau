--!strict
-- 1~5번 보스의 몸과, 모든 보스의 버릇: 숨 쉬는 모양, 맞을 때의 움찔, 지쳤을 때, 쓰러지는 모습.
-- 치수는 모두 보스 키(H)에 대한 비율이다. 조립은 BossBuilder 가 하고, 움직임은 StageView 가 부른다.

local BeyondBoss = require(script.Parent:WaitForChild("BeyondBoss"))

local BossCast = {}

export type Spec = BeyondBoss.Spec -- 조각 하나의 뜻은 BeyondBoss 와 BossBuilder 에 적었다

local function one(n: string, p: { number }, s: { number }, c: string, shape: string?, r: { number }?, wave: number?): Spec
	return { n = n, p = p, s = s, c = c, shape = shape, r = r, wave = wave }
end

local function pair(out: { Spec }, n: string, p: { number }, s: { number }, c: string, shape: string?, r: { number }?, wave: number?)
	table.insert(out, one(n .. "L", { -p[1], p[2], p[3] }, s, c, shape, r and { r[1], -r[2], -r[3] }, wave))
	table.insert(out, one(n .. "R", p, s, c, shape, r, wave))
end

-- 1. 통나무 대장: 세워 놓은 통나무에 얼굴이 났다. 머리에 새싹, 어깨에 버섯, 손에 몽둥이
local LOG: { Spec } = {
	one("Log", { 0, 0.5, 0 }, { 0.44, 0.64, 0.44 }, "body", "rodY"),
	one("LogFoot", { 0, 0.21, 0 }, { 0.47, 0.07, 0.47 }, "dark", "rodY"),
	one("Ring", { 0, 0.825, 0 }, { 0.47, 0.05, 0.47 }, "dark", "rodY"),
	one("Cut", { 0, 0.84, 0 }, { 0.4, 0.05, 0.4 }, "pale", "rodY"),
	one("CutCore", { 0, 0.85, 0 }, { 0.2, 0.05, 0.2 }, "body", "rodY"),
	one("Nose", { 0, 0.605, 0.25 }, { 0.07, 0.07, 0.13 }, "dark", "rodZ"),
	one("JawMouth", { 0, 0.52, 0.2 }, { 0.23, 0.09, 0.06 }, "ink", "egg"),
	one("Stem", { 0, 0.91, 0 }, { 0.035, 0.12, 0.035 }, "accent"),
	one("MushStem", { -0.15, 0.89, 0.06 }, { 0.05, 0.08, 0.05 }, "white", "rodY"),
	one("MushCap", { -0.15, 0.94, 0.06 }, { 0.15, 0.09, 0.15 }, "red", "egg"),
	one("Club", { 0.34, 0.42, 0.17 }, { 0.11, 0.44, 0.11 }, "dark", "rodY", { 12, 0, 0 }),
	one("ClubKnot", { 0.34, 0.63, 0.21 }, { 0.17, 0.17, 0.17 }, "dark", "ball"),
}
pair(LOG, "Leg", { 0.11, 0.1, 0 }, { 0.15, 0.2, 0.15 }, "dark", "rodY")
pair(LOG, "Foot", { 0.12, 0.035, 0.05 }, { 0.18, 0.08, 0.25 }, "dark", "egg")
pair(LOG, "Arm", { 0.27, 0.48, 0.02 }, { 0.1, 0.32, 0.1 }, "body", "rodY", { 0, 0, 16 })
pair(LOG, "Fist", { 0.31, 0.32, 0.07 }, { 0.15, 0.15, 0.15 }, "body", "ball")
pair(LOG, "Ball", { 0.088, 0.68, 0.19 }, { 0.14, 0.15, 0.08 }, "white", "egg")
pair(LOG, "Eye", { 0.076, 0.672, 0.232 }, { 0.06, 0.08, 0.02 }, "ink", "egg")
pair(LOG, "Brow", { 0.09, 0.765, 0.225 }, { 0.17, 0.045, 0.06 }, "dark", nil, { 0, 0, 14 })
pair(LOG, "Tooth", { 0.045, 0.545, 0.235 }, { 0.04, 0.04, 0.02 }, "white")
pair(LOG, "Leaf", { 0.095, 0.985, 0 }, { 0.2, 0.05, 0.11 }, "accent", "egg", { 0, 0, 24 }, 0.1)

-- 2. 철갑 기사: 양동이 투구의 눈 틈 속에서 붉은 눈이 빛난다. 긴 깃털, 십자 방패, 세워 든 칼
local KNIGHT: { Spec } = {
	one("Hips", { 0, 0.39, 0 }, { 0.34, 0.1, 0.22 }, "dark"),
	one("Chest", { 0, 0.58, 0 }, { 0.38, 0.28, 0.26 }, "body"),
	one("Tabard", { 0, 0.32, 0.125 }, { 0.15, 0.3, 0.02 }, "accent", nil, nil, 0.03),
	one("Gorget", { 0, 0.735, 0 }, { 0.28, 0.06, 0.28 }, "dark", "rodY"),
	one("Helm", { 0, 0.865, 0 }, { 0.27, 0.23, 0.27 }, "steel", "rodY"),
	one("HelmTop", { 0, 0.98, 0 }, { 0.27, 0.12, 0.27 }, "steel", "egg"),
	one("Slit", { 0, 0.885, 0.122 }, { 0.22, 0.055, 0.04 }, "ink"),
	one("JawGuard", { 0, 0.795, 0.12 }, { 0.2, 0.09, 0.06 }, "dark"),
	one("PlumeA", { 0, 1.07, 0.04 }, { 0.055, 0.12, 0.13 }, "accent", nil, { -12, 0, 0 }, 0.05),
	one("PlumeB", { 0, 1.08, -0.07 }, { 0.055, 0.14, 0.13 }, "accent", nil, { 16, 0, 0 }, 0.08),
	one("PlumeC", { 0, 1.01, -0.17 }, { 0.055, 0.2, 0.1 }, "accent", nil, { 24, 0, 0 }, 0.12),
	one("ShieldRim", { -0.33, 0.46, 0.13 }, { 0.28, 0.38, 0.03 }, "steel"),
	one("Shield", { -0.33, 0.46, 0.145 }, { 0.24, 0.34, 0.03 }, "accent"),
	one("CrossA", { -0.33, 0.46, 0.165 }, { 0.045, 0.28, 0.015 }, "white"),
	one("CrossB", { -0.33, 0.5, 0.165 }, { 0.19, 0.045, 0.015 }, "white"),
	one("Blade", { 0.33, 0.66, 0.15 }, { 0.07, 0.52, 0.025 }, "steel"),
	one("Guard", { 0.33, 0.39, 0.15 }, { 0.2, 0.04, 0.06 }, "gold"),
	one("Grip", { 0.33, 0.32, 0.15 }, { 0.035, 0.12, 0.035 }, "ink"),
}
pair(KNIGHT, "Leg", { 0.1, 0.18, 0 }, { 0.14, 0.34, 0.17 }, "body")
pair(KNIGHT, "Foot", { 0.1, 0.03, 0.05 }, { 0.16, 0.06, 0.25 }, "dark")
pair(KNIGHT, "Pauldron", { 0.25, 0.7, 0 }, { 0.24, 0.19, 0.29 }, "steel", "egg")
pair(KNIGHT, "Arm", { 0.29, 0.52, 0.02 }, { 0.11, 0.28, 0.13 }, "dark")
pair(KNIGHT, "Gauntlet", { 0.31, 0.36, 0.08 }, { 0.14, 0.14, 0.14 }, "steel", "ball")
pair(KNIGHT, "Eye", { 0.055, 0.886, 0.142 }, { 0.065, 0.034, 0.016 }, "eye")
pair(KNIGHT, "Brow", { 0.065, 0.932, 0.135 }, { 0.14, 0.04, 0.05 }, "dark", nil, { 0, 0, 12 })

-- 3. 황금 골렘: 등이 굽고 팔이 땅에 끌린다. 주걱턱, 가슴의 큰 보석, 돌기 왕관
local GOLEM: { Spec } = {
	one("Belly", { 0, 0.33, 0 }, { 0.3, 0.17, 0.24 }, "dark"),
	one("Chest", { 0, 0.56, 0 }, { 0.46, 0.32, 0.3 }, "body"),
	one("Hump", { 0, 0.71, -0.06 }, { 0.46, 0.26, 0.28 }, "body", "egg"),
	one("GemRim", { 0, 0.56, 0.15 }, { 0.2, 0.2, 0.03 }, "accent", nil, { 0, 0, 45 }),
	one("Gem", { 0, 0.56, 0.165 }, { 0.14, 0.14, 0.04 }, "eye", nil, { 0, 0, 45 }),
	one("Head", { 0, 0.84, 0.09 }, { 0.25, 0.17, 0.22 }, "body"),
	one("JawChin", { 0, 0.745, 0.11 }, { 0.3, 0.085, 0.25 }, "dark"),
	one("StudTop", { 0, 0.965, 0.1 }, { 0.08, 0.13, 0.08 }, "accent", nil, { 0, 45, 0 }),
}
pair(GOLEM, "Leg", { 0.12, 0.12, 0 }, { 0.18, 0.24, 0.22 }, "dark")
pair(GOLEM, "Shoulder", { 0.28, 0.67, 0 }, { 0.25, 0.25, 0.25 }, "body", "ball")
pair(GOLEM, "UpperArm", { 0.3, 0.48, 0.03 }, { 0.13, 0.22, 0.13 }, "dark", "rodY")
pair(GOLEM, "Forearm", { 0.31, 0.31, 0.06 }, { 0.19, 0.22, 0.19 }, "body")
pair(GOLEM, "Fist", { 0.31, 0.12, 0.08 }, { 0.24, 0.19, 0.26 }, "body")
pair(GOLEM, "Knuckle", { 0.31, 0.13, 0.213 }, { 0.19, 0.06, 0.02 }, "accent")
pair(GOLEM, "Eye", { 0.063, 0.85, 0.203 }, { 0.08, 0.05, 0.02 }, "eye")
pair(GOLEM, "Brow", { 0.068, 0.902, 0.205 }, { 0.15, 0.055, 0.07 }, "dark", nil, { 0, 0, 12 })
pair(GOLEM, "JawTusk", { 0.085, 0.8, 0.22 }, { 0.05, 0.07, 0.04 }, "accent")
pair(GOLEM, "Stud", { 0.1, 0.945, 0.09 }, { 0.055, 0.09, 0.055 }, "accent", nil, { 0, 45, 0 })

-- 4. 수정 거인: 다리 없이 떠 있다. 조각난 몸 속에 빛나는 핵, 둘레를 도는 수정 조각
local CRYSTAL: { Spec } = {
	one("Chest", { 0, 0.62, 0 }, { 0.28, 0.28, 0.18 }, "body", nil, { 0, 0, 45 }),
	one("Core", { 0, 0.6, 0.04 }, { 0.15, 0.15, 0.15 }, "eye", "ball"),
	one("Waist", { 0, 0.37, 0 }, { 0.17, 0.17, 0.14 }, "body", nil, { 0, 0, 45 }),
	one("Tail", { 0, 0.2, 0 }, { 0.11, 0.2, 0.11 }, "accent", nil, { 0, 45, 0 }, 0.05),
	one("TailTip", { 0, 0.06, 0 }, { 0.06, 0.12, 0.06 }, "body", nil, { 0, 45, 0 }, 0.1),
	one("Head", { 0, 0.9, 0.02 }, { 0.22, 0.22, 0.17 }, "body", nil, { 0, 0, 45 }),
	one("Mask", { 0, 0.9, 0.095 }, { 0.22, 0.12, 0.05 }, "ink", "egg"),
	one("JawCrack", { 0, 0.845, 0.12 }, { 0.09, 0.022, 0.015 }, "eye"),
	one("Spike", { 0, 1.08, 0 }, { 0.075, 0.2, 0.075 }, "accent", nil, { 0, 45, 0 }),
}
pair(CRYSTAL, "Shard", { 0.24, 0.78, -0.01 }, { 0.11, 0.32, 0.12 }, "accent", nil, { 0, 0, -32 })
pair(CRYSTAL, "ShardOut", { 0.31, 0.68, -0.03 }, { 0.08, 0.22, 0.09 }, "body", nil, { 0, 0, -58 })
pair(CRYSTAL, "Arm", { 0.29, 0.47, 0.05 }, { 0.1, 0.24, 0.1 }, "body", nil, { 0, 45, 10 }, 0.04)
pair(CRYSTAL, "Claw", { 0.31, 0.29, 0.08 }, { 0.12, 0.12, 0.1 }, "accent", nil, { 0, 0, 45 }, 0.05)
pair(CRYSTAL, "Eye", { 0.052, 0.905, 0.122 }, { 0.065, 0.045, 0.02 }, "eye", nil, { 0, 0, 14 })
pair(CRYSTAL, "Brow", { 0.065, 0.958, 0.11 }, { 0.14, 0.035, 0.05 }, "accent", nil, { 0, 0, 20 })
pair(CRYSTAL, "SpikeSide", { 0.1, 1.04, 0 }, { 0.055, 0.16, 0.055 }, "accent", nil, { 0, 0, -26 })
for index = 0, 5 do
	local angle = index / 6 * math.pi * 2
	local shard = one(
		"Chip" .. index,
		{ math.sin(angle) * 0.38, 0.56 + math.cos(angle) * 0.38, -0.12 },
		{ 0.05, if index % 2 == 0 then 0.12 else 0.08, 0.05 },
		if index % 2 == 0 then "accent" else "body",
		nil,
		{ 0, 45, math.deg(-angle) }
	)
	shard.orbit = true
	table.insert(CRYSTAL, shard)
end

-- 5. 성의 왕: 배 나온 폭군. 흰 수염과 눈썹, 다섯 뿔 왕관, 털 깃을 두른 붉은 망토, 짚고 선 큰 칼
local KING: { Spec } = {
	one("Skirt", { 0, 0.33, 0 }, { 0.42, 0.14, 0.28 }, "red"),
	one("Belly", { 0, 0.49, 0.03 }, { 0.44, 0.36, 0.36 }, "body", "egg"),
	one("Belt", { 0, 0.405, 0.02 }, { 0.4, 0.05, 0.36 }, "gold", "egg"),
	one("Buckle", { 0, 0.41, 0.2 }, { 0.08, 0.07, 0.03 }, "gold"),
	one("Chest", { 0, 0.63, 0 }, { 0.4, 0.16, 0.26 }, "body"),
	one("Collar", { 0, 0.735, 0 }, { 0.54, 0.12, 0.36 }, "white", "egg"),
	one("Cape", { 0, 0.42, -0.17 }, { 0.56, 0.68, 0.03 }, "red", nil, nil, 0.02),
	one("CapeHem", { 0, 0.085, -0.165 }, { 0.57, 0.05, 0.05 }, "white", nil, nil, 0.02),
	one("Head", { 0, 0.85, 0.02 }, { 0.24, 0.2, 0.21 }, "body"),
	one("Nose", { 0, 0.835, 0.14 }, { 0.065, 0.065, 0.08 }, "red", "egg"),
	one("JawBeard", { 0, 0.725, 0.125 }, { 0.25, 0.23, 0.12 }, "white", "egg"),
	one("CrownBand", { 0, 0.965, 0.02 }, { 0.28, 0.06, 0.28 }, "gold", "rodY"),
	one("CrownA", { 0, 1.045, 0.13 }, { 0.055, 0.13, 0.04 }, "gold"),
	one("CrownGem", { 0, 0.967, 0.162 }, { 0.055, 0.055, 0.02 }, "eye", nil, { 0, 0, 45 }),
	one("Blade", { 0.34, 0.34, 0.2 }, { 0.08, 0.66, 0.03 }, "steel"),
	one("Hilt", { 0.34, 0.68, 0.2 }, { 0.21, 0.04, 0.05 }, "gold"),
	one("Grip", { 0.34, 0.75, 0.2 }, { 0.035, 0.12, 0.035 }, "red"),
}
pair(KING, "Boot", { 0.11, 0.05, 0.03 }, { 0.16, 0.1, 0.25 }, "ink")
pair(KING, "Leg", { 0.11, 0.19, 0 }, { 0.15, 0.2, 0.18 }, "dark")
pair(KING, "Arm", { 0.28, 0.53, 0.04 }, { 0.14, 0.28, 0.16 }, "body", nil, { -12, 0, 8 })
pair(KING, "Cuff", { 0.3, 0.4, 0.08 }, { 0.16, 0.055, 0.18 }, "white")
pair(KING, "Fist", { 0.31, 0.34, 0.1 }, { 0.14, 0.14, 0.14 }, "dark", "ball")
pair(KING, "Eye", { 0.058, 0.872, 0.13 }, { 0.065, 0.042, 0.02 }, "eye")
pair(KING, "Brow", { 0.065, 0.918, 0.138 }, { 0.13, 0.042, 0.05 }, "white", nil, { 0, 0, 18 })
pair(KING, "JawLip", { 0.062, 0.795, 0.17 }, { 0.14, 0.045, 0.045 }, "white", "egg", { 0, 0, -18 })
pair(KING, "CrownB", { 0.115, 1.035, 0.06 }, { 0.045, 0.11, 0.045 }, "gold")
pair(KING, "CrownC", { 0.08, 1.035, -0.08 }, { 0.045, 0.11, 0.045 }, "gold")
pair(KING, "Horn", { 0.165, 0.94, 0 }, { 0.055, 0.17, 0.055 }, "dark", nil, { 0, 0, -30 })

BossCast.Whole = { LOG, KNIGHT, GOLEM, CRYSTAL, KING } :: { { Spec } }

-- 갑옷 조각이 놓이는 자리. 좌우 한 쌍씩 { x, y, z, 폭, 높이, 두께 }. 얼굴은 가리지 않는다.
BossCast.Armor = {
	{
		{ 0.105, 0.42, 0.205, 0.18, 0.12, 0.05 },
		{ 0.105, 0.29, 0.205, 0.18, 0.12, 0.05 },
		{ 0.265, 0.66, 0, 0.15, 0.06, 0.2 },
		{ 0.3, 0.45, 0.08, 0.12, 0.15, 0.04 },
	},
	{
		{ 0.097, 0.645, 0.145, 0.185, 0.13, 0.04 },
		{ 0.097, 0.505, 0.145, 0.185, 0.13, 0.04 },
		{ 0.25, 0.8, 0, 0.18, 0.05, 0.22 },
		{ 0.1, 0.17, 0.1, 0.15, 0.18, 0.04 },
	},
	{
		{ 0.165, 0.67, 0.165, 0.13, 0.09, 0.04 },
		{ 0.165, 0.47, 0.165, 0.13, 0.12, 0.04 },
		{ 0.28, 0.81, 0, 0.2, 0.05, 0.22 },
		{ 0.31, 0.32, 0.165, 0.16, 0.17, 0.04 },
		{ 0.12, 0.12, 0.125, 0.16, 0.17, 0.04 },
	},
	{
		{ 0.115, 0.7, 0.11, 0.14, 0.11, 0.04 },
		{ 0.115, 0.52, 0.11, 0.14, 0.11, 0.04 },
		{ 0.25, 0.62, 0.08, 0.1, 0.12, 0.05 },
		{ 0.29, 0.47, 0.12, 0.13, 0.15, 0.04 },
		{ 0.07, 0.36, 0.095, 0.12, 0.12, 0.04 },
	},
	{
		{ 0.1, 0.55, 0.19, 0.18, 0.11, 0.05 },
		{ 0.11, 0.33, 0.155, 0.18, 0.1, 0.04 },
		{ 0.27, 0.79, 0, 0.17, 0.05, 0.24 },
		{ 0.29, 0.56, 0.13, 0.13, 0.14, 0.04 },
		{ 0.11, 0.19, 0.1, 0.15, 0.16, 0.04 },
	},
} :: { { { number } } }

----------------------------------------------------------------------------------------------------
-- 버릇. 몸통 번호마다 다르다. 11~20번의 것은 BeyondBoss 에 있다.

type Manner = BeyondBoss.Manner

local MANNERS: { Manner } = {
	-- 통나무: 기우뚱거리다 나무 쓰러지듯 옆으로 넘어가 구른다
	{
		rate = 2.4,
		bob = 0.01,
		roll = 3.5,
		yaw = 0,
		hit = { -3, 0, 7 },
		topple = { 0, 10, -62, 0 },
		burst = { 1.1, 0.35, 0.3, 1 },
		hat = "Leaf",
	},
	-- 기사: 꼿꼿하다. 무릎을 꿇듯 앞으로 숙이고, 투구 깃이 솟는다
	{
		rate = 1.6,
		bob = 0.006,
		roll = 0,
		yaw = 3,
		hit = { -7, 5, 0 },
		topple = { 34, 0, 0, -0.12 },
		burst = { 0.5, 0.7, 0.9, 1.4 },
		hat = "Plume",
	},
	-- 골렘: 느리고 무겁다. 그 자리에서 허물어진다
	{
		rate = 1.3,
		bob = 0.02,
		roll = 1.5,
		yaw = 0,
		hit = { -2, 9, 0 },
		topple = { 12, 0, 4, -0.3 },
		burst = { 0.3, 0.2, 0.35, 1.2 },
		hat = "Stud",
	},
	-- 수정: 떠 있다. 높이 떠올라 사방으로 산산조각 난다
	{
		rate = 1.8,
		bob = 0.03,
		roll = 2,
		yaw = 5,
		hit = { -4, 16, 5 },
		topple = { 0, 120, 0, 0.16 },
		burst = { 0.9, 1, 0.7, 3 },
		hat = "Spike",
	},
	-- 왕: 거드름을 피운다. 몸을 비틀며 모로 넘어가고 왕관이 날아간다
	{
		rate = 1.5,
		bob = 0.012,
		roll = 1.2,
		yaw = 4,
		hit = { -8, 0, 0 },
		topple = { -14, -30, 58, 0 },
		burst = { 0.6, 0.6, 0.5, 1.5 },
		hat = "Crown",
	},
	-- 역장: 기관차처럼 잘게 떤다
	{
		rate = 7,
		bob = 0.005,
		roll = 0.6,
		yaw = 0,
		hit = { -5, 0, 3 },
		topple = { 30, -24, 0, 0 },
		burst = { 0.4, 0.5, 1.2, 1.3 },
		hat = "Cap",
	},
	-- 문어: 물결친다. 납작하게 퍼진다
	{
		rate = 2,
		bob = 0.018,
		roll = 2.5,
		yaw = 0,
		hit = { -5, 0, 6 },
		topple = { 0, 0, 0, -0.34 },
		burst = { 1.2, 0.25, 0.9, 2 },
		hat = "Coral",
	},
	-- 천둥: 구름을 타고 둥실거린다. 번개처럼 위로 터진다
	{
		rate = 1.7,
		bob = 0.028,
		roll = 1.5,
		yaw = 0,
		hit = { -7, -6, 0 },
		topple = { -16, 40, 0, 0.14 },
		burst = { 0.6, 1.3, 0.4, 1.6 },
		hat = "Drum",
	},
	-- 용암: 묵직하게 들썩인다. 분수처럼 솟는다
	{
		rate = 1.4,
		bob = 0.016,
		roll = 1,
		yaw = 0,
		hit = { -5, 5, 0 },
		topple = { 8, 0, 0, -0.2 },
		burst = { 0.4, 1.5, 0.4, 1 },
		hat = "Flame",
	},
	-- 별지기: 고요히 떠 있다. 빙글 돌며 하늘로 흩어진다
	{
		rate = 1.2,
		bob = 0.022,
		roll = 0,
		yaw = 4,
		hit = { -6, 8, 0 },
		topple = { 0, 200, 0, 0.24 },
		burst = { 0.8, 1.2, 0.5, 2.2 },
		hat = "Star",
	},
}

local function manner(body: number): Manner
	return MANNERS[body] or BeyondBoss.Manners[body - BeyondBoss.FIRST + 1] or MANNERS[1]
end

BossCast.BROW_TIRED = math.rad(12) -- 지치면 눈썹이 안쪽으로 이만큼 더 기운다
BossCast.EYE_EVERY = 1 -- 지친 눈이 흐려지는 간격(초)
BossCast.EYE_DIP = 0.3 -- 흐려졌다 돌아오는 시간(초)

-- 발 가운데에서 본 몸의 움직임. recoil 은 맞은 정도, tired 는 지친 정도(0~1).
-- 움직임을 줄여 달라는 사람에게는 still 로 숨만 쉬게 한다.
function BossCast.pose(body: number, clock: number, height: number, recoil: number, tired: number, still: boolean): CFrame
	local m = manner(body)
	local beat = math.sin(clock * m.rate + body)
	local roll, yaw, pitch = 0, 0, 0
	if not still then
		roll = m.roll * beat + 3 * tired * math.sin(clock * math.pi * 6) -- 지치면 1초에 세 번 좌우로 흔들린다
		yaw = m.yaw * math.sin(clock * m.rate * 0.45)
		-- 맞으면 저마다 다르게 움찔한다
		pitch += m.hit[1] * recoil
		yaw += m.hit[2] * recoil
		roll += m.hit[3] * recoil
	end
	pitch += 6 * tired -- 앞으로 숙인다
	return CFrame.new(0, m.bob * height * (1 + beat) / 2, -0.03 * height * recoil * (if still then 0 else 1))
		* CFrame.Angles(math.rad(pitch), math.rad(yaw), math.rad(roll))
end

----------------------------------------------------------------------------------------------------
-- 놀란 얼굴: 큰 한 방이 떨어지는 동안 위를 본다.

-- 조각 하나가 놀라면 바뀌는 것: grow 크기(배), move 옮기는 길이(키에 대한 비율), turn 눈썹의 안쪽 끝이 들리는 각(도)
export type Scare = { grow: Vector3, move: Vector3, turn: number }

local function scare(grow: { number }?, move: { number }?, turn: number?): Scare
	local g, m = grow or { 1, 1, 1 }, move or { 0, 0, 0 }
	return { grow = Vector3.new(g[1], g[2], g[3]), move = Vector3.new(m[1], m[2], m[3]), turn = turn or 0 }
end

-- 따로 정하지 않은 조각은 얼굴의 어느 곳인가로 정한다. 눈썹이나 턱이 없는 보스는 있는 것만 움직인다.
local SCARE_FACE: { [string]: Scare } = {
	brow = scare(nil, { 0, 0.06, 0 }, 26),
	jaw = scare(nil, { 0, -0.045, 0 }),
	eye = scare({ 1.35, 1.35, 1.35 }),
}

-- 1~10번 보스는 저마다 맞춘다. 이름은 조각의 이름(좌우 한 쌍은 끝의 L, R 을 뗀 것)
local SCARE_OF: { { [string]: Scare } } = {
	-- 통나무: 흰자가 커지고 눈동자가 작아져 위를 보고, 입이 떡 벌어진다.
	-- 시작 화면에서는 내 머리가 입 바로 앞에 있다. 입은 내 머리의 양옆으로 벌어지고 눈은 그 위로 튀어 오른다
	{
		Ball = scare({ 1.4, 1.45, 1.35 }, { 0.008, 0.055, 0 }),
		Eye = scare({ 0.75, 0.75, 1 }, { 0, 0.082, 0.02 }),
		Brow = scare(nil, { 0, 0.125, 0.01 }, 32),
		JawMouth = scare({ 1.75, 2.5, 3.3 }, { 0, 0.02, -0.02 }),
		Tooth = scare({ 1.3, 1.2, 1 }, { 0.015, 0.05, 0.032 }),
		Nose = scare(nil, { 0, 0.06, 0 }),
	},
	-- 기사: 투구의 틈이 벌어지고 눈 가리개가 떨어지고 깃이 곤두선다
	{
		Slit = scare({ 1, 2, 1 }),
		Eye = scare({ 1.2, 2, 1 }, { 0, 0.004, 0.004 }),
		Brow = scare(nil, { 0, 0.06, 0 }, 26),
		JawGuard = scare(nil, { 0, -0.06, 0.01 }),
		PlumeA = scare({ 1, 1.3, 1 }, { 0, 0.05, 0 }),
		PlumeB = scare({ 1, 1.3, 1 }, { 0, 0.06, 0 }),
	},
	{
		Eye = scare({ 1.2, 1.9, 1 }),
		Brow = scare(nil, { 0, 0.06, 0 }, 24),
		JawChin = scare(nil, { 0, -0.06, 0.01 }),
		JawTusk = scare(nil, { 0, -0.06, 0.01 }),
	},
	{
		Eye = scare({ 1.2, 1.7, 1 }, { 0.008, 0.006, 0 }, 14),
		Mask = scare({ 1, 1.3, 1 }),
		JawCrack = scare({ 0.5, 1, 1 }, { 0, -0.05, -0.02 }), -- 흰 금은 검은 입 속으로 숨는다. 눈과 한 덩어리로 보이지 않게
		Brow = scare(nil, { 0, 0.05, 0 }, 34),
	},
	-- 왕: 왕관이 들썩 떠오른다
	{
		Eye = scare({ 1.25, 1.9, 1 }),
		Brow = scare(nil, { 0, 0.05, 0.01 }, 34),
		JawBeard = scare(nil, { 0, -0.06, 0 }),
		JawLip = scare(nil, { 0, -0.02, 0 }, -10),
		CrownBand = scare(nil, { 0, 0.07, 0 }),
		CrownA = scare(nil, { 0, 0.07, 0 }),
		CrownGem = scare(nil, { 0, 0.07, 0 }),
		CrownB = scare(nil, { 0, 0.07, 0 }),
		CrownC = scare(nil, { 0, 0.07, 0 }),
	},
	-- 역장: 모자가 들썩 떠오른다
	{
		Eye = scare({ 1.3, 2, 1 }),
		Brow = scare(nil, { 0, 0.045, 0.01 }, 30),
		Beard = scare(nil, { 0, -0.03, 0 }),
		CapBand = scare(nil, { 0, 0.07, 0 }),
		CapTop = scare(nil, { 0, 0.07, 0 }),
		CapBrim = scare(nil, { 0, 0.07, 0 }),
	},
	-- 문어: 눈동자가 콩알만 해진다
	{
		Eye = scare({ 1.3, 1.35, 1.2 }),
		Pupil = scare({ 0.7, 0.55, 1 }, { 0, 0.03, 0.014 }),
		Brow = scare(nil, { 0, 0.08, 0.01 }, 38),
	},
	-- 천둥: 머리털이 곤두선다
	{
		Eye = scare({ 1.3, 2.2, 1 }, nil, 12),
		Brow = scare(nil, { 0, 0.05, 0.02 }, 38),
		Beard = scare(nil, { 0, -0.05, 0.01 }),
		Hair = scare({ 1, 1.5, 1 }, { 0, 0.04, 0 }),
	},
	{
		Eye = scare({ 1.3, 2.2, 1 }, nil, 16),
		Brow = scare(nil, { 0, 0.05, 0 }, 36),
		Jaw = scare({ 0.9, 3.2, 1 }, { 0, -0.02, 0.006 }),
	},
	{
		Eye = scare({ 1.55, 1.55, 1 }),
		Brow = scare(nil, { 0, 0.05, 0.01 }, 38),
	},
}

-- 벌어진 입이 따로 없는 얼굴에는 놀라는 동안만 검은 입이 생긴다: 가운데 자리와 크기(키에 대한 비율)
local GAPE_SMALL = 0.2 -- 처음에는 이만하다
BossCast.Gape = {
	[2] = { { 0, 0.8, 0.13 }, { 0.12, 0.1, 0.05 } },
	[3] = { { 0, 0.775, 0.2 }, { 0.17, 0.1, 0.08 } },
	[4] = { { 0, 0.795, 0.115 }, { 0.095, 0.085, 0.05 } },
	[5] = { { 0, 0.77, 0.185 }, { 0.1, 0.1, 0.06 } },
	[6] = { { 0, 0.79, 0.11 }, { 0.1, 0.07, 0.05 } },
	[7] = { { 0, 0.5, 0.215 }, { 0.1, 0.13, 0.06 } },
	[8] = { { 0, 0.79, 0.15 }, { 0.1, 0.1, 0.05 } },
} :: { [number]: { { number } } }
BossCast.GAPE = scare({ 1 / GAPE_SMALL, 1 / GAPE_SMALL, 1 / GAPE_SMALL })

-- 그 보스의 놀란 입을 만든다. 처음 크기와 자리는 발 가운데에서 본 것이다.
function BossCast.gape(number: number, height: number): (Part?, CFrame)
	local spec = BossCast.Gape[number]
	if not spec then
		return nil, CFrame.identity
	end
	local at, long = spec[1], spec[2]
	local part = Instance.new("Part")
	part.Name = "JawGape"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromRGB(22, 20, 32)
	part.Size = Vector3.new(long[1], long[2], long[3]) * (height * GAPE_SMALL)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part, CFrame.new(at[1] * height, at[2] * height, at[3] * height)
end

-- 이 조각이 놀라면 어떻게 바뀌나. 그대로면 nil. number 는 성의 번호다(11번부터는 얼굴만 같은 셈으로).
function BossCast.scare(number: number, name: string, face: string?): Scare?
	local own = SCARE_OF[number]
	local found = own and (own[name] or own[string.sub(name, 1, -2)])
	return found or (if face then SCARE_FACE[face] else nil)
end

-- 놀란 만큼(0~1) 옮긴 조각의 자리.
function BossCast.startle(what: Scare, side: number, cf: CFrame, height: number, dread: number): CFrame
	local away = Vector3.new(what.move.X * side, what.move.Y, what.move.Z) * (height * dread)
	return CFrame.new(away) * cf * CFrame.Angles(0, 0, -side * math.rad(what.turn * dread))
end

-- 몸을 움츠린다: 뒤로 젖히고 발이 조금 묻힌 채 바들바들 떤다. 키는 줄이지 않는다(이음새가 벌어진다).
-- 작은 1번은 묻히지 않는다. 묻히면 입이 내 머리 뒤로 들어간다.
function BossCast.cower(number: number, clock: number, height: number, dread: number): CFrame
	local shiver = math.sin(clock * math.pi * 2 * 11)
	local sink = if number == 1 then 0 else 0.04
	return CFrame.new(0, -sink * height * dread, 0) * CFrame.Angles(math.rad(-12 * dread), 0, math.rad(1.2 * dread * shiver))
end

-- 쓰러지는 몸. t 는 0(맞은 순간)~1(터지기 직전).
function BossCast.topple(body: number, height: number, t: number): CFrame
	local lean = manner(body).topple
	local k = t * t
	local pivot = (lean[5] or 0) * height
	return CFrame.new(0, lean[4] * height * k + pivot, 0)
		* CFrame.Angles(math.rad(lean[1] * k), math.rad(lean[2] * k), math.rad(lean[3] * k))
		* CFrame.new(0, -pivot, 0)
end

-- 지친 눈이 얼마나 흐린가(0~1). 껐다 켜지 않고 부드럽게.
function BossCast.dim(clock: number, tired: number): number
	local into = clock % BossCast.EYE_EVERY
	if into >= BossCast.EYE_DIP then
		return 0
	end
	return math.sin(into / BossCast.EYE_DIP * math.pi) * 0.7 * tired
end

-- 조각 하나가 튀어 나가는 속도. side 가 0이 아니면 잇달아 쓰러지는 중이라 통째로 그쪽으로 튕겨 나간다.
function BossCast.fling(body: number, name: string, away: Vector3, height: number, side: number): Vector3
	local m = manner(body)
	local function spread(): number
		return math.random() * 2 - 1
	end
	if side ~= 0 then
		return Vector3.new(
			height * side * (1.5 + math.random() * 0.9) + away.X,
			height * (0.9 + math.random() * 0.6) + away.Y * 0.5,
			height * (0.1 + math.random() * 0.5)
		)
	end
	local force = m.burst
	local hat = m.hat ~= nil and string.sub(name, 1, #m.hat) == m.hat
	local way = m.topple[3]
	return Vector3.new(
		away.X * force[4] + spread() * height * force[1] - (if math.abs(way) > 30 then math.sign(way) * height * 0.9 else 0),
		height * (if hat then 2 + math.random() * 0.4 else force[2] * (0.5 + math.random()) + 0.15) + math.max(0, away.Y) * force[4] * 0.4,
		away.Z * force[4] + height * (0.1 + math.random() * force[3])
	)
end

return BossCast
