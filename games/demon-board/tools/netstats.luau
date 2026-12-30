-- 서버가 화면으로 보내는 소식의 크기와 빈도를 흉내 엔진에서 잰다.
--   실행(게임 폴더에서): bash tools/netstats.sh
-- 크기는 보낸 값을 JSON 글자로 바꾼 길이다. 실제 로블록스의 전송 크기와 같지는 않고, 어림이다.

local serde = require("@lune/serde")

local Play = require("../tests/harness/Play")
local Sim = require("../tests/harness/Sim")

local function measure(count)
	local t = {
		sim = function(options)
			return Sim.new(options)
		end,
		ok = function() end,
	}
	local sim, clients = Play.start(t, { count = count, seed = 11 })
	local client = clients[1]
	local Net = client:require("ReplicatedStorage.Shared.Net")
	local ticks, bytes, biggest, events = 0, 0, 0, 0
	local perSecond, second, inSecond, busiest = {}, 0, 0, 0
	Net.Tick.OnClientEvent:Connect(function(tick, list, gold, advice)
		local size = #serde.encode("json", { tick, list, gold, advice or false })
		ticks += 1
		bytes += size
		biggest = math.max(biggest, size)
		events += #list
		local now = math.floor(sim.sched.now)
		if now ~= second then
			busiest = math.max(busiest, inSecond)
			table.insert(perSecond, inSecond)
			second, inSecond = now, 0
		end
		inSecond += 1
	end)
	local snapshot = 0
	Net.Snapshot.OnClientEvent:Connect(function(data)
		snapshot = math.max(snapshot, #serde.encode("json", data))
	end)
	local started = sim.sched.now
	Play.autoplay(sim, clients)
	local seconds = sim.sched.now - started
	-- 늦게 들어온 사람이 받는 판 전체.
	local late = sim:addClient({})
	late:require("ReplicatedStorage.Shared.Net").Snapshot.OnClientEvent:Connect(function(data)
		snapshot = math.max(snapshot, #serde.encode("json", data))
	end)
	sim:run(2)
	local sent = client.world.stats.sent
	print(string.format("%d명, 한 판 %.0f초 (한 사람의 화면 기준)", count, seconds))
	print(string.format("  Tick     %d번 = 1초에 평균 %.1f번, 가장 바쁜 1초에 %d번", ticks, ticks / seconds, busiest))
	print(
		string.format(
			"           한 번에 평균 %d글자, 가장 큰 것 %d글자, 1초에 평균 %d글자",
			bytes // math.max(1, ticks),
			biggest,
			bytes // seconds
		)
	)
	print(string.format("           사건 %d개 = 한 번에 평균 %.1f개", events, events / math.max(1, ticks)))
	print(string.format("  Snapshot 가장 큰 것 %d글자 (들어올 때·새 판마다 한 번)", snapshot))
	print(string.format("  Cmd      화면 → 서버 %d번 = 1초에 %.2f번", sent.Cmd or 0, (sent.Cmd or 0) / seconds))
	if #sim:errors() > 0 then
		print("  스크립트 오류: " .. tostring(sim:errors()[1]))
	end
end

measure(1)
measure(4)
