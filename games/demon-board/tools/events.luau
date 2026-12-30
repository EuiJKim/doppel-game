-- 한 판의 사건을 시간과 함께 적는다(살펴볼 때 쓴다): lune run tools/events.luau 로봇 씨앗 [전에 한 판 수] [부터 초] [까지 초]
local process = require("@lune/process")
local Pure = require("../tests/harness/Pure")
local Runner = require("../tests/harness/Runner")
local P = Pure.load()
local kind, seed, runs = process.args[1] or "normal", tonumber(process.args[2]) or 1, tonumber(process.args[3]) or 1
local from, to = tonumber(process.args[4]) or 0, tonumber(process.args[5]) or 1e9
local old = P.Match.step
P.Match.step = function(m)
	old(m)
	local now = m.tick / 10
	if now >= from and now <= to then
		for _, e in m.board.events do
			if e[1] ~= "shot" and e[1] ~= "gold" and e[1] ~= "shell" and e[1] ~= "boom" then
				local parts = {}
				for i = 1, #e do
					parts[i] = tostring(e[i])
				end
				print(string.format("%6.1f %s", now, table.concat(parts, " ")))
			end
		end
	end
end
Runner.play(P, { seed = seed, bots = { kind }, runs = runs })
