-- 밸런스 계산: 화면과 통신 없이 규칙(Rules)만으로 "사람이 어떻게 플레이할지"를 흉내 내어
-- 화살마다 얻는 데 걸리는 시간을 잰다. 실제 게임과 같은 Rules/Formulas/Config 를 쓴다.

local Balance = {}

-- 간단한 난수(시드마다 같은 결과).
local function rng(seed)
	local state = (seed * 2654435761 + 12345) % 4294967296
	return function()
		state = (state * 1664525 + 1013904223) % 4294967296
		return state / 4294967296
	end
end

-- 한 판을 끝까지 돌린다. 돌려주는 값: 단계별 기록과 전체 요약.
--   options.efficiency: 실제로 맞히는 비율(조준 실수, 강화 창 보는 시간 등). 1이면 쉬지 않고 다 맞힘
--   options.travel: 성과 성 사이를 걸어가는 시간(초)
--   options.upgrades: false 면 강화를 전혀 사지 않는다
function Balance.playthrough(m, seed, options)
	options = options or {}
	local Config, Formulas, Rules, Profile = m.Config, m.Formulas, m.Rules, m.Profile
	local efficiency = options.efficiency or 0.85
	local travel = options.travel or 8
	local roll = rng(seed)
	local profile = Profile.new()
	local session = Rules.newSession(profile)
	local time = 0
	local stages = {}

	local function buy()
		if options.upgrades == false then
			return
		end
		local again = true
		while again do
			again = false
			-- 든 화살 강화가 가장 싸고 효과가 크다
			if Rules.enhance(profile, profile.equipped) then
				again = true
			end
			-- 골드는 더 싼 쪽부터
			local speed, crit = Formulas.speedCost(profile.speedLv), Formulas.critCost(profile.critLv)
			if speed and (not crit or speed <= crit) then
				if Rules.upgradeSpeed(profile) then
					again = true
				end
			elseif crit then
				if Rules.upgradeCrit(profile) then
					again = true
				end
			end
		end
	end

	for stage = 1, Config.TIERS do
		local record = { stage = stage, start = time, kills = 0, shots = 0 }
		time += travel
		local function finished()
			if stage < Config.TIERS then
				return profile.owned[stage + 1]
			end
			return Profile.hasEarnedSkin(profile, Config.BOSS_SKIN)
		end
		local guard = 0
		while not finished() do
			guard += 1
			assert(guard < 5e6, "끝나지 않는다")
			local result, loot = Rules.resolveShot(profile, session, stage, roll)
			assert(result.kind ~= Rules.KIND_BLOCKED, "든 화살로 이 성을 칠 수 없다")
			record.shots += 1
			time += 1 / Formulas.attackSpeed(profile.speedLv) / efficiency
			if result.flag and result.kind == Rules.KIND_GATE then
				record.gateTime = time - record.start
			end
			if loot then
				record.kills += 1
				buy()
			end
		end
		record.time = time - record.start
		record.enh = profile.enh[stage]
		record.speedLv = profile.speedLv
		record.critLv = profile.critLv
		record.dps = Formulas.dps(profile)
		table.insert(stages, record)
	end

	return {
		stages = stages,
		allArrows = stages[Config.TIERS].start, -- 마지막 화살을 얻은 때
		total = time, -- 마지막 스킨까지
		profile = profile,
	}
end

local function percentile(sorted, p)
	local index = math.clamp(math.floor(p * (#sorted - 1) + 0.5) + 1, 1, #sorted)
	return sorted[index]
end

-- 여러 판을 돌려 중앙값과 빠른/느린 10%를 낸다.
function Balance.summary(m, runs, options)
	local perStage = {}
	local allArrows, total = {}, {}
	for i = 1, m.Config.TIERS do
		perStage[i] = { time = {}, kills = {}, gate = {}, dps = {}, enh = {}, speedLv = {}, critLv = {} }
	end
	for seed = 1, runs do
		local result = Balance.playthrough(m, seed, options)
		for i, record in result.stages do
			table.insert(perStage[i].time, record.time)
			table.insert(perStage[i].kills, record.kills)
			table.insert(perStage[i].gate, record.gateTime)
			table.insert(perStage[i].dps, record.dps)
			table.insert(perStage[i].enh, record.enh)
			table.insert(perStage[i].speedLv, record.speedLv)
			table.insert(perStage[i].critLv, record.critLv)
		end
		table.insert(allArrows, result.allArrows)
		table.insert(total, result.total)
	end
	local function stats(list)
		table.sort(list)
		return { p10 = percentile(list, 0.1), p50 = percentile(list, 0.5), p90 = percentile(list, 0.9), max = list[#list] }
	end
	local out = { stages = {}, allArrows = stats(allArrows), total = stats(total) }
	for i = 1, m.Config.TIERS do
		local entry = {}
		for key, list in perStage[i] do
			entry[key] = stats(list)
		end
		out.stages[i] = entry
	end
	return out
end

return Balance
