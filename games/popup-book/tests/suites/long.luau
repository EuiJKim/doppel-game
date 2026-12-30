-- 오래 돌려 보기: 책을 여러 번 처음부터 끝까지 넘겨도 만든 물건(인스턴스)이 쌓이지 않는지 본다.
--   POPUP_LONG=1 bash tools/test.sh  로 돌린다(1분쯤 걸린다).

local Check = require("../harness/Check")
local test = Check.test

local Bot = require("../harness/Bot")

Check.group("오래 돌리기")

test("책을 세 번 끝까지 넘겨도 인스턴스가 늘지 않는다", function(t)
	local sim, clients = Bot.start(t, { count = 2 })
	sim.dt = 1 / 30
	local BookService = Bot.serverModule(sim, "BookService")
	local function census()
		local counts = {}
		for index, client in clients do
			counts["화면" .. index .. " 세계"] = #client.world.dm:GetService("Workspace"):GetDescendants()
			counts["화면" .. index .. " 화면틀"] = #client:gui():GetDescendants()
			counts["화면" .. index .. " 소리"] = #client.world.dm:GetService("SoundService"):GetDescendants()
		end
		counts["서버 세계"] = #sim.server.dm:GetService("Workspace"):GetDescendants()
		return counts
	end
	local function loop(number)
		for page = 2, 5 do
			-- 장치를 조금씩 만져 본다.
			if page == 2 then
				Bot.hold(sim, clients[1], "tab", 1)
				Bot.sticker(sim, clients[2], 1)
			end
			BookService.debugNext()
			t.ok(Bot.waitPage(sim, page, 30), number .. "번째 판 " .. page .. "쪽")
		end
		local won = Bot.fightDragon(sim, clients)
		t.ok(won, number .. "번째 판: 용을 접었다")
		t.ok(Bot.waitPage(sim, 1, 60), number .. "번째 판이 끝나고 1쪽으로 돌아온다")
		sim:run(4)
	end
	loop(1)
	local first = census()
	loop(2)
	loop(3)
	local last = census()
	for key, count in first do
		t.ok(math.abs(last[key] - count) <= 45, string.format("%s: 첫 판 뒤 %d개, 셋째 판 뒤 %d개", key, count, last[key]))
	end
	t.eq(Bot.book(sim).run, 4, "넷째 판이 시작됐다")
	for _, client in clients do
		t.eq(Bot.entryOf(sim, client).profile.clears, 3, "끝낸 횟수 3")
	end
end)
