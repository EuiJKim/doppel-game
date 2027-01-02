-- 밸런스 계산: 화면과 통신 없이 규칙(Rules)만으로 "사람이 어떻게 플레이할지"를 흉내 내어
-- 화살마다 얻는 데 걸리는 시간과, 화살이 쏟아지고 부서지는 정도를 잰다. 실제 게임과 같은 Rules/Formulas/Config 를 쓴다.
-- 1판(폭풍이 없는 Config)의 모듈을 주면 1판도 같은 사람 모형으로 잰다.
--
-- 사람 모형은 가정이다: 쏜 화살 가운데 efficiency 만큼만 맞고, 성과 성 사이는 8초에 걷고, 살 수 있으면 바로 강화를 산다.
-- 성벽은 화면에서만 부서지므로 규칙 코드에 없다. Config.Wall 의 값으로 여기서 따로 센다.

local Balance = {}

local MISS_ON_WALL = 0.6 -- 빗나간 화살 가운데 성벽에 꽂히는 비율(가정). 나머지는 땅이나 하늘로 간다

-- 간단한 난수(시드마다 같은 결과).
local function rng(seed)
	local state = (seed * 2654435761 + 12345) % 4294967296
	return function()
		state = (state * 1664525 + 1013904223) % 4294967296
		return state / 4294967296
	end
end

-- 사건(부서짐, 보상)이 일어난 때를 모아 횟수와 가장 긴 빈틈을 낸다. 빈틈은 쏘기 시작한 때부터 센다.
local function newTrack(start)
	return { count = 0, last = start, gap = 0 }
end

local function mark(track, time)
	track.gap = math.max(track.gap, time - track.last)
	track.last = time
	track.count += 1
end

-- 1판의 문짝: 세로 널빤지가 체력에 맞게 떨어졌다(1판 StageView 의 식).
local function v1Planks(stage, hp)
	local count = math.clamp(math.floor(stage.gateW / 2 + 0.5), 6, 14)
	return math.clamp(math.ceil(count * hp / stage.gateHp), 1, count)
end

-- 한 판을 끝까지 돌린다. 돌려주는 값: 단계별 기록과 전체 요약.
--   options.efficiency: 맞히는 비율
--   options.travel: 성과 성 사이를 걸어가는 시간(초)
--   options.upgrades: false 면 강화를 전혀 사지 않는다
--   options.last: 이 성까지만 한다(3판에서는 그 뒤를 환생하며 지난다. 환생은 Journey 가 잰다)
function Balance.playthrough(m, seed, options)
	options = options or {}
	local Config, Formulas, Rules, Profile = m.Config, m.Formulas, m.Rules, m.Profile
	local v2 = Config.Storm ~= nil
	local efficiency = options.efficiency or 0.85
	local travel = options.travel or 8
	local drawLimit = if v2 then Config.Draw.desktop.own else math.huge
	local roll = rng(seed)
	local aim = rng(seed + 700001) -- 맞혔는지는 따로 굴린다
	local profile = Profile.new()
	local session = Rules.newSession(profile)
	local time = 0
	local stages = {}
	local firstBreak = nil

	local function buy()
		if options.upgrades == false then
			return
		end
		repeat
			local again = false
			-- 든 화살 강화가 가장 싸고 효과가 크다
			if Rules.enhance(profile, profile.equipped) then
				again = true
			end
			-- 골드는 가장 싼 것부터
			local best, buyIt = math.huge, nil
			local speed, crit = Formulas.speedCost(profile.speedLv), Formulas.critCost(profile.critLv)
			if speed and speed < best then
				best, buyIt = speed, Rules.upgradeSpeed
			end
			if crit and crit < best then
				best, buyIt = crit, Rules.upgradeCrit
			end
			if Formulas.powerCost then -- 3판에서 더한 강화
				local power, magnet = Formulas.powerCost(profile.powerLv), Formulas.magnetCost(profile.magnetLv)
				if power < best then
					best, buyIt = power, Rules.upgradePower
				end
				if magnet < best then
					best, buyIt = magnet, Rules.upgradeMagnet
				end
			end
			if v2 and Rules.stormUnlocked(profile) then
				local storm = Formulas.stormCost(profile.stormLv)
				if storm and storm < best then
					best, buyIt = storm, Rules.upgradeStorm
				end
			end
			if buyIt and profile.gold >= best and buyIt(profile) then
				again = true
			end
		until not again
	end

	local last = options.last or Config.TIERS
	for stage = 1, last do
		local def = Config.Stages[stage]
		local record = { stage = stage, start = time, kills = 0, shots = 0, golden = 0, fled = 0, storms = 0 }
		time += travel
		local shooting = time
		local breaks, rewards = newTrack(time), newTrack(time)
		local arrows, strays, wallAt, wallDown = 0, 0, -math.huge, {}
		local goldenUp = false

		local function finished()
			if stage < Config.TIERS then
				return profile.owned[stage + 1]
			end
			if v2 then
				return Rules.specialDrop(profile, stage) == nil
			end
			return Profile.hasEarnedSkin(profile, Config.BOSS_SKIN)
		end
		local function broke()
			mark(breaks, time)
			firstBreak = firstBreak or time
		end

		local function goldenSeen(result)
			if goldenUp then
				if result.flag then
					record.golden += 1
				elseif not result.golden then
					record.fled += 1
				end
			end
			goldenUp = result.golden
		end
		local function rewarded(result, loot)
			if result.flag or (result.gold or 0) > 0 then
				mark(rewards, time)
			end
			if result.flag and result.kind == Rules.KIND_GATE then
				record.gateTime = time - record.start
			end
			if loot then
				record.kills += 1
				buy()
			end
		end

		local guard = 0
		while not finished() do
			guard += 1
			assert(guard < 5e6, "끝나지 않는다")
			local rate = Formulas.attackSpeed(profile.speedLv)
			time += 1 / rate
			record.shots += 1
			local forks = if v2 then Formulas.forks(profile.equipped, Rules.inStorm(session, time)) else 1
			arrows += math.min(forks, drawLimit / rate)
			local brokeNow = false
			local hit = aim() < efficiency

			if v2 then
				-- 옆으로 샌 화살이 성벽을 부순다
				while wallDown[1] and time - wallDown[1] >= Config.Wall.regrowSeconds do
					table.remove(wallDown, 1)
				end
				strays += if hit then Config.Wall.strayShare * (forks - 1) else MISS_ON_WALL * forks
				if strays >= Config.Wall.straysPerCell and time - wallAt >= Config.Wall.minGap and #wallDown < Config.Wall.cells then
					strays = 0
					wallAt = time
					table.insert(wallDown, time)
					brokeNow = true
				end
			end

			-- 떨어지던 큰 한 방이 닿는다
			if v2 and session.finale then
				local result, loot = Rules.landFinale(profile, session, roll, time)
				if result then
					record.storms += 1
					brokeNow = true
					goldenSeen(result)
					rewarded(result, loot)
				end
			end

			if hit then
				local planks = if v2 or profile.gates[stage] then 0 else v1Planks(def, session.gateHp[stage])
				local result, loot = Rules.resolveShot(profile, session, stage, roll, time)
				assert(result.kind ~= Rules.KIND_BLOCKED, "든 화살로 이 성을 칠 수 없다")
				if v2 then
					brokeNow = brokeNow or result.cells > 0
					goldenSeen(result)
				elseif result.kind == Rules.KIND_GATE and not result.flag then
					brokeNow = v1Planks(def, result.hp) < planks
				end
				brokeNow = brokeNow or result.flag
				rewarded(result, loot)
			end
			if brokeNow then
				broke()
			end
		end
		local seconds = time - shooting
		record.time = time - record.start
		record.enh = profile.enh[stage]
		record.speedLv = profile.speedLv
		record.critLv = profile.critLv
		record.stormLv = profile.stormLv or 0
		record.dps = Formulas.dps(profile)
		record.arrows = arrows / seconds
		record.breaks = breaks.count / seconds * 60
		record.breakGap = math.max(breaks.gap, time - breaks.last)
		record.rewardEvery = seconds / rewards.count
		record.rewardGap = math.max(rewards.gap, time - rewards.last)
		table.insert(stages, record)
	end

	return {
		stages = stages,
		firstBreak = firstBreak,
		allArrows = stages[last].start, -- 마지막 화살을 얻은 때
		total = time, -- 마지막 스킨까지
		profile = profile,
	}
end

local function percentile(sorted, p)
	local index = math.clamp(math.floor(p * (#sorted - 1) + 0.5) + 1, 1, #sorted)
	return sorted[index]
end

local KEYS = {
	"time",
	"kills",
	"gateTime",
	"dps",
	"enh",
	"speedLv",
	"critLv",
	"stormLv",
	"arrows",
	"breaks",
	"breakGap",
	"rewardEvery",
	"rewardGap",
	"start",
}

-- 여러 판을 돌려 중앙값과 빠른/느린 10%를 낸다. 황금 보스는 모든 판을 합쳐 센다.
function Balance.summary(m, runs, options)
	local perStage = {}
	local last = options and options.last or m.Config.TIERS
	local allArrows, total, firstBreak = {}, {}, {}
	for i = 1, last do
		perStage[i] = { golden = 0, fled = 0, storms = 0 }
		for _, key in KEYS do
			perStage[i][key] = {}
		end
	end
	for seed = 1, runs do
		local result = Balance.playthrough(m, seed, options)
		for i, record in result.stages do
			-- 여러 단계를 뛰어 건너뛴 성에는 머문 시간이 없다. 머문 사람만 센다.
			if record.arrows == record.arrows then
				for _, key in KEYS do
					table.insert(perStage[i][key], record[key])
				end
			end
			perStage[i].golden += record.golden
			perStage[i].fled += record.fled
			perStage[i].storms += record.storms
		end
		table.insert(allArrows, result.allArrows)
		table.insert(total, result.total)
		table.insert(firstBreak, result.firstBreak)
	end
	local function stats(list)
		table.sort(list)
		return { p10 = percentile(list, 0.1), p50 = percentile(list, 0.5), p90 = percentile(list, 0.9), max = list[#list] }
	end
	local out = { stages = {}, allArrows = stats(allArrows), total = stats(total), firstBreak = stats(firstBreak), golden = 0, fled = 0 }
	for i = 1, last do
		local entry = {}
		for _, key in KEYS do
			entry[key] = stats(perStage[i][key])
		end
		entry.gate = entry.gateTime
		entry.golden = perStage[i].golden / runs
		entry.fled = perStage[i].fled / runs
		out.golden += perStage[i].golden
		out.fled += perStage[i].fled
		out.stages[i] = entry
	end
	out.fledShare = out.fled / math.max(1, out.golden + out.fled)
	return out
end

return Balance
