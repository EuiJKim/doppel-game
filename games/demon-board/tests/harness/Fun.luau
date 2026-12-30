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
	local function batch(bot, runs, tree, offset, count)
		local games = {}
		local bots = {}
		for index = 1, count or 1 do
			bots[index] = bot
		end
		for seed = 1, seeds do
			games[seed] = Runner.play(P, { seed = seed + (offset or 0), bots = bots, runs = runs, tree = tree })
		end
		return games
	end
	-- 견줌은 봐주기가 끝난 판(넷째 판)에서, 강화 없이 한다.
	local BASE = 3

	say("가만 로봇(첫 판)")
	local idle = batch("idle", 0)
	say("느긋 로봇(첫 판)")
	local relaxed = batch("relaxed", 0)
	say("느린 사람 로봇(첫 판)")
	local slowFirst = batch("slow", 0)
	say("보통 로봇(넷째 판, 강화 없음)")
	local normal = batch("normal", BASE)
	say("계산 로봇")
	local calc = batch("calc", BASE)
	say("눈가림 로봇(같은 추천, 선언만 가림)")
	local blind = batch("blind", BASE)
	say("선언 무시 로봇(고르게 짓기)")
	local ignore = batch("ignore", BASE)
	say("반대로 로봇")
	local contrary = batch("contrary", BASE)
	say("느린 사람 · 늦게 짓기 · 미로 로봇")
	local slow = batch("slow", BASE)
	local late = batch("late", BASE)
	local maze = batch("maze", BASE)
	say("둘 · 셋 · 넷이서(보통 로봇)")
	local crowd = { normal, batch("normal", BASE, nil, nil, 2), batch("normal", BASE, nil, nil, 3), batch("normal", BASE, nil, nil, 4) }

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
	for _, games in { relaxed, normal, calc, ignore, blind, slow, late, upgraded } do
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
	local trio = { { "느긋", relaxed }, { "보통", normal }, { "계산", calc }, { "느린 사람", slow } }
	local withPress, withoutPress, lowest = {}, {}, math.huge
	for _, pair in trio do
		table.insert(withPress, string.format("%s %.0f", pair[1], mean(column(pair[2], "perMinute"))))
		table.insert(withoutPress, string.format("%s %.0f", pair[1], mean(column(pair[2], "passivePerMinute"))))
		lowest = math.min(lowest, mean(column(pair[2], "passivePerMinute")))
	end
	row(
		"분당 보상 사건",
		"판 평균 20 이상(누름을 뺀 값으로 판정)",
		string.format("누름을 뺀 값: %s. 누름까지 세면: %s", table.concat(withoutPress, ", "), table.concat(withPress, ", ")),
		lowest >= 20,
		"같은 종류 0.5초 안은 1번. 누름 = 놓기·강화, 카드 고르기, 일찍 부름"
	)
	-- 6
	local function gapRow(key)
		local parts, worst, over, played, over12 = {}, 0, 0, 0, 0
		for _, pair in trio do
			local list = column(pair[2], key)
			worst = math.max(worst, maxOf(list))
			for _, gap in list do
				played += 1
				if gap > 8 then
					over += 1
				end
				if gap > 12 then
					over12 += 1
				end
			end
			table.insert(parts, string.format("%s %.1f초(중앙값 %.1f)", pair[1], maxOf(list), median(list)))
		end
		return string.format("%s. 8초를 넘긴 판 %d / %d, 12초를 넘긴 판 %d", table.concat(parts, ", "), over, played, over12),
			worst
	end
	local pressText, pressWorst = gapRow("longestGap")
	local passiveText, passiveWorst = gapRow("passiveGap")
	row(
		"보상 사이 가장 긴 빈틈(누름을 뺀 값)",
		"8초 이하",
		"가장 긴 판: " .. passiveText,
		passiveWorst <= 8,
		"결과 화면은 빼고 잰다. 판정은 이 줄로 한다"
	)
	row(
		"보상 사이 가장 긴 빈틈(누름까지 세면)",
		"8초 이하",
		"가장 긴 판: " .. pressText,
		pressWorst <= 8,
		"놓기·강화·카드 고르기·일찍 부름도 보상으로 센 값"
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
	local okFrozen, allFrozen, flips = 0, 0, 0
	for _, games in { relaxed, normal, calc, slow } do
		for _, game in games do
			okFrozen += game.frozenOk
			allFrozen += game.frozenDeclares
			flips += game.flips
		end
	end
	row(
		"굳은 선언에 받아칠 수 있었나",
		"95% 이상",
		string.format(
			"%.1f%% (%d / %d 습격). 처음 선언과 굳은 선언의 주력이 달랐던 습격 %.1f%%",
			okFrozen / allFrozen * 100,
			okFrozen,
			allFrozen,
			flips / allFrozen * 100
		),
		okFrozen / allFrozen >= 0.95,
		"선언이 굳는 순간(일찍 불렀으면 그 순간) 상성 탑이 서 있거나 살 골드가 있었나"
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
	row(
		"느긋 봇의 첫 판 승률",
		"90% 이상",
		string.format("%.1f%% (느린 사람 로봇의 첫 판 %.1f%%)", winRate(relaxed), winRate(slowFirst)),
		winRate(relaxed) >= 90,
		"느린 사람 = 첫 입력 8초, 1.5초에 한 번"
	)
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
	local wentBuyable = buyable / careerGames * 100
	row(
		"판 끝에 찍을 나무 칸이 있나",
		"80% 이상",
		string.format("%.0f%% (%d / %d 판)", wentBuyable, buyable, careerGames),
		wentBuyable >= 80,
		"보통 로봇의 열 판. 판이 끝난 순간 살 수 있는 칸이 하나라도 있는 판"
	)
	local drop = winRate(career[1]) - winRate(career[2])
	row(
		"보통 봇의 2~10판 승률",
		"60~75%",
		string.format("%.1f%% (판마다: %s). 첫 판에서 둘째 판으로의 낙차 %.0f%%p", rate, table.concat(perGame, " "), drop),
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
		string.format(
			"가장 적은 판 %d (진 판 %d개의 평균 %.0f). 한 번도 안 누른 가만 로봇은 %d",
			least,
			#lostShards,
			mean(lostShards),
			maxOf(column(idle, "shards"))
		),
		least >= 20 and maxOf(column(idle, "shards")) == 0,
		"한 번이라도 누른 사람의 판. 가만히 있으면 0 이어야 한다"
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
	local bReach, bHold = fifth(blind)
	local iReach, iHold = fifth(ignore)
	local readGain = winRate(normal) - winRate(blind)
	row(
		"읽기가 살아 있나",
		"선언을 본 봇이 선언만 가린 봇보다 15%p 이상 높다",
		string.format(
			"판 승률 %.1f%% 대 %.1f%% (%+.1f%%p). 다섯째 습격까지 간 판만: %.1f%% (%d판) 대 %.1f%% (%d판) (%+.1f%%p)",
			winRate(normal),
			winRate(blind),
			readGain,
			nHold,
			nReach,
			bHold,
			bReach,
			nHold - bHold
		),
		readGain >= 15 and bReach >= 50,
		"보통 로봇 대 눈가림 로봇(같은 추천, 선언만 못 봄). 같은 씨앗, 넷째 판, 강화 없음"
	)
	local ignoreGain = winRate(normal) - winRate(ignore)
	row(
		"선언을 무시해도 판이 되나",
		"무시 봇 승률 25~45%, 보통 봇이 15~35%p 높다",
		string.format(
			"무시(고르게) %.1f%%, 보통과의 차이 %+.1f%%p. 다섯째 습격까지 간 판만: %.1f%% (%d판) 대 %.1f%% (%d판). 반대로 짓는 봇 %.1f%%",
			winRate(ignore),
			ignoreGain,
			nHold,
			nReach,
			iHold,
			iReach,
			winRate(contrary)
		),
		winRate(ignore) >= 25 and winRate(ignore) <= 45 and ignoreGain >= 15 and ignoreGain <= 35 and iReach >= 50,
		"무시 = 상성을 안 보고 네 종류에 골드를 고르게. 반대로 = 선언에 가장 안 듣는 탑만"
	)
	local function leaksOf(games)
		return mean(column(games, "leaks"))
	end
	row(
		"받아치면 더 벌고 덜 새나",
		"(기준 없음. 읽어 볼 값)",
		string.format(
			"번 골드: 보통 %.0f, 눈가림 %.0f, 무시 %.0f. 샌 적: 보통 %.1f, 눈가림 %.1f, 무시 %.1f. 조각: 보통 %.0f, 눈가림 %.0f, 무시 %.0f",
			mean(column(normal, "earned")),
			mean(column(blind, "earned")),
			mean(column(ignore, "earned")),
			leaksOf(normal),
			leaksOf(blind),
			leaksOf(ignore),
			mean(column(normal, "shards")),
			mean(column(blind, "shards")),
			mean(column(ignore, "shards"))
		),
		true,
		"판 평균"
	)
	row(
		"다르게 두는 사람들",
		"(기준 없음. 읽어 볼 값)",
		string.format("느린 사람 %.1f%%, 늦게 짓기 %.1f%%, 계산 %.1f%%", winRate(slow), winRate(late), winRate(calc)),
		true,
		'늦게 짓기 = 준비 때는 "덤벼"만 누르고 굳은 선언을 본 뒤 습격 중에 짓는다'
	)
	local mazeGain = winRate(maze) - winRate(normal)
	row(
		"벽을 더 지으면 이득인가",
		"미로 봇이 보통 봇보다 낮지 않다",
		string.format(
			"미로 %.1f%% 대 보통 %.1f%% (%+.1f%%p). 샌 적 %.1f 대 %.1f",
			winRate(maze),
			winRate(normal),
			mazeGain,
			leaksOf(maze),
			leaksOf(normal)
		),
		mazeGain >= 0,
		"미로 = 보통처럼 하되 준비 때마다 탑이 덮는 길이 늘어나는 칸에 벽을 먼저 놓는다"
	)
	local crowdRates, crowdOk = {}, true
	for count = 1, 4 do
		local rate = winRate(crowd[count])
		table.insert(crowdRates, string.format("%d명 %.1f%%", count, rate))
		if math.abs(rate - winRate(normal)) > 15 then
			crowdOk = false
		end
	end
	row(
		"여럿일 때의 승률",
		"혼자와 ±15%p 안",
		table.concat(crowdRates, ", "),
		crowdOk,
		"모두 보통 로봇. 넷째 판, 강화 없음"
	)
	local ownCounter = column(relaxed, "firstOwnCounter")
	row(
		"첫 받아침을 내 탑이 했나",
		"(기준 없음. 읽어 볼 값)",
		string.format(
			"느긋 로봇 첫 판: 내가 놓은 탑의 첫 받아침 중앙값 %.1f초 (못 본 판 %d)",
			median(ownCounter),
			seeds - #ownCounter
		),
		true,
		"처음부터 있던 화살탑이 한 받아침은 빼고"
	)

	-- 검토 문서 4절에서 아직 재지 않던 줄들.
	do
		local firstParts, firstWorst = {}, 0
		for _, pair in { { "느긋", relaxed }, { "느린 사람", slowFirst } } do
			local list = column(pair[2], "passiveGap")
			firstWorst = math.max(firstWorst, maxOf(list))
			local over = 0
			for _, gap in list do
				over += if gap > 6 then 1 else 0
			end
			table.insert(
				firstParts,
				string.format(
					"%s 가장 긴 판 %.1f초(중앙값 %.1f, 6초를 넘긴 판 %d / %d)",
					pair[1],
					maxOf(list),
					median(list),
					over,
					#list
				)
			)
		end
		row(
			"첫 판의 가장 긴 빈틈(누름을 뺀 값)",
			"6초 이하",
			table.concat(firstParts, ". "),
			firstWorst <= 6,
			"처음 온 사람의 판. 느긋 로봇과 느린 사람 로봇"
		)

		local fightParts, prepParts, fightLow, prepLow = {}, {}, math.huge, math.huge
		for _, pair in trio do
			local fight, prep, fightSec, prepSec = 0, 0, 0, 0
			for _, game in pair[2] do
				fight += game.raidPassive
				prep += game.prepPassive
				fightSec += game.raidSeconds
				prepSec += game.prepSeconds
			end
			local f = fight / math.max(1, fightSec) * 60
			local q = prep / math.max(1, prepSec) * 60
			fightLow, prepLow = math.min(fightLow, f), math.min(prepLow, q)
			table.insert(fightParts, string.format("%s %.0f", pair[1], f))
			table.insert(prepParts, string.format("%s %.0f", pair[1], q))
		end
		row(
			"싸움 중 · 준비 중의 분당 보상(누름을 뺀 값)",
			"싸움 중 40 이상, 준비 중 6 이상",
			string.format("싸움 중: %s. 선언·준비 중: %s", table.concat(fightParts, ", "), table.concat(prepParts, ", ")),
			fightLow >= 40 and prepLow >= 6,
			"준비 중의 보상은 선발대를 잡아서 나온다(처치, 받아침, 연속 처치, 갑옷 깨짐)"
		)

		local windows, ok, least = 0, 0, math.huge
		local worstParts = {}
		for _, pair in trio do
			local w, k, low = 0, 0, math.huge
			for _, game in pair[2] do
				w += game.windows
				k += game.windowsOk
				if game.windows > 0 then
					low = math.min(low, game.windowMin)
				end
			end
			windows += w
			ok += k
			least = math.min(least, low)
			table.insert(worstParts, string.format("%s %.1f%%(가장 적은 창 %d종)", pair[1], k / math.max(1, w) * 100, low))
		end
		row(
			"30초 창마다 보상 종류 수",
			"어느 창에서나 3종 이상",
			string.format(
				"3종 이상인 창 %.1f%% (%d / %d). %s",
				ok / math.max(1, windows) * 100,
				ok,
				windows,
				table.concat(worstParts, ", ")
			),
			ok == windows,
			"판을 30초씩 끊어(끝의 자투리는 뺀다) 그 안에 나온 보상의 종류를 센다. 누름(놓기·카드·일찍 부름)도 종류로 센다"
		)

		local lostGames, lostLate = 0, 0
		local byWave = { 0, 0, 0, 0, 0 }
		for _, games in { normal, slow, calc } do
			for _, game in games do
				if not game.won then
					lostGames += 1
					byWave[math.clamp(game.wave, 1, 5)] += 1
					lostLate += if game.wave >= 3 then 1 else 0
				end
			end
		end
		row(
			"지는 판의 진행",
			"진 판의 80%가 습격 3 이후에 진다",
			string.format(
				"%.1f%% (%d / %d판). 진 습격: 1번 %d, 2번 %d, 3번 %d, 4번 %d, 5번 %d",
				lostLate / math.max(1, lostGames) * 100,
				lostLate,
				lostGames,
				byWave[1],
				byWave[2],
				byWave[3],
				byWave[4],
				byWave[5]
			),
			lostGames == 0 or lostLate / lostGames >= 0.8,
			"보통·느린 사람·계산 로봇의 넷째 판"
		)

		-- "읽기"의 다섯째 습격 비교를 같은 씨앗끼리 짝지어 본다(살아남은 판만 고르면 생기는 치우침을 걷어 낸다).
		local both, nWin, bWin, onlyNormal, onlyBlind, neither = 0, 0, 0, 0, 0, 0
		local nCastle, bCastle, nInvest, bInvest = {}, {}, {}, {}
		local soloCastle, soloInvest, soloWin = {}, {}, 0
		for seed = 1, seeds do
			local a, b = normal[seed], blind[seed]
			if a.at5 and b.at5 then
				both += 1
				nWin += if a.won then 1 else 0
				bWin += if b.won then 1 else 0
				table.insert(nCastle, a.at5.castle)
				table.insert(bCastle, b.at5.castle)
				table.insert(nInvest, a.at5.invest)
				table.insert(bInvest, b.at5.invest)
			elseif a.at5 then
				onlyNormal += 1
				soloWin += if a.won then 1 else 0
				table.insert(soloCastle, a.at5.castle)
				table.insert(soloInvest, a.at5.invest)
			elseif b.at5 then
				onlyBlind += 1
			else
				neither += 1
			end
		end
		row(
			"읽기: 다섯째 습격을 같은 씨앗끼리 짝지어",
			"(기준 없음. 읽어 볼 값)",
			string.format(
				"둘 다 다섯째 습격에 닿은 씨앗 %d개: 보통 %.1f%% 대 눈가림 %.1f%%. 그때의 성 체력 %.1f 대 %.1f, 탑에 들인 골드 %.0f 대 %.0f. "
					.. "보통만 닿은 씨앗 %d개(그 판의 보통 승률 %.1f%%, 성 체력 %.1f, 들인 골드 %.0f), 눈가림만 닿은 씨앗 %d개, 둘 다 못 닿은 씨앗 %d개",
				both,
				nWin / math.max(1, both) * 100,
				bWin / math.max(1, both) * 100,
				mean(nCastle),
				mean(bCastle),
				mean(nInvest),
				mean(bInvest),
				onlyNormal,
				soloWin / math.max(1, onlyNormal) * 100,
				mean(soloCastle),
				mean(soloInvest),
				onlyBlind,
				neither
			),
			true,
			"보통 로봇과 눈가림 로봇의 같은 씨앗. 넷째 판, 강화 없음"
		)
	end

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
		blindWin = winRate(blind),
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
