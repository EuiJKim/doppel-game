-- 첫 환생까지의 한 판을 진짜 규칙으로 한 발씩 쏜다.

local Journey = require("./Journey")

local First = {}

-- 로봇(tests/timeline.luau)과 같은 사람: 새 화살을 얻고 3초 더 쏘고 옮기는 데 1.5초, 살 것이 있으면 2초 뒤에 산다.
function First.life(m, seed, castleOnly, pick)
	local me = Journey.new(m, seed, { pick = pick })
	local profile, session = me.profile, me.session
	local out = { news = { 0 }, first = {}, gate = {}, gold = 0, mats = 0, rains = 0, golden = 0, fled = 0, field = 0, trips = 0 }
	local at, leave, cameAt = 1, nil, 0
	local buyAt, wentAt = nil, 0
	local light, level = m.Rules.touchPeak(profile), profile.level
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
		me.time += 1 / m.Formulas.rate(profile)
		m.Rules.wear(profile, 1 / m.Formulas.rate(profile))
		local function took(result, loot)
			if not result then
				return
			end
			m.Rules.noteXp(profile, session, result, loot, Journey.clock(me))
			Journey.learn(me)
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
		local now = Journey.clock(me)
		local place = session.place
		local function hit(result, loot)
			if result and result.field then
				m.Rules.noteXp(profile, session, result, nil, Journey.clock(me))
				Journey.learn(me)
				out.gold += result.gold
				out.mats += result.field.mats
				out.field += result.gold
				if result.flag and (result.field.train or place == "rock") then
					news()
				end
				return
			end
			took(result, loot)
		end
		hit(m.Rules.landFinale(profile, session, me.roll, now))
		if me.aim() < me.efficiency then
			if place == "castle" then
				hit(m.Rules.resolveShot(profile, session, at, me.roll, now))
			elseif m.Layout.fieldUp(place, session.fields[place], now) then
				hit(m.Rules.resolveShot(profile, session, 0, me.roll, now, place))
			end
		end
		-- 마차 길과 채석장: 막 열렸거나 짐이 찼으면 갔다가, 짐이 떨어지면 돌아온다.
		local to = nil
		if place == "castle" then
			to = if leave or castleOnly then nil else Journey.choose(me)
		elseif not session.fields[place].loaded or me.time >= me.stay then
			to = "castle"
		end
		if to then
			me.time += 3
			assert(m.Rules.enterPlace(profile, session, to, Journey.clock(me)))
			me.stay = if to == "castle" then nil else me.time + (if me.seen[to] then 150 else 60)
			Journey.note(me, to)
			if to == "castle" then
				cameAt += me.time - wentAt -- 다른 곳에 있던 시간은 성의 것이 아니다
				leave = leave and me.time
			end
			out.trips += if to == "castle" then 0 else 1
			out.out = (out.out or 0) + (if to == "castle" then me.time - wentAt else 0)
			wentAt = me.time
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
		if profile.level > level then
			level = profile.level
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
