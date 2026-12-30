-- 로봇으로 한 판을 돌리고, 그 판에서 일어난 일을 잰다(재미의 대리 지표).
-- 보상 사건은 같은 종류가 0.5초 안에 여러 번 나면 한 번으로 센다.

local Bots = require("./Bots")

local Runner = {}

Runner.DEDUPE = 0.5

-- 보상으로 세는 사건의 종류.
--   kill 처치 / combo 연속 단계 상승 / multi 한 방 여럿 / counter 받아침 / perfect 완벽 방어 / clear 습격 완료
--   stagger 우두머리 휘청임 / crack 갑옷 깨짐 / card 카드를 받음·고름 / build 놓기·강화 / early 일찍 부름
-- "누름을 뺀" 값은 자기 단추 누름에서 바로 나오는 것(build, 카드 고름, early)을 빼고 센다.

export type Options = {
	seed: number,
	bots: { string }, -- 자리마다의 로봇 종류
	mode: string?,
	runs: number?, -- 이 사람이 전에 한 판 수(0 이면 처음)
	tree: { [string]: number }?, -- 영구 강화
	maxTicks: number?,
}

function Runner.play(P, options: Options)
	local Match, Board, Data = P.Match, P.Board, P.Data
	local tree = options.tree or {}
	local m = Match.new({ seed = options.seed, mode = options.mode, mods = P.Meta.mods(tree) })
	local bots = {}
	for index, kind in options.bots do
		local memory = { name = "시험" .. index, runs = options.runs or 0, wins = 0, openers = {}, mains = {} }
		local seat = Match.join(m, 1000 + index, memory.name, memory)
		bots[seat.slot] = Bots.new(kind, options.seed + index)
	end

	local stats = {
		seed = options.seed,
		rewards = 0,
		byKind = {},
		firstReward = nil, -- 첫 보상(초)
		firstAction = nil, -- 첫 입력
		firstOwn = nil, -- 내가 놓거나 올린 탑이 처음으로 적을 잡은 때
		firstCard = nil,
		firstCounter = nil,
		longestGap = 0,
		gapAt = 0,
		passive = 0, -- 누름을 뺀 보상 수
		passiveGap = 0, -- 누름을 뺀 가장 긴 빈틈
		passiveGapAt = 0,
		frozenDeclares = 0, -- 굳은 선언의 수
		frozenOk = 0, -- 굳는 순간 상성 탑이 서 있거나 살 수 있었던 수
		flips = 0, -- 처음 선언과 굳은 선언의 주력이 달랐던 습격 수
		firstOwnCounter = nil, -- 내가 놓거나 올린 탑의 첫 받아침
		raids = {}, -- 습격마다: 길이, 샌 수
		waves = {}, -- 습격마다: 선언과 실행, 살 수 있었나
		honest = true, -- 선언 = 실행
		honestNote = nil,
		affordable = 0,
		declares = 0,
		offers = 0,
		uselessOffers = 0,
		counters = 0,
		kills = 0,
		leaks = 0,
		goldEarned = 0,
		inputs = 0,
		raidSeconds = 0,
		prepSeconds = 0, -- 선언 + 준비
		raidPassive = 0, -- 습격 중의 보상(누름을 뺀 것)
		prepPassive = 0, -- 선언·준비 중의 보상(누름을 뺀 것)
		windows = 0, -- 30초 창의 수(끝의 자투리는 뺀다)
		windowsOk = 0, -- 보상 종류가 3종 이상인 창
		windowMin = math.huge,
		at5 = nil, -- 다섯째 습격이 시작할 때의 형편
	}
	local windowKinds, windowIndex = {}, 0
	local function closeWindows(now)
		while now >= (windowIndex + 1) * 30 do
			local n = 0
			for _ in windowKinds do
				n += 1
			end
			stats.windows += 1
			stats.windowsOk += if n >= 3 then 1 else 0
			stats.windowMin = math.min(stats.windowMin, n)
			windowKinds = {}
			windowIndex += 1
		end
	end
	local last = {}
	local lastReward = 0
	local lastPassive = 0
	local PRESS = { build = true, pick = true, early = true }
	local mine = {} -- 사람이 놓거나 올린 탑의 칸
	local spawned = {}
	local current = nil

	local function reward(kind, now)
		if last[kind] and now - last[kind] < Runner.DEDUPE - 1e-9 then
			return
		end
		last[kind] = now
		closeWindows(now)
		windowKinds[kind] = true
		if not PRESS[kind] then
			stats.passive += 1
			if m.phase == "raid" then
				stats.raidPassive += 1
			elseif m.phase == "declare" or m.phase == "prep" then
				stats.prepPassive += 1
			end
			if m.phase ~= "result" and m.phase ~= "over" then
				local gap = now - lastPassive
				if gap > stats.passiveGap then
					stats.passiveGap = gap
					stats.passiveGapAt = now
					stats.passiveGapNote = string.format("%s 습격%d %s", m.phase, m.wave, kind)
				end
			end
			lastPassive = now
		end
		if kind == "pick" then
			kind = "card"
			if last.card and now - last.card < Runner.DEDUPE - 1e-9 then
				return
			end
			last.card = now
		end
		stats.rewards += 1
		stats.byKind[kind] = (stats.byKind[kind] or 0) + 1
		stats.firstReward = stats.firstReward or now
		if m.phase ~= "result" and m.phase ~= "over" then
			local gap = now - lastReward
			if gap > stats.longestGap then
				stats.longestGap = gap
				stats.gapAt = now
				stats.gapNote = string.format("%s 습격%d %s", m.phase, m.wave, kind)
			end
		end
		lastReward = now
	end

	local function checkWave()
		if not current then
			return
		end
		local plan = current.plan
		-- 나온 것이 선언한 목록과 순서까지 같은가(진 판은 나온 데까지).
		for index, kind in spawned do
			if plan.units[index] ~= kind then
				stats.honest = false
				stats.honestNote =
					string.format("습격 %d: %d번째가 %s, 선언은 %s", plan.wave, index, kind, tostring(plan.units[index]))
				break
			end
		end
		if current.finished and #spawned ~= #plan.units then
			stats.honest = false
			stats.honestNote = string.format("습격 %d: %d마리 선언, %d마리 나옴", plan.wave, #plan.units, #spawned)
		end
		if plan.spent > plan.budget then
			stats.honest = false
			stats.honestNote = string.format("습격 %d: 예산 %d 인데 %d 를 씀", plan.wave, plan.budget, plan.spent)
		end
		local declared = 0
		for _, kind in plan.units do
			if table.find(plan.declared, kind) then
				local def = m.rules.units[kind]
				declared += if def.boss then plan.bossCost else def.cost
			end
		end
		if declared * 2 < plan.budget then
			stats.honest = false
			stats.honestNote =
				string.format("습격 %d: 선언 유닛이 예산의 절반에 못 미침(%d / %d)", plan.wave, declared, plan.budget)
		end
		current = nil
	end

	-- 이 선언에 받아칠 수 있는가: 상성 탑을 새로 사거나 올릴 골드가 있는가. buyOnly 가 아니면 이미 서 있는 상성 탑도 쳐 준다.
	local firstPrimary = nil
	local frozenCan = nil
	local function canAnswer(plan, buyOnly)
		local answers = P.Mods.answers(m.rules, plan.boss or plan.primary)
		for slot in bots do
			local gold = m.board.gold[slot] or 0
			for _, kind in answers do
				if gold >= m.rules.towers[kind].cost then
					return true
				end
				for _, tower in m.board.towers do
					if tower.kind == kind then
						if not buyOnly then
							return true
						end
						if tower.level < m.rules.maxLevel and gold >= P.Mods.upgradeCost(m.rules, kind, tower.level) then
							return true
						end
					end
				end
			end
		end
		return false
	end

	local maxTicks = options.maxTicks or 12000
	local events = m.board.events
	local prevPhase = m.phase
	while m.phase ~= "result" and m.phase ~= "over" and m.tick < maxTicks do
		local now = m.tick * Data.TICK
		-- 선언이 처음 나온 때: 가진 골드로 상성 탑을 하나라도 살 수 있는가.
		if m.phase == "declare" and prevPhase ~= "declare" then
			local plan = m.plan
			local can = canAnswer(plan, true)
			firstPrimary = plan.primary
			stats.declares += 1
			if can then
				stats.affordable += 1
			end
			table.insert(stats.waves, { wave = m.wave, can = can, primary = plan.primary, goldAtDeclare = m.board.gold[1] })
		end
		prevPhase = m.phase
		for slot, bot in bots do
			local before = bot.inputs
			Bots.act(P, bot, m, slot, now)
			if bot.inputs > before then
				stats.firstAction = stats.firstAction or now
			end
		end
		if m.phase == "raid" then
			stats.raidSeconds += Data.TICK
		elseif m.phase == "declare" or m.phase == "prep" then
			stats.prepSeconds += Data.TICK
		end
		Match.step(m)
		now = m.tick * Data.TICK
		for _, event in events do
			local name = event[1]
			if name == "kill" then
				stats.kills += 1
				reward("kill", now)
				if event[6] then
					stats.counters += 1
					stats.firstCounter = stats.firstCounter or now
					reward("counter", now)
				end
				if mine[event[8]] then
					stats.firstOwn = stats.firstOwn or now
					if event[6] then
						stats.firstOwnCounter = stats.firstOwnCounter or now
					end
				end
			elseif name == "combo" or name == "multi" or name == "perfect" or name == "early" or name == "stagger" or name == "crack" then
				reward(name, now)
			elseif name == "clear" then
				reward("clear", now)
				local raid = stats.raids[#stats.raids]
				if raid and not raid.to then
					raid.to = now
					raid.gold = m.board.earned100 / 100 - raid.gold
				end
				if current then
					current.finished = true
				end
				checkWave()
				spawned = {} -- 여기서부터 나오는 것은 다음 습격의 것이다(선발대가 준비 중에 먼저 나온다)
			elseif name == "frozen" then
				frozenCan = canAnswer(m.plan)
			elseif name == "leak" then
				stats.leaks += 1
				local raid = stats.raids[#stats.raids]
				if raid then
					raid.leaks += 1
				end
			elseif name == "spawn" then
				table.insert(spawned, event[3])
			elseif name == "cards" then
				stats.firstCard = stats.firstCard or now
				reward("card", now)
				local seat = m.seats[event[2]]
				local _, counts = Board.census(m.board)
				local useful = false
				for _, id in seat.offers do
					if P.Cards.useful(P.Cards.get(id), counts) then
						useful = true
					end
				end
				stats.offers += 1
				if not useful then
					stats.uselessOffers += 1
				end
			elseif name == "picked" then
				reward("pick", now)
			elseif name == "grid" then
				if (event[3] == "place" or event[3] == "upgrade") and bots[event[4]] then
					mine[event[2]] = true
					reward("build", now)
				end
			elseif name == "phase" and event[2] == "raid" then
				-- 굳은 선언: 상성 탑이 서 있었거나, 굳는 순간(또는 일찍 불렀으면 그 순간) 살 수 있었는가.
				local final = m.plans[#m.plans]
				stats.frozenDeclares += 1
				if firstPrimary and firstPrimary ~= final.primary then
					stats.flips += 1
				end
				local okNow = frozenCan
				if okNow == nil then
					okNow = canAnswer(final)
				end
				if okNow then
					stats.frozenOk += 1
				end
				frozenCan = nil
				current = { plan = final, finished = false }
				if m.wave == 5 then
					local invest = 0
					for _, tower in m.board.towers do
						invest += tower.invested
					end
					stats.at5 = { castle = m.board.castle, invest = invest, earned = m.board.earned100 / 100, counters = m.board.counters }
				end
				table.insert(
					stats.raids,
					{ wave = m.wave, from = now, to = nil, units = #current.plan.units, leaks = 0, gold = m.board.earned100 / 100 }
				)
			end
		end
		table.clear(events)
	end
	checkWave()
	closeWindows(m.tick * Data.TICK)
	if stats.windowMin == math.huge then
		stats.windowMin = 0
	end
	local result = m.result
	stats.finished = result ~= nil
	stats.won = result ~= nil and result.won
	stats.wave = m.wave
	stats.castle = m.board.castle
	stats.castleMax = m.rules.board.castleHp
	stats.seconds = m.tick * Data.TICK
	stats.cards = table.clone(m.cards)
	stats.shards = 0
	if result then
		-- 첫 자리 사람이 받는 조각(가만히 있었으면 0).
		local record = result.seats[1001]
		stats.shards = if record then P.Meta.award(record.tally, record.inputs, tree) else 0
	end
	stats.passivePerMinute = stats.passive / math.max(1, stats.seconds) * 60
	stats.perMinute = stats.rewards / math.max(1, stats.seconds) * 60
	stats.plans = m.plans
	stats.earned = m.board.earned100 / 100
	for _, bot in bots do
		stats.inputs += bot.inputs
	end
	return stats, m
end

return Runner
