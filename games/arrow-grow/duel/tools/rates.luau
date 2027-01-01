-- 승률 표: 사람 모형이 실제 규칙으로 열두 판씩 한다.  lune run tools/rates.luau <normal|slow|fast|perfect|still> <사람 수>
local process = require("@lune/process")
local Pure = require("../tests/harness/Pure")
local Bot = require("../tests/harness/DuelBot")
local r =
	{ Config = Pure.load("DuelConfig"), Hazard = Pure.load("DuelHazard"), Path = Pure.load("DuelPath"), Rules = Pure.load("DuelRules") }
local kind = process.args[1]
local n = tonumber(process.args[2])
local c0 = os.clock()
local win, first = {}, {}
local hits = { train = 0, boulder = 0, arm = 0, steam = 0 }
local T, rolls, slips, wep, bo, pl, quiet, delay, wlen = 0, 0, 0, 0, 0, 0, {}, 0, {}
for s = 1, n do
	local c = Bot.career(r, kind, s, 12)
	local f = 99
	for i, g in c do
		win[i] = (win[i] or 0) + (if g.won then 1 else 0)
		if g.won then
			f = math.min(f, i)
			table.insert(wlen, g.seconds)
		end
		for k, v in g.stats.hits do
			hits[k] += v
		end
		T += g.seconds
		rolls += g.stats.rolls
		slips += g.stats.slips
		wep += g.stats.weapons
		bo += g.stats.boulders
		pl += g.stats.plates
		delay += g.stats.delays
		table.insert(quiet, g.stats.quiet)
	end
	table.insert(first, f)
end
table.sort(first)
table.sort(quiet)
table.sort(wlen)
local w = {}
for i, v in win do
	w[i] = math.round(v / n * 100)
end
local q = function(l, p)
	return if #l > 0 then math.round(l[math.clamp(math.ceil(#l * p), 1, #l)] * 10) / 10 else "-"
end
print(kind, "win%", table.concat(w, " "), "first", q(first, 0.1), q(first, 0.5), q(first, 0.9))
local h = hits.train + hits.boulder + hits.arm + hits.steam
print(
	" hits tr/bo/arm/st",
	math.round(hits.train / h * 100),
	math.round(hits.boulder / h * 100),
	math.round(hits.arm / h * 100),
	math.round(hits.steam / h * 100),
	" /min roll",
	math.round(rolls / T * 600) / 10,
	"slip",
	math.round(slips / T * 600) / 10,
	"bo",
	math.round(bo / T * 600) / 10,
	"plate",
	math.round(pl / T * 600) / 10,
	"weapon every",
	math.round(T / wep * 10) / 10,
	"delay/min",
	math.round(delay / T * 600) / 10
)
print(" winlen", q(wlen, 0.1), q(wlen, 0.5), q(wlen, 0.9), "quiet", q(quiet, 0.5), q(quiet, 0.9), "cpu", os.clock() - c0, "fights", n * 12)
