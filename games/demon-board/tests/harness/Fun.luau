-- 재미의 대리 지표(docs/design.md 의 표)를 로봇으로 잰다. tools/funmetrics.luau 와 시험이 함께 쓴다.

local Runner = require("./Runner")

local Fun = {}

local function median(list)
	local sorted = table.clone(list)
	table.sort(sorted)
	local n = #sorted
	if n == 0 then
		return 0
	end
	return if n % 2 == 1 then sorted[(n + 1) // 2] else (sorted[n // 2] + sorted[n // 2 + 1]) / 2
end

local function maxOf(list)
	local best = -math.huge
	for _, value in list do
		best = math.max(best, value)
	end
	return best
end

local function mean(list)
	local sum = 0
	for _, value in list do
		sum += value
	end
	return if #list > 0 then sum / #list else 0
end

local function column(games, key)
	local out = {}
	for _, game in games do
		if game[key] ~= nil then
			table.insert(out, game[key])
		end
	end
	return out
end

local function winRate(games)
	local wins = 0
	for _, game in games do
		if game.won then
			wins += 1
		end
	end
	return if #games > 0 then wins / #games * 100 else 0
end

local function jaccard(a, b)
	local set, both, either = {}, 0, 0
	for _, id in a do
		set[id] = true
		either += 1
	end
	local seen = {}
	for _, id in b do
		if not seen[id] then
			seen[id] = true
			if set[id] then
				both += 1
			else
				either += 1
			end
		end
	end
	return if either > 0 then both / either else 0
end

local function mmss(seconds)
	return string.format("%d:%02d", seconds // 60, math.floor(seconds % 60))
end

-- 살 수 있는 칸을 싼 것부터 산다(판이 끝난 뒤의 사람 흉내).
local function spend(P, tree, shards)
	while true do
		local buy = P.Meta.next(tree, shards)
		if not buy then
			return shards
		end
		shards -= P.Meta.cost(tree, buy.id)
		tree[buy.id] = (tree[buy.id] or 0) + 1
	end
end
Fun.spend = spend

-- seeds 개의 씨앗으로 모든 줄을 잰다. 돌려주는 값: 줄 목록, 원자료.
function Fun.measure(P, seeds: number, progress: ((string) -> ())?)
	local say = progress or function() end
	local function batch(bot, runs, tree, offset)
		local games = {}
		for seed = 1, seeds do
			games[seed] = Runner.play(P, { seed = seed + (offset or 0), bots = { bot }, runs = runs, tree = tree })
		end
		return games
	end

	say("가만 로봇(첫 판)")
	local idle = batch("idle", 0)
	say("느긋 로봇(첫 판)")
	local relaxed = batch("relaxed", 0)
	say("보통 로봇(둘째 판, 강화 없음)")
	local normal = batch("normal", 1)
	say("계산 로봇(둘째 판, 강화 없음)")
	local calc = batch("calc", 1)
	say("선언 무시 로봇(둘째 판, 강화 없음)")
	local ignore = batch("ignore", 1)

	say("보통 로봇의 열 판(판마다 조각으로 강화)")
	local career = {} -- [판 번호] = 그 판들의 목록
	local trees = {}
	local buyable, careerGames = 0, 0
	for index = 1, 10 do
		career[index] = {}
	end
	for seed = 1, seeds do
		local tree, shards = {}, 0
		for index = 1, 10 do
			local game = Runner.play(P, { seed = seed * 1000 + index, bots = { "normal" }, runs = index - 1, tree = table.clone(tree) })
			table.insert(career[index], game)
			shards += game.shards
			careerGames += 1
			if P.Meta.next(tree, shards) then
				buyable += 1
			end
			shards = spend(P, tree, shards)
		end
		trees[seed] = tree
	end
	say("열 판치 강화를 든 보통 로봇")
	local upgraded = {}
	for seed = 1, seeds do
		upgraded[seed] = Runner.play(P, { seed = seed, bots = { "normal" }, runs = 1, tree = trees[seed] })
	end

	local all = {}
	for _, games in { relaxed, normal, calc, ignore, upgraded } do
		for _, game in games do
			table.insert(all, game)
		end
	end
	for index = 1, 10 do
		for _, game in career[index] do
			table.insert(all, game)
		end
	end

	local rows = {}
	local function row(name, limit, value, pass, where)
		table.insert(rows, { name = name, limit = limit, value = value, pass = pass, where = where })
	end

	-- 1
	local first = maxOf(column(idle, "firstReward"))
	local noReward = seeds - #column(idle, "firstReward")
	row(
		"첫 보상까지(아무것도 안 눌러도)",
		"5초 이하",
		string.format("가장 늦은 판 %.1f초", first),
		first <= 5 and noReward == 0,
		"가만 로봇"
	)
	-- 2
	local own = column(relaxed, "firstOwn")
	local ownMax = maxOf(own)
	row(
		'첫 "내 행동 → 보상"까지',
		"20초 이하",
		string.format("중앙값 %.1f초, 가장 늦은 판 %.1f초 (못 본 판 %d)", median(own), ownMax, seeds - #own),
		ownMax <= 20 and #own == seeds,
		"느긋 로봇: 내가 놓은 탑의 첫 처치"
	)
	-- 3
	local card = maxOf(column(relaxed, "firstCard"))
	row(
		"첫 카드까지",
		"45초 이하",
		string.format("가장 늦은 판 %.1f초", card),
		card <= 45 and #column(relaxed, "firstCard") == seeds,
		"느긋 로봇"
	)
	-- 4
	local within = 0
	for _, game in relaxed do
		if game.firstCounter and game.firstCounter <= 75 then
			within += 1
		end
	end
	row(
		"첫 받아침까지(느긋 봇)",
		"75초 이하, 95%",
		string.format("%.1f%% (중앙값 %.1f초)", within / seeds * 100, median(column(relaxed, "firstCounter"))),
		within / seeds >= 0.95,
		"느긋 로봇"
	)
	-- 5
	local rates = {
		string.format("느긋 %.0f", mean(column(relaxed, "perMinute"))),
		string.format("보통 %.0f", mean(column(normal, "perMinute"))),
		string.format("계산 %.0f", mean(column(calc, "perMinute"))),
	}
	local lowest = math.min(mean(column(relaxed, "perMinute")), mean(column(normal, "perMinute")), mean(column(calc, "perMinute")))
	row("분당 보상 사건", "판 평균 20 이상", table.concat(rates, ", "), lowest >= 20, "같은 종류 0.5초 안은 1번")
	-- 6
	local gaps, worst, over, played = {}, 0, 0, 0
	for _, pair in { { "느긋", relaxed }, { "보통", normal }, { "계산", calc } } do
		local list = column(pair[2], "longestGap")
		worst = math.max(worst, maxOf(list))
		for _, gap in list do
			played += 1
			if gap > 8 then
				over += 1
			end
		end
		table.insert(gaps, string.format("%s %.1f초", pair[1], maxOf(list)))
	end
	row(
		"보상 사이 가장 긴 빈틈",
		"8초 이하",
		string.format("가장 긴 판: %s. 8초를 넘긴 판 %d / %d", table.concat(gaps, ", "), over, played),
		worst <= 8,
		"결과 화면은 빼고 잰다"
	)
	-- 7
	local lengths = {}
	local parts = {}
	for _, pair in { { "느긋", relaxed }, { "보통", normal }, { "계산", calc } } do
		local seconds = column(pair[2], "seconds")
		for _, value in seconds do
			table.insert(lengths, value)
		end
		table.insert(parts, string.format("%s %s", pair[1], mmss(median(seconds))))
	end
	local mid, long = median(lengths), maxOf(lengths)
	row(
		"빠른 판 길이",
		"중앙값 4~5분, 가장 긴 판 5분 30초 이하",
		string.format("중앙값 %s (%s), 가장 긴 판 %s", mmss(mid), table.concat(parts, ", "), mmss(long)),
		mid >= 240 and mid <= 300 and long <= 330,
		"세 로봇의 판을 모두 합쳐서"
	)
	-- 8
	local lies, raids, note = 0, 0, nil
	for _, game in all do
		raids += #game.plans
		if not game.honest then
			lies += 1
			note = game.honestNote
		end
	end
	row(
		"선언 = 실행",
		"모든 습격에서 100%",
		string.format("%d판 %d습격 중 어긋난 판 %d%s", #all, raids, lies, if note then " (" .. note .. ")" else ""),
		lies == 0,
		"나온 순서까지 같고, 예산 안, 선언 유닛이 예산의 절반 이상"
	)
	-- 9
	local can, total = 0, 0
	for _, games in { relaxed, normal, calc } do
		for _, game in games do
			can += game.affordable
			total += game.declares
		end
	end
	row(
		"선언 시점에 상성 탑을 살 수 있었나",
		"95% 이상",
		string.format("%.1f%% (%d / %d 습격)", can / total * 100, can, total),
		can / total >= 0.95,
		"새로 짓거나, 지은 상성 탑을 올릴 골드"
	)
	-- 10
	local overlaps = {}
	for _, games in { normal, calc } do
		for seed = 1, seeds - 1 do
			table.insert(overlaps, jaccard(games[seed].cards, games[seed + 1].cards))
		end
	end
	row(
		"카드 조합의 다양성",
		"두 판의 카드 겹침 평균 0.5 이하(15장)",
		string.format("%.2f", mean(overlaps)),
		mean(overlaps) <= 0.5,
		"보통·계산 로봇, 이웃한 씨앗끼리"
	)
	-- 11
	local useless, offers = 0, 0
	for _, game in all do
		useless += game.uselessOffers
		offers += game.offers
	end
	row(
		"쓸모없는 3장",
		"1% 이하",
		string.format("%.2f%% (%d / %d 번)", useless / offers * 100, useless, offers),
		useless / offers <= 0.01,
		"석 장 모두 붙을 탑이 없는 경우"
	)
	-- 12
	row("느긋 봇의 첫 판 승률", "90% 이상", string.format("%.1f%%", winRate(relaxed)), winRate(relaxed) >= 90, "")
	-- 13
	local later = {}
	local perGame = {}
	for index = 1, 10 do
		if index >= 2 then
			for _, game in career[index] do
				table.insert(later, game)
			end
		end
		table.insert(perGame, string.format("%.0f", winRate(career[index])))
	end
	local rate = winRate(later)
	row(
		"보통 봇의 2~10판 승률",
		"60~75%",
		string.format("%.1f%% (판마다: %s)", rate, table.concat(perGame, " ")),
		rate >= 60 and rate <= 75,
		"판마다 조각으로 싼 칸부터 강화"
	)
	-- 14
	local least = math.huge
	for _, game in all do
		least = math.min(least, game.shards)
	end
	local lostShards = {}
	for _, game in all do
		if not game.won then
			table.insert(lostShards, game.shards)
		end
	end
	row(
		"지는 판 포함, 판 끝 기억 조각",
		"20 이상",
		string.format("가장 적은 판 %d (진 판 %d개의 평균 %.0f)", least, #lostShards, mean(lostShards)),
		least >= 20,
		""
	)
	-- 15
	local hp0, hp1 = {}, {}
	for seed = 1, seeds do
		table.insert(hp0, normal[seed].castle / normal[seed].castleMax * 100)
		table.insert(hp1, upgraded[seed].castle / upgraded[seed].castleMax * 100)
	end
	local winGain = winRate(upgraded) - winRate(normal)
	local hpGain = mean(hp1) - mean(hp0)
	row(
		"강화가 느껴지나",
		"승률 또는 남은 체력 15%p 이상",
		string.format(
			"승률 %.1f%% → %.1f%% (%+.1f%%p), 남은 체력 %.0f%% → %.0f%% (%+.1f%%p)",
			winRate(normal),
			winRate(upgraded),
			winGain,
			mean(hp0),
			mean(hp1),
			hpGain
		),
		winGain >= 15 or hpGain >= 15,
		"같은 씨앗. 강화 없음 대 열 판치 강화"
	)
	-- 16
	local function fifth(games)
		local reached, held = 0, 0
		for _, game in games do
			if game.wave >= 5 and #game.cards >= 5 then
				reached += 1
				if game.won then
					held += 1
				end
			end
		end
		return reached, if reached > 0 then held / reached * 100 else 0
	end
	local nReach, nHold = fifth(normal)
	local iReach, iHold = fifth(ignore)
	local diff = winRate(normal) - winRate(ignore)
	row(
		"읽기가 살아 있나",
		"받아친 봇의 승률이 15%p 이상 높다",
		string.format(
			"판 승률 %.1f%% 대 %.1f%% (%+.1f%%p). 다섯째 습격까지 간 판만: %.1f%% (%d판) 대 %.1f%% (%d판) (%+.1f%%p)",
			winRate(normal),
			winRate(ignore),
			diff,
			nHold,
			nReach,
			iHold,
			iReach,
			nHold - iHold
		),
		diff >= 15 and nHold - iHold >= 15,
		"보통 로봇 대 선언 무시 로봇. 같은 씨앗, 둘째 판, 강화 없음"
	)

	local raw = {
		idle = idle,
		relaxed = relaxed,
		normal = normal,
		calc = calc,
		ignore = ignore,
		upgraded = upgraded,
		career = career,
		buyable = buyable / careerGames * 100,
		calcWin = winRate(calc),
		ignoreWin = winRate(ignore),
	}
	return rows, raw
end

function Fun.table(rows)
	local lines = { "| 재는 것 | 합격 기준 | 잰 값 | 판정 | 재는 법 |", "|---|---|---|---|---|" }
	for _, row in rows do
		table.insert(
			lines,
			string.format(
				"| %s | %s | %s | %s | %s |",
				row.name,
				row.limit,
				row.value,
				if row.pass then "합격" else "**미달**",
				row.where
			)
		)
	end
	return table.concat(lines, "\n")
end

Fun.winRate = winRate
Fun.mean = mean
Fun.median = median
Fun.column = column

return Fun
