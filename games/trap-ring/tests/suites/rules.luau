-- 규칙만 확인한다(화면, 통신 없이). 모듈은 빌드된 장소 파일에서 읽어 온다.

local Check = require("../harness/Check")
local Mods = require("../harness/Mods")
local test = Check.test

Check.group("규칙")

local function human(key, first)
	return { key = key, userId = 100, name = "사람" .. key, first = first == true }
end

-- 사람 하나가 든 판을 만들고, 그 사람의 자리를 돌려준다.
local function solo(M, first)
	local m = M.Rules.newMatch(42, 0, { human("a", first) })
	return m, M.Rules.seatOf(m, "a")
end

-- 자리 seat 를 칸 cell 까지 정상 걸음으로 보낸다. 돌려주는 것: 도착 시각
local function walk(M, m, seat, t, toCell)
	local Rules, Track = M.Rules, M.Track
	if seat.pos == nil then
		assert(Rules.enterCell(m, seat, seat.gate, t, 2))
	end
	while seat.pos ~= toCell do
		t += Track.cellTime(seat.pos)
		local ok, why = Rules.enterCell(m, seat, Track.nextCell(seat.pos), t)
		assert(ok, why)
	end
	return t
end

test("길: 칸 열, 한 바퀴의 길이와 시간", function(t)
	local M = Mods.load(t)
	local Config, Track = M.Config, M.Track
	t.eq(Config.CELLS, 10, "칸 열")
	t.eq(Config.CELL_LEN, 48, "한 칸 48스터드")
	t.near(Config.CELL_LEN / Config.WALK, 3, 1e-9, "한 칸 3초")
	t.between(Track.LAP_TIME, 30, 36, "한 바퀴(끝을 도는 길 포함)")
	-- 칸 좌표와 월드 좌표가 서로 맞는다
	for cell = 0, 9 do
		local wx, wz = Track.toWorld(cell, 20, 3)
		local back, x, z = Track.locate(wx, wz)
		t.eq(back, cell, "칸 찾기 " .. cell)
		t.near(x, 20, 1e-6, "x")
		t.near(z, 3, 1e-6, "z")
	end
	-- 두 길의 간격 32, 끝을 도는 길은 칸 4 의 끝에서 칸 5 의 시작으로 이어진다
	local ax, az = Track.toWorld(0, 0, 0)
	local bx, bz = Track.toWorld(9, 48, 0)
	t.near(az - bz, 32, 1e-6, "두 길의 간격")
	t.near(ax, bx, 1e-6, "칸 9 의 끝은 칸 0 의 시작과 같은 x")
	local ex, ez = Track.along(4, 48 + Track.TURN_LEN, 0)
	local sx, sz = Track.toWorld(5, 0, 0)
	t.near(ex, sx, 1e-6, "도는 길의 끝 x")
	t.near(ez, sz, 1e-6, "도는 길의 끝 z")
end)

test("자리 배정: 문 둘에 넷씩, 내 칸은 맞은편 줄, 겹치지 않는다", function(t)
	local M = Mods.load(t)
	for seed = 1, 40 do
		local m = M.Rules.newMatch(seed, 0, { human("a", true), human("b", false) })
		local gates, cells = { [0] = 0, [5] = 0 }, {}
		for _, seat in m.seats do
			gates[seat.gate] += 1
			t.ok(cells[seat.mine] == nil, "칸이 겹치지 않는다")
			cells[seat.mine] = true
			t.ok((seat.gate < 5) ~= (seat.mine < 5), "내 칸은 맞은편 줄")
			local ahead = (seat.mine - seat.gate) % 10
			t.between(ahead, 5, 8, "문에서 5~8칸 앞(등 뒤에는 깔지 않는다)")
			t.eq(#seat.offer, 3, "문 셋")
		end
		t.eq(gates[0], 4, "문 0 에 넷")
		t.eq(gates[5], 4, "문 5 에 넷")
		t.ok(not cells[4] and not cells[9], "칸 4, 9 는 누구의 칸도 아니다")
		local a = M.Rules.seatOf(m, "a")
		t.eq((a.mine - a.gate) % 10, 8, "처음 온 사람의 칸은 가장 가까운 자리")
		t.eq(a.skill, 1, "사람은 보통 실력 자리를 받는다")
		t.ok(a.noRide, "첫 판의 첫 함정에는 옆길이 없다")
	end
	-- 판마다 섞인다
	local seen = {}
	for seed = 1, 30 do
		local m = M.Rules.newMatch(seed, 0, { human("b", false) })
		seen[M.Rules.seatOf(m, "b").mine] = true
	end
	local kinds = 0
	for _ in seen do
		kinds += 1
	end
	t.ok(kinds >= 5, "판마다 내 칸이 달라진다")
end)

test("문: 지나면 고른 함정이 내 칸에 솟는다. 직전 종류는 문에 없다", function(t)
	local M = Mods.load(t)
	local Rules = M.Rules
	local m, seat = solo(M, false)
	local offer = table.clone(seat.offer)
	t.ok(offer[1] ~= offer[2] and offer[2] ~= offer[3] and offer[1] ~= offer[3], "문 셋은 서로 다르다")
	t.ok(Rules.enterCell(m, seat, seat.gate, 1, 3), "문을 지난다")
	local trap = Rules.trapOf(m, seat)
	t.ok(trap ~= nil, "함정이 생겼다")
	t.eq(trap.cell, seat.mine, "내 칸에")
	t.eq(trap.motion.kind, offer[3], "고른 문의 종류")
	t.eq(trap.pot, 2, "씨앗 2")
	t.eq(trap.motion.level, 0, "0단계")
	t.ok(not table.find(seat.offer, offer[3]), "직전에 깐 종류는 다음 문에 없다")
	t.eq(m.events[#m.events].e, "lay", "깔았다는 소식")
	-- 남의 문을 지나도 깔리지 않는다
	local other
	for _, s in m.seats do
		if s.gate ~= seat.gate then
			other = s
		end
	end
	other.pos = (seat.gate - 1) % 10
	other.posT = -100
	t.ok(Rules.enterCell(m, other, seat.gate, 2, 1), "남의 문을 지난다")
	t.eq(Rules.trapOf(m, other), nil, "남의 문에서는 깔리지 않는다")
	-- 이미 함정이 있으면 다시 깔리지 않는다
	local t2 = walk(M, m, seat, 1, (seat.gate + 9) % 10)
	t2 = walk(M, m, seat, t2, seat.gate)
	t.eq(Rules.trapOf(m, seat).id, trap.id, "한 바퀴 돌아도 같은 함정")
	t.ok(t2 > 30, "한 바퀴")
end)

test("문: 판이 얼마 안 남았으면 깔지 않는다", function(t)
	local M = Mods.load(t)
	local m, seat = solo(M, false)
	local late = m.endT - M.Rules.layMin(seat) + 1
	t.ok(M.Rules.enterCell(m, seat, seat.gate, late, 1), "문을 지난다")
	t.eq(M.Rules.trapOf(m, seat), nil, "깔지 않는다")
end)

test("항아리: 걸렸다 +2, 건너면 통째로, 자폭하면 4분의 1", function(t)
	local M = Mods.load(t)
	local Rules = M.Rules
	local m, seat = solo(M, false)
	Rules.enterCell(m, seat, seat.gate, 0, 1)
	local trap = Rules.trapOf(m, seat)
	-- 남 둘이 걸린다
	local victims = {}
	for _, s in m.seats do
		if s.id ~= seat.id and #victims < 2 then
			table.insert(victims, s)
		end
	end
	for index, v in victims do
		v.pos = (seat.mine - 1) % 10
		v.posT = -100
		t.ok(Rules.enterCell(m, v, seat.mine, 5 + index, nil), "남이 내 칸에 들어온다")
		t.ok(Rules.trapResult(m, v, seat.mine, "hit", 6 + index), "걸렸다")
	end
	t.eq(trap.pot, 6, "2 + 2 + 2")
	t.eq(seat.stats.hits, 2, "걸린 횟수")
	-- 걸린 사람은 점수를 잃지 않는다(칸 동전만 받았다)
	t.eq(victims[1].score, 0.25, "걸린 사람의 점수")
	local arrive = walk(M, m, seat, 0, seat.mine)
	local before = seat.score
	t.ok(Rules.trapResult(m, seat, seat.mine, "clear", arrive + 2.7), "건넜다")
	t.eq(seat.score, before + 6, "항아리가 통째로 들어온다")
	t.eq(Rules.trapOf(m, seat), nil, "함정이 사라진다")
	t.eq(seat.stats.bestPot, 6, "가장 큰 항아리")

	-- 자폭
	local m2, seat2 = solo(M, false)
	Rules.enterCell(m2, seat2, seat2.gate, 0, 1)
	Rules.trapOf(m2, seat2).pot = 10
	local at = walk(M, m2, seat2, 0, seat2.mine)
	local before2 = seat2.score
	t.ok(Rules.trapResult(m2, seat2, seat2.mine, "hit", at + 1), "내 함정에서 떨어졌다")
	t.eq(seat2.score, before2 + 2.5, "4분의 1만 남는다")
	t.eq(Rules.trapOf(m2, seat2), nil, "함정이 사라진다")
	t.eq(seat2.stats.boomLost, 10, "쏟은 항아리")
	-- 다음에 내 문을 지나면 새로 깐다
	walk(M, m2, seat2, at + 6, seat2.gate)
	t.ok(Rules.trapOf(m2, seat2) ~= nil, "다시 깔린다")
end)

test("옆길: 두 번까지, 탈 때마다 한 단계 오른다", function(t)
	local M = Mods.load(t)
	local Rules = M.Rules
	local m, seat = solo(M, false)
	m.endT = 10000 -- 시간 제한과 상관없이 본다
	Rules.enterCell(m, seat, seat.gate, 0, 1)
	local trap = Rules.trapOf(m, seat)
	local at = walk(M, m, seat, 0, seat.mine)
	t.ok(Rules.trapResult(m, seat, seat.mine, "ride", at + 2.8), "옆길 1")
	t.eq(trap.motion.level, 1, "1단계")
	t.eq(trap.rides, 1, "탄 횟수")
	t.ok(Rules.trapOf(m, seat) == trap, "함정은 그대로 있다")
	at = walk(M, m, seat, at + 3, (seat.mine - 1) % 10)
	at = walk(M, m, seat, at, seat.mine)
	t.ok(Rules.trapResult(m, seat, seat.mine, "ride", at + 2.8), "옆길 2")
	t.eq(trap.motion.level, 2, "2단계")
	at = walk(M, m, seat, at + 3, (seat.mine - 1) % 10)
	at = walk(M, m, seat, at, seat.mine)
	local ok, why = Rules.trapResult(m, seat, seat.mine, "ride", at + 2.8)
	t.ok(not ok, "세 번째는 안 된다: " .. tostring(why))
	t.eq(trap.motion.level, 2, "단계는 2 에서 멈춘다")
	t.ok(Rules.trapResult(m, seat, seat.mine, "clear", at + 2.9), "이제 건넌다")
	-- 남의 함정에는 옆길이 없다
	local other = m.seats[seat.id % 8 + 1]
	Rules.enterCell(m, seat, Rules.nextCell and 0 or M.Track.nextCell(seat.pos), at + 6)
	other.pos = nil
	Rules.enterCell(m, other, other.gate, at + 7, 1)
	local trap2 = Rules.trapOf(m, other)
	local third = m.seats[(seat.id + 1) % 8 + 1]
	third.pos = (trap2.cell - 1) % 10
	third.posT = -100
	Rules.enterCell(m, third, trap2.cell, at + 20)
	local ok2 = Rules.trapResult(m, third, trap2.cell, "ride", at + 23)
	t.ok(not ok2, "남의 함정에서 옆길은 받지 않는다")
end)

test("옆길: 첫 판의 첫 함정에는 없다. 판이 얼마 안 남아도 닫힌다", function(t)
	local M = Mods.load(t)
	local Rules = M.Rules
	local m, seat = solo(M, true)
	Rules.enterCell(m, seat, seat.gate, 0, 1)
	local trap = Rules.trapOf(m, seat)
	t.eq(m.forceHit[trap.id], 1, "첫 판의 첫 함정에는 로봇 하나가 꼭 걸린다(연출)")
	local at = walk(M, m, seat, 0, seat.mine)
	t.ok(not Rules.trapResult(m, seat, seat.mine, "ride", at + 2.8), "첫 함정에는 옆길이 없다")
	t.ok(Rules.trapResult(m, seat, seat.mine, "clear", at + 2.8), "건넌다")
	t.ok(not seat.noRide, "그다음부터는 옆길이 열린다")
	t.ok(Rules.rideOpen(0, false, Rules.RIDE_MIN + 1), "열림")
	t.ok(not Rules.rideOpen(0, false, Rules.RIDE_MIN - 1), "한 바퀴 남짓도 안 남았으면 닫힘")
	t.ok(not Rules.rideOpen(2, false, 100), "두 번 탔으면 닫힘")
end)

test("내 함정을 겪지 않고 넘어오면: 옆길로 치고, 닫혀 있었으면 자폭으로 친다", function(t)
	local M = Mods.load(t)
	local Rules, Track = M.Rules, M.Track
	local m, seat = solo(M, false)
	Rules.enterCell(m, seat, seat.gate, 0, 1)
	local trap = Rules.trapOf(m, seat)
	local at = walk(M, m, seat, 0, seat.mine)
	t.ok(Rules.enterCell(m, seat, Track.nextCell(seat.mine), at + 3), "결과를 알리지 않고 다음 칸으로")
	t.eq(trap.rides, 1, "옆길로 친다")
	-- 옆길이 닫힌 뒤에는 자폭
	trap.rides = 2
	seat.pos = (seat.mine - 1) % 10
	seat.posT = at
	Rules.enterCell(m, seat, seat.mine, at + 10)
	local before = seat.score
	t.ok(Rules.enterCell(m, seat, Track.nextCell(seat.mine), at + 13), "다음 칸으로")
	t.eq(Rules.trapOf(m, seat), nil, "함정이 사라졌다")
	t.eq(seat.score, before + trap.pot * 0.25 + 0.25, "4분의 1 과 칸 동전")
end)

test("판 시간 150초, 끝나면 남은 항아리는 절반", function(t)
	local M = Mods.load(t)
	local Rules = M.Rules
	local m, seat = solo(M, false)
	t.eq(m.endT - m.t0, 150, "판 길이")
	Rules.enterCell(m, seat, seat.gate, 0, 1)
	-- 끝날 때까지 정상으로 달린다(서 있으면 항아리가 샌다)
	seat.pos, seat.posT = 2, 145
	Rules.trapOf(m, seat).pot = 9
	t.ok(not Rules.tick(m, 149.9), "아직 안 끝났다")
	local before = seat.score
	t.ok(Rules.tick(m, 150), "끝났다")
	t.eq(m.phase, "result", "결과")
	t.eq(seat.score, before + 4.5, "남은 항아리의 절반")
	t.eq(#m.result.ranks, 8, "순위 여덟 줄")
	t.eq(m.result.ranks[1].seat, seat.id, "1위")
	t.ok(not Rules.enterCell(m, seat, (seat.gate + 1) % 10, 151), "끝난 뒤에는 받지 않는다")
	for index = 2, 8 do
		t.ok(m.result.ranks[index - 1].score >= m.result.ranks[index].score, "점수 순")
	end
end)

test("서 있으면 샌다: 10초 넘게 칸을 넘지 않으면 1초에 1점", function(t)
	local M = Mods.load(t)
	local Rules = M.Rules
	local m, seat = solo(M, false)
	Rules.enterCell(m, seat, seat.gate, 0, 1)
	local trap = Rules.trapOf(m, seat)
	trap.pot = 5
	Rules.tick(m, 9.9)
	t.eq(trap.pot, 5, "10초까지는 그대로")
	Rules.tick(m, 11.01)
	t.eq(trap.pot, 4, "11초에 1점 샌다")
	Rules.tick(m, 13.5)
	t.eq(trap.pot, 2, "13초에 3점")
	Rules.tick(m, 30)
	t.eq(trap.pot, 0, "0 아래로는 안 간다")
	-- 다시 달리면 멈춘다
	trap.pot = 5
	Rules.enterCell(m, seat, (seat.gate + 1) % 10, 31)
	Rules.tick(m, 35)
	t.eq(trap.pot, 5, "칸을 넘으면 새지 않는다")
end)

test("칸 순서 검사: 건너뛰기, 거꾸로, 너무 빠름, 두 번 겪기", function(t)
	local M = Mods.load(t)
	local Rules, Track = M.Rules, M.Track
	local m, seat = solo(M, false)
	m.endT = 10000 -- 판 시간 때문에 거절되는 것과 섞이지 않게
	local g = seat.gate
	t.ok(not Rules.enterCell(m, seat, (g + 1) % 10, 0), "문이 아닌 칸에서 시작할 수 없다")
	t.ok(Rules.enterCell(m, seat, g, 0, 1), "문")
	t.ok(not Rules.enterCell(m, seat, (g + 2) % 10, 10), "한 칸 건너뛰기")
	t.ok(not Rules.enterCell(m, seat, (g - 1) % 10, 10), "거꾸로")
	t.ok(not Rules.enterCell(m, seat, g, 10), "같은 칸 또")
	t.ok(not Rules.enterCell(m, seat, 3.5, 10), "없는 칸")
	t.ok(not Rules.enterCell(m, seat, 0 / 0, 10), "NaN")
	t.ok(not Rules.enterCell(m, seat, (g + 1) % 10, 1.5), "너무 빠르다(1.5초)")
	t.ok(Rules.enterCell(m, seat, (g + 1) % 10, 2.5), "조금 빠른 것은 받는다(2.5초)")
	t.eq(seat.score, 0.5, "칸 동전 둘")
	-- 끝 칸은 도는 길만큼 더 걸린다
	seat.pos, seat.posT = 4, 100
	t.ok(not Rules.enterCell(m, seat, 5, 102.5), "끝 칸을 2.5초에")
	t.ok(Rules.enterCell(m, seat, 5, 100 + Track.minCellTime(4) + 0.01), "끝 칸의 최소 시간")
	-- 함정 결과: 그 칸에 있어야 하고, 한 번만
	local owner = m.seats[seat.id % 8 + 1]
	owner.pos = nil
	Rules.enterCell(m, owner, owner.gate, 0, 1)
	local trap = Rules.trapOf(m, owner)
	seat.pos, seat.posT = (trap.cell - 1) % 10, 200
	t.ok(not Rules.trapResult(m, seat, trap.cell, "hit", 204), "그 칸에 있지 않다")
	Rules.enterCell(m, seat, trap.cell, 205)
	t.ok(not Rules.trapResult(m, seat, trap.cell, "clear", 205.5), "0.5초 만에 건널 수 없다")
	t.ok(not Rules.trapResult(m, seat, trap.cell, "뭐", 208), "모르는 결과")
	t.ok(Rules.trapResult(m, seat, trap.cell, "hit", 206), "걸렸다")
	t.eq(trap.pot, 4, "+2")
	t.ok(not Rules.trapResult(m, seat, trap.cell, "hit", 206.5), "같은 함정에 두 번 걸릴 수 없다")
	t.ok(not Rules.trapResult(m, seat, trap.cell, "clear", 208), "걸린 뒤에 건넜다고 할 수 없다")
	t.eq(trap.pot, 4, "그대로")
	-- 떨어졌으면 그 칸에서 더 오래 걸린다
	local release = Rules.releaseTime(205, 206)
	t.near(release, 205 + 3 + 1.5, 1e-9, "다시 서는 시각")
	t.ok(not Rules.enterCell(m, seat, Track.nextCell(trap.cell), 208.2), "떨어졌는데 3.2초 만에 다음 칸")
	t.ok(Rules.enterCell(m, seat, Track.nextCell(trap.cell), release + 0.2), "다시 선 뒤")
end)

test("같은 사람이 이어서 걸리면 1점. 사이에 남이 걸리면 다시 2점", function(t)
	local M = Mods.load(t)
	local Rules = M.Rules
	local m, seat = solo(M, false)
	m.endT = 10000
	Rules.enterCell(m, seat, seat.gate, 0, 1)
	local trap = Rules.trapOf(m, seat)
	local a, b = m.seats[seat.id % 8 + 1], m.seats[(seat.id + 1) % 8 + 1]
	local at = 10
	local function fall(who)
		at += 40
		who.pos, who.posT, who.fellT = (seat.mine - 1) % 10, -100, nil
		assert(Rules.enterCell(m, who, seat.mine, at))
		assert(Rules.trapResult(m, who, seat.mine, "hit", at + 1))
	end
	fall(a)
	t.eq(trap.pot, 4, "처음 +2")
	fall(a)
	t.eq(trap.pot, 5, "이어서 +1")
	fall(b)
	t.eq(trap.pot, 7, "다른 사람 +2")
	fall(a)
	t.eq(trap.pot, 9, "다시 +2")
end)

test(
	"자폭을 '그냥 떨어졌다'로 속일 수 없다. 옆길은 들어설 때 열려 있었으면 끝까지 열려 있다",
	function(t)
		local M = Mods.load(t)
		local Rules = M.Rules
		local m, seat = solo(M, false)
		Rules.enterCell(m, seat, seat.gate, 0, 1)
		local at = walk(M, m, seat, 0, seat.mine)
		t.ok(Rules.trapResult(m, seat, seat.mine, "fall", at + 1), "그냥 떨어졌다고 알린다")
		t.eq(seat.stats.booms, 1, "자폭으로 친다")
		t.eq(Rules.trapOf(m, seat), nil, "함정이 사라진다")
		-- 들어설 때 막 열려 있었고, 지나는 동안 시간이 넘어갔다
		local m2, seat2 = solo(M, false)
		Rules.enterCell(m2, seat2, seat2.gate, 0, 1)
		local at2 = walk(M, m2, seat2, 0, seat2.mine)
		m2.endT = at2 + Rules.RIDE_MIN + 0.5
		t.ok(Rules.trapResult(m2, seat2, seat2.mine, "ride", at2 + 2.8), "옆길을 받아 준다")
		local m3, seat3 = solo(M, false)
		Rules.enterCell(m3, seat3, seat3.gate, 0, 1)
		local at3 = walk(M, m3, seat3, 0, seat3.mine)
		m3.endT = at3 + Rules.RIDE_MIN - 1.5
		t.ok(not Rules.trapResult(m3, seat3, seat3.mine, "ride", at3 + 2.8), "들어설 때 이미 닫혀 있었으면 안 된다")
	end
)

test("두 번 거두기: 거둔 뒤의 요청은 받지 않는다", function(t)
	local M = Mods.load(t)
	local Rules = M.Rules
	local m, seat = solo(M, false)
	Rules.enterCell(m, seat, seat.gate, 0, 1)
	local at = walk(M, m, seat, 0, seat.mine)
	t.ok(Rules.trapResult(m, seat, seat.mine, "clear", at + 2.8), "거뒀다")
	local score = seat.score
	t.ok(not Rules.trapResult(m, seat, seat.mine, "clear", at + 2.9), "또 거둘 수 없다")
	t.ok(not Rules.trapResult(m, seat, seat.mine, "ride", at + 2.9), "거둔 뒤 옆길도 안 된다")
	t.eq(seat.score, score, "점수 그대로")
end)

test("솟는 2초: 그 전에 칸에 들어온 사람에게는 해가 없다", function(t)
	local M = Mods.load(t)
	local Rules = M.Rules
	local m, seat = solo(M, false)
	local a, b = m.seats[seat.id % 8 + 1], m.seats[(seat.id + 1) % 8 + 1]
	-- a 는 함정이 솟을 때 이미 그 칸에 있다. b 는 솟는 중에 들어온다.
	a.pos, a.posT = seat.mine, -1
	Rules.enterCell(m, seat, seat.gate, 0, 1)
	local trap = Rules.trapOf(m, seat)
	t.ok(a.immune, "그 칸에 있던 사람")
	b.pos, b.posT = (seat.mine - 1) % 10, -100
	Rules.enterCell(m, b, seat.mine, 1.5)
	t.ok(b.immune, "솟는 중에 들어온 사람")
	t.ok(Rules.trapResult(m, a, seat.mine, "hit", 2.5), "떨어졌다고 알려도")
	t.eq(trap.pot, 2, "항아리는 그대로다")
	t.eq(a.stats.falls, 1, "떨어진 횟수에는 든다")
	-- 다 솟은 뒤에 들어온 사람은 걸린다
	local c = m.seats[(seat.id + 2) % 8 + 1]
	c.pos, c.posT = (seat.mine - 1) % 10, -100
	Rules.enterCell(m, c, seat.mine, 2.1)
	t.ok(not c.immune, "다 솟은 뒤")
	t.ok(Rules.trapResult(m, c, seat.mine, "hit", 3), "걸렸다")
	t.eq(trap.pot, 4, "+2")
end)

test("나감·들어옴: 함정이 사라지고 로봇이 자리를 받는다. 늦으면 구경", function(t)
	local M = Mods.load(t)
	local Rules = M.Rules
	local m = Rules.newMatch(7, 0, { human("a"), human("b") })
	local a = Rules.seatOf(m, "a")
	Rules.enterCell(m, a, a.gate, 0, 1)
	a.score = 7
	t.ok(Rules.trapOf(m, a) ~= nil, "함정이 있다")
	local seat = Rules.leave(m, "a")
	t.eq(seat.id, a.id, "그 자리")
	t.ok(a.bot, "로봇이 받는다")
	t.eq(m.cells[a.mine], nil, "함정이 사라진다")
	t.eq(a.score, 7, "점수는 남는다")
	t.eq(Rules.seatOf(m, "a"), nil, "이제 그 사람의 자리가 아니다")
	-- 들어옴: 로봇 자리를 받는다
	local got = Rules.join(m, human("c", true), 50)
	t.ok(got ~= nil and not got.bot, "로봇 자리를 받았다")
	t.eq(got.pos, nil, "내 문에서 시작한다")
	t.eq(Rules.seatOf(m, "c").id, got.id, "자리 찾기")
	-- 40초 아래로 남았으면 구경
	t.eq(Rules.join(m, human("d"), 150 - 39), nil, "구경")
	-- 여덟이 다 사람이면 자리가 없다
	local humans = {}
	for i = 1, 8 do
		humans[i] = human("h" .. i)
	end
	local full = Rules.newMatch(9, 0, humans)
	t.eq(Rules.join(full, human("z"), 10), nil, "자리가 없다")
	for _, s in full.seats do
		t.ok(not s.bot, "모두 사람")
	end
end)

test("화면에 보내는 판: 함수나 섞인 표가 없다", function(t)
	local M = Mods.load(t)
	local Rules = M.Rules
	local m, seat = solo(M, false)
	Rules.enterCell(m, seat, seat.gate, 0, 1)
	local function plain(value, path)
		local kind = type(value)
		if kind == "table" then
			t.ok(getmetatable(value) == nil, "메타테이블 없음: " .. path)
			for key, item in value do
				plain(item, path .. "." .. tostring(key))
			end
		else
			t.ok(kind == "number" or kind == "string" or kind == "boolean", "보낼 수 있는 값: " .. path .. " (" .. kind .. ")")
		end
	end
	plain(Rules.snapshot(m), "snapshot")
	plain(m.events, "events")
end)
