-- 사람 모형이 실제 규칙으로 싸운다. 기준은 numbers.md 의 "자동 시험 통과 기준".
-- 시간을 아끼려고 사람 수를 줄였다. 큰 표는 lune run tools/rates.luau 로 따로 뽑는다.
local Bot = require("../harness/DuelBot")
local Check = require("../harness/Check")
local rules = require("../harness/Rules")

local test = Check.test
Check.group("사람 모형")

local function careers(kind, from, to, fights, stop)
	local firsts, seconds, quiet = {}, {}, {}
	local hits = { train = 0, boulder = 0, arm = 0, steam = 0 }
	local total, time, weapons, opening = 0, 0, 0, 0
	for person = from, to do
		local seen, lost, first = {}, 0, 99
		for index = 1, fights do
			local state = Bot.fight(rules, kind, { seed = person * 1000 + index, seen = seen, lost = lost })
			time += state.t
			weapons += state.stats.weapons
			table.insert(quiet, state.stats.quiet)
			for name, count in state.stats.hits do
				hits[name] += count
				total += count
			end
			if state.over == "win" then
				first = math.min(first, index)
				opening += if index == 1 then 1 else 0
				table.insert(seconds, state.t)
				if stop then
					break
				end
			else
				lost += 1
			end
		end
		table.insert(firsts, first)
	end
	table.sort(firsts)
	table.sort(quiet)
	return { firsts = firsts, seconds = seconds, quiet = quiet, hits = hits, total = total, every = time / weapons, opening = opening }
end

for part = 0, 1 do
	test("보통 사람은 첫 판에 대개 지고 3~6번째에 이긴다 (" .. part + 1 .. ")", function(t)
		local out = careers("normal", 1 + part * 12, 12 + part * 12, 8, true)
		t.between(out.firsts[6], 3, 6, "첫 승리 가운데값")
		t.ok(out.opening <= 3, "첫 판 승리가 드물다: " .. out.opening)
		local good = 0
		for _, value in out.seconds do
			good += if value >= 60 and value <= 150 then 1 else 0
		end
		t.ok(good / #out.seconds >= 0.8, "이긴 판이 60~150초")
		t.ok(out.quiet[math.ceil(#out.quiet * 0.9)] <= 4, "부서짐 사이가 4초 안")
		t.ok(out.every <= 15, "무기가 15초에 한 번 이상 부서진다: " .. out.every)
		for kind, count in out.hits do
			t.between(count / out.total, 0.08, 0.5, "맞은 원인의 몫 " .. kind)
		end
	end, 22)
end

test("느린 사람도 열두 번 안에 이긴다", function(t)
	local out = careers("slow", 1, 10, 12, true)
	t.ok(out.firsts[9] <= 12, "열에 아홉이 이긴다: " .. out.firsts[9])
	t.between(out.firsts[5], 4, 11, "가운데값")
end, 26)

test("빠른 사람은 한두 번에 이기지만 첫 판이 거저는 아니다", function(t)
	local out = careers("fast", 1, 12, 3, true)
	t.between(out.firsts[6], 1, 2, "첫 승리 가운데값")
	t.ok(out.total > 0, "맞기도 한다")
end, 8)

test("반응 0.5초에 실수 없는 사람은 한 번도 안 맞는다", function(t)
	for person = 1, 36 do
		local state = Bot.fight(
			rules,
			"perfect",
			{ seed = person * 31, seen = if person % 2 == 0 then { train = 9, boulder = 9, arm = 9, steam = 9 } else {} }
		)
		t.eq(state.over, "win", "이긴다, 씨앗 " .. person)
		t.eq(state.maxLives - state.lives, 0, "안 맞는다, 씨앗 " .. person)
	end
end, 14)

test("가만히 서 있으면 진다", function(t)
	for seed = 1, 12 do
		t.eq(Bot.fight(rules, "still", { seed = seed }).over, "lose", "씨앗 " .. seed)
	end
end, 3)
