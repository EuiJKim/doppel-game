--!strict
-- 보스 모형을 블록으로 조립한다. 모든 치수는 보스 키(H)에 대한 비율이라, 키만 바꾸면 전체가 같이 커진다.
-- 보스는 +Z(플레이어 쪽)를 보고 서 있다. 갑옷 조각은 몸 위에 덧입히고, 맞으면 하나씩 떨어진다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BeyondLook = require(Shared:WaitForChild("BeyondLook"))
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Layout = require(Shared:WaitForChild("Layout"))
local Theme = require(Shared:WaitForChild("Theme"))

local BeyondBoss = require(script.Parent:WaitForChild("BeyondBoss"))
local BossCast = require(script.Parent:WaitForChild("BossCast"))
local BossGarb = require(script.Parent:WaitForChild("BossGarb"))

local BossBuilder = {}

-- 조각 하나: 이름, 가운데 위치(x, y, z), 크기(x, y, z), 색 종류.
-- 색 종류: "body" 몸, "accent" 장식, "dark" 어두운 부분, "eye" 빛나는 부분, "hot" 빛나는 장식, "steel" 쇠,
--          그 밖의 이름은 BeyondLook.Paints 의 물감(11~20번 보스)
--          "red" 붉은 천, "gold" 금, "white" 흰색, "ink" 검은색, "pale" 몸보다 밝은 색(나무 단면)
-- 깊은 성의 차림(BossGarb)만 쓰는 색: "shine" 재질의 밝은 색, "glow" 재질의 빛, "tint1"~"tint6" 무지개 색
-- shape: "ball" 공(크기는 x값을 지름으로 쓴다), "egg" 늘어나는 둥근 모양, "rodX"/"rodY"/"rodZ" 그 방향으로 누운 원기둥
type Spec = BossCast.Spec

-- 움직일 때 쓰는 자료: 파트와, 발 가운데에서 본 제자리.
-- face: "brow" 눈썹, "jaw" 턱과 수염, "eye" 눈. side 는 왼쪽 -1, 오른쪽 1.
export type RigPart = {
	part: Part,
	cf: CFrame,
	wave: number,
	phase: number,
	orbit: boolean,
	face: string?,
	side: number,
	move: BeyondBoss.Move?,
}
export type Rig = {
	parts: { RigPart },
	armor: { Part },
	stowed: { RigPart }, -- 떨어져 나간 갑옷. 잇달아 쓰러질 때 다시 입힌다
	eyes: { { part: Part, color: Color3 } },
	plates: number,
	orbitY: number,
	body: number, -- 몸통 번호(1~20). 버릇을 고른다
	wide: number, -- 옆과 앞뒤의 길이(스터드). 재질의 차림에 따라 키와 다르다
	tall: number,
}

local function one(n: string, p: { number }, s: { number }, c: string, shape: string?, r: { number }?, wave: number?): Spec
	return { n = n, p = p, s = s, c = c, shape = shape, r = r, wave = wave }
end

-- 좌우로 똑같은 것 한 쌍
local function pair(out: { Spec }, n: string, p: { number }, s: { number }, c: string, shape: string?, r: { number }?)
	table.insert(out, one(n .. "L", { -p[1], p[2], p[3] }, s, c, shape, r and { r[1], -r[2], -r[3] }))
	table.insert(out, one(n .. "R", p, s, c, shape, r))
end

-- 6. 무쇠 역장: 기관차 보일러 몸통, 옆구리의 큰 바퀴, 역장 모자와 흰 콧수염, 손에 든 붉은 신호판
local STATION: { Spec } = {
	one("Boiler", { 0, 0.55, 0 }, { 0.42, 0.42, 0.28 }, "body", "rodZ"),
	one("Ring", { 0, 0.55, 0.135 }, { 0.38, 0.38, 0.03 }, "gold", "rodZ"),
	one("Door", { 0, 0.55, 0.15 }, { 0.32, 0.32, 0.03 }, "dark", "rodZ"),
	one("Cowcatcher", { 0, 0.07, 0.15 }, { 0.34, 0.14, 0.06 }, "accent", nil, { -32, 0, 0 }),
	one("Chimney", { -0.17, 0.86, -0.1 }, { 0.1, 0.26, 0.1 }, "dark", "rodY"),
	one("ChimneyTop", { -0.17, 0.99, -0.1 }, { 0.14, 0.05, 0.14 }, "gold", "rodY"),
	one("Head", { 0, 0.85, 0 }, { 0.22, 0.17, 0.2 }, "steel"),
	one("CapBand", { 0, 0.95, 0 }, { 0.25, 0.05, 0.25 }, "gold", "rodY"),
	one("CapTop", { 0, 0.995, 0 }, { 0.32, 0.055, 0.32 }, "accent", "rodY"),
	one("CapBrim", { 0, 0.93, 0.13 }, { 0.22, 0.02, 0.1 }, "ink", nil, { 14, 0, 0 }),
	one("SignalPole", { 0.29, 0.5, 0.14 }, { 0.025, 0.5, 0.025 }, "white"),
	one("SignalDisc", { 0.29, 0.8, 0.14 }, { 0.2, 0.2, 0.03 }, "accent", "rodZ"),
	one("SignalBar", { 0.29, 0.8, 0.16 }, { 0.15, 0.04, 0.02 }, "white"),
}
pair(STATION, "Leg", { 0.11, 0.17, 0 }, { 0.14, 0.34, 0.18 }, "dark")
pair(STATION, "Wheel", { 0.21, 0.19, 0 }, { 0.05, 0.34, 0.34 }, "accent", "rodX")
pair(STATION, "Hub", { 0.235, 0.19, 0 }, { 0.02, 0.12, 0.12 }, "gold", "rodX")
pair(STATION, "Shoulder", { 0.26, 0.68, 0 }, { 0.15, 0.15, 0.15 }, "accent", "ball")
pair(STATION, "Arm", { 0.28, 0.5, 0.02 }, { 0.1, 0.34, 0.1 }, "steel", "rodY")
pair(STATION, "Fist", { 0.28, 0.32, 0.03 }, { 0.14, 0.14, 0.14 }, "dark")
pair(STATION, "Eye", { 0.055, 0.875, 0.103 }, { 0.05, 0.035, 0.014 }, "eye")
pair(STATION, "Beard", { 0.065, 0.82, 0.115 }, { 0.13, 0.04, 0.04 }, "white", nil, { 0, 0, -14 })

-- 7. 심해 대왕: 커다란 문어 머리와 산호 왕관, 여덟 다리, 황금 삼지창
local OCEAN: { Spec } = {
	one("Mantle", { 0, 0.68, -0.02 }, { 0.5, 0.56, 0.44 }, "body", "egg"),
	one("Face", { 0, 0.5, 0.05 }, { 0.4, 0.3, 0.34 }, "body", "egg"),
	one("SpotA", { -0.17, 0.84, 0.08 }, { 0.1, 0.1, 0.08 }, "accent", "egg"),
	one("SpotB", { 0.15, 0.87, 0.07 }, { 0.07, 0.07, 0.06 }, "accent", "egg"),
	one("CrownBand", { 0, 0.93, -0.02 }, { 0.28, 0.05, 0.26 }, "gold", "rodY"),
	one("CoralTop", { 0, 1.03, 0.07 }, { 0.05, 0.19, 0.05 }, "accent"),
	one("ArmR", { 0.25, 0.47, 0.08 }, { 0.13, 0.13, 0.2 }, "body", "egg"),
	one("TridentPole", { 0.3, 0.5, 0.16 }, { 0.03, 0.84, 0.03 }, "gold"),
	one("TridentBar", { 0.3, 0.9, 0.16 }, { 0.2, 0.03, 0.03 }, "gold"),
	one("ProngA", { 0.215, 0.98, 0.16 }, { 0.03, 0.16, 0.03 }, "gold"),
	one("ProngB", { 0.3, 1.0, 0.16 }, { 0.03, 0.2, 0.03 }, "gold"),
	one("ProngC", { 0.385, 0.98, 0.16 }, { 0.03, 0.16, 0.03 }, "gold"),
}
pair(OCEAN, "Eye", { 0.1, 0.62, 0.185 }, { 0.13, 0.15, 0.07 }, "eye", "egg")
pair(OCEAN, "Pupil", { 0.09, 0.615, 0.22 }, { 0.05, 0.09, 0.02 }, "ink")
pair(OCEAN, "Brow", { 0.1, 0.71, 0.2 }, { 0.16, 0.035, 0.05 }, "dark", nil, { 0, 0, 18 })
pair(OCEAN, "Coral", { 0.11, 1.0, 0.03 }, { 0.045, 0.15, 0.045 }, "accent", nil, { 0, 0, -20 })
for index = 0, 7 do
	local angle = (index + 0.5) / 8 * math.pi * 2
	local x, z, turn = math.sin(angle), math.cos(angle), math.deg(angle)
	table.insert(OCEAN, one("Leg" .. index, { x * 0.14, 0.26, z * 0.11 }, { 0.13, 0.36, 0.13 }, "body", "egg", { -24, turn, 0 }, 0.08))
	table.insert(OCEAN, one("Tip" .. index, { x * 0.24, 0.06, z * 0.19 }, { 0.1, 0.1, 0.26 }, "accent", "egg", { 0, turn, 0 }, 0.16))
end

-- 8. 천둥 장군: 먹구름을 타고, 등 뒤에 둥근 북 다섯, 손에 번개
local THUNDER: { Spec } = {
	one("CloudA", { 0, 0.1, 0.02 }, { 0.5, 0.24, 0.36 }, "white", "egg", nil, 0.03),
	one("CloudB", { -0.22, 0.09, 0.03 }, { 0.3, 0.19, 0.3 }, "white", "egg", nil, 0.05),
	one("CloudC", { 0.22, 0.09, 0.03 }, { 0.3, 0.19, 0.3 }, "white", "egg", nil, 0.05),
	one("CloudD", { -0.1, 0.2, 0.06 }, { 0.26, 0.18, 0.26 }, "white", "egg", nil, 0.04),
	one("CloudE", { 0.11, 0.19, 0.06 }, { 0.24, 0.17, 0.24 }, "white", "egg", nil, 0.04),
	one("Skirt", { 0, 0.36, 0 }, { 0.36, 0.18, 0.24 }, "red"),
	one("Belt", { 0, 0.45, 0 }, { 0.37, 0.05, 0.25 }, "gold"),
	one("Torso", { 0, 0.6, 0 }, { 0.38, 0.28, 0.24 }, "body"),
	one("Head", { 0, 0.85, 0.01 }, { 0.22, 0.2, 0.21 }, "body"),
	one("Beard", { 0, 0.77, 0.09 }, { 0.2, 0.17, 0.12 }, "white", "egg"),
	one("Hair", { 0, 0.96, -0.02 }, { 0.3, 0.13, 0.26 }, "white", "egg"),
	one("BoltA", { 0.33, 0.72, 0.12 }, { 0.05, 0.2, 0.04 }, "hot", nil, { 0, 0, -28 }),
	one("BoltB", { 0.35, 0.57, 0.12 }, { 0.05, 0.2, 0.04 }, "hot", nil, { 0, 0, 34 }),
	one("BoltC", { 0.33, 0.4, 0.12 }, { 0.04, 0.22, 0.04 }, "hot", nil, { 0, 0, -24 }),
}
pair(THUNDER, "Arm", { 0.27, 0.62, 0.02 }, { 0.13, 0.28, 0.15 }, "body", nil, { 0, 0, 28 })
pair(THUNDER, "Fist", { 0.34, 0.48, 0.05 }, { 0.14, 0.14, 0.14 }, "body", "ball")
pair(THUNDER, "Eye", { 0.055, 0.875, 0.118 }, { 0.05, 0.03, 0.014 }, "eye", nil, { 0, 0, 12 })
pair(THUNDER, "Horn", { 0.1, 1.01, 0.04 }, { 0.045, 0.16, 0.045 }, "gold", nil, { 0, 0, -24 })
for index = 0, 4 do
	local angle = math.rad(-76 + index * 38)
	local x, y = math.sin(angle) * 0.36, 0.72 + math.cos(angle) * 0.34
	table.insert(THUNDER, one("Drum" .. index, { x, y, -0.16 }, { 0.18, 0.18, 0.09 }, "red", "rodZ"))
	table.insert(THUNDER, one("Skin" .. index, { x, y, -0.11 }, { 0.13, 0.13, 0.02 }, "gold", "rodZ"))
end

-- 9. 용암 군주: 산처럼 쌓인 바위 몸에 용암이 흐르고, 어깨의 두 분화구와 불꽃 머리
local VOLCANO: { Spec } = {
	one("Base", { 0, 0.36, 0 }, { 0.5, 0.2, 0.32 }, "dark"),
	one("Middle", { 0, 0.52, 0 }, { 0.44, 0.2, 0.3 }, "body"),
	one("Chest", { 0, 0.68, 0 }, { 0.38, 0.16, 0.27 }, "dark"),
	one("LavaA", { 0, 0.55, 0.152 }, { 0.05, 0.3, 0.014 }, "hot", nil, { 0, 0, 16 }),
	one("LavaB", { -0.1, 0.43, 0.158 }, { 0.035, 0.18, 0.014 }, "hot", nil, { 0, 0, -30 }),
	one("LavaC", { 0.12, 0.41, 0.158 }, { 0.035, 0.18, 0.014 }, "hot", nil, { 0, 0, 38 }),
	one("Head", { 0, 0.83, 0.03 }, { 0.22, 0.17, 0.22 }, "body"),
	one("Jaw", { 0, 0.775, 0.142 }, { 0.15, 0.03, 0.02 }, "hot"),
	one("FlameA", { 0, 0.97, 0.02 }, { 0.08, 0.2, 0.08 }, "hot", nil, { 0, 45, 0 }, 0.16),
	one("FlameB", { -0.08, 0.94, 0 }, { 0.06, 0.14, 0.06 }, "eye", nil, { 0, 45, 14 }, 0.2),
	one("FlameC", { 0.08, 0.94, 0 }, { 0.06, 0.14, 0.06 }, "eye", nil, { 0, 45, -14 }, 0.2),
}
pair(VOLCANO, "Leg", { 0.13, 0.14, 0 }, { 0.2, 0.28, 0.25 }, "body")
pair(VOLCANO, "Crater", { 0.27, 0.74, 0 }, { 0.2, 0.18, 0.2 }, "body", "rodY")
pair(VOLCANO, "Pool", { 0.27, 0.835, 0 }, { 0.15, 0.03, 0.15 }, "hot", "rodY")
pair(VOLCANO, "Arm", { 0.3, 0.5, 0.02 }, { 0.15, 0.32, 0.18 }, "dark")
pair(VOLCANO, "Fist", { 0.3, 0.28, 0.04 }, { 0.2, 0.18, 0.22 }, "body")
pair(VOLCANO, "Knuckle", { 0.3, 0.27, 0.155 }, { 0.15, 0.05, 0.02 }, "hot")
pair(VOLCANO, "Eye", { 0.055, 0.85, 0.143 }, { 0.055, 0.03, 0.014 }, "eye", nil, { 0, 0, 16 })

-- 10. 별지기: 땅에 끌리는 밤하늘 옷, 두건 속의 빛나는 눈, 머리 뒤를 도는 별 고리, 초승달 지팡이
local STARS: { Spec } = {
	one("RobeA", { 0, 0.07, 0 }, { 0.5, 0.14, 0.36 }, "body", "rodY"),
	one("RobeB", { 0, 0.21, 0 }, { 0.43, 0.15, 0.33 }, "dark", "rodY"),
	one("RobeC", { 0, 0.36, 0 }, { 0.36, 0.16, 0.3 }, "body", "rodY"),
	one("Robe", { 0, 0.55, 0 }, { 0.3, 0.26, 0.26 }, "body", "rodY"),
	one("Hem", { 0, 0.145, 0 }, { 0.47, 0.02, 0.35 }, "gold", "rodY"),
	one("Sash", { 0, 0.45, 0 }, { 0.33, 0.035, 0.29 }, "gold", "rodY"),
	one("Mantle", { 0, 0.69, 0 }, { 0.46, 0.13, 0.32 }, "dark", "egg"),
	one("Hood", { 0, 0.86, -0.02 }, { 0.28, 0.3, 0.28 }, "body", "egg"),
	one("HoodTip", { 0, 1.0, -0.06 }, { 0.12, 0.16, 0.12 }, "body", "egg", { -24, 0, 0 }),
	one("Face", { 0, 0.84, 0.08 }, { 0.19, 0.2, 0.1 }, "ink", "egg"),
	one("StaffPole", { 0.29, 0.5, 0.15 }, { 0.028, 0.8, 0.028 }, "gold"),
	one("MoonA", { 0.235, 0.93, 0.15 }, { 0.05, 0.12, 0.04 }, "eye", nil, { 0, 0, 34 }),
	one("MoonB", { 0.285, 0.875, 0.15 }, { 0.1, 0.05, 0.04 }, "eye", nil, { 0, 0, -10 }),
	one("MoonC", { 0.345, 0.925, 0.15 }, { 0.05, 0.13, 0.04 }, "eye", nil, { 0, 0, -32 }),
	one("DotA", { -0.08, 0.3, 0.155 }, { 0.03, 0.03, 0.02 }, "eye", nil, { 0, 0, 45 }),
	one("DotB", { 0.09, 0.22, 0.165 }, { 0.035, 0.035, 0.02 }, "eye", nil, { 0, 0, 45 }),
	one("DotC", { -0.03, 0.09, 0.185 }, { 0.03, 0.03, 0.02 }, "eye", nil, { 0, 0, 45 }),
}
pair(STARS, "Sleeve", { 0.24, 0.52, 0.05 }, { 0.15, 0.32, 0.17 }, "body", "egg", { 0, 0, 16 })
pair(STARS, "Hand", { 0.28, 0.38, 0.09 }, { 0.08, 0.08, 0.08 }, "eye", "ball")
pair(STARS, "Eye", { 0.042, 0.85, 0.13 }, { 0.045, 0.045, 0.02 }, "eye", nil, { 0, 0, 45 })
for index = 0, 9 do
	local angle = index / 10 * math.pi * 2
	local size = if index % 2 == 0 then 0.06 else 0.035
	local star = one(
		"Star" .. index,
		{ math.sin(angle) * 0.29, 0.86 + math.cos(angle) * 0.29, -0.15 },
		{ size, size, size },
		"eye",
		nil,
		{ 45, 0, 45 }
	)
	star.orbit = true
	table.insert(STARS, star)
end

-- 눈썹. 7번에는 이미 있다.
pair(STATION, "Brow", { 0.06, 0.908, 0.108 }, { 0.1, 0.03, 0.03 }, "ink", nil, { 0, 0, 14 })
pair(THUNDER, "Brow", { 0.065, 0.915, 0.125 }, { 0.13, 0.045, 0.05 }, "white", nil, { 0, 0, 20 })
pair(VOLCANO, "Brow", { 0.065, 0.893, 0.145 }, { 0.14, 0.05, 0.06 }, "dark", nil, { 0, 0, 18 })
pair(STARS, "Brow", { 0.05, 0.898, 0.125 }, { 0.085, 0.022, 0.03 }, "gold", nil, { 0, 0, 20 })

local WHOLE: { [number]: { Spec } } = { [6] = STATION, [7] = OCEAN, [8] = THUNDER, [9] = VOLCANO, [10] = STARS }

-- 갑옷 조각이 놓이는 자리. 좌우 한 쌍씩 { x, y, z, 폭, 높이, 두께 }. 앞에서부터 그 성의 armorCells 개를 쓴다.
-- 몸 모양마다 자리를 따로 정한다(1~5번은 BossCast). 얼굴은 가리지 않는다.
local ARMOR_OF: { [number]: { { number } } } = {
	[6] = {
		{ 0.085, 0.64, 0.185, 0.16, 0.14, 0.04 },
		{ 0.085, 0.47, 0.185, 0.16, 0.14, 0.04 },
		{ 0.27, 0.765, 0, 0.19, 0.05, 0.22 },
		{ 0.285, 0.55, 0.09, 0.13, 0.15, 0.04 },
		{ 0.11, 0.24, 0.115, 0.15, 0.16, 0.04 },
		{ 0.245, 0.19, 0, 0.035, 0.24, 0.24 },
	},
	[7] = {
		{ 0.13, 0.82, 0.18, 0.19, 0.1, 0.05 },
		{ 0.1, 0.48, 0.225, 0.18, 0.1, 0.05 },
		{ 0.25, 0.7, 0.06, 0.05, 0.24, 0.22 },
		{ 0.09, 0.36, 0.215, 0.16, 0.12, 0.05 },
		{ 0.22, 0.34, 0.13, 0.1, 0.12, 0.12 },
		{ 0.1, 0.2, 0.235, 0.14, 0.14, 0.05 },
	},
	[8] = {
		{ 0.1, 0.665, 0.14, 0.185, 0.13, 0.04 },
		{ 0.1, 0.535, 0.14, 0.185, 0.12, 0.04 },
		{ 0.26, 0.77, 0.01, 0.2, 0.06, 0.24 },
		{ 0.1, 0.37, 0.14, 0.17, 0.18, 0.04 },
		{ 0.31, 0.58, 0.1, 0.13, 0.16, 0.04 },
		{ 0.215, 0.38, 0, 0.05, 0.18, 0.24 },
	},
	[9] = {
		{ 0.1, 0.7, 0.16, 0.18, 0.12, 0.05 },
		{ 0.13, 0.56, 0.18, 0.15, 0.13, 0.05 },
		{ 0.3, 0.6, 0.13, 0.17, 0.15, 0.05 },
		{ 0.3, 0.44, 0.13, 0.17, 0.13, 0.05 },
		{ 0.17, 0.38, 0.185, 0.15, 0.13, 0.05 },
		{ 0.13, 0.15, 0.145, 0.19, 0.18, 0.05 },
	},
	[10] = {
		{ 0.09, 0.62, 0.15, 0.16, 0.13, 0.04 },
		{ 0.09, 0.5, 0.155, 0.16, 0.08, 0.04 },
		{ 0.2, 0.735, 0.02, 0.2, 0.06, 0.28 },
		{ 0.11, 0.37, 0.165, 0.15, 0.12, 0.04 },
		{ 0.25, 0.52, 0.145, 0.12, 0.17, 0.04 },
		{ 0.13, 0.2, 0.185, 0.16, 0.13, 0.04 },
	},
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local ARMOR_COLORS = {
	rgb(78, 120, 62),
	rgb(66, 78, 110),
	rgb(206, 128, 44),
	rgb(70, 130, 196),
	rgb(128, 34, 44),
	rgb(172, 128, 62),
	rgb(44, 148, 156),
	rgb(212, 166, 60),
	rgb(126, 92, 82),
	rgb(196, 190, 236),
}

local GOLD, GOLD_LIGHT, GOLD_DARK = rgb(255, 200, 44), rgb(255, 236, 140), rgb(206, 142, 24)

local function paint(part: Part, kind: string, look: Theme.StageLook, golden: boolean, finish: Theme.Finish?)
	local tint = tonumber(string.match(kind, "^tint(%d)$"))
	if tint or kind == "shine" or kind == "glow" then
		local color = if tint
			then Theme.Rainbow[tint]
			elseif finish then (if kind == "glow" then finish.glow else finish.light)
			else look.accent
		part.Color = if golden then (if kind == "glow" then rgb(255, 255, 232) else GOLD_LIGHT) else color
		part.Material = if golden
			then Enum.Material.Foil
			elseif kind == "glow" or not finish then Enum.Material.Neon
			else finish.lightMaterial
	elseif kind == "eye" or kind == "hot" then
		part.Color = if golden then rgb(255, 255, 232) elseif kind == "eye" then look.eye else look.accent
		part.Material = Enum.Material.Neon
	elseif golden then
		-- 황금 보스: 온몸이 금으로 번쩍인다.
		part.Color = if kind == "dark" or kind == "ink" then GOLD_DARK elseif kind == "body" then GOLD else GOLD_LIGHT
		part.Material = Enum.Material.Foil
	elseif kind == "accent" then
		part.Color = look.accent
		part.Material = look.bodyMaterial
	elseif kind == "dark" then
		part.Color = look.body:Lerp(Color3.new(0, 0, 0), 0.45)
		part.Material = look.bodyMaterial
	elseif kind == "pale" then
		part.Color = look.body:Lerp(rgb(255, 226, 176), 0.6)
		part.Material = look.bodyMaterial
	elseif kind == "steel" then
		part.Color = rgb(206, 212, 224)
		part.Material = Enum.Material.Metal
	elseif kind == "red" then
		part.Color = rgb(184, 40, 48)
		part.Material = Enum.Material.Fabric
	elseif kind == "gold" then
		part.Color = rgb(240, 190, 72)
		part.Material = Enum.Material.Metal
	elseif kind == "white" then
		part.Color = rgb(242, 244, 250)
		part.Material = Enum.Material.SmoothPlastic
	elseif kind == "ink" then
		part.Color = rgb(22, 20, 32)
		part.Material = Enum.Material.SmoothPlastic
	elseif BeyondLook.Paints[kind] then
		local dye = BeyondLook.Paints[kind]
		part.Color = dye.color
		part.Material = dye.material
		part.Transparency = dye.clear or 0
		if finish then
			-- 깊은 성에서는 밝기만 남기고 그 재질의 빛깔로 물든다.
			local t = dye.color.R * 0.3 + dye.color.G * 0.59 + dye.color.B * 0.11
			local deep = if t < 0.5 then finish.dark:Lerp(finish.base, t * 2) else finish.base:Lerp(finish.light, t * 2 - 1)
			part.Color = dye.color:Lerp(deep, 0.7)
		end
	else
		part.Color = look.body
		part.Material = look.bodyMaterial
		part.Transparency = look.bodyTransparency
	end
	if finish and not golden and (kind == "steel" or kind == "red" or kind == "gold" or kind == "white") then
		part.Color = part.Color:Lerp(finish.light, 0.55) -- 끝없는 성의 보스는 장식까지 그 재질의 빛을 띤다
	end
end

local function newPart(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

-- 모양에 맞게 크기를 주고, 원기둥이면 눕히거나 세우는 회전을 돌려준다.
local function form(part: Part, shape: string?, size: Vector3): CFrame
	part.Size = size
	if shape == "ball" then
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.new(size.X, size.X, size.X)
	elseif shape == "egg" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	elseif shape == "rodX" then
		part.Shape = Enum.PartType.Cylinder
	elseif shape == "rodY" then
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(size.Y, size.X, size.Z)
		return CFrame.Angles(0, 0, math.pi / 2)
	elseif shape == "rodZ" then
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(size.Z, size.Y, size.X)
		return CFrame.Angles(0, math.pi / 2, 0)
	end
	return CFrame.identity
end

-- 이름으로 얼굴의 어느 곳인지 안다.
local function faceOf(name: string): string?
	if string.find(name, "^Brow") then
		return "brow"
	elseif string.find(name, "^Jaw") or string.find(name, "^Beard") then
		return "jaw"
	elseif string.find(name, "^Eye") then
		return "eye"
	end
	return nil
end

-- n번 성의 보스를 만든다. 모형, 발 가운데에 있는 보이지 않는 기준 조각, 움직일 때 쓰는 자료를 돌려준다.
-- 모형은 원점(발이 0,0,0)에 만들어진다. 21번부터는 5~20번 보스의 모습이 다른 재질을 입고 나온다.
function BossBuilder.build(number: number, golden: boolean?): (Model, Part, Rig)
	local slot = Layout.slot(number)
	local stage, finish = Theme.lookOf(number)
	local look = Theme.stageLook(number)
	local height = Config.Stages[slot].bossH
	local armorCells = Formulas.stageDef(number).armorCells
	local gold = golden == true

	local model = Instance.new("Model")
	model.Name = "Boss" .. slot

	local rig: Rig = {
		parts = {},
		armor = {},
		stowed = {},
		eyes = {},
		plates = 0,
		orbitY = (if stage == 4 then 0.56 else 0.86) * height,
		body = stage,
		wide = height,
		tall = height,
	}
	local function join(part: Part, cf: CFrame, wave: number, orbit: boolean, move: BeyondBoss.Move?, side: number?)
		part.CFrame = cf
		part.Parent = model
		local face = faceOf(part.Name)
		table.insert(rig.parts, {
			part = part,
			cf = cf,
			wave = wave,
			phase = #rig.parts * 0.9,
			orbit = orbit,
			face = face,
			side = side or (if cf.Position.X < 0 then -1 else 1),
			move = move,
		})
		if face == "eye" then
			table.insert(rig.eyes, { part = part, color = part.Color })
		end
	end

	local root = newPart("Root")
	root.Size = Vector3.new(1, 1, 1)
	root.Transparency = 1
	root.CanQuery = false
	join(root, CFrame.identity, 0, false)
	model.PrimaryPart = root

	-- 깊은 성에서는 재질마다 몸집과 차림이 다르다.
	local _, kind = Formulas.look(number)
	local garb = BossGarb.All[kind]
	local wide, tall = (if garb then garb.wide else 1) * height, (if garb then garb.tall else 1) * height
	rig.orbitY = rig.orbitY / height * tall
	rig.wide, rig.tall = wide, tall

	local function add(spec: Spec)
		local part = newPart(spec.n)
		-- 기운 조각은 늘이면 이음새가 벌어지므로 옆과 키를 섞은 만큼만 키운다.
		local up = if spec.r then (wide + tall) / 2 else tall
		local stand = form(part, spec.shape, Vector3.new(spec.s[1] * wide, spec.s[2] * up, spec.s[3] * wide))
		local cf = CFrame.new(spec.p[1] * wide, spec.p[2] * tall, spec.p[3] * wide)
		if spec.r then
			cf *= CFrame.fromOrientation(math.rad(spec.r[1]), math.rad(spec.r[2]), math.rad(spec.r[3]))
		end
		paint(part, spec.c, look, gold, finish)
		local move = spec.move
		if move then
			-- 비율로 적은 길이를 이 보스의 크기로 바꾼다.
			move = table.clone(move)
			move.x, move.y = move.x * wide, move.y * tall
			if move.kind ~= "sway" then
				move.amount *= height
			end
		end
		join(part, cf * stand, spec.wave or 0, spec.orbit == true, move, spec.side)
	end

	local new = stage - BeyondBoss.FIRST + 1 -- 1 이상이면 11~20번의 새 보스
	for _, spec in WHOLE[stage] or BossCast.Whole[stage] or BeyondBoss.Whole[new] do
		if not garb or not BossGarb.drops(stage, spec.n) then
			add(spec)
		end
	end
	if garb then
		for _, spec in BossGarb.head(kind, stage) do
			add(spec)
		end
		-- 날개와 뿔은 몸집을 곱하지 않는다. 마른 보스도 날개는 넓다.
		wide, tall = height, height
		for _, spec in garb.specs do
			if new < 1 or BossGarb.behind(spec) then -- 새 보스는 제 무기와 얼굴을 지키고 등 장식만 얻는다
				add(spec)
			end
		end
		wide, tall = garb.wide * height, garb.tall * height
	end

	local places = ARMOR_OF[stage] or BossCast.Armor[stage] or BeyondBoss.Armor[new]
	local alone = BeyondBoss.ALONE[new] == true
	for index = 1, math.min(armorCells, if alone then #places else #places * 2) do
		local place = if alone then places[index] else places[(index + 1) // 2]
		local side = if index % 2 == 1 and not alone then -1 else 1
		local plate = newPart("Armor")
		plate.Size = Vector3.new(place[4] * wide, place[5] * tall, place[6] * wide)
		plate.Color = if gold
			then GOLD_LIGHT
			elseif finish then finish.light:Lerp(look.wall, 0.35)
			elseif new >= 1 then BeyondLook.Castles[stage].armor
			else ARMOR_COLORS[stage]
		plate.Material = if gold then Enum.Material.Foil elseif finish then look.bodyMaterial else Enum.Material.Metal
		local move = if alone then nil else BeyondBoss.armorMove(rig.body, (index + 1) // 2, side)
		if move then
			move.amount *= height
		end
		join(plate, CFrame.new(side * place[1] * wide, place[2] * tall, place[3] * wide), 0, false, move)
		rig.armor[index] = plate
		rig.plates = index
	end

	if gold then
		-- 멀리서도 알아보게 빛과 반짝이를 단다.
		local carrier = rig.parts[2].part
		local light = Instance.new("PointLight")
		light.Color = rgb(255, 214, 90)
		light.Range = math.min(60, height * 1.6)
		light.Brightness = 3
		light.Parent = carrier
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Name = "Sparkle"
		sparkle.Color = ColorSequence.new(rgb(255, 244, 170))
		sparkle.Size = NumberSequence.new(height * 0.03, 0)
		sparkle.Lifetime = NumberRange.new(0.5, 1)
		sparkle.Speed = NumberRange.new(height * 0.2, height * 0.5)
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.Rate = 24
		sparkle.LightEmission = 1
		sparkle.Parent = carrier
	end

	return model, root, rig
end

return BossBuilder
