-- 규칙과 계산만 따로 확인한다(화면, 통신 없이). 모듈은 빌드된 장소 파일에서 읽어 온다.

local Check = require("../harness/Check")
local Sim = Check.Sim
local test = Check.test
local R = Sim.R

local function modules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	return setmetatable({}, {
		__index = function(self, name)
			local module = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
			rawset(self, name, module)
			return module
		end,
	})
end

Check.group("규칙과 계산")

test("접힘: 눕기 전에 반대쪽으로 움찔한다(예비 동작)", function(t)
	local m = modules(t)
	local Fold, F = m.Fold, m.Config.Fold
	local low = 0
	for step = 0, 200 do
		low = math.min(low, Fold.fallAngle(14, 1, step * 0.005))
	end
	t.near(low, -F.antiAmp * 90, 0.05, "움찔하는 크기(누울 방향의 반대, 음수)")
	t.ok(low < 0, "부호가 반대다")
	t.between(F.antiAmp, 0.1, 0.4, "예비 동작의 크기는 본 동작의 0.1~0.4배")
	t.eq(Fold.fallAngle(14, 1, 0), 0, "처음에는 서 있다")
	-- 예비 동작의 길이: 0.12초 + 무게 등급마다 0.10초
	t.near(Fold.antiTime(4), 0.12, 1e-9, "작은 조각")
	t.near(Fold.antiTime(10), 0.22, 1e-9, "보통 조각")
	t.near(Fold.antiTime(18), 0.32, 1e-9, "큰 조각")
	t.near(Fold.antiTime(30), 0.42, 1e-9, "아주 큰 조각")
	-- 모든 조각이 함께 움찔한다: 바깥쪽과 안쪽이 같은 때 같은 각도
	t.near(Fold.fallAngle(14, 0, 0.2), Fold.fallAngle(14, 1, 0.2), 1e-9, "안쪽과 바깥쪽이 함께 움찔한다")
	-- 움찔이 끝난 뒤에는 그 자세로 기다린다.
	t.near(Fold.fallAngle(4, 0, 0.3), -F.antiAmp * 90, 1e-6, "작은 조각은 먼저 움찔을 끝내고 기다린다")
end)

test("접힘: 바깥쪽부터 차례로, 점점 빨라지며 눕는다", function(t)
	local m = modules(t)
	local Fold, F = m.Fold, m.Config.Fold
	local function timeTo(u, angle)
		for step = 0, 2000 do
			if Fold.fallAngle(12, u, step * 0.002) >= angle then
				return step * 0.002
			end
		end
		return math.huge
	end
	local outer, middle, inner = timeTo(1, 45), timeTo(0.5, 45), timeTo(0, 45)
	t.ok(outer < middle and middle < inner, string.format("바깥 %.2f < 가운데 %.2f < 안 %.2f", outer, middle, inner))
	t.near(inner - outer, F.fallStagger, 0.01, "차례의 간격")
	-- 점점 빨라진다: 같은 시간 간격의 각도 변화가 커진다.
	local start = Fold.fallDelay(1)
	local duration = Fold.fallTime(12)
	local first = Fold.fallAngle(12, 1, start + duration * 0.3) - Fold.fallAngle(12, 1, start + duration * 0.2)
	local later = Fold.fallAngle(12, 1, start + duration * 0.9) - Fold.fallAngle(12, 1, start + duration * 0.8)
	t.ok(later > first * 2, string.format("뒤로 갈수록 빠르다(%.1f도 → %.1f도)", first, later))
	-- 한 번 누우면 그대로 있고, 뒤로 돌아가지 않는다.
	local before = -math.huge
	for step = 0, 400 do
		local angle = Fold.fallAngle(12, 1, start + step * 0.005)
		t.ok(angle >= before - 1e-9, "눕는 동안 각도가 줄지 않는다")
		before = angle
	end
	t.eq(Fold.fallAngle(12, 1, 10), 90, "끝에는 완전히 눕는다")
	t.eq(Fold.fallAngle(12, 0, 10), 90, "안쪽도 완전히 눕는다")
end)

test("솟음: 안쪽부터 솟고, 지나쳤다가 흔들리며 멈춘다", function(t)
	local m = modules(t)
	local Fold, F = m.Fold, m.Config.Fold
	t.eq(Fold.riseAngle(12, 0, 0), 90, "처음에는 누워 있다")
	t.eq(Fold.riseAngle(12, 1, 0.1), 90, "바깥쪽은 차례를 기다린다")
	t.ok(Fold.riseAngle(12, 0, 0.1) < 90, "안쪽이 먼저 솟는다")
	t.near(Fold.riseDelay(1) - Fold.riseDelay(0), F.riseStagger, 1e-9, "차례의 간격")
	-- 지나침: 가장 낮은 각도가 -(넘침 비율 × 90)
	local low, lowAt = 0, 0
	local crossings = 0
	local previous = 90
	local peaks = {}
	local rising = false
	for step = 1, 3000 do
		local time = step * 0.001
		local angle = Fold.riseAngle(12, 0, time)
		if angle < low then
			low, lowAt = angle, time
		end
		if (previous > 0) ~= (angle > 0) and angle ~= 0 and previous ~= 0 then
			crossings += 1
		end
		if angle > previous and not rising then
			rising = true
			table.insert(peaks, math.abs(previous))
		elseif angle < previous and rising then
			rising = false
			table.insert(peaks, math.abs(previous))
		end
		previous = angle
	end
	local expected = 90 * math.exp(-math.pi * F.zeta / math.sqrt(1 - F.zeta ^ 2))
	t.near(-low, expected, 0.1, "지나침의 크기(감쇠비 0.5 → 약 16%)")
	t.near(Fold.overshoot(), expected, 1e-9, "식과 같다")
	t.between(expected / 90, 0.1, 0.25, "지나침 비율이 10~25% 사이")
	t.ok(lowAt > 0.1 and lowAt < 0.6, "지나치는 때: " .. lowAt)
	t.ok(crossings >= 2, "선 자리를 두 번 이상 지나며 흔들린다: " .. crossings)
	t.ok(#peaks >= 2 and peaks[2] < peaks[1] * 0.3, "흔들림이 빠르게 줄어든다")
	-- 가라앉는 시간: 흔들림이 2% 아래로 내려가면 멈춘다.
	local settle = Fold.settleTime(12)
	t.near(settle, math.log(1 / F.settle) / (F.zeta * Fold.omega(12)), 1e-9, "가라앉는 시간의 식")
	t.eq(Fold.riseAngle(12, 0, settle + 0.001), 0, "가라앉은 뒤에는 정확히 선다")
	t.ok(math.abs(Fold.riseAngle(12, 0, settle - 0.001)) < 90 * F.settle * 1.2, "멈추는 순간의 남은 흔들림이 작다")
end)

test("접힘과 솟음: 큰 종이는 느리게(시간이 크기의 제곱근에 비례)", function(t)
	local m = modules(t)
	local Fold = m.Fold
	t.near(Fold.fallTime(10), 0.34, 1e-9, "기준 높이 10")
	t.near(Fold.fallTime(40) / Fold.fallTime(10), 2, 1e-9, "네 배 크면 두 배 느리다")
	t.near(Fold.omega(10) / Fold.omega(40), 2, 1e-9, "흔들림도 두 배 느리다")
	t.ok(Fold.settleTime(30) > Fold.settleTime(8), "큰 종이는 오래 흔들린다")
	t.eq(Fold.fallTime(1), Fold.fallTime(3), "아주 작은 조각은 한도에서 멈춘다")
	t.between(Fold.fallTime(3), 0.18, 0.25, "가장 빠른 눕기")
	t.between(Fold.fallTime(40), 0.6, 0.8, "가장 느린 눕기")
	-- 쪽 전체의 시간에는 한도가 있다(사람을 오래 기다리게 하지 않는다).
	local F = m.Config.Fold
	for index = 1, 5 do
		local items = m.Pages.foldItems(index)
		t.ok(#items > 5, index .. "쪽에 접히는 조각이 있다")
		t.between(Fold.fallTotal(items), 0.8, F.maxFall, index .. "쪽이 눕는 시간")
		t.between(Fold.riseTotal(items), 0.8, F.maxRise, index .. "쪽이 솟는 시간")
		local times = m.Pages.schedule(index - 1, index, 100)
		t.ok(times.playAt - 100 < 9, index .. "쪽으로 넘기기가 9초 안에 끝난다")
	end
	-- 낮밤처럼 조각 하나만 서고 눕는 경우
	t.eq(Fold.toggleAngle(12, false, 5), 90, "누우라고 하면 눕는다")
	t.eq(Fold.toggleAngle(12, true, 5), 0, "서라고 하면 선다")
	t.ok(Fold.toggleTime(12, true) < 1.5 and Fold.toggleTime(12, false) < 1.0, "하나만 바뀔 때는 빨리 끝난다")
end)

test("조각의 자세: 접는 선을 축으로 뒤로 눕는다. 덩어리와 바닥 조각은 가라앉는다", function(t)
	local m = modules(t)
	local Pose, Rules = m.Pose, m.Rules
	local page = m.Pages.get(1)
	local snap = Rules.staticSnap(page, {}, false)
	local tree = { piece = "PineL", at = { 10, 0, 5 } }
	local standing = Pose.cframe(tree, snap, 0)
	t.near(standing.Position.X, 10, 1e-6, "자리 x")
	t.near(standing.Position.Z, 5, 1e-6, "자리 z")
	t.near(standing.YVector.Y, 1, 1e-6, "서 있다")
	local lying = Pose.cframe(tree, snap, 90)
	t.near(lying.YVector.Z, -1, 1e-6, "누우면 위쪽이 뒤(-Z)를 본다")
	t.near(standing.Position.Y, 0, 1e-6, "서 있을 때 접는 선은 쪽 표면에 있다")
	t.near(lying.Position.Y, Pose.lieLift(tree), 1e-6, "누우면 조금 떠서 눕는다(바닥 색종이 위)")
	t.near(Pose.cframe(tree, snap, 45).Position.Y, Pose.lieLift(tree) / 2, 1e-6, "눕는 만큼 조금씩 뜬다")
	local anti = Pose.cframe(tree, snap, -10)
	t.ok(anti.YVector.Z > 0.1, "움찔할 때는 앞(+Z)으로 기운다")
	t.near(anti.Position.Y, 0, 1e-6, "움찔할 때는 뜨지 않는다")
	local hill = { piece = "Hill", at = { 0, 0, 0 } }
	t.ok(Pose.cframe(hill, snap, 90).Position.Y < -12, "언덕 같은 덩어리는 쪽 아래로 가라앉는다")
	local wheel = { piece = "DayNightWheel", at = { 0, 0, 0 } }
	t.ok(Pose.cframe(wheel, snap, 90).Position.Y < -1, "바닥에 누운 조각도 가라앉는다")
	t.near(Pose.cframe(wheel, snap, 90).YVector.Y, 1, 1e-6, "바닥 조각은 돌지 않는다")
end)

test("장치 값: 당기면 오르고, 놓으면 잠시 걸려 있다가 되돌아간다", function(t)
	local m = modules(t)
	local Rules = m.Rules
	local def = { id = "x", kind = "pull", at = { 0, 0, 0 }, rise = 2, fall = 4, latch = 7 }
	local page = { mechs = { def }, platforms = {}, barriers = {}, hazards = {}, night = false }
	local state = Rules.newMechState(def, 0)
	local snap = Rules.staticSnap(page, {}, false)
	t.eq(Rules.mechValue(def, state, 5), 0, "아무도 잡지 않으면 0")
	t.eq(Rules.grab(def, state, snap, 10), true, "잡는다")
	t.eq(Rules.grab(def, state, snap, 10.5), false, "이미 잡혀 있으면 그대로")
	t.near(Rules.mechValue(def, state, 11), 0.5, 1e-9, "1초 뒤 절반")
	t.near(Rules.mechValue(def, state, 13), 1, 1e-9, "끝까지")
	-- 중간에 놓으면 곧바로 되돌아간다.
	local half = table.clone(state)
	Rules.letGo(def, half, 11)
	t.near(Rules.mechValue(def, half, 12), 0.25, 1e-9, "중간에 놓으면 바로 되돌아간다")
	-- 끝까지 당기고 놓으면 걸려 있다가 되돌아간다.
	Rules.letGo(def, state, 13)
	t.near(Rules.mechValue(def, state, 19.9), 1, 1e-9, "걸려 있는 동안 그대로")
	t.near(Rules.mechValue(def, state, 22), 0.5, 1e-9, "그 뒤로 천천히 되돌아간다")
	t.eq(Rules.mechValue(def, state, 40), 0, "끝에는 0")
	-- 막는 조건이 있는 장치는 한도에서 멈춘다.
	local gated = { id = "rope", kind = "pull", at = { 0, 0, 0 }, rise = 1, fall = 10, cap = 0.46, gate = { min = { wave = 0.9 } } }
	table.insert(page.mechs, { id = "wave", kind = "pull", at = { 0, 0, 0 } })
	local closed = Rules.staticSnap(page, { wave = 0 }, false)
	local open = Rules.staticSnap(page, { wave = 1 }, false)
	local rope = Rules.newMechState(gated, 0)
	Rules.grab(gated, rope, closed, 0)
	t.near(Rules.mechValue(gated, rope, 5), 0.46, 1e-9, "조건이 안 되면 한도에서 멈춘다")
	t.eq(Rules.recap(gated, rope, open, 5), true, "조건이 풀리면 한도가 풀린다")
	t.near(Rules.mechValue(gated, rope, 5.3), 0.76, 1e-9, "다시 오른다")
	-- 누르는 장치
	local flap = { id = "f", kind = "flap", at = { 0, 0, 0 } }
	local flapState = Rules.newMechState(flap, 0)
	t.eq(Rules.mechValue(flap, flapState, 3), 0, "닫혀 있다")
	flapState.on = true
	flapState.t = 3
	t.near(Rules.mechValue(flap, flapState, 3.25), 0.5, 1e-9, "열리는 중")
	t.eq(Rules.mechValue(flap, flapState, 9), 1, "열렸다")
	t.eq(Rules.isHoldKind("pull") and Rules.isHoldKind("string"), true, "당기는 장치")
	t.eq(Rules.isHoldKind("flap") or Rules.isHoldKind("wheel") or Rules.isHoldKind("lamp"), false, "누르는 장치")
end)

test("뛰어넘기 한도: 걷는 속도와 뛰는 높이에서 계산한다", function(t)
	local m = modules(t)
	local Rules, Config = m.Rules, m.Config
	local body = Config.Body
	-- 같은 높이로 뛸 때 공중에 있는 시간 = 2 * sqrt(2h/g)
	local air = 2 * math.sqrt(2 * body.jumpHeight / body.gravity)
	t.near(
		Rules.jumpGap({ reach = 1, up = 7, overlap = 0, diagonal = true }, 0),
		body.walkSpeed * air,
		0.05,
		"같은 높이로 뛰는 거리"
	)
	local careful, generous = Config.Jump.careful, Config.Jump.generous
	t.ok(Rules.jumpGap(careful, 0) < Rules.jumpGap(generous, 0), "조심스러운 한도가 더 짧다")
	t.ok(careful.up < body.jumpHeight, "조심스러운 한도는 실제 뛰는 높이보다 낮게 오른다")
	t.ok(generous.up > body.jumpHeight, "넉넉한 한도는 실제보다 높이 오른다고 본다")
	t.ok(Rules.jumpGap(careful, 6) < Rules.jumpGap(careful, 0), "높이 오를수록 멀리 못 간다")
	t.ok(Rules.jumpGap(careful, -8) > Rules.jumpGap(careful, 0), "내려뛰면 더 멀리 간다")
	-- 강(너비 20)과 골짜기는 넉넉한 한도로도 못 넘는다.
	t.ok(Rules.jumpGap(generous, 0) < 20, "너비 20의 강은 못 넘는다: " .. Rules.jumpGap(generous, 0))
	t.eq(Rules.votesNeeded(1), 1, "1명")
	t.eq(Rules.votesNeeded(2), 1, "2명")
	t.eq(Rules.votesNeeded(3), 2, "3명")
	t.eq(Rules.votesNeeded(4), 2, "4명")
	t.eq(Rules.votesNeeded(6), 3, "6명")
	t.eq(Rules.stickerIndex(1, 1), 1, "스티커 번호")
	t.eq(Rules.stickerIndex(5, 3), 15, "스티커 번호")
end)

test("저장 자료: 틀린 값은 기본값으로 고친다", function(t)
	local m = modules(t)
	local Profile, Config = m.Profile, m.Config
	local fresh = Profile.new()
	t.eq(#fresh.stickers, 15, "스티커 칸")
	t.eq(Profile.stickerCount(fresh), 0, "처음에는 없다")
	t.eq(fresh.scarf, Config.DEFAULT_SCARF, "기본 목도리")
	local fixed = Profile.sanitize({ stickers = { true, "x", 1, true }, scarf = "nope", hat = 3, clears = -4, best = "a", seconds = 1e99 })
	t.eq(#fixed.stickers, 15, "칸 수를 맞춘다")
	t.eq(fixed.stickers[1], true, "참은 그대로")
	t.eq(fixed.stickers[2], false, "글자는 거짓으로")
	t.eq(fixed.stickers[3], false, "숫자는 거짓으로")
	t.eq(fixed.stickers[4], true, "참은 그대로")
	t.eq(fixed.scarf, Config.DEFAULT_SCARF, "없는 꾸미기는 기본으로")
	t.eq(fixed.hat, Config.DEFAULT_HAT, "틀린 값은 기본으로")
	t.eq(fixed.clears, 0, "음수는 0으로")
	t.eq(fixed.best, 0, "글자는 0으로")
	t.ok(fixed.seconds <= 1e15, "너무 큰 값은 자른다")
	t.eq(Profile.sanitize(nil).clears, 0, "아무것도 없으면 새 자료")
	t.eq(Profile.sanitize("x").scarf, Config.DEFAULT_SCARF, "표가 아니면 새 자료")
	t.eq(Profile.canUse({}, "scarf_red"), true, "기본 꾸미기는 누구나")
	t.eq(Profile.canUse({}, "scarf_gold"), false, "게임 패스 꾸미기는 가진 사람만")
	t.eq(Profile.canUse({ scarf_gold = true }, "scarf_gold"), true, "가졌으면 쓴다")
	t.eq(Profile.canUse({}, "nope"), false, "없는 꾸미기")
	-- 꾸미기는 겉모습뿐이다: 설정에 능력치가 없다.
	for _, def in Config.Cosmetics do
		for key in def do
			t.ok(
				table.find({ "id", "slot", "name", "source", "passId", "price", "color" }, key),
				"꾸미기 설정에 능력치 항목이 없다: " .. key
			)
		end
	end
end)

test("조각 이름과 크기 표가 조각 자료와 맞는다", function(t)
	local m = modules(t)
	local PieceInfo = m.PieceInfo
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local folder = world.dm:GetService("ReplicatedStorage").Shared.Pieces
	local checked = 0
	for _, module in folder:GetChildren() do
		if module.Name == "DragonRig" then
			continue -- 조각이 아니라 용의 골격이다
		end
		local data = sim.engine:requirePath(world, "ReplicatedStorage.Shared.Pieces." .. module.Name)
		t.ok(PieceInfo.has(module.Name), "약속 목록에 있는 이름: " .. module.Name)
		if PieceInfo.has(module.Name) and type(data.boundsMin) == "table" then
			local info = PieceInfo.get(module.Name)
			for axis = 1, 3 do
				local size = data.boundsMax[axis] - data.boundsMin[axis]
				t.ok(
					math.abs(size - info.size[axis]) <= math.max(1.2, info.size[axis] * 0.25),
					string.format("%s 의 크기(축 %d): 표 %.1f, 자료 %.1f", module.Name, axis, info.size[axis], size)
				)
			end
			checked += 1
		end
	end
	t.ok(checked >= 50, "견준 조각 수: " .. checked)
	local _ = R
end)

test("바닥 색종이: 쪽 안에 있고, 다른 색끼리 같은 높이에서 겹치지 않는다", function(t)
	local m = modules(t)
	local Pages, Ground = m.Pages, nil
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	Ground = sim.engine:requirePath(world, "ReplicatedStorage.Shared.Pages.Ground")
	for index = 1, 5 do
		local page = Pages.get(index)
		local shapes = page.ground
		local parts = Pages.groundParts(index)
		t.between(#parts, 30, 160, index .. "쪽의 바닥 색종이 수")
		t.eq(#parts, #shapes, "한 장이 파트 하나")
		local tops = {}
		for number, part in parts do
			local top = part.at[2] + (if part.disc then part.size[1] else part.size[2]) / 2
			t.between(top, 0.02, 0.25, "윗면 높이")
			t.ok(tops[top] == nil, "윗면 높이가 서로 다르다")
			tops[top] = true
			local shape = shapes[number]
			local reach = math.max(shape.w, shape.d) / 2
			t.ok(
				math.abs(shape.x) + (if shape.disc then reach else shape.w / 2) <= 80.01 or shape.yaw ~= 0,
				index .. "쪽 " .. number .. "번이 쪽 안에 있다(x)"
			)
			t.ok(
				math.abs(shape.z) + (if shape.yaw ~= 0 then 0 else shape.d / 2) <= 55.01,
				index .. "쪽 " .. number .. "번이 쪽 안에 있다(z)"
			)
		end
		-- 같은 겹에서 색이 다른 두 장이 겹치면 윗면이 거의 같은 높이라 깜빡거린다.
		local function radius(shape)
			return if shape.disc then shape.w / 2 else math.sqrt(shape.w ^ 2 + shape.d ^ 2) / 2
		end
		local function overlaps(a, b)
			if a.disc or b.disc or a.yaw ~= 0 or b.yaw ~= 0 then
				if a.disc and not b.disc and b.yaw == 0 then
					local dx = math.max(math.abs(a.x - b.x) - b.w / 2, 0)
					local dz = math.max(math.abs(a.z - b.z) - b.d / 2, 0)
					return dx * dx + dz * dz < (a.w / 2) ^ 2
				elseif b.disc and not a.disc and a.yaw == 0 then
					local dx = math.max(math.abs(a.x - b.x) - a.w / 2, 0)
					local dz = math.max(math.abs(a.z - b.z) - a.d / 2, 0)
					return dx * dx + dz * dz < (b.w / 2) ^ 2
				end
				return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) < radius(a) + radius(b)
			end
			return math.abs(a.x - b.x) < (a.w + b.w) / 2 and math.abs(a.z - b.z) < (a.d + b.d) / 2
		end
		local clashes = {}
		for i = 1, #shapes do
			for j = i + 1, #shapes do
				local a, b = shapes[i], shapes[j]
				if a.layer == b.layer and a.color ~= b.color and overlaps(a, b) then
					table.insert(clashes, string.format("%d-%d(겹 %d)", i, j, a.layer))
				end
			end
		end
		t.eq(table.concat(clashes, " "), "", index .. "쪽: 같은 겹에서 겹치는 다른 색")
		-- 물·골짜기 칠(윗면 0.1)과 같은 높이인 장이 없다.
		t.ok(Ground.top(1, 200) < 0.1 and Ground.top(2, 1) > 0.1, "물 칠과 높이가 다르다")
		-- 조각 수는 30~60개
		t.between(#page.pieces, 30, 62, index .. "쪽의 조각 수")
	end
end)

test("쪽별 파트 수가 한도를 넘지 않는다", function(t)
	local m = modules(t)
	local Pages = m.Pages
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local counts = {}
	local function partsOf(name)
		if counts[name] == nil then
			local ok, data = pcall(function()
				return sim.engine:requirePath(world, "ReplicatedStorage.Shared.Pieces." .. name)
			end)
			counts[name] = if ok and type(data) == "table" and type(data.parts) == "table" then #data.parts else 0
			t.ok(counts[name] > 0, "조각 자료가 있다: " .. name)
		end
		return counts[name]
	end
	-- 어느 쪽에나 있는 것: 책상, 표지, 쪽 종이, 등불
	local always = 0
	for _, name in { "Desk", "BookCover", "PageSheet", "DeskLamp" } do
		always += partsOf(name)
	end
	local LIMIT = 900
	for index, page in Pages.list do
		-- 조건에 따라 숨는 조각까지 모두 센다(가장 많을 때).
		local total = always + #Pages.groundParts(index) + #page.hazards
		for _, def in page.pieces do
			total += partsOf(def.piece)
		end
		if index == Pages.count then
			-- 용의 몸(골격에 붙는 조각)
			for _, name in { "DragonHead", "DragonBody", "DragonTail", "DragonTab", "SlamShadow" } do
				total += partsOf(name)
			end
			total += 4 * partsOf("DragonNeck") + 2 * partsOf("DragonWing")
		end
		t.ok(total <= LIMIT, string.format("%d쪽의 파트 수 %d (한도 %d)", index, total, LIMIT))
	end
end)

test("누운 조각: 포개지는 조각끼리 높이가 다르고, 바닥 색종이보다 위에 눕는다", function(t)
	local m = modules(t)
	local Pages, Pose = m.Pages, m.Pose
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	for index, page in Pages.list do
		local snap = m.Rules.staticSnap(page, {}, false)
		-- 바닥 색종이의 가장 높은 윗면
		local paperTop = 0
		for _, shape in Pages.groundParts(index) do
			local thick = if shape.disc then shape.size[1] else shape.size[2]
			paperTop = math.max(paperTop, shape.at[2] + thick / 2)
		end
		t.ok(
			paperTop > 0.05 and paperTop <= 0.2 + 1e-6,
			string.format("%d쪽 바닥 색종이의 가장 높은 윗면 %.3f", index, paperTop)
		)
		local thin = {}
		for _, def in page.pieces do
			if Pose.isThin(def) and not def.drive then
				table.insert(thin, def)
			end
		end
		t.ok(#thin >= 20, index .. "쪽의 얇은 조각 수: " .. #thin)
		local same = {}
		for i, a in thin do
			-- 서 있을 때의 자리는 그대로다.
			local up = Pose.cframe(a, snap, 0)
			local base = Pose.base(a)
			t.ok((up.Position - base.Position).Magnitude < 1e-6, index .. "쪽 " .. a.piece .. ": 서 있을 때 자리가 그대로")
			-- 다 누우면 조각의 가장 낮은 면(뒷면)이 바닥 색종이보다 위에 있다.
			local down = Pose.cframe(a, snap, 90)
			local lift = down.Position.Y - a.at[2]
			t.near(lift, Pose.lieLift(a), 1e-4, "누운 높이")
			local data = sim.engine:requirePath(world, "ReplicatedStorage.Shared.Pieces." .. a.piece)
			local lowest = lift + data.boundsMin[3] * (a.scale or 1)
			if a.at[2] < 0.5 then
				t.ok(
					lowest > paperTop + 0.02,
					string.format("%d쪽 %s: 누운 조각의 밑면 %.3f, 바닥 색종이 %.3f", index, a.piece, lowest, paperTop)
				)
			end
			local ra = Pose.lieRect(a)
			for j = i + 1, #thin do
				local b = thin[j]
				local rb = Pose.lieRect(b)
				local overlap = math.min(ra[3], rb[3]) > math.max(ra[1], rb[1]) and math.min(ra[4], rb[4]) > math.max(ra[2], rb[2])
				if overlap and math.abs(a.at[2] - b.at[2]) < 0.5 then
					local other = Pose.cframe(b, snap, 90).Position.Y
					if math.abs(down.Position.Y - other) < 0.02 then
						table.insert(same, a.piece .. "/" .. b.piece)
					end
				end
			end
		end
		t.eq(table.concat(same, " "), "", index .. "쪽: 포개지는데 높이가 같은 조각 쌍")
	end
	-- 층 번호를 지우면 실제로 겹치는 쌍이 있다(이 시험이 빈 시험이 아님을 본다).
	local stacked = 0
	for _, def in Pages.list[3].pieces do
		if (def.layer or 0) > 0 then
			stacked += 1
		end
	end
	t.ok(stacked > 0, "3쪽에 층이 1 이상인 조각이 있다: " .. stacked)
end)
