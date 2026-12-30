-- 속이는 요청: 화면을 거치지 않고 서버에 바로 보낸 요청을 서버가 거르는지 본다.

local Check = require("../harness/Check")
local Play = require("../harness/Play")
local test = Check.test

Check.group("속이는 요청")

local function gridCount(sim)
	local n = 0
	for _ in Play.match(sim).board.grid do
		n += 1
	end
	return n
end

test("골드 없이 놓기, 길 막기, 남의 탑 팔기, 없는 칸은 모두 거절된다", function(t)
	local sim, clients = Play.start(t, { count = 2 })
	sim:run(0.3)
	local m = Play.match(sim)
	local before = gridCount(sim)
	local gold = m.board.gold[1]
	t.ok(gold < 60, "저격탑을 살 골드가 없다")
	Play.cmd(clients[1], "place", "sniper", 8 + 16)
	sim:run(0.3)
	t.eq(gridCount(sim), before, "골드 없이는 놓이지 않는다")
	t.eq(m.board.gold[1], gold, "골드도 그대로")
	t.ok(clients[1]:sees("골드가 모자랍니다"), "까닭을 알려 준다")
	-- 남의 탑 팔기.
	sim:run(1)
	Play.cmd(clients[2], "place", "cannon", 8 + 16)
	sim:run(0.3)
	t.eq(m.board.grid[8 + 16].owner, 2, "2번의 대포")
	Play.untilPhase(sim, "card", 60)
	for _, client in clients do
		Play.input(client).card(1)
	end
	Play.untilPhase(sim, "prep", 30)
	Play.cmd(clients[1], "sell", 8 + 16)
	sim:run(0.3)
	t.ok(m.board.grid[8 + 16] ~= nil, "남의 탑은 못 판다")
	t.ok(clients[1]:sees("내가 놓은 것만"), "까닭")
	Play.cmd(clients[2], "sell", 8 + 16)
	sim:run(0.3)
	t.eq(m.board.grid[8 + 16], nil, "주인은 판다")
	-- 길 막기: 5열의 남은 칸. (선발대가 그 칸에 서 있으면 다른 까닭으로 거절되므로, 이 대목에서는 내보내지 않는다.)
	m.vanIn = 1e9
	m.timer = 6000
	sim:runUntil(function()
		return #m.board.enemies == 0
	end, 30)
	t.eq(m.phase, "prep", "아직 준비 중")
	m.board.gold[1] = 100
	local count = gridCount(sim)
	Play.cmd(clients[1], "place", "wall", 5 + 16 * 6)
	Play.cmd(clients[1], "place", "wall", 5 + 16 * 7)
	Play.cmd(clients[1], "place", "wall", 5 + 16 * 8)
	sim:run(0.3)
	t.eq(gridCount(sim), count + 2, "셋째 벽은 길을 막아서 거절")
	t.eq(m.board.grid[5 + 16 * 8], nil, "놓이지 않았다")
	t.ok(clients[1]:sees("길을 다 막을 수는 없습니다"), "까닭")
	t.ok(Play.sameGrid(sim, clients[1]), "화면의 판도 그대로")
	-- 없는 칸, 문, 성.
	local rejected = Play.stats(sim).rejected
	for _, cell in { 0, -5, 145, 99999, m.board.g.gate[1], m.board.g.castle[1], 1.5 } do
		Play.cmd(clients[1], "place", "wall", cell)
		Play.cmd(clients[1], "upgrade", cell)
		Play.cmd(clients[1], "sell", cell)
	end
	sim:run(1.5)
	Play.cmd(clients[1], "card", 2)
	Play.cmd(clients[1], "again")
	sim:run(0.5)
	t.ok(Play.stats(sim).rejected - rejected >= 15, "모두 거절로 센다")
	-- 처음부터 있던 벽과 탑은 팔 수 없다(한 사람이 다 팔아 길을 뚫지 못한다).
	local starts, goldBefore = 0, m.board.gold[1]
	for cell, s in m.board.grid do
		if s.start then
			starts += 1
			Play.cmd(clients[1], "sell", cell)
			sim:run(0.15)
		end
	end
	t.ok(starts >= 10, "시작 벽과 탑 " .. starts .. "개")
	local still = 0
	for _, s in m.board.grid do
		if s.start then
			still += 1
		end
	end
	t.eq(still, starts, "하나도 팔리지 않았다")
	t.ok(m.board.gold[1] < goldBefore + 40, "판 값(78골드)을 받지 않았다")
	t.ok(Play.sameGrid(sim, clients[1]), "판은 그대로")
end)

test("모양이 틀린 요청은 조용히 버린다(오류도 변화도 없다)", function(t)
	local sim, client = Play.start(t, {})
	sim:run(0.3)
	local m = Play.match(sim)
	m.board.gold[1] = 500
	local before = gridCount(sim)
	local Net = client:require("ReplicatedStorage.Shared.Net")
	local nan = 0 / 0
	local junk = {
		{ "place", 5, "wall" },
		{ "place", "wall", "8" },
		{ "place", "wall", nan },
		{ "place", "wall", math.huge },
		{ "place", { "wall" }, 24 },
		{ "place", "wall", 24, 99 },
		{ "place", string.rep("x", 5000), 24 },
		{ "upgrade", "3" },
		{ "upgrade", nan },
		{ "sell", {} },
		{ "card", "1" },
		{ "card", 0 },
		{ "card", 99 },
		{ "ready", true },
		{ "tree", 5 },
		{ "tree", string.rep("g", 100) },
		{ "tree", "nothing" },
		{ "equip", "gold" },
		{ "buy", "nothing" },
		{ "cursor", "x" },
		{ "cursor", 99999 },
		{ "nothing" },
		{ 7 },
		{ {} },
		{},
	}
	for index, args in junk do
		Net.Cmd:FireServer(args[1], args[2], args[3], args[4])
		if index % 8 == 0 then
			sim:run(1) -- 속도 제한에 걸리지 않게 띄운다
		end
	end
	sim:run(1)
	t.eq(gridCount(sim), before, "아무것도 놓이지 않았다")
	t.ok(m.board.gold[1] >= 500, "골드가 줄지 않았다")
	t.eq(Play.entryOf(sim, client).profile.frame, "iron", "가지지 않은 꾸미기는 못 쓴다")
	t.eq(next(Play.entryOf(sim, client).profile.tree), nil, "조각 없이 나무를 못 찍는다")
	t.eq(Play.stats(sim).limited, 0, "속도 제한 때문이 아니라 검사에서 걸렀다")
	-- 정상 요청은 여전히 된다.
	Net.Cmd:FireServer("place", "wall", 24)
	sim:run(0.3)
	t.eq(gridCount(sim), before + 1, "바른 요청은 통한다")
end)

test("너무 빠른 요청은 버린다(1초에 10번, 한꺼번에는 15번까지)", function(t)
	local sim, client = Play.start(t, {})
	sim:run(2)
	local m = Play.match(sim)
	m.board.gold[1] = 5000
	local before = gridCount(sim)
	local g = m.board.g
	local sent = 0
	for row = 1, 3 do
		for col = 7, 9 do
			for _ = 1, 12 do
				Play.cmd(client, "place", "wall", col + (row - 1) * g.cols)
				sent += 1
			end
		end
	end
	sim:run(0.2)
	t.eq(sent, 108, "한 프레임에 108번")
	local stats = Play.stats(sim)
	t.ok(stats.limited >= 108 - 18, "대부분 버렸다(" .. stats.limited .. ")")
	t.ok(gridCount(sim) - before <= 2, "놓인 것은 많아야 둘(같은 칸 12번씩이므로)")
	-- 잠시 뒤에는 다시 된다.
	sim:run(2)
	Play.cmd(client, "place", "wall", 9 + 2 * g.cols)
	sim:run(0.3)
	t.ok(m.board.grid[9 + 2 * g.cols] ~= nil, "기다리면 다시 통한다")
	-- 손가락 자리 알림도 제한한다.
	local events = stats.events
	for index = 1, 200 do
		Play.cmd(client, "cursor", 20 + index % 5)
	end
	sim:run(0.3)
	t.ok(stats.events - events < 30, "손가락 자리는 1초에 5번까지(" .. (stats.events - events) .. ")")
end)

test("화면 준비를 알리지 않은 사람에게는 판을 보내지 않고, 불러오기 전의 요청은 버린다", function(t)
	local sim, first = Play.start(t, {})
	local store = sim.server.datastore
	store.delay = 3
	local slow = sim:addClient({ scripts = false })
	local Net = slow:require("ReplicatedStorage.Shared.Net")
	Net.Cmd:FireServer("place", "wall", 24)
	sim:run(1)
	t.eq(Play.match(sim).board.grid[24], nil, "불러오기 전의 요청은 버린다")
	t.eq(Play.slotOf(sim, slow), nil, "아직 자리가 없다")
	sim:run(4)
	t.eq(Play.slotOf(sim, slow), 2, "불러온 뒤에 자리를 받는다")
	t.eq(slow.world.stats.received.Tick, nil, "준비를 알리기 전에는 판 소식을 보내지 않는다")
	t.eq(slow.world.stats.received.Snapshot, nil, "판의 모습도 보내지 않는다")
	t.ok((first.world.stats.received.Tick or 0) > 10, "준비를 알린 사람은 받는다")
	t.ok(first:state().seats[2] ~= nil, "다른 사람에게는 보인다")
end)
