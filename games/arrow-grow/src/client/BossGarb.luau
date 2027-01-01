--!strict
-- 깊은 성(11번부터)의 보스는 5~10번의 몸에 재질을 입고 나온다. 재질 여섯마다 몸집, 뿔, 날개, 무기가 달라
-- 멀리서 윤곽만 보아도 다른 보스로 보이게 한다. 치수는 보스 키(H)에 대한 비율이다. 조립은 BossBuilder 가 한다.
--   본래 들고 있던 무기는 내려놓고 새 무기를 든다. 더하는 파트는 MORE 개까지다.
--   얼굴을 가리지 않게 날개와 뿔은 머리 뒤와 위에만 둔다.
--   머리도 통째로 갈아 끼운다. 얼굴 여섯을 재질과 몸통에 번갈아 씌워, 잇달아 만나는 성에서도 같은 얼굴이 나오지 않는다.

local BossCast = require(script.Parent:WaitForChild("BossCast"))

local BossGarb = {}

BossGarb.MORE = 10

type Spec = BossCast.Spec
export type Garb = {
	wide: number, -- 몸집: 옆과 앞뒤
	tall: number, -- 몸집: 키
	specs: { Spec },
}

local function one(n: string, p: { number }, s: { number }, c: string, shape: string?, r: { number }?, wave: number?): Spec
	return { n = n, p = p, s = s, c = c, shape = shape, r = r, wave = wave }
end

local function pair(out: { Spec }, n: string, p: { number }, s: { number }, c: string, shape: string?, r: { number }?, wave: number?)
	table.insert(out, one(n .. "L", { -p[1], p[2], p[3] }, s, c, shape, r and { r[1], -r[2], -r[3] }, wave))
	table.insert(out, one(n .. "R", p, s, c, shape, r, wave))
end

-- 얼음: 여위고 길다. 등에 부챗살처럼 선 고드름과 긴 얼음 창
local ice: { Spec } = {
	one("SpinePeak", { 0, 1.14, -0.2 }, { 0.09, 0.5, 0.09 }, "glow", nil, { 0, 45, 0 }),
	one("SpearPole", { 0.36, 0.55, 0.17 }, { 0.028, 0.98, 0.028 }, "dark"),
	one("SpearTip", { 0.36, 1.1, 0.17 }, { 0.085, 0.27, 0.05 }, "glow", nil, { 0, 45, 0 }),
}
pair(ice, "SpineA", { 0.24, 1.06, -0.2 }, { 0.085, 0.56, 0.085 }, "glow", nil, { 0, 0, -26 })
pair(ice, "SpineB", { 0.43, 0.86, -0.2 }, { 0.08, 0.5, 0.08 }, "shine", nil, { 0, 0, -52 })
pair(ice, "SpineC", { 0.46, 0.62, -0.2 }, { 0.065, 0.4, 0.065 }, "glow", nil, { 0, 0, -78 })

-- 불: 떡 벌어졌다. 위로 휜 황소 뿔과 타오르는 불 날개, 넓은 도끼
local fire: { Spec } = {
	one("AxePole", { 0.38, 0.5, 0.17 }, { 0.04, 0.86, 0.04 }, "dark"),
	one("AxeBlade", { 0.38, 0.86, 0.17 }, { 0.2, 0.18, 0.05 }, "shine"),
	one("AxeEdgeL", { 0.27, 0.86, 0.17 }, { 0.07, 0.3, 0.05 }, "glow"),
	one("AxeEdgeR", { 0.49, 0.86, 0.17 }, { 0.07, 0.3, 0.05 }, "glow"),
}
pair(fire, "HornLow", { 0.2, 0.98, 0.02 }, { 0.2, 0.085, 0.085 }, "dark", nil, { 0, 0, 20 })
pair(fire, "HornHigh", { 0.31, 1.1, 0.02 }, { 0.07, 0.22, 0.07 }, "shine", nil, { 0, 0, 8 })
pair(fire, "FireWing", { 0.46, 0.94, -0.2 }, { 0.2, 0.68, 0.05 }, "tint1", "egg", { 0, 0, -42 }, 0.07)
pair(fire, "FireWingLow", { 0.48, 0.62, -0.19 }, { 0.16, 0.54, 0.05 }, "tint2", "egg", { 0, 0, -74 }, 0.09)

-- 수정: 어깨가 집채만 하다. 어깨와 이마에서 자란 큰 결정과 넓적한 수정 칼
local crystal: { Spec } = {
	one("CrystalHorn", { 0, 1.1, 0.06 }, { 0.07, 0.26, 0.07 }, "glow", nil, { 12, 45, 0 }),
	one("CrystalHilt", { 0.38, 0.36, 0.17 }, { 0.16, 0.04, 0.05 }, "dark"),
	one("CrystalSword", { 0.38, 0.72, 0.17 }, { 0.1, 0.72, 0.1 }, "tint5", nil, { 0, 45, 0 }),
}
pair(crystal, "CrystalBig", { 0.3, 0.9, -0.05 }, { 0.15, 0.42, 0.15 }, "shine", nil, { 0, 45, -20 })
pair(crystal, "CrystalMid", { 0.41, 0.78, -0.04 }, { 0.11, 0.28, 0.11 }, "glow", nil, { 0, 45, -50 })
pair(crystal, "CrystalIn", { 0.19, 0.98, -0.13 }, { 0.09, 0.3, 0.09 }, "glow", nil, { 0, 45, -8 })

-- 황금: 가장 우람하다. 머리 뒤의 둥근 해와 빛살, 커다란 망치
local gold: { Spec } = {
	one("SunDisc", { 0, 0.88, -0.16 }, { 0.84, 0.84, 0.04 }, "glow", "rodZ"),
	one("SunCore", { 0, 0.88, -0.14 }, { 0.7, 0.7, 0.04 }, "tint1", "rodZ"),
	one("RayTop", { 0, 1.34, -0.16 }, { 0.09, 0.17, 0.04 }, "glow"),
	one("HammerPole", { 0.39, 0.48, 0.17 }, { 0.045, 0.78, 0.045 }, "dark"),
	one("HammerHead", { 0.39, 0.88, 0.17 }, { 0.2, 0.2, 0.34 }, "shine"),
	one("HammerBand", { 0.39, 0.88, 0.17 }, { 0.215, 0.215, 0.07 }, "glow"),
}
pair(gold, "RayA", { 0.33, 1.21, -0.16 }, { 0.09, 0.17, 0.04 }, "glow", nil, { 0, 0, -45 })
pair(gold, "RayB", { 0.48, 0.88, -0.16 }, { 0.09, 0.17, 0.04 }, "glow", nil, { 0, 0, -90 })

-- 무지개: 가볍고 날씬하다. 네 장의 나비 날개와 더듬이, 별 지팡이
local rainbow: { Spec } = {
	one("WandPole", { 0.36, 0.5, 0.17 }, { 0.028, 0.7, 0.028 }, "white"),
	one("WandStarA", { 0.36, 0.94, 0.17 }, { 0.16, 0.16, 0.05 }, "tint3"),
	one("WandStarB", { 0.36, 0.94, 0.17 }, { 0.16, 0.16, 0.06 }, "tint3", nil, { 0, 0, 45 }),
}
pair(rainbow, "Feeler", { 0.11, 1.12, 0.02 }, { 0.022, 0.3, 0.022 }, "white", nil, { 0, 0, -22 }, 0.06)
pair(rainbow, "Butterfly", { 0.42, 0.95, -0.2 }, { 0.62, 0.42, 0.035 }, "tint5", "egg", { 0, 0, 34 }, 0.05)
pair(rainbow, "ButterflyLow", { 0.38, 0.52, -0.19 }, { 0.46, 0.32, 0.035 }, "tint1", "egg", { 0, 0, -30 }, 0.07)

-- 은하: 크고 그늘졌다. 초승달 뿔, 박쥐처럼 접힌 어두운 날개, 별빛 낫
local galaxy: { Spec } = {
	-- 날은 바깥으로 굽는다. 얼굴 앞을 지나지 않는다.
	one("ScythePole", { 0.4, 0.6, 0.17 }, { 0.036, 1.1, 0.036 }, "shine"),
	one("ScytheBlade", { 0.49, 1.13, 0.17 }, { 0.26, 0.085, 0.04 }, "glow", nil, { 0, 0, -16 }),
	one("ScytheTip", { 0.645, 1.03, 0.17 }, { 0.17, 0.06, 0.04 }, "glow", nil, { 0, 0, -50 }),
}
pair(galaxy, "MoonHornLow", { 0.17, 1.02, 0 }, { 0.075, 0.2, 0.075 }, "shine", nil, { 0, 0, -48 })
pair(galaxy, "MoonHornHigh", { 0.225, 1.15, 0 }, { 0.055, 0.17, 0.055 }, "shine", nil, { 0, 0, 14 })
pair(galaxy, "NightWing", { 0.44, 0.9, -0.2 }, { 0.2, 0.86, 0.04 }, "tint6", "egg", { 0, 0, -32 }, 0.03)

-- Theme.finishes 의 차례: 얼음, 불, 수정, 황금, 무지개, 은하
BossGarb.All = {
	{ wide = 0.9, tall = 1.06, specs = ice },
	{ wide = 1.14, tall = 0.97, specs = fire },
	{ wide = 1.04, tall = 0.98, specs = crystal },
	{ wide = 1.2, tall = 1, specs = gold },
	{ wide = 0.84, tall = 1, specs = rainbow },
	{ wide = 1, tall = 1.08, specs = galaxy },
} :: { Garb }

-- 얼굴 여섯. 치수는 머리 가운데가 (0, 0, 0)이고 앞이 +z 다. 몸통마다 머리의 자리와 크기에 맞춰 놓는다(HEADS).
-- 이름이 Brow, Eye, Jaw 로 시작하면 살아 움직인다(BossBuilder).

-- 1. 고드름 턱: 길고 여윈 얼굴, 실처럼 가는 눈, 턱에 매달린 고드름
local icicle: { Spec } = {
	one("Skull", { 0, 0.02, 0 }, { 0.2, 0.28, 0.2 }, "body"),
	one("Bridge", { 0, -0.01, 0.11 }, { 0.03, 0.13, 0.04 }, "shine"),
	one("JawMid", { 0, -0.2, 0.09 }, { 0.055, 0.26, 0.055 }, "shine", nil, { 0, 45, 0 }),
}
pair(icicle, "Eye", { 0.056, 0.035, 0.104 }, { 0.085, 0.016, 0.014 }, "eye", nil, { 0, 0, 10 })
pair(icicle, "Brow", { 0.06, 0.075, 0.11 }, { 0.13, 0.035, 0.05 }, "shine", nil, { 0, 0, 16 })
pair(icicle, "JawIn", { 0.045, -0.165, 0.09 }, { 0.045, 0.18, 0.045 }, "glow", nil, { 0, 45, 0 })
pair(icicle, "JawOut", { 0.085, -0.135, 0.08 }, { 0.04, 0.12, 0.04 }, "shine", nil, { 0, 45, 0 })

-- 2. 불 뿜는 입: 넓적한 머리, 벌어진 아래턱에서 새는 불, 위로 솟은 송곳니
local maw: { Spec } = {
	one("Skull", { 0, 0.045, 0 }, { 0.3, 0.17, 0.22 }, "dark"),
	one("Mouth", { 0, -0.055, 0.02 }, { 0.26, 0.07, 0.19 }, "glow"),
	one("JawLow", { 0, -0.115, 0.045 }, { 0.3, 0.07, 0.25 }, "dark"),
	one("Breath", { 0, -0.06, 0.17 }, { 0.12, 0.06, 0.16 }, "glow", "egg", nil, 0.12),
	one("Snout", { 0, 0.005, 0.125 }, { 0.11, 0.045, 0.05 }, "body"),
}
pair(maw, "Eye", { 0.075, 0.06, 0.114 }, { 0.08, 0.04, 0.014 }, "eye", nil, { 0, 0, 26 })
pair(maw, "Brow", { 0.08, 0.108, 0.12 }, { 0.16, 0.05, 0.06 }, "body", nil, { 0, 0, 22 })
pair(maw, "JawFang", { 0.105, -0.045, 0.165 }, { 0.036, 0.12, 0.036 }, "white", nil, { 0, 45, 0 })

-- 3. 외눈 수정: 머리가 통째로 깎은 수정이고, 한가운데에 큰 눈 하나
local cyclops: { Spec } = {
	one("Skull", { 0, 0.02, 0 }, { 0.19, 0.27, 0.19 }, "shine", nil, { 0, 45, 0 }),
	one("FacetTop", { 0, 0.14, 0 }, { 0.14, 0.14, 0.14 }, "body", nil, { 45, 0, 45 }),
	one("FacetLow", { 0, -0.11, 0.01 }, { 0.13, 0.13, 0.13 }, "body", nil, { 45, 0, 45 }),
	one("Socket", { 0, 0.02, 0.1 }, { 0.17, 0.17, 0.08 }, "ink", "egg"),
	one("Eye", { 0, 0.02, 0.13 }, { 0.12, 0.12, 0.05 }, "eye", "egg"),
	one("Pupil", { 0, 0.02, 0.157 }, { 0.03, 0.085, 0.014 }, "ink"),
}
pair(cyclops, "Facet", { 0.12, 0, -0.01 }, { 0.09, 0.17, 0.09 }, "glow", nil, { 0, 45, 14 })

-- 4. 웃는 가면: 둥글고 반질반질한 가면. 눈도 입도 웃고 있다. 여섯 가운데 이 얼굴만 관을 쓴다
local mask: { Spec } = {
	one("Skull", { 0, 0, -0.01 }, { 0.26, 0.28, 0.2 }, "body", "egg"),
	one("Mask", { 0, 0, 0.085 }, { 0.3, 0.31, 0.05 }, "shine", "rodZ"),
	one("JawSmile", { 0, -0.095, 0.118 }, { 0.1, 0.028, 0.016 }, "ink"),
	one("Crown", { 0, 0.16, 0.01 }, { 0.24, 0.05, 0.22 }, "gold", "rodY"),
	one("CrownTop", { 0, 0.225, 0.08 }, { 0.05, 0.13, 0.04 }, "gold"),
}
pair(mask, "EyeIn", { 0.05, 0.035, 0.118 }, { 0.05, 0.022, 0.016 }, "ink", nil, { 0, 0, 38 })
pair(mask, "EyeOut", { 0.087, 0.035, 0.118 }, { 0.05, 0.022, 0.016 }, "ink", nil, { 0, 0, -38 })
pair(mask, "JawCorner", { 0.073, -0.072, 0.118 }, { 0.07, 0.028, 0.016 }, "ink", nil, { 0, 0, 42 })
pair(mask, "Cheek", { 0.108, -0.028, 0.113 }, { 0.045, 0.045, 0.014 }, "tint1", "rodZ")
pair(mask, "CrownSide", { 0.09, 0.215, 0.05 }, { 0.045, 0.1, 0.04 }, "gold")

-- 5. 큰 눈: 하얗고 둥근 얼굴의 절반이 눈이다. 작은 입
local wideEyed: { Spec } = {
	one("Skull", { 0, 0.01, 0 }, { 0.32, 0.29, 0.24 }, "white", "egg"),
	one("JawMouth", { 0, -0.085, 0.112 }, { 0.045, 0.035, 0.02 }, "ink", "egg"),
	one("Tuft", { 0, 0.16, 0.01 }, { 0.07, 0.1, 0.07 }, "glow", "egg"),
}
pair(wideEyed, "Eye", { 0.075, 0.015, 0.095 }, { 0.115, 0.15, 0.06 }, "ink", "egg")
pair(wideEyed, "Iris", { 0.072, -0.002, 0.118 }, { 0.075, 0.095, 0.03 }, "tint5", "egg")
pair(wideEyed, "Glint", { 0.053, 0.045, 0.138 }, { 0.032, 0.038, 0.012 }, "eye", "egg")
pair(wideEyed, "Blush", { 0.123, -0.065, 0.075 }, { 0.05, 0.03, 0.03 }, "tint1", "egg")

-- 6. 얼굴 없는 두건: 두건 속은 캄캄하고 별만 떠 있다
local void: { Spec } = {
	one("Cowl", { 0, 0.02, -0.02 }, { 0.33, 0.37, 0.27 }, "dark", "egg"),
	one("CowlTip", { 0, 0.2, -0.05 }, { 0.12, 0.2, 0.12 }, "dark", "egg", { -28, 0, 0 }),
	one("Void", { 0, 0, 0.065 }, { 0.23, 0.27, 0.13 }, "ink", "egg"),
	one("EyeStarA", { -0.045, 0.05, 0.128 }, { 0.034, 0.034, 0.014 }, "eye", nil, { 0, 0, 45 }),
	one("EyeStarB", { 0.06, 0.02, 0.122 }, { 0.022, 0.022, 0.014 }, "eye", nil, { 0, 0, 45 }),
	one("EyeStarC", { 0.01, -0.03, 0.133 }, { 0.044, 0.044, 0.014 }, "glow", nil, { 0, 0, 45 }),
	one("EyeStarD", { -0.055, -0.05, 0.122 }, { 0.02, 0.02, 0.014 }, "eye", nil, { 0, 0, 45 }),
	one("EyeStarE", { 0.035, -0.085, 0.112 }, { 0.024, 0.024, 0.014 }, "eye", nil, { 0, 0, 45 }),
}

BossGarb.Faces = { icicle, maw, cyclops, mask, wideEyed, void } :: { { Spec } }

-- 몸통마다 머리가 놓이는 자리: 높이, 앞뒤, 크기
local HEADS: { [number]: { number } } = {
	[5] = { 0.855, 0.02, 1.05 },
	[6] = { 0.875, 0, 1.05 },
	[7] = { 0.68, 0.11, 1.35 },
	[8] = { 0.87, 0.01, 1.05 },
	[9] = { 0.86, 0.03, 1.05 },
	[10] = { 0.87, 0, 1.05 },
}

-- 그 재질과 몸통의 얼굴(1~6). 왕의 몸(5)은 재질과 같은 차례이고, 몸통이 하나 바뀔 때마다 하나씩 밀린다.
function BossGarb.faceOf(finish: number, body: number): number
	return (finish - 1 + body - 5) % #BossGarb.Faces + 1
end

-- 그 몸통의 머리 자리에 놓은 얼굴.
function BossGarb.head(finish: number, body: number): { Spec }
	local place = HEADS[body]
	local out: { Spec } = {}
	if not place then
		return out
	end
	local k = place[3]
	for _, spec in BossGarb.Faces[BossGarb.faceOf(finish, body)] do
		local copy = table.clone(spec)
		copy.p = { spec.p[1] * k, place[1] + spec.p[2] * k, place[2] + spec.p[3] * k }
		copy.s = { spec.s[1] * k, spec.s[2] * k, spec.s[3] * k }
		table.insert(out, copy)
	end
	return out
end

-- 새 무기와 새 머리를 가지므로 빼는 것. 몸통 번호마다 이름의 앞글자로 고른다.
local DROP: { [number]: { string } } = {
	[5] = { "Blade", "Hilt", "Grip", "Head", "Nose", "Jaw", "Crown", "Eye", "Brow", "Horn", "Collar" },
	[6] = { "Signal", "Head", "Cap", "Eye", "Brow", "Beard" },
	[7] = { "Trident", "Prong", "Face", "Eye", "Pupil", "Brow", "Crown", "Coral" },
	[8] = { "Bolt", "Head", "Beard", "Hair", "Eye", "Brow", "Horn" },
	[9] = { "Head", "Jaw", "Flame", "Eye", "Brow" },
	[10] = { "StaffPole", "Moon", "Hood", "Face", "Eye", "Brow" },
}

function BossGarb.drops(body: number, name: string): boolean
	local heads: { string } = DROP[body] or {}
	for _, head in heads do
		if string.sub(name, 1, #head) == head then
			return true
		end
	end
	return false
end

return BossGarb
