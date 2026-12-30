local Pure = require("../tests/harness/Pure")
local Runner = require("../tests/harness/Runner")
local process = require("@lune/process")
local P = Pure.load()
local kind = process.args[1] or "normal"
local n = tonumber(process.args[2]) or 5
local runs = tonumber(process.args[3]) or 0
local tree = nil
if process.env.TREE == "full" then
	tree = {}
	for _, node in P.Meta.NODES do
		tree[node.id] = node.levels
	end
end
local t0 = os.clock()
local wins = 0
local quiet = process.env.Q == "1"
local hp, len = 0, 0
local lost = { 0, 0, 0, 0, 0 }
local leaksBy = { 0, 0, 0, 0, 0 }
for seed = 1, n do
	local bots = {}
	for index = 1, tonumber(process.env.COUNT) or 1 do
		bots[index] = kind
	end
	local s = Runner.play(P, { seed = seed, bots = bots, runs = runs, tree = tree })
	if s.won then
		wins += 1
	end
	hp += s.castle
	if not s.won then
		lost[s.wave] += 1
	end
	for _, raid in s.raids do
		leaksBy[raid.wave] += raid.leaks
	end
	len += s.seconds
	if quiet then
		if process.env.GAP and s.longestGap > 8 then
			print(seed, s.longestGap, s.gapAt, s.gapNote, s.won)
		end
		continue
	end
	local parts = {}
	for _, plan in s.plans do
		table.insert(parts, string.format("%d:%s×%d(%d/%d)", plan.wave, plan.primary, #plan.units, plan.spent, plan.budget))
	end
	print(
		string.format(
			"seed %d %s wave %d hp %d  %.0fs raid %.0fs  rew %d (%.1f/min) gap %.1f@%.0f first %.1f own %s card %s ctr %s  kills %d leaks %d counters %d earned %.0f shards %d honest %s",
			seed,
			s.won and "WIN " or "LOSE",
			s.wave,
			s.castle,
			s.seconds,
			s.raidSeconds,
			s.rewards,
			s.perMinute,
			s.longestGap,
			s.gapAt,
			s.firstReward or -1,
			tostring(s.firstOwn),
			tostring(s.firstCard),
			tostring(s.firstCounter),
			s.kills,
			s.leaks,
			s.counters,
			s.earned,
			s.shards,
			tostring(s.honest)
		)
	)
	local r = {}
	for _, raid in s.raids do
		table.insert(r, string.format("%d: %d마리 %.0f초 샘%d", raid.wave, raid.units, (raid.to or s.seconds) - raid.from, raid.leaks))
	end
	print("   " .. table.concat(r, " | "))
	print("   " .. table.concat(parts, " ") .. "  cards " .. table.concat(s.cards, ","))
end
print(
	string.format(
		"%s: %d/%d wins, hp %.1f, len %.0fs, lost@ %s, leaks@ %s",
		kind,
		wins,
		n,
		hp / n,
		len / n,
		table.concat(lost, " "),
		table.concat(leaksBy, " ")
	)
)
