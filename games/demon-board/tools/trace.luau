-- 한 판을 따라가며 습격마다의 판 모양과 선언을 적는다(수치를 맞춰 볼 때 쓴다): lune run tools/trace.luau 로봇 씨앗 [전에 한 판 수]
local process = require("@lune/process")
local Pure = require("../tests/harness/Pure")
local Runner = require("../tests/harness/Runner")
local P = Pure.load()
local kind, seed, runs = process.args[1] or "normal", tonumber(process.args[2]) or 1, tonumber(process.args[3]) or 1
local Match = P.Match
local old = Match.step
local lastPhase, lastText
Match.step = function(m)
	old(m)
	if m.plan and m.plan.text ~= lastText and (m.phase == "declare" or m.phase == "prep") then
		lastText = m.plan.text
		print(string.format("   [%5.1f] 선언: %s → %s×%d", m.tick / 10, m.plan.text, m.plan.primary, #m.plan.units))
	end
	if m.phase ~= lastPhase then
		lastPhase = m.phase
		if m.phase == "raid" or m.phase == "result" then
			local invest, counts = P.Board.census(m.board)
			local plan = m.plans[#m.plans]
			local mix = {}
			if plan then
				local c = {}
				for _, u in plan.units do
					c[u] = (c[u] or 0) + 1
				end
				for u, n in c do
					table.insert(mix, u .. n)
				end
				table.sort(mix)
			end
			print(
				string.format(
					"[%5.1f] %s 습격%d 성%d 골드%d | 화살%d(%d) 대포%d(%d) 마법%d(%d) 저격%d(%d) 벽%d | %s | hp×%.1f gap %.2f",
					m.tick / 10,
					m.phase,
					m.wave,
					m.board.castle,
					m.board.gold[1] or 0,
					counts.arrow,
					invest.arrow,
					counts.cannon,
					invest.cannon,
					counts.magic,
					invest.magic,
					counts.sniper,
					invest.sniper,
					counts.wall,
					table.concat(mix, " "),
					P.Mods.hpScale(m.rules, m.wave),
					plan and plan.gap or 0
				)
			)
		end
	end
end
local s = Runner.play(P, { seed = seed, bots = { kind }, runs = runs })
print(s.won and "이김" or "짐", "카드", table.concat(s.cards, ","))
