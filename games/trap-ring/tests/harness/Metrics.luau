-- 로봇만의 판을 여러 번 돌려 재는 도구. 실제 규칙 코드(Rules, Bots, Traps, Motion)를 그대로 쓴다.
local Metrics = {}

local function mean(list)
	local sum = 0
	for _, v in list do
		sum += v
	end
	return if #list > 0 then sum / #list else 0
end

-- ride: 모든 로봇이 옆길을 타는 횟수(0, 1, 2). nil 이면 로봇마다의 성격대로.
-- rideFor: function(seat) -> 횟수. 자리마다 따로 정할 때.
function Metrics.run(req, games, ride, rideFor)
	local Rules, Bots, Config = req("Rules"), req("Bots"), req("Config")
	local out = {
		games = games,
		pots = {},
		bySkill = {}, -- [실력] = { lays, collects, booms, hits, falls, score, perMin, gap, n }
		planned = 0,
		noSafe = 0,
		noFall = 0,
		maxGap = 0,
		dulls = {},
		firstHits = {},
		replanned = 0,
	}
	for game = 1, games do
		local m = Rules.newMatch(1000 + game * 7, 0, {})
		local ctl = Bots.new(m, 5000 + game)
		ctl.rideOverride = ride
		if rideFor then
			ctl.rideFor = {}
			for _, seat in m.seats do
				ctl.rideFor[seat.id] = rideFor(seat)
			end
		end
		Bots.start(ctl, 0)
		local t = 0
		while m.phase == "run" do
			t += 0.25
			Bots.step(ctl, t)
			Rules.tick(m, t)
			table.clear(m.events)
			table.clear(ctl.out)
		end
		out.planned += ctl.stats.planned
		out.noSafe += ctl.stats.noSafe
		out.noFall += ctl.stats.noFall
		out.replanned += ctl.stats.replanned
		for _, seat in m.seats do
			local key = string.format("%.1f", seat.skill)
			local row = out.bySkill[key]
			if not row then
				row = {
					lays = 0,
					collects = 0,
					booms = 0,
					hits = 0,
					falls = 0,
					score = 0,
					perMin = 0,
					gap = 0,
					moments = 0,
					dull = 0,
					n = 0,
					rides = 0,
				}
				out.bySkill[key] = row
			end
			local s = seat.stats
			row.n += 1
			row.lays += s.lays
			row.collects += s.collects
			row.booms += s.booms
			row.hits += s.hits
			row.falls += s.falls
			row.rides += s.rides
			row.score += seat.score
			row.perMin += #s.rewards / (Config.ROUND / 60)
			local gap, last = 0, 0
			for _, at in s.rewards do
				gap = math.max(gap, at - last)
				last = at
			end
			gap = math.max(gap, Config.ROUND - last)
			row.gap += gap
			row.moments += #s.moments / (Config.ROUND / 60)
			local dull, before = 0, 0
			for _, at in s.moments do
				dull = math.max(dull, at - before)
				before = at
			end
			dull = math.max(dull, Config.ROUND - before)
			row.dull += dull
			table.insert(out.dulls, dull)
			out.maxGap = math.max(out.maxGap, gap)
			for _, pot in s.crossPots do
				table.insert(out.pots, pot)
			end
		end
	end
	local seedOnly, big = 0, 0
	for _, pot in out.pots do
		if pot <= Config.POT_SEED then
			seedOnly += 1
		end
		if pot >= 8 then
			big += 1
		end
	end
	out.potMean = mean(out.pots)
	out.seedOnly = seedOnly / math.max(1, #out.pots)
	out.big = big / math.max(1, #out.pots)
	for _, row in out.bySkill do
		for _, field in { "lays", "collects", "booms", "hits", "falls", "score", "perMin", "gap", "moments", "dull", "rides" } do
			row[field] /= row.n
		end
	end
	return out
end

function Metrics.triple(r, field, format)
	local parts = {}
	for _, key in { "0.4", "1.0", "2.0" } do
		table.insert(parts, string.format(format or "%.1f", r.bySkill[key][field]))
	end
	return table.concat(parts, "/")
end

function Metrics.line(r)
	return string.format(
		"항아리 평균 %.1f 씨앗만 %.0f%% 8점이상 %.0f%% | 깖 %s 거둠 %s 자폭 %s 걸렸다 %s 떨어짐 %s | 점수 %s | 분당 보상 %s 가장 긴 빈틈(평균) %s 최악 %.1f | 계획 %d 길없음 %d 못떨어짐 %d",
		r.potMean,
		r.seedOnly * 100,
		r.big * 100,
		Metrics.triple(r, "lays"),
		Metrics.triple(r, "collects"),
		Metrics.triple(r, "booms"),
		Metrics.triple(r, "hits"),
		Metrics.triple(r, "falls"),
		Metrics.triple(r, "score"),
		Metrics.triple(r, "perMin"),
		Metrics.triple(r, "gap"),
		r.maxGap,
		r.planned,
		r.noSafe,
		r.noFall
	)
end

return Metrics
