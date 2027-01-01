-- 첫 환생까지의 한 판을 진짜 규칙으로 한 발씩 쏜다.

local Journey = require("./Journey")

local First = {}

-- 로봇(tests/timeline.luau)과 같은 사람: 새 화살을 얻고 3초 더 쏘고 옮기는 데 1.5초, 살 것이 있으면 2초 뒤에 산다.
function First.life(m, seed)
	local me = Journey.new(m, seed, {})
	local profile, session = me.profile, me.session
	local out = { news = { 0 }, first = {}, gate = {}, gold = 0, mats = 0, rains = 0, golden = 0, fled = 0 }
	local at, leave, cameAt = 1, nil, 0
	local buyAt = nil
	local light = m.Rules.touchPeak(profile)
	local function news()
		table.insert(out.news, me.time)
	end
	while not m.Rules.canRebirth(profile) and me.time < 5400 do
		local best = m.Profile.bestOwned(profile)
		if best ~= at then
			leave = leave or me.time + 3
			if me.time >= leave then
				at, leave, cameAt = best, nil, me.time
				me.time += 1.5
			end
		end
		me.time += 1 / m.Formulas.attackSpeed(profile.speedLv)
		m.Rules.wear(profile, 1 / m.Formulas.attackSpeed(profile.speedLv))
		local function took(result, loot)
			if not result then
				return
			end
			out.gold += result.gold
			if result.flag and result.kind == 1 then
				out.gate[at] = me.time - cameAt
				news()
			end
			if loot then
				out.gold += loot.gold
				out.mats += loot.mats
				out.first[at] = out.first[at] or me.time - cameAt
				if loot.rain then
					out.rains += 1
				end
				if loot.golden then
					out.golden += 1
				end
				if loot.arrow > 0 or loot.golden or loot.rain or result.golden then
					news()
				end
			end
		end
		took(m.Rules.landFinale(profile, session, me.roll, me.time))
		if me.aim() < me.efficiency then
			took(m.Rules.resolveShot(profile, session, at, me.roll, me.time))
		end
		if m.Rules.canBuyAny(profile) then
			buyAt = buyAt or me.time + 2
			if me.time >= buyAt then
				m.Rules.buyAll(profile)
				buyAt = nil
			end
		end
		local now = m.Rules.touchPeak(profile)
		if now > light then
			light = now
			news()
		end
	end
	out.time = me.time
	out.gap = 0
	out.long = 0
	for i = 2, #out.news do
		local gap = out.news[i] - out.news[i - 1]
		out.gap = math.max(out.gap, gap)
		out.long += if gap > 90 then 1 else 0
	end
	return out
end

return First
