-- 로봇: 함정이 실제로 지나가는 순간에 날아가는가, 판이 규칙대로 도는가.

local Check = require("../harness/Check")
local Mods = require("../harness/Mods")
local test = Check.test

Check.group("로봇")

test(
	"로봇은 함정이 정말로 닿는 순간에 날아가고, 건널 때는 닿지 않는다(주인이 단계를 올린 직후에도)",
	function(t)
		local M = Mods.load(t)
		local Rules, Bots, Traps, Motion = M.Rules, M.Bots, M.Traps, M.Motion
		local falls, badFalls, frames, ghostHits, noFloor, replanned = 0, 0, 0, 0, 0, 0
		for game = 1, 6 do
			local m = Rules.newMatch(300 + game, 0, {})
			local ctl = Bots.new(m, 900 + game)
			Bots.start(ctl, 0)
			local records = {}
			local now = 0
			while m.phase == "run" do
				now += 1 / 30
				-- 떨어지기 직전의 함정을 본다(결과가 처리되면 함정이 사라질 수 있다)
				for _, bot in ctl.bots do
					if bot.result == "hit" and bot.resultT and bot.resultT <= now and bot.motion then
						local record = bot.record
						local at = bot.resultT
						local pose = Bots.pose(record, at - 1e-6)
						local touch = false
						for back = 0, 4 do
							local s = at - back * Motion.DT / 4
							local p = Bots.pose(record, s - 1e-6)
							if record.fallCause == "hit" and Traps.hit(bot.motion, s, p.x, p.y, p.z, 0.35) then
								touch = true
							elseif record.fallCause == "void" and not Traps.floor(bot.motion, s, p.x + 0.4, p.z) then
								touch = true
							end
						end
						falls += 1
						if not touch and pose then
							badFalls += 1
						end
					end
				end
				Bots.step(ctl, now)
				Rules.tick(m, now)
				for _, record in ctl.out do
					records[record.seat] = record
				end
				table.clear(ctl.out)
				table.clear(m.events)
				for id, record in records do
					local seat = m.seats[id]
					local trap = m.cells[record.cell]
					if trap and seat.pos == record.cell and not seat.immune and not record.side and not seat.resolved then
						local pose = Bots.pose(record, now)
						if pose.state == "run" or pose.state == "air" then
							frames += 1
							-- 날아가기 직전 한 틱(0.05초) 안의 닿음은 바로 그 맞음이다.
							local falling = record.fallTick and now >= record.t0 + (record.fallTick - 1) * Motion.DT
							if not falling and Traps.hit(trap.motion, now, pose.x, pose.y, pose.z, -0.3) then
								ghostHits += 1
							end
							if
								pose.state == "run"
								and not (
									Traps.floor(trap.motion, now, pose.x - 0.6, pose.z)
									or Traps.floor(trap.motion, now, pose.x + 0.6, pose.z)
								)
							then
								noFloor += 1
							end
						end
					end
				end
			end
			replanned += ctl.stats.replanned
			t.eq(ctl.stats.noSafe, 0, "길을 못 찾은 적이 없다")
		end
		t.ok(falls > 100, "떨어짐을 충분히 보았다: " .. falls)
		t.eq(badFalls, 0, "함정이 닿지 않았는데 날아간 로봇")
		t.ok(frames > 20000, "지켜본 순간: " .. frames)
		t.eq(ghostHits, 0, "망치·막대가 몸을 지나갔는데 멀쩡한 순간")
		t.ok(noFloor <= frames * 0.0005, "바닥 없는 곳을 걷는 순간: " .. noFloor)
		t.ok(replanned > 0, "도중에 함정이 바뀌어 다시 계산한 적이 있다: " .. replanned)
	end
)

test("도중에 주인이 거둬 함정이 사라지면 로봇은 날아가지 않고 그냥 달린다", function(t)
	local M = Mods.load(t)
	local Rules, Bots = M.Rules, M.Bots
	local seen = 0
	for game = 1, 12 do
		local m = Rules.newMatch(70 + game, 0, {})
		local ctl = Bots.new(m, game)
		Bots.start(ctl, 0)
		local now = 0
		while m.phase == "run" and now < 120 do
			now += 0.05
			Bots.step(ctl, now)
			Rules.tick(m, now)
			for _, bot in ctl.bots do
				if bot.result == "hit" and bot.resultT and bot.resultT > now + 0.3 and seen < 10 then
					seen += 1
					table.clear(ctl.out)
					local falls = m.seats[bot.seat].stats.falls
					m.cells[bot.record.cell] = nil
					Bots.step(ctl, now)
					local record = ctl.out[1]
					t.ok(record ~= nil and record.seat == bot.seat, "새 계획을 보낸다")
					t.eq(record and record.fallTick, nil, "떨어지지 않는다")
					local before = m.seats[bot.seat].pos
					Bots.step(ctl, bot.enterT + 0.01)
					t.ok(m.seats[bot.seat].pos ~= before, "다음 칸으로 간다")
					t.eq(m.seats[bot.seat].stats.falls, falls, "떨어진 횟수 그대로")
					now = 200
					break
				end
			end
		end
	end
	t.ok(seen >= 8, "그런 순간을 보았다: " .. seen)
end)

test("로봇만의 판: 스무 판, 규칙이 지켜지고 멈춘 로봇이 없다", function(t)
	local M = Mods.load(t)
	local Rules, Bots, Config = M.Rules, M.Bots, M.Config
	for game = 1, 20 do
		local m = Rules.newMatch(game * 17, 0, {})
		local ctl = Bots.new(m, game)
		Bots.start(ctl, 0)
		local now = 0
		while m.phase == "run" do
			now += 0.25
			Bots.step(ctl, now)
			Rules.tick(m, now)
			for cell, trap in m.cells do
				t.checks += 1
				if m.seats[trap.owner].mine ~= cell or trap.rides > Config.MAX_RIDES or trap.pot < 0 or trap.motion.level ~= trap.rides then
					t.fail("함정의 상태가 이상하다")
				end
			end
		end
		for _, seat in m.seats do
			local s = seat.stats
			-- 한 칸을 가장 느리게 지나도 5.5초쯤이다
			t.ok(seat.score > 0 and #s.rewards > 25, "끝까지 달렸다: " .. #s.rewards)
			t.ok(s.lays - s.collects - s.booms <= 1 and s.lays >= s.collects + s.booms, "깐 것 = 거둠 + 자폭 (+ 남은 하나)")
		end
	end
end)
