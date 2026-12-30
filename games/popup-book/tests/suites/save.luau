-- 저장과 불러오기. 로블록스의 저장소(DataStore)는 흉내 낸 것을 쓴다.

local serde = require("@lune/serde")

local Check = require("../harness/Check")
local Sim = Check.Sim
local test = Check.test

local Bot = require("../harness/Bot")

local function stored(store, userId)
	local raw = store.data["u_" .. userId]
	return raw and serde.decode("json", raw) or nil
end

Check.group("저장")

test("나가면 저장되고, 새 서버에서 그대로 이어진다", function(t)
	local store = Sim.newStore("ok")
	local sim, client = Bot.start(t, { store = store })
	t.eq(store.gets, 1, "접속할 때 한 번 읽는다")
	t.eq(store.name, "PopupBook_v1", "저장소 이름")
	t.ok(Bot.sticker(sim, client, 1), "스티커를 하나 줍는다")
	sim:run(0.5)
	t.eq(store.sets, 0, "줍자마자 쓰지는 않는다(자동 저장이나 나갈 때 쓴다)")
	sim:removeClient(client)
	sim:run(1)
	t.eq(store.sets, 1, "나갈 때 한 번 쓴다")
	local saved = stored(store, client.userId)
	t.eq(saved.stickers[1], true, "스티커가 저장됐다")
	t.eq(saved.stickers[2], false, "줍지 않은 것은 그대로")
	t.eq(saved.v, 1, "자료 판 번호")
	t.eq(sim:shutdownServer(), true, "서버가 제때 닫힌다")

	local sim2, client2 = Bot.start(t, { store = store })
	t.eq(client2:state().profile.stickers[1], true, "새 서버에서 스티커가 이어진다")
	t.eq(client2:state().saveOk, true, "저장이 되는 상태")
	client2:click(Bot.HUD .. "Buttons.Book")
	sim2:run(0.2)
	t.eq(client2:text(Bot.PANELS .. "book.Count"), "1 / 15", "수첩에도 보인다")
	-- 새 판의 쪽 진행도는 0부터다(수첩은 모은 것, 진행도는 이번 판에 찾은 것).
	t.eq(client2:text(Bot.HUD .. "Top.Progress"), "스티커 0/3", "이번 판의 진행도")
end)

test("불러오기에 실패하면 저장하지 않는다(옛 자료를 덮어쓰지 않는다)", function(t)
	local store = Sim.newStore("ok")
	store.data["u_1001"] = serde.encode(
		"json",
		{ v = 1, stickers = { true, true, true }, scarf = "scarf_red", hat = "hat_none", clears = 3, best = 200, seconds = 900 }
	)
	store.mode = "failing"
	local sim = t.sim({})
	t.allowWarnings = true
	sim:startServer({ store = store })
	local client = sim:addClient({})
	t.ok(
		sim:runUntil(function()
			return client:state() ~= nil
		end, 40),
		"그래도 놀 수는 있다"
	)
	t.eq(client:state().saveOk, false, "저장이 안 되는 상태임을 안다")
	sim:run(0.5)
	t.ok(client:sees("이번 판은 저장되지 않습니다"), "화면에 알린다")
	t.eq(client:state().profile.clears, 0, "새 자료로 논다")
	t.ok(Bot.sticker(sim, client, 1), "스티커를 줍는다")
	store.mode = "ok" -- 저장소가 돌아와도
	sim:run(130)
	sim:removeClient(client)
	sim:run(2)
	t.eq(sim:shutdownServer(), true, "서버 닫기")
	t.eq(store.sets, 0, "한 번도 쓰지 않는다")
	t.eq(stored(store, 1001).clears, 3, "옛 자료가 그대로 남아 있다")
	t.ok(#sim.engine.warnings >= 1, "출력 창에 실패를 알렸다")
end)

test("저장소를 열 수 없으면(스튜디오의 게시 전 상태) 읽지도 쓰지도 않는다", function(t)
	local store = Sim.newStore("noaccess")
	local sim = t.sim({})
	t.allowWarnings = true
	sim:startServer({ store = store })
	local client = sim:addClient({})
	t.ok(
		sim:runUntil(function()
			return client:state() ~= nil
		end, 20),
		"놀 수 있다"
	)
	t.eq(client:state().saveOk, false, "저장이 안 되는 상태")
	sim:run(70)
	sim:removeClient(client)
	sim:run(2)
	t.eq(sim:shutdownServer(), true, "서버 닫기")
	t.eq(store.sets, 0, "쓰기 요청 없음")
	t.eq(store.gets, 0, "읽기 요청 없음")
	t.eq(#sim.engine.warnings, 1, "출력 창에는 한 번만 알린다")
end)

test("저장이 한두 번 실패해도 다시 해 본다", function(t)
	local store = Sim.newStore("ok")
	local sim, client = Bot.start(t, { store = store })
	t.allowWarnings = true
	t.ok(Bot.sticker(sim, client, 1), "스티커")
	store.failNext = 2
	sim:removeClient(client)
	sim:run(20)
	t.eq(store.sets, 3, "두 번 실패하고 세 번째에 성공한다")
	t.eq(stored(store, client.userId).stickers[1], true, "저장됐다")
end)

test("자동 저장: 바뀐 것이 있을 때만, 1분쯤마다", function(t)
	local store = Sim.newStore("ok")
	local sim, client = Bot.start(t, { store = store })
	sim.dt = 1 / 20
	sim:run(130)
	local idle = store.sets
	t.ok(idle <= 2, "가만히 있으면 거의 쓰지 않는다(놀이 시간만): " .. idle)
	t.ok(Bot.sticker(sim, client, 1), "스티커")
	t.ok(
		sim:runUntil(function()
			return store.sets > idle
		end, 70),
		"1분 안에 자동 저장된다"
	)
	t.eq(stored(store, client.userId).stickers[1], true, "스티커가 저장됐다")
	t.ok(
		store.minInterval >= 55 or store.sets <= 1,
		string.format("같은 사람 자료를 너무 자주 쓰지 않는다(가장 짧은 간격 %.1f초)", store.minInterval)
	)
end)

test("서버가 닫힐 때 남은 사람의 자료를 저장한다", function(t)
	local store = Sim.newStore("ok")
	local sim, clients = Bot.start(t, { store = store, count = 2 })
	t.ok(Bot.sticker(sim, clients[1], 1), "스티커")
	t.eq(sim:shutdownServer(), true, "서버가 제때 닫힌다")
	for _, client in clients do
		t.eq(stored(store, client.userId).stickers[1], true, "함께 받은 스티커가 저장됐다 " .. client.userId)
	end
end)

test("끝까지 깬 기록(횟수, 가장 빠른 시간)이 저장된다", function(t)
	local store = Sim.newStore("ok")
	local sim, client = Bot.start(t, { store = store })
	local BookService = Bot.serverModule(sim, "BookService")
	for page = 2, 5 do
		BookService.debugNext()
		t.ok(Bot.waitPage(sim, page, 30), page .. "쪽")
	end
	local won = Bot.fightDragon(sim, { client })
	t.ok(won, "용을 접었다")
	t.ok(
		sim:runUntil(function()
			return Bot.book(sim).phase == "result"
		end, 20),
		"결과"
	)
	sim:removeClient(client)
	sim:run(1)
	local saved = stored(store, client.userId)
	t.eq(saved.clears, 1, "끝낸 횟수")
	t.ok(saved.best > 0, "가장 빠른 기록: " .. tostring(saved.best))
end)
