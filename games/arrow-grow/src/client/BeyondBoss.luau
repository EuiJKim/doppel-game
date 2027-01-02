--!strict
-- 달 너머(11~20번)의 보스 열: 몸, 갑옷 자리, 버릇, 나오는 모습, 쓰러지는 모습.
-- 왕의 몸을 벗어나 윤곽부터 다르다. 치수는 모두 보스 키(H)에 대한 비율이고, +Z(플레이어 쪽)를 본다.
-- 조립은 BossBuilder 가 하고, 움직임은 StageView 가 BossCast 를 거쳐 부른다.

local BeyondBoss = {}

BeyondBoss.FIRST = 11

-- 조각 하나의 제 움직임.
--   "sway"  (x, y)를 축으로 좌우로 까딱인다. amount 는 도
--   "lift"  위아래로 오르내린다. amount 는 H
--   "slide" 좌우로 물결친다. amount 는 H
--   "whirl" 몸의 세로축을 돈다. amount 는 쓰지 않는다. tilt(도)가 있으면 그만큼 옆으로 기운 축을 돈다(축은 높이 y 를 지난다)
export type Move = { kind: string, x: number, y: number, amount: number, rate: number, phase: number, tilt: number? }

-- 조각 하나: 이름, 가운데 위치(x, y, z), 크기(x, y, z), 색 종류. 색 종류와 모양은 BossBuilder 에 적었다.
-- 이름이 Brow, Eye, Jaw 로 시작하면 얼굴로 움직인다: 눈썹은 찌푸리고 치켜뜨며, 눈은 지치면 흐려지고, 턱은 맞으면 벌어진다.
export type Spec = {
	n: string,
	p: { number },
	s: { number },
	c: string,
	shape: string?,
	r: { number }?, -- 기울기(도)
	wave: number?, -- 살아 움직이는 정도(라디안)
	orbit: boolean?, -- 천천히 둘레를 돈다(별지기의 별, 수정 거인의 조각)
	move: Move?, -- 제 움직임
	side: number?, -- 얼굴의 왼쪽(-1), 오른쪽(1). 없으면 자리로 안다
}

local function one(n: string, p: { number }, s: { number }, c: string, shape: string?, r: { number }?, wave: number?): Spec
	return { n = n, p = p, s = s, c = c, shape = shape, r = r, wave = wave }
end

local function pair(out: { Spec }, n: string, p: { number }, s: { number }, c: string, shape: string?, r: { number }?, wave: number?)
	table.insert(out, one(n .. "L", { -p[1], p[2], p[3] }, s, c, shape, r and { r[1], -r[2], -r[3] }, wave))
	table.insert(out, one(n .. "R", p, s, c, shape, r, wave))
end

local function moving(spec: Spec, kind: string, amount: number, rate: number, phase: number, x: number?, y: number?): Spec
	spec.move = { kind = kind, x = x or 0, y = y or 0, amount = amount, rate = rate, phase = phase }
	return spec
end

-- 눈 한 쌍: 흰자, 눈동자, 눈썹. 멀리서도 표정이 읽히게 크게 그린다.
local function eyes(out: { Spec }, x: number, y: number, z: number, size: number, brow: string, tilt: number, white: string?)
	pair(out, "White", { x, y, z }, { size, size * 1.15, size * 0.5 }, white or "cream", "egg")
	pair(out, "Eye", { x * 0.9, y - size * 0.06, z + size * 0.2 }, { size * 0.5, size * 0.62, size * 0.24 }, "eye", "egg")
	pair(out, "Brow", { x, y + size * 0.72, z + size * 0.16 }, { size * 1.25, size * 0.26, size * 0.3 }, brow, nil, { 0, 0, tilt })
end

-- 11. 똑딱 대장: 세모난 메트로놈. 바늘이 까딱이고, 아래에 건반 허리띠
local TICK: { Spec } = {
	one("Foot", { 0, 0.1, 0 }, { 0.62, 0.07, 0.36 }, "silk"),
	one("Low", { 0, 0.25, 0 }, { 0.5, 0.25, 0.28 }, "body"),
	one("Middle", { 0, 0.47, 0 }, { 0.4, 0.24, 0.25 }, "body"),
	one("High", { 0, 0.69, 0 }, { 0.29, 0.24, 0.21 }, "body"),
	one("Top", { 0, 0.86, 0 }, { 0.2, 0.12, 0.17 }, "body"),
	one("Cap", { 0, 0.94, 0 }, { 0.25, 0.05, 0.22 }, "gold"),
	one("Dial", { 0, 0.72, 0.112 }, { 0.15, 0.3, 0.012 }, "ivory"),
	one("Keys", { 0, 0.2, 0.15 }, { 0.48, 0.13, 0.03 }, "ivory"),
	one("KeyA", { -0.15, 0.225, 0.168 }, { 0.05, 0.08, 0.02 }, "ink"),
	one("KeyB", { -0.05, 0.225, 0.168 }, { 0.05, 0.08, 0.02 }, "ink"),
	one("KeyC", { 0.05, 0.225, 0.168 }, { 0.05, 0.08, 0.02 }, "ink"),
	one("KeyD", { 0.15, 0.225, 0.168 }, { 0.05, 0.08, 0.02 }, "ink"),
	moving(one("Needle", { 0, 0.88, 0.155 }, { 0.026, 0.62, 0.026 }, "steel"), "sway", 24, 3.2, 0, 0, 0.58),
	moving(one("Weight", { 0, 1, 0.16 }, { 0.13, 0.1, 0.06 }, "cherry"), "sway", 24, 3.2, 0, 0, 0.58),
	one("Knob", { 0, 0.58, 0.15 }, { 0.06, 0.06, 0.05 }, "gold", "rodZ"),
	one("Baton", { 0.43, 0.5, 0.17 }, { 0.022, 0.4, 0.022 }, "white", nil, { 20, 0, -12 }),
}
pair(TICK, "Board", { 0.215, 0.51, 0 }, { 0.045, 0.84, 0.33 }, "dark", nil, { 0, 0, 11 })
pair(TICK, "Shoe", { 0.18, 0.035, 0.06 }, { 0.17, 0.09, 0.26 }, "gold", "egg")
pair(TICK, "Arm", { 0.33, 0.45, 0.06 }, { 0.055, 0.28, 0.055 }, "silk", "rodY", { 0, 0, 24 })
pair(TICK, "Glove", { 0.39, 0.32, 0.1 }, { 0.12, 0.12, 0.12 }, "white", "ball")
eyes(TICK, 0.088, 0.44, 0.13, 0.11, "silk", 14)
pair(TICK, "Beard", { 0.07, 0.335, 0.15 }, { 0.15, 0.055, 0.05 }, "silk", "egg", { 0, 0, -16 })

-- 12. 푸딩 대왕: 낮고 둥글다. 캐러멜을 뒤집어쓰고 크림과 체리를 얹었다
local PUDDING: { Spec } = {
	one("Plate", { 0, 0.03, 0 }, { 0.98, 0.07, 0.66 }, "white", "egg"),
	one("Bottom", { 0, 0.22, 0 }, { 0.84, 0.44, 0.52 }, "body", "egg", nil, 0.02),
	one("Body", { 0, 0.4, 0 }, { 0.72, 0.52, 0.46 }, "body", "egg", nil, 0.025),
	one("Caramel", { 0, 0.56, 0 }, { 0.62, 0.3, 0.42 }, "caramel", "egg", nil, 0.03),
	one("Cream", { 0, 0.72, 0 }, { 0.38, 0.16, 0.3 }, "cream", "egg", nil, 0.04),
	one("CreamTop", { 0, 0.81, 0 }, { 0.24, 0.14, 0.2 }, "cream", "egg", nil, 0.05),
	one("Cherry", { 0, 0.92, 0 }, { 0.16, 0.16, 0.16 }, "cherry", "ball", nil, 0.06),
	one("CherryStem", { 0.03, 1.04, 0 }, { 0.018, 0.14, 0.018 }, "leaf", nil, { 0, 0, -18 }, 0.08),
	one("JawMouth", { 0, 0.245, 0.235 }, { 0.17, 0.085, 0.05 }, "ink", "egg"),
	one("JawTongue", { 0, 0.225, 0.25 }, { 0.1, 0.045, 0.04 }, "blush", "egg"),
	one("SpoonPole", { 0.43, 0.42, 0.14 }, { 0.03, 0.5, 0.03 }, "steel", nil, { 0, 0, -8 }),
	one("SpoonBowl", { 0.46, 0.72, 0.14 }, { 0.15, 0.2, 0.05 }, "steel", "egg", { 0, 0, -8 }),
	one("DripA", { -0.22, 0.44, 0.17 }, { 0.09, 0.2, 0.07 }, "caramel", "egg", nil, 0.03),
	one("DripB", { 0.24, 0.42, 0.165 }, { 0.08, 0.24, 0.07 }, "caramel", "egg", nil, 0.03),
	one("DripC", { 0.02, 0.49, 0.2 }, { 0.09, 0.14, 0.07 }, "caramel", "egg", nil, 0.03),
}
pair(PUDDING, "Arm", { 0.39, 0.27, 0.1 }, { 0.15, 0.13, 0.15 }, "body", "egg")
pair(PUDDING, "Blush", { 0.235, 0.27, 0.19 }, { 0.1, 0.06, 0.04 }, "blush", "egg")
pair(PUDDING, "Puff", { 0.2, 0.68, 0.06 }, { 0.15, 0.13, 0.15 }, "cream", "egg", nil, 0.04)
eyes(PUDDING, 0.125, 0.355, 0.205, 0.13, "caramel", 10)

-- 13. 회전목마 쌍둥이: 장대에 꿰인 목마 둘. 하나가 오르면 하나가 내린다
local HORSE_LIFT, HORSE_RATE = 0.055, 2.6 -- 오르내리는 높이(H)와 빠르기
local HORSES: { Spec } = {
	one("Stage", { 0, 0.04, 0 }, { 0.98, 0.08, 0.46 }, "accent"),
	one("StageTop", { 0, 0.09, 0 }, { 0.92, 0.03, 0.4 }, "gold"),
}
for index, side in { -1, 1 } do
	local x = side * 0.245
	local mane = if side < 0 then "rose" else "sky"
	local phase = if side < 0 then 0 else math.pi
	local function put(n: string, p: { number }, s: { number }, c: string, shape: string?, r: { number }?): Spec
		local spec = moving(one(n .. index, { x + p[1], p[2], p[3] }, s, c, shape, r), "lift", HORSE_LIFT, HORSE_RATE, phase)
		spec.side = if p[1] < 0 then -1 else 1
		table.insert(HORSES, spec)
		return spec
	end
	local pole = put("Pole", { 0, 0.62, -0.06 }, { 0.035, 1.08, 0.035 }, "gold", "rodY")
	pole.move = nil
	local knob = put("Knob", { 0, 1.17, -0.06 }, { 0.11, 0.11, 0.11 }, mane, "ball")
	knob.move = nil
	put("Body", { 0, 0.46, -0.05 }, { 0.25, 0.27, 0.42 }, "body", "egg")
	put("Saddle", { 0, 0.55, -0.06 }, { 0.24, 0.14, 0.2 }, mane, "egg")
	put("Neck", { 0, 0.62, 0.1 }, { 0.14, 0.32, 0.16 }, "body", "egg", { 18, 0, 0 })
	put("Head", { 0, 0.79, 0.16 }, { 0.21, 0.21, 0.22 }, "body", "egg")
	put("JawSnout", { 0, 0.71, 0.25 }, { 0.15, 0.13, 0.17 }, "blush", "egg")
	put("Mane", { 0, 0.91, 0.1 }, { 0.1, 0.17, 0.17 }, mane, "egg")
	put("Lock", { 0, 0.72, 0 }, { 0.12, 0.34, 0.1 }, mane, "egg", { 18, 0, 0 })
	for _, ear in { -1, 1 } do
		put("Ear" .. ear, { ear * 0.075, 0.92, 0.14 }, { 0.05, 0.12, 0.04 }, "body", "egg", { 0, 0, -ear * 16 })
		put("Eye" .. ear, { ear * 0.062, 0.81, 0.256 }, { 0.052, 0.07, 0.03 }, "eye", "egg")
		put("Brow" .. ear, { ear * 0.066, 0.87, 0.25 }, { 0.075, 0.022, 0.03 }, mane, nil, { 0, 0, ear * 16 })
		put("Leg" .. ear, { ear * 0.07, 0.29, 0.06 }, { 0.065, 0.24, 0.075 }, "body", nil, { -24 * ear, 0, 0 })
		put("Hoof" .. ear, { ear * 0.07, 0.18, 0.06 - ear * -0.05 }, { 0.08, 0.06, 0.1 }, mane)
	end
end

-- 14. 서리 매머드: 네 다리와 긴 코, 휜 엄니. 붉은 목도리를 둘렀다
local MAMMOTH: { Spec } = {
	one("Body", { 0, 0.54, -0.08 }, { 0.64, 0.52, 0.48 }, "fur", "egg"),
	one("Hump", { 0, 0.77, -0.12 }, { 0.4, 0.3, 0.34 }, "body", "egg"),
	one("Head", { 0, 0.74, 0.13 }, { 0.38, 0.38, 0.3 }, "fur", "egg"),
	one("Tuft", { 0, 0.95, 0.12 }, { 0.22, 0.17, 0.18 }, "body", "egg", nil, 0.05),
	one("Scarf", { 0, 0.52, 0.12 }, { 0.48, 0.1, 0.32 }, "scarf", "egg"),
	one("ScarfTail", { 0.17, 0.4, 0.24 }, { 0.09, 0.22, 0.03 }, "scarf", nil, { 0, 0, 10 }, 0.06),
	one("TrunkA", { 0, 0.64, 0.27 }, { 0.14, 0.18, 0.14 }, "fur", "egg"),
	one("TrunkB", { 0, 0.52, 0.31 }, { 0.12, 0.17, 0.12 }, "body", "egg", nil, 0.04),
	one("TrunkC", { 0, 0.4, 0.33 }, { 0.105, 0.17, 0.105 }, "fur", "egg", nil, 0.06),
	one("TrunkD", { 0, 0.28, 0.35 }, { 0.09, 0.16, 0.09 }, "body", "egg", nil, 0.08),
	one("TrunkTip", { 0, 0.2, 0.39 }, { 0.08, 0.08, 0.13 }, "fur", "egg", nil, 0.1),
	one("Fringe", { 0, 0.36, 0 }, { 0.6, 0.2, 0.46 }, "body", "egg"),
}
pair(MAMMOTH, "Ear", { 0.27, 0.74, 0.06 }, { 0.22, 0.3, 0.07 }, "body", "egg", { 0, -20, -12 }, 0.05)
pair(MAMMOTH, "TuskA", { 0.17, 0.55, 0.29 }, { 0.08, 0.24, 0.08 }, "ivory", "egg", { -20, 0, 20 })
pair(MAMMOTH, "TuskB", { 0.205, 0.39, 0.36 }, { 0.07, 0.2, 0.07 }, "ivory", "egg", { -28, 0, -6 })
pair(MAMMOTH, "TuskC", { 0.145, 0.295, 0.42 }, { 0.055, 0.17, 0.055 }, "ivory", "egg", { 0, 0, -66 })
pair(MAMMOTH, "LegFront", { 0.2, 0.18, 0.12 }, { 0.18, 0.34, 0.18 }, "fur", "rodY")
pair(MAMMOTH, "LegBack", { 0.23, 0.18, -0.18 }, { 0.18, 0.34, 0.18 }, "body", "rodY")
pair(MAMMOTH, "Toes", { 0.2, 0.035, 0.15 }, { 0.2, 0.07, 0.2 }, "ivory", "egg")
eyes(MAMMOTH, 0.105, 0.78, 0.245, 0.085, "body", 12)

-- 15. 황금 풍뎅이: 옆으로 퍼진 여섯 다리, 갈라진 등딱지, 큰 뿔. 머리 위에 해를 받들었다
local SCARAB: { Spec } = {
	one("Belly", { 0, 0.36, -0.02 }, { 0.56, 0.4, 0.42 }, "teal", "egg"),
	one("Seam", { 0, 0.6, -0.02 }, { 0.03, 0.3, 0.4 }, "teal", "egg"),
	one("Chest", { 0, 0.43, 0.13 }, { 0.46, 0.34, 0.24 }, "body", "egg"),
	one("Head", { 0, 0.41, 0.235 }, { 0.3, 0.22, 0.18 }, "teal", "egg"),
	one("Horn", { 0, 0.62, 0.27 }, { 0.07, 0.34, 0.07 }, "gold", "egg", { 12, 0, 0 }),
	one("JawMouth", { 0, 0.335, 0.31 }, { 0.12, 0.04, 0.03 }, "ink", "egg"),
	one("SunBall", { 0, 0.97, 0.16 }, { 0.25, 0.25, 0.25 }, "star", "ball", nil, 0.02),
	one("SunRing", { 0, 0.97, 0.14 }, { 0.34, 0.34, 0.03 }, "cherry", "rodZ"),
}
pair(SCARAB, "Shell", { 0.15, 0.54, -0.06 }, { 0.36, 0.48, 0.48 }, "body", "egg", { 0, 0, -10 })
pair(SCARAB, "HornTip", { 0.07, 0.81, 0.3 }, { 0.055, 0.19, 0.055 }, "gold", "egg", { 0, 0, -34 })
pair(SCARAB, "Jewel", { 0.17, 0.66, 0.14 }, { 0.05, 0.11, 0.05 }, "cherry", "egg", { 0, 0, -24 })
for index, leg in { { 0.62, 0.16, 0.12 }, { 0.46, 0.04, 0.06 }, { 0.3, -0.14, 0 } } do
	local y, z, far = leg[1], leg[2], leg[3]
	pair(SCARAB, "Thigh" .. index, { 0.33, y * 0.62, z }, { 0.2, 0.065, 0.065 }, "teal", "egg", { 0, 0, 34 - index * 10 })
	pair(SCARAB, "Shin" .. index, { 0.42 + far * 0.1, y * 0.36, z }, { 0.05, y * 0.66, 0.05 }, "gold", "egg", { 0, 0, 10 })
end
eyes(SCARAB, 0.085, 0.43, 0.3, 0.085, "gold", 16)

-- 16. 왕눈이 운석: 떠 있는 바위에 큰 눈. 두 주먹도 따로 떠 있고 작은 돌이 둘레를 돈다
local ROCKY: { Spec } = {
	one("Core", { 0, 0.66, 0 }, { 0.5, 0.48, 0.42 }, "body", "egg"),
	one("LumpA", { -0.15, 0.83, -0.07 }, { 0.26, 0.24, 0.28 }, "rock", nil, { 20, 30, 24 }),
	one("LumpB", { 0.17, 0.82, -0.08 }, { 0.22, 0.24, 0.26 }, "body", nil, { 14, 40, -30 }),
	one("LumpC", { 0.02, 0.43, -0.03 }, { 0.32, 0.2, 0.28 }, "rock", nil, { 10, 45, 8 }),
	one("LumpD", { -0.21, 0.58, -0.03 }, { 0.2, 0.24, 0.26 }, "body", nil, { 30, 20, 40 }),
	one("LumpE", { 0.22, 0.6, -0.03 }, { 0.2, 0.22, 0.24 }, "rock", nil, { 24, 60, 20 }),
	one("FireA", { 0, 0.3, -0.02 }, { 0.3, 0.34, 0.24 }, "flame", "egg", nil, 0.07),
	one("FireB", { 0, 0.16, -0.02 }, { 0.15, 0.3, 0.13 }, "flame", "egg", nil, 0.12),
	one("JawMouth", { 0, 0.525, 0.185 }, { 0.17, 0.05, 0.05 }, "ink", "egg"),
	one("Crack", { -0.19, 0.72, 0.13 }, { 0.022, 0.2, 0.05 }, "hot", nil, { 0, 0, 30 }),
	one("CrackB", { 0.21, 0.66, 0.12 }, { 0.022, 0.16, 0.05 }, "hot", nil, { 0, 0, -36 }),
}
pair(ROCKY, "Horn", { 0.19, 1, 0 }, { 0.09, 0.24, 0.09 }, "flame", "egg", { 0, 0, -24 }, 0.05)
for _, side in { -1, 1 } do
	local phase = if side < 0 then 0 else 1.6
	table.insert(
		ROCKY,
		moving(
			one("Fist" .. side, { side * 0.4, 0.42, 0.14 }, { 0.19, 0.18, 0.2 }, "body", nil, { 20, 30 * side, 14 }),
			"lift",
			0.045,
			2.2,
			phase
		)
	)
	table.insert(
		ROCKY,
		moving(
			one("Knuckle" .. side, { side * 0.4, 0.43, 0.24 }, { 0.15, 0.05, 0.05 }, "hot", nil, { 0, 0, 8 * side }),
			"lift",
			0.045,
			2.2,
			phase
		)
	)
end
for n = 1, 6 do
	local a = n / 6 * math.pi * 2
	table.insert(
		ROCKY,
		moving(
			one(
				"Pebble" .. n,
				{ math.cos(a) * 0.43, 0.84 + (n % 2) * 0.1, math.sin(a) * 0.3 },
				{ 0.07, 0.07, 0.08 },
				if n % 2 == 0 then "rock" else "hot",
				nil,
				{ 30, 40, 20 }
			),
			"whirl",
			0,
			0.9,
			0
		)
	)
end
eyes(ROCKY, 0.105, 0.68, 0.19, 0.17, "rock", 12, "glint")

-- 17. 팽이 대왕: 한 점으로 서서 돈다. 넓은 고리를 두르고 손잡이에 왕관
local RING_Y, RING_TILT = 0.49, 6 -- 고리의 높이(H)와 기울기(도)
local TOP: { Spec } = {
	one("Tip", { 0, 0.07, 0 }, { 0.06, 0.14, 0.06 }, "steel", "rodY"),
	one("ConeA", { 0, 0.17, 0 }, { 0.16, 0.09, 0.16 }, "gold", "rodY"),
	one("ConeB", { 0, 0.25, 0 }, { 0.3, 0.09, 0.3 }, "body", "rodY"),
	one("ConeC", { 0, 0.33, 0 }, { 0.44, 0.09, 0.44 }, "cream", "rodY"),
	one("ConeD", { 0, 0.41, 0 }, { 0.54, 0.09, 0.54 }, "body", "rodY"),
	one("Waist", { 0, 0.48, 0 }, { 0.6, 0.07, 0.6 }, "accent", "rodY"),
	one("Ring", { 0, RING_Y, 0 }, { 0.98, 0.045, 0.84 }, "sun", "egg", { 0, 0, RING_TILT }),
	one("RingIn", { 0, RING_Y, 0 }, { 0.84, 0.06, 0.72 }, "accent", "egg", { 0, 0, RING_TILT }),
	one("Dome", { 0, 0.56, 0 }, { 0.58, 0.46, 0.5 }, "body", "egg"),
	one("Stripe", { 0, 0.72, 0 }, { 0.45, 0.06, 0.38 }, "cream", "egg"),
	one("Crest", { 0, 0.79, 0 }, { 0.3, 0.1, 0.28 }, "accent", "egg"),
	one("Stick", { 0, 0.92, 0 }, { 0.08, 0.2, 0.08 }, "gold", "rodY"),
	one("Crown", { 0, 1.02, 0 }, { 0.2, 0.06, 0.2 }, "gold", "rodY"),
	one("CrownGem", { 0, 1.11, 0 }, { 0.11, 0.11, 0.11 }, "cherry", "ball"),
	one("JawMouth", { 0, 0.535, 0.245 }, { 0.14, 0.035, 0.03 }, "ink", "egg"),
}
pair(TOP, "CrownSide", { 0.08, 1.075, 0.02 }, { 0.04, 0.1, 0.04 }, "gold")
for n = 1, 8 do
	-- 기운 고리 위의 둥근 길을 따라 돈다. 고리와 같은 각도로 기울인다.
	local a, tilt = n / 8 * math.pi * 2, math.rad(RING_TILT)
	local out = math.cos(a) * 0.41
	local stud = moving(
		one(
			"Stud" .. n,
			{ out * math.cos(tilt), RING_Y + out * math.sin(tilt), math.sin(a) * 0.41 },
			{ 0.07, 0.07, 0.07 },
			if n % 2 == 0 then "cherry" else "star",
			"ball"
		),
		"whirl",
		0,
		3.4,
		0,
		0,
		RING_Y
	)
	if stud.move then
		stud.move.tilt = RING_TILT
	end
	table.insert(TOP, stud)
end
eyes(TOP, 0.11, 0.63, 0.215, 0.125, "accent", 14, "glint")

-- 18. 해바라기 여왕: 긴 목 위의 큰 꽃 얼굴. 잎이 팔이고 화분이 발이다
local FLOWER: { Spec } = {
	one("Pot", { 0, 0.1, 0 }, { 0.36, 0.2, 0.36 }, "terra", "rodY"),
	one("PotRim", { 0, 0.21, 0 }, { 0.43, 0.06, 0.43 }, "terra", "rodY"),
	one("Soil", { 0, 0.235, 0 }, { 0.37, 0.03, 0.37 }, "cocoa", "rodY"),
	one("StemA", { 0, 0.34, 0 }, { 0.09, 0.24, 0.09 }, "leaf", "rodY", nil, 0.02),
	one("StemB", { 0.015, 0.52, 0 }, { 0.08, 0.22, 0.08 }, "body", "rodY", { 0, 0, -6 }, 0.02),
	one("Back", { 0, 0.82, -0.02 }, { 0.44, 0.44, 0.06 }, "leaf", "rodZ"),
	one("Disc", { 0, 0.82, 0.06 }, { 0.36, 0.36, 0.14 }, "cocoa", "egg"),
	one("JawMouth", { 0, 0.745, 0.128 }, { 0.1, 0.04, 0.03 }, "cherry", "egg"),
	one("Tiara", { 0, 1, 0.1 }, { 0.15, 0.08, 0.04 }, "gold", nil, { 0, 0, 45 }),
	one("TiaraGem", { 0, 1, 0.125 }, { 0.055, 0.055, 0.03 }, "sky", "egg"),
}
for n = 1, 12 do
	local a = (n - 0.5) / 12 * math.pi * 2
	table.insert(
		FLOWER,
		one(
			"Petal" .. n,
			{ math.cos(a) * 0.27, 0.82 + math.sin(a) * 0.27, 0.01 + (n % 2) * 0.03 },
			{ 0.25, 0.14, 0.05 },
			if n % 2 == 0 then "accent" else "sun",
			"egg",
			{ 0, 0, math.deg(a) },
			0.05
		)
	)
end
pair(FLOWER, "LeafArm", { 0.2, 0.44, 0.04 }, { 0.34, 0.13, 0.05 }, "body", "egg", { 0, 0, 24 }, 0.07)
pair(FLOWER, "LeafHand", { 0.38, 0.54, 0.07 }, { 0.2, 0.13, 0.05 }, "leaf", "egg", { 0, 0, 50 }, 0.09)
pair(FLOWER, "Blush", { 0.115, 0.775, 0.122 }, { 0.055, 0.035, 0.02 }, "blush", "egg")
eyes(FLOWER, 0.075, 0.845, 0.125, 0.085, "sun", 8)

-- 19. 거미 백작: 가늘고 긴 여덟 다리 위의 작고 둥근 몸. 높은 모자와 나비넥타이
local SPIDER: { Spec } = {
	one("Belly", { 0, 0.66, -0.16 }, { 0.44, 0.4, 0.38 }, "silk", "egg"),
	one("Mark", { 0, 0.84, -0.12 }, { 0.16, 0.1, 0.16 }, "ember", "egg"),
	one("Head", { 0, 0.57, 0.1 }, { 0.38, 0.36, 0.32 }, "body", "egg"),
	one("HatBrim", { 0, 0.745, 0.08 }, { 0.34, 0.03, 0.34 }, "silk", "rodY", { 0, 0, -7 }),
	one("HatTop", { 0.018, 0.87, 0.08 }, { 0.22, 0.24, 0.22 }, "silk", "rodY", { 0, 0, -7 }),
	one("HatBand", { 0.006, 0.785, 0.08 }, { 0.232, 0.055, 0.232 }, "ember", "rodY", { 0, 0, -7 }),
	one("JawSmile", { 0, 0.465, 0.245 }, { 0.14, 0.035, 0.03 }, "ink", "egg"),
	one("TieKnot", { 0, 0.385, 0.18 }, { 0.05, 0.05, 0.05 }, "ember", "ball"),
}
pair(SPIDER, "Tie", { 0.065, 0.385, 0.18 }, { 0.1, 0.08, 0.04 }, "cherry", "egg", { 0, 0, 14 })
pair(SPIDER, "Bead", { 0.155, 0.655, 0.19 }, { 0.045, 0.05, 0.03 }, "hot", "egg")
for index, leg in { { 0.9, 0.16, 0.34 }, { 0.98, 0.04, 0.4 }, { 0.9, -0.1, 0.45 }, { 0.76, -0.22, 0.36 } } do
	local knee, z, out = leg[1], leg[2], leg[3]
	-- 몸에서 무릎까지 오르고, 무릎에서 땅까지 내려온다.
	local hipX, hipY = 0.13, 0.6
	local kneeX = out * 0.78
	local rise = math.sqrt((kneeX - hipX) ^ 2 + (knee - hipY) ^ 2)
	local up = math.deg(math.atan2(knee - hipY, kneeX - hipX))
	pair(
		SPIDER,
		"LegUp" .. index,
		{ (hipX + kneeX) / 2, (hipY + knee) / 2, z },
		{ rise * 1.08, 0.055, 0.055 },
		"silk",
		"egg",
		{ 0, 0, up },
		0.02
	)
	local fall = math.sqrt((out - kneeX) ^ 2 + knee ^ 2)
	local lean = math.deg(math.atan2(out - kneeX, knee))
	pair(SPIDER, "LegDown" .. index, { (out + kneeX) / 2, knee / 2, z }, { 0.05, fall * 1.03, 0.05 }, "body", "egg", { 0, 0, lean })
end
eyes(SPIDER, 0.085, 0.57, 0.225, 0.13, "silk", 12, "glint")

-- 20. 별자리 용: 하늘에 에스(S)자로 뜬 긴 몸. 여의주 대신 별 하나를 쥐었다
local DRAGON: { Spec } = {}
do
	-- 꼬리(아래)에서 목(위)까지의 등뼈: x, y, z, 굵기
	local spine = {
		{ 0.4, 0.14, -0.1, 0.07 },
		{ 0.27, 0.1, -0.06, 0.1 },
		{ 0.11, 0.13, -0.02, 0.13 },
		{ -0.05, 0.2, 0, 0.155 },
		{ -0.19, 0.3, 0, 0.17 },
		{ -0.22, 0.43, -0.02, 0.18 },
		{ -0.12, 0.54, -0.04, 0.18 },
		{ 0.03, 0.6, -0.05, 0.175 },
		{ 0.15, 0.7, -0.03, 0.165 },
		{ 0.12, 0.82, 0.02, 0.155 },
	}
	for n, bone in spine do
		local before, after = spine[math.max(1, n - 1)], spine[math.min(#spine, n + 1)]
		local turn = math.deg(math.atan2(after[2] - before[2], after[1] - before[1]))
		local phase = n * 0.6
		local thick = bone[4] * 1.15
		table.insert(
			DRAGON,
			moving(
				one(
					"Spine" .. n,
					{ bone[1], bone[2], bone[3] },
					{ 0.23, thick, thick },
					if n % 2 == 0 then "body" else "sky",
					"egg",
					{ 0, 0, turn }
				),
				"slide",
				0.016,
				2,
				phase
			)
		)
		if n >= 3 then
			table.insert(
				DRAGON,
				moving(
					one(
						"Scale" .. n,
						{ bone[1], bone[2], bone[3] + thick * 0.42 },
						{ 0.12, thick * 0.6, 0.05 },
						if n % 3 == 0 then "star" else "belly",
						"egg",
						{ 0, 0, turn }
					),
					"slide",
					0.016,
					2,
					phase
				)
			)
		end
	end
	local head = {
		one("Head", { 0.04, 0.92, 0.12 }, { 0.3, 0.26, 0.28 }, "body", "egg"),
		one("Snout", { 0.04, 0.865, 0.27 }, { 0.2, 0.12, 0.2 }, "sky", "egg"),
		one("JawLow", { 0.04, 0.8, 0.24 }, { 0.17, 0.06, 0.18 }, "belly", "egg"),
		one("TailFin", { 0.46, 0.2, -0.1 }, { 0.07, 0.2, 0.04 }, "pearl", "egg", { 0, 0, -30 }, 0.1),
		one("ManeTop", { 0.06, 1.04, 0.02 }, { 0.14, 0.2, 0.12 }, "accent", "egg", { -20, 0, 0 }, 0.06),
	}
	for _, spec in head do
		table.insert(DRAGON, spec)
	end
	for _, side in { -1, 1 } do
		local function put(n: string, p: { number }, s: { number }, c: string, shape: string?, r: { number }?, wave: number?)
			local spec =
				one(n .. side, { 0.04 + side * p[1], p[2], p[3] }, s, c, shape, if r then { r[1], r[2] * side, r[3] * side } else nil, wave)
			spec.side = side
			table.insert(DRAGON, spec)
		end
		put("Horn", { 0.1, 1.09, 0.06 }, { 0.05, 0.22, 0.05 }, "gold", "egg", { -10, 0, -24 })
		put("Mane", { 0.15, 0.92, 0.03 }, { 0.16, 0.2, 0.1 }, "accent", "egg", { 0, 0, -30 }, 0.06)
		put("Whisker", { 0.19, 0.83, 0.3 }, { 0.26, 0.022, 0.022 }, "pearl", "egg", { 0, 0, -22 }, 0.12)
		put("White", { 0.075, 0.965, 0.225 }, { 0.095, 0.1, 0.05 }, "glint", "egg")
		put("Eye", { 0.068, 0.96, 0.25 }, { 0.05, 0.062, 0.02 }, "ink", "egg")
		put("Brow", { 0.08, 1.025, 0.235 }, { 0.12, 0.03, 0.04 }, "gold", nil, { 0, 0, 14 })
	end
	table.insert(DRAGON, one("Claw", { -0.29, 0.52, 0.12 }, { 0.12, 0.1, 0.1 }, "sky", "egg"))
	table.insert(DRAGON, moving(one("Pearl", { -0.36, 0.62, 0.16 }, { 0.15, 0.15, 0.15 }, "pearl", "ball"), "lift", 0.02, 2, 0))
end

BeyondBoss.Whole = { TICK, PUDDING, HORSES, MAMMOTH, SCARAB, ROCKY, TOP, FLOWER, SPIDER, DRAGON } :: { { Spec } }

-- 갑옷 조각이 놓이는 자리. 좌우 한 쌍씩 { x, y, z, 폭, 높이, 두께 }. 얼굴은 가리지 않는다.
BeyondBoss.Armor = {
	{
		{ 0.09, 0.79, 0.12, 0.08, 0.1, 0.03 },
		{ 0.13, 0.64, 0.12, 0.09, 0.11, 0.03 },
		{ 0.2, 0.32, 0.15, 0.09, 0.08, 0.04 },
		{ 0.34, 0.47, 0.11, 0.1, 0.13, 0.04 },
		{ 0.22, 0.1, 0.19, 0.16, 0.06, 0.04 },
	},
	{
		{ 0.13, 0.13, 0.25, 0.2, 0.09, 0.05 },
		{ 0.33, 0.14, 0.17, 0.16, 0.1, 0.05 },
		{ 0.13, 0.58, 0.2, 0.15, 0.08, 0.05 },
		{ 0.29, 0.5, 0.13, 0.1, 0.13, 0.05 },
		{ 0.4, 0.34, 0.13, 0.11, 0.05, 0.13 },
	},
	{
		{ 0.245, 0.44, 0.16, 0.16, 0.1, 0.03 },
		{ 0.245, 0.55, 0.17, 0.13, 0.08, 0.03 },
		{ 0.38, 0.46, 0, 0.03, 0.13, 0.2 },
		{ 0.11, 0.46, 0, 0.03, 0.13, 0.2 },
		{ 0.245, 0.04, 0.24, 0.24, 0.05, 0.03 },
	},
	{
		{ 0.24, 0.86, 0, 0.13, 0.08, 0.16 },
		{ 0.3, 0.55, 0.12, 0.1, 0.15, 0.05 },
		{ 0.2, 0.22, 0.225, 0.15, 0.12, 0.04 },
		{ 0.13, 0.93, 0.06, 0.09, 0.07, 0.12 },
		{ 0.2, 0.1, 0.23, 0.15, 0.07, 0.04 },
	},
	{
		{ 0.26, 0.58, 0.14, 0.12, 0.13, 0.04 },
		{ 0.13, 0.74, 0.1, 0.13, 0.07, 0.08 },
		{ 0.2, 0.42, 0.24, 0.08, 0.12, 0.04 },
		{ 0.1, 0.24, 0.17, 0.15, 0.09, 0.05 },
		{ 0.31, 0.7, -0.04, 0.07, 0.11, 0.18 },
	},
	{
		{ 0.08, 0.41, 0.13, 0.12, 0.07, 0.05 },
		{ 0.26, 0.76, 0.08, 0.07, 0.12, 0.05 },
		{ 0.09, 0.93, 0.06, 0.12, 0.07, 0.1 },
		{ 0.4, 0.52, 0.16, 0.15, 0.05, 0.15 },
		{ 0.23, 0.5, 0.11, 0.09, 0.09, 0.05 },
	},
	{
		{ 0.25, 0.57, 0.17, 0.07, 0.09, 0.04 },
		{ 0.17, 0.41, 0.22, 0.08, 0.07, 0.04 },
		{ 0.11, 0.33, 0.2, 0.07, 0.07, 0.04 },
		{ 0.11, 0.8, 0.12, 0.09, 0.07, 0.05 },
		{ 0.4, 0.49, 0.1, 0.11, 0.06, 0.14 },
	},
	{
		{ 0.1, 0.11, 0.17, 0.15, 0.12, 0.04 },
		{ 0.25, 0.44, 0.075, 0.13, 0.07, 0.03 },
		{ 0.08, 0.215, 0.19, 0.14, 0.05, 0.04 },
		{ 0.07, 0.4, 0.06, 0.06, 0.12, 0.04 },
		{ 0.15, 0.56, 0.04, 0.12, 0.08, 0.04 },
	},
	{
		{ 0.17, 0.5, 0.17, 0.06, 0.12, 0.05 },
		{ 0.27, 0.86, 0.05, 0.09, 0.08, 0.05 },
		{ 0.33, 0.64, 0.18, 0.06, 0.13, 0.04 },
		{ 0.1, 0.32, 0.12, 0.13, 0.07, 0.05 },
		{ 0.19, 0.74, -0.06, 0.1, 0.07, 0.14 },
	},
	{ -- 굽은 몸을 따라 하나씩 놓는다(ALONE)
		{ 0.17, 0.1, 0.08, 0.1, 0.07, 0.04 },
		{ 0.03, 0.16, 0.11, 0.11, 0.08, 0.04 },
		{ -0.12, 0.25, 0.12, 0.1, 0.1, 0.04 },
		{ -0.215, 0.36, 0.12, 0.11, 0.09, 0.04 },
		{ -0.18, 0.49, 0.1, 0.1, 0.09, 0.04 },
		{ -0.045, 0.575, 0.09, 0.11, 0.08, 0.04 },
		{ 0.1, 0.645, 0.09, 0.1, 0.09, 0.04 },
		{ 0.16, 0.76, 0.1, 0.1, 0.08, 0.04 },
		{ 0.34, 0.11, 0.03, 0.09, 0.06, 0.04 },
		{ -0.29, 0.43, 0.06, 0.05, 0.1, 0.06 },
	},
} :: { { { number } } }

-- 좌우로 짝지을 수 없는 몸(별자리 용)은 갑옷도 하나씩 놓는다.
BeyondBoss.ALONE = { [10] = true } :: { [number]: boolean }

-- 목마에 붙은 갑옷은 목마와 함께 오르내린다. 받침의 다섯째 쌍은 가만히 있다. n 은 갑옷 자리 번호, side 는 왼쪽 -1, 오른쪽 1.
function BeyondBoss.armorMove(body: number, n: number, side: number): Move?
	if body ~= 13 or n >= 5 then
		return nil
	end
	return { kind = "lift", x = 0, y = 0, amount = HORSE_LIFT, rate = HORSE_RATE, phase = if side < 0 then 0 else math.pi }
end

-- 가운데가 비었거나 낮은 몸: 자동 조준이 한가운데 대신 이 자리 가운데 하나를 겨눈다. 자리는 { x, y, z }, 흩기는 좌우와 위아래(H).
export type Aim = { spots: { { number } }, dx: number, dy: number }
BeyondBoss.Aims = {
	[12] = { spots = { { 0, 0.42, 0.2 } }, dx = 0.22, dy = 0.2 }, -- 낮고 둥근 푸딩(어깨 위가 비어 있다)
	[13] = { spots = { { -0.245, 0.58, 0.1 }, { 0.245, 0.58, 0.1 } }, dx = 0.06, dy = 0.2 }, -- 두 목마
	[20] = { spots = {}, dx = 0.03, dy = 0.03 }, -- 굽은 몸을 따라(갑옷 자리와 같다)
} :: { [number]: Aim }
for n = 1, 8 do
	table.insert(BeyondBoss.Aims[20].spots, BeyondBoss.Armor[10][n])
end
table.insert(BeyondBoss.Aims[20].spots, { 0.04, 0.9, 0.24 }) -- 머리

----------------------------------------------------------------------------------------------------
-- 버릇(BossCast 의 표와 같은 뜻)

export type Manner = {
	rate: number, -- 숨 쉬는 빠르기
	bob: number, -- 위아래(H)
	roll: number, -- 좌우로 기우뚱(도)
	yaw: number, -- 좌우로 둘러봄(도)
	hit: { number }, -- 맞았을 때의 기울기(도): 뒤로, 비틀기, 옆으로
	topple: { number }, -- 쓰러질 때의 기울기(도): 앞뒤, 비틀기, 옆으로. 넷째 수는 위로 뜨거나 가라앉는 높이(H). 다섯째 수가 있으면 발이 아니라 그 높이(H)를 축으로 돈다
	burst: { number }, -- 조각이 튀는 세기(H): 옆, 위, 앞, 몸에서 멀어지는 정도
	hat: string?, -- 높이 솟구치는 것(왕관, 모자, 깃털)
}

local function manner(
	rate: number,
	bob: number,
	roll: number,
	yaw: number,
	hit: { number },
	topple: { number },
	burst: { number },
	hat: string
): Manner
	return { rate = rate, bob = bob, roll = roll, yaw = yaw, hit = hit, topple = topple, burst = burst, hat = hat }
end

BeyondBoss.Manners = {
	manner(3.2, 0.004, 2.5, 0, { -3, 0, 10 }, { 0, 8, -74, 0 }, { 0.9, 0.5, 0.5, 1.2 }, "Weight"), -- 모로 쿵
	manner(3, 0.02, 2.5, 0, { -4, 0, 9 }, { 0, 0, 5, -0.34 }, { 1.5, 0.15, 1, 2.4 }, "Cherry"), -- 철퍽
	manner(1.3, 0.004, 0, 5, { -5, 8, 0 }, { 0, 0, 0, 0 }, { 1, 0.5, 0.5, 1.8 }, "Knob"), -- 둘로 갈라진다(fall)
	manner(1.2, 0.012, 1.6, 2, { -3, 0, 4 }, { 38, 0, 0, -0.14 }, { 0.5, 0.25, 1.1, 1.3 }, "Tuft"), -- 앞무릎을 꿇는다
	manner(2.6, 0.01, 1.5, 0, { -9, 0, 0 }, { -180, 0, 0, 0.06, 0.5 }, { 0.8, 0.8, 0.4, 1.6 }, "SunBall"), -- 제자리에서 홀렁 뒤집혀 배를 보인다
	manner(1.6, 0.035, 2, 4, { -6, 12, 4 }, { 14, 30, 0, -0.42 }, { 0.8, 1.5, 0.5, 1.4 }, "Horn"), -- 툭 떨어져 높이 터진다
	manner(4.4, 0.004, 5, 0, { -4, 0, 14 }, { 0, 360, 76, 0 }, { 1.3, 0.3, 0.8, 1.6 }, "Crown"), -- 한 바퀴 비틀거리다 옆으로 눕는다
	manner(1.5, 0.008, 4, 3, { -9, 0, 5 }, { 64, 0, 0, 0 }, { 0.9, 0.5, 1, 1.5 }, "Petal"), -- 푹 숙고 꽃잎이 날린다
	manner(2.2, 0.03, 1.2, 0, { -4, 0, 5 }, { 0, 0, 0, -0.5 }, { 1, 0.35, 0.7, 2.2 }, "Hat"), -- 털썩 내려앉는다
	manner(1.5, 0.03, 2, 4, { -6, 10, 4 }, { 0, 320, 0, 0.3 }, { 1, 1.3, 0.5, 2.4 }, "Pearl"), -- 돌며 하늘로
} :: { Manner }

-- 나오는 모습. t 는 0(통로 안)~1(다 나옴). 발 가운데에서 본 몸의 자리와, 통로에서 걸어 나오는가(아니면 선 자리에서 바로 나타난다).
type Enter = { walk: boolean, at: (t: number) -> (number, number, number, number) } -- 높이(H), 앞뒤, 비틀기, 옆으로(도)

local function hop(t: number, times: number): number
	return math.abs(math.sin(t * math.pi * times)) * (1 - t * 0.5)
end

local ENTERS: { Enter } = {
	{
		walk = true,
		at = function(t)
			return 0, 0, 0, 16 * math.sin(t * math.pi * 4) * (1 - t) -- 똑딱똑딱
		end,
	},
	{
		walk = true,
		at = function(t)
			return 0.3 * hop(t, 3), 0, 0, 0 -- 통통
		end,
	},
	{
		walk = true,
		at = function(t)
			return 0, 0, -360 * (1 - t), 0 -- 한 바퀴 돌며
		end,
	},
	{
		walk = true,
		at = function(t)
			return 0.09 * hop(t, 4), 7 * math.sin(t * math.pi * 4) * (1 - t), 0, 0 -- 쿵쿵
		end,
	},
	{
		walk = false,
		at = function(t)
			return -1.2 * (1 - t), -24 * (1 - t), 0, 6 * math.sin(t * math.pi * 6) * (1 - t) -- 모래 속에서
		end,
	},
	{
		walk = false,
		at = function(t)
			-- 하늘에서 떨어져 한 번 튄다. t 는 이미 끝이 느린 값이라 앞쪽에서 빨리 떨어진다.
			return if t < 0.8 then 2.4 * (1 - t / 0.8) else 0.14 * math.sin((t - 0.8) / 0.2 * math.pi), 0, 0, 0
		end,
	},
	{
		walk = true,
		at = function(t)
			return 0, 0, -720 * (1 - t), 14 * (1 - t) * math.sin(t * math.pi * 3) -- 팽팽
		end,
	},
	{
		walk = false,
		at = function(t)
			return -1.25 * (1 - t), 0, 60 * (1 - t), 0 -- 땅에서 쑥
		end,
	},
	{
		walk = false,
		at = function(t)
			return 1.9 * (1 - t), 0, 20 * math.sin(t * math.pi * 2) * (1 - t), 0 -- 줄을 타고
		end,
	},
	{
		walk = false,
		at = function(t)
			return -1.3 * (1 - t), 0, -300 * (1 - t), 0 -- 감아 돌며 떠오른다
		end,
	},
}

-- 그 몸통의 나오는 모습이 따로 있으면, 몸의 자리와 통로에서 걸어 나오는가를 돌려준다.
function BeyondBoss.enter(body: number, height: number, t: number): (CFrame?, boolean)
	local enter = ENTERS[body - BeyondBoss.FIRST + 1]
	if not enter then
		return nil, true
	end
	local up, pitch, yaw, roll = enter.at(t)
	return CFrame.new(0, up * height, 0) * CFrame.Angles(math.rad(pitch), math.rad(yaw), math.rad(roll)), enter.walk
end

-- 제 움직임이 있는 조각의 자리. cf 는 제자리, move 의 길이는 모두 스터드로 바뀌어 있다.
function BeyondBoss.move(move: Move, cf: CFrame, clock: number): CFrame
	local beat = math.sin(clock * move.rate + move.phase)
	if move.kind == "sway" then
		local hub = CFrame.new(move.x, move.y, 0)
		return hub * CFrame.Angles(0, 0, math.rad(move.amount * beat)) * hub:Inverse() * cf
	elseif move.kind == "lift" then
		return CFrame.new(0, move.amount * beat, 0) * cf
	elseif move.kind == "slide" then
		return CFrame.new(move.amount * beat, 0, 0) * cf
	end
	local turn = CFrame.Angles(0, clock * move.rate % (math.pi * 2), 0)
	if move.tilt then
		local hub = CFrame.new(0, move.y, 0) * CFrame.Angles(0, 0, math.rad(move.tilt))
		return hub * turn * hub:Inverse() * cf
	end
	return turn * cf
end

-- 쓰러질 때 둘로 갈라지는 몸(회전목마 쌍둥이): 그 조각이 제 발을 축으로 바깥으로 넘어간다. t 는 0~1.
function BeyondBoss.split(body: number, cf: CFrame, height: number, t: number): CFrame
	if body ~= 13 or math.abs(cf.Position.X) < 0.02 * height then
		return cf -- 가운데의 받침은 그대로 남는다
	end
	local side = if cf.Position.X < 0 then -1 else 1
	local hub = CFrame.new(side * 0.245 * height, 0, 0)
	return hub * CFrame.Angles(0, 0, math.rad(-side * 62 * t * t)) * hub:Inverse() * cf
end

return BeyondBoss
