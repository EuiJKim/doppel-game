-- 퍼즐이 풀리는지를 계산으로 증명한다(화면·통신 없이 쪽 자료와 규칙만으로).
--   (가) 처음 상태에서는 넘김 탭에 갈 수 없다("넉넉한" 뜀 한도로도)
--   (나) 풀이 순서대로 장치를 다루면 갈 수 있다("조심스러운" 뜀 한도로)
--   (다) 혼자서도 된다(장치에서 손을 떼면 되돌아가는 시간까지 따진다)
--   (라) 스티커 15개에 모두 닿을 수 있다

local Check = require("../harness/Check")
local Solver = require("../harness/Solver")
local test = Check.test

local function modules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local function load(name)
		return sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return { Config = load("Config"), Rules = load("Rules"), Pages = load("Pages"), PieceInfo = load("PieceInfo") }
end

Check.group("퍼즐 증명")

test("쪽 자료가 올바르다(다섯 쪽, 바닥이 빈틈없이 덮임, 이름이 약속 목록에 있음)", function(t)
	local m = modules(t)
	t.eq(m.Pages.count, m.Config.PAGES, "쪽 수")
	for index = 1, m.Config.PAGES do
		local page = m.Pages.get(index)
		t.eq(page.index, index, "쪽 번호")
		t.eq(m.Pages.validate(page), {}, index .. "쪽 자료 검사")
		t.eq(#page.stickers, m.Config.STICKERS_PER_PAGE, index .. "쪽 스티커 수")
		t.ok(page.name ~= "" and page.hint ~= "", index .. "쪽 이름과 힌트")
		for _, def in page.pieces do
			t.ok(m.PieceInfo.has(def.piece), index .. "쪽 조각 이름이 약속 목록에 있다: " .. def.piece)
		end
		local kinds = {}
		for _, def in page.mechs do
			kinds[def.kind] = true
		end
		t.ok(next(kinds) ~= nil, index .. "쪽에 장치가 있다")
		t.ok(m.Rules.startPlatform(page, m.Rules.staticSnap(page, {}, page.night)), index .. "쪽 시작점이 발판 위다")
	end
	t.eq(m.Pages.get(m.Config.PAGES).tab, nil, "마지막 쪽에는 넘김 탭이 없다")
end)

test("네 가지 장치(당김 탭, 돌림판, 덮개, 줄)가 모두 쓰인다", function(t)
	local m = modules(t)
	local seen = {}
	for index = 1, m.Config.PAGES do
		for _, def in m.Pages.get(index).mechs do
			seen[def.kind] = true
		end
	end
	for _, kind in { "pull", "wheel", "flap", "string" } do
		t.ok(seen[kind], "장치 종류 " .. kind)
	end
end)

for index = 1, 4 do
	test(index .. "쪽 (가) 처음 상태에서는 넘김 탭에 갈 수 없다", function(t)
		local m = modules(t)
		local solver = Solver.new(m, index, {})
		t.eq(solver:canReachTab(m.Config.Jump.generous), false, "넉넉하게 뛰어도 닿지 않는다")
		t.eq(solver:canReachTab(m.Config.Jump.careful), false, "조심스럽게 뛰면 당연히 닿지 않는다")
	end)

	test(index .. "쪽 (나)(다) 혼자서 풀이를 따라가면 넘김 탭에 선다", function(t)
		local m = modules(t)
		local solver = Solver.new(m, index, {})
		local ok, why = solver:run()
		t.ok(ok, "풀이 따라가기: " .. tostring(why) .. "\n" .. table.concat(solver.log, "\n"))
		if ok then
			local onTab, whyTab = solver:gotoTab()
			t.ok(onTab, "넘김 탭 위에 선다: " .. tostring(whyTab) .. "\n" .. table.concat(solver.log, "\n"))
			-- 혼자일 때 필요한 사람 수는 1명. 탭 위에서 5초를 버틸 수 있어야 한다(발판이 사라지지 않는다).
			local stay = solver:advance(m.Config.Vote.seconds + 0.5)
			t.ok(stay, "넘김 탭 위에서 투표 시간만큼 서 있을 수 있다")
			t.ok(solver.t - 100 < 240, "혼자서 4분 안에 끝난다: " .. math.floor(solver.t - 100) .. "초")
		end
	end)

	test(index .. "쪽 (라) 풀이에서 스티커 세 장을 모두 줍는다", function(t)
		local m = modules(t)
		local solver = Solver.new(m, index, {})
		local ok, why = solver:run()
		t.ok(ok, "풀이 따라가기: " .. tostring(why))
		for slot = 1, m.Config.STICKERS_PER_PAGE do
			t.ok(solver.found[slot], index .. "쪽 스티커 " .. slot)
		end
	end)

	test(index .. "쪽: 친구가 장치를 잡아 줘도 풀린다", function(t)
		local m = modules(t)
		local solver = Solver.new(m, index, { friend = true })
		local ok, why = solver:run()
		t.ok(ok, "풀이 따라가기: " .. tostring(why))
		t.ok(ok and solver:gotoTab(), "넘김 탭 위에 선다")
	end)
end

test("5쪽 (라) 스티커 세 장에 닿을 수 있다(셋째는 용의 마디가 둘 접힌 뒤)", function(t)
	local m = modules(t)
	local solver = Solver.new(m, 5, {})
	local page = solver.page
	t.ok(solver:step({ sticker = 1 }), "스티커 1")
	t.ok(solver:step({ sticker = 2 }), "스티커 2")
	local ok = solver:step({ sticker = 3 })
	t.eq(ok, false, "마디가 접히기 전에는 셋째 스티커가 없다")
	solver.book.dragon.tabs = 2
	t.ok(solver:step({ sticker = 3 }), "마디가 둘 접히면 셋째 스티커가 나온다")
	-- 용의 탭은 쉬는 동안 차례대로만 내려온다.
	for number = 1, 3 do
		local def = m.Rules.findMech(page, "dtab" .. number)
		t.ok(def, "용의 탭 " .. number)
		for rest = 0, 3 do
			local snap = m.Rules.staticSnap(page, {}, page.night, rest, 0)
			t.eq(
				m.Rules.holds(def.when, snap),
				rest == number,
				"탭 " .. number .. " 은 " .. number .. "번째 쉼에만 내려온다(rest=" .. rest .. ")"
			)
		end
	end
end)

test("풀이를 건너뛰면 실패한다(증명이 헐겁지 않은지)", function(t)
	local m = modules(t)
	-- 1쪽: 다리를 내리지 않고 가운데로 가려 하면 길이 없다.
	local solver = Solver.new(m, 1, {})
	local ok = solver:run({ { go = "mid" } })
	t.eq(ok, false, "1쪽: 탭을 당기지 않으면 강을 못 건넌다")
	-- 1쪽: 열쇠 없이 동쪽으로 가려 하면 문이 막는다.
	solver = Solver.new(m, 1, {})
	ok = solver:run({ { hold = "tab" }, { go = "mid" }, { go = "east" } })
	t.eq(ok, false, "1쪽: 열쇠가 없으면 문을 못 지난다")
	-- 3쪽: 파도를 일으키지 않으면 배가 중간에서 멈춰 동쪽에 닿지 못한다.
	solver = Solver.new(m, 3, {})
	ok = solver:run({ { go = "boat" }, { hold = "rope" } })
	t.eq(ok, false, "3쪽: 파도 없이는 줄이 끝까지 당겨지지 않는다")
	-- 4쪽: 등불을 다 켜지 않으면 줄을 쓸 수 없다.
	solver = Solver.new(m, 4, {})
	ok = solver:run({ { press = "lamp1" }, { press = "lamp2" }, { hold = "string" } })
	t.eq(ok, false, "4쪽: 등불 둘로는 줄이 내려오지 않는다")
	-- 2쪽: 낮에는 구름 다리가 없다.
	solver = Solver.new(m, 2, {})
	ok = solver:run({ { go = "top" }, { go = "cloud1" } })
	t.eq(ok, false, "2쪽: 낮에는 구름 다리가 없다")
end)

test("혼자서는 손을 떼면 장치가 되돌아간다(시간 계산이 실제로 들어간다)", function(t)
	local m = modules(t)
	-- 1쪽: 탭을 당긴 뒤 한참 기다리면 다리가 다시 올라가 건널 수 없다.
	local solver = Solver.new(m, 1, {})
	t.ok(solver:run({ { hold = "tab" } }), "탭 당기기")
	t.ok(solver:value("tab") >= 0.99, "다 당겨졌다")
	solver:advance(30)
	t.ok(solver:value("tab") < 0.1, "30초 뒤에는 되돌아갔다")
	t.eq((solver:run({ { go = "mid" } })), false, "되돌아간 뒤에는 못 건넌다")
end)
