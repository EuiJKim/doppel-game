-- 여럿, 나감·들어옴, 오래 돌리기.

local Check = require("../harness/Check")
local Pilot = require("../harness/Pilot")
local test = Check.test

Check.group("여럿")

local function service(sim)
	return sim.engine:requirePath(sim.server, "ServerScriptService.Server.MatchService")
end

local function run(t, count, at)
	local sim = t.sim({})
	sim.dt = 1 / 20
	sim.sched.now = at or 0
	sim:startServer()
	local clients, pilots = {}, {}
	for index = 1, count do
		clients[index] = sim:addClient({})
		pilots[index] = Pilot.new(sim, clients[index], { policy = if index % 3 == 0 then "blind" else "safe", ride = index % 3 })
	end
	return sim, clients, pilots
end

local function humansIn(m)
	local n = 0
	for _, seat in m.seats do
		n += if seat.bot then 0 else 1
	end
	return n
end

test("둘이서: 한 판을 끝까지. 자리와 칸이 다르고, 서로의 함정에 걸린다", function(t)
	local sim, clients, pilots = run(t, 2)
	sim:run(4)
	local a, b = clients[1]:state(), clients[2]:state()
	t.ok(a.you and b.you and a.you ~= b.you, "자리가 다르다")
	t.eq(a.t0, b.t0, "같은 판")
	sim:run(150)
	t.eq(a.phase, "result", "끝났다")
	t.eq(b.phase, "result", "끝났다")
	t.eq(a.result, b.result, "두 화면의 결과가 같다")
	for index, pilot in pilots do
		t.ok(pilot.stats.cells >= 30, index .. " 달렸다")
		t.eq(clients[index]:state().stats.rejects, 0, "거절 없음")
	end
	t.ok(clients[2]:click("RingHud.Root.Result.Again"), "한 사람만 눌러도")
	sim:run(5)
	t.eq(a.phase, "run", "둘 다 새 판으로")
	t.eq(b.phase, "run", "둘 다 새 판으로")
end)

test("여덟이서: 로봇 없이 한 판. 아홉째는 구경한다", function(t)
	local sim, clients, pilots = run(t, 8)
	sim:run(2)
	t.ok(humansIn(service(sim).debug()) == 8, "여덟 자리가 모두 사람")
	local ninth = sim:addClient({})
	sim:run(2)
	t.eq(ninth:state().you, nil, "아홉째는 자리가 없다")
	t.ok(ninth:sees("다음 판을 기다린다"), "구경 안내")
	sim:run(148)
	local first = clients[1]:state()
	t.eq(first.phase, "result", "끝났다")
	local collects = 0
	for index, client in clients do
		local st = client:state()
		t.eq(st.result, first.result, "결과가 같다")
		t.eq(st.stats.rejects, 0, index .. " 거절 없음")
		t.eq(pilots[index].stats.missedHits, 0, "놓친 맞음 없음")
		collects += st.stats.collects
	end
	t.ok(collects >= 8, "거둠: " .. collects)
	local stats = sim.server.stats.sent
	local perClient = (stats.Event or 0) / 9 / 150
	t.ok(perClient < 12, string.format("한 화면에 1초 %.1f번", perClient))
end)

test(
	"도중에 들어오면 로봇 자리를 받아 자기 문에서 달리고, 나가면 함정이 사라지고 로봇이 잇는다",
	function(t)
		local sim, clients = run(t, 1)
		sim:run(20)
		local m = service(sim).debug()
		t.eq(humansIn(m), 1, "하나")
		local late = sim:addClient({})
		local pilot = Pilot.new(sim, late, { policy = "safe" })
		sim:run(1)
		t.eq(humansIn(m), 2, "로봇 자리를 받았다")
		local st = late:state()
		t.eq(st.phase, "run", "같은 판")
		local seat = m.seats[st.you]
		t.ok(not clients[1]:state().seats[st.you].bot, "먼저 있던 화면도 안다")
		t.eq(clients[1]:state().bots[st.you], nil, "그 로봇은 사라졌다")
		sim:run(25)
		t.ok(pilot.stats.cells >= 5, "달린다")
		-- 함정이 깔려 있는 순간에 나가야 뜻이 있는 시험이다
		t.ok(
			sim:runUntil(function()
				local trap = m.cells[seat.mine]
				return trap ~= nil and trap.owner == seat.id
			end, 40),
			"함정이 깔려 있을 때 나간다"
		)
		local left = m.cells[seat.mine].id
		sim:removeClient(late)
		sim:run(0.5)
		t.eq(humansIn(m), 1, "나갔다")
		local now = m.cells[seat.mine]
		t.ok(now == nil or now.id ~= left, "나간 사람의 함정이 사라졌다")
		sim:run(12)
		t.ok(seat.pos ~= nil, "로봇이 이어 달린다")
		t.eq(#sim:errors(), 0, "오류 없음")
		-- 모두 나가면 판을 멈추고, 다시 들어오면 새 판
		sim:removeClient(clients[1])
		sim:run(1)
		local _, phase = service(sim).debug()
		t.eq(phase, "idle", "사람이 없으면 쉰다")
		local back = sim:addClient({ userId = 1001 })
		sim:run(2)
		t.eq(back:state().phase, "run", "새 판")
		-- 40초 아래로 남으면 구경
		sim:run(150 - 38)
		local watcher = sim:addClient({})
		sim:run(1)
		t.eq(watcher:state().you, nil, "늦으면 구경")
		sim:run(42)
		t.eq(watcher:state().phase, "result", "결과를 같이 본다")
		t.ok(watcher:click("RingHud.Root.Result.Again"), "구경하던 사람도 누를 수 있다")
		sim:run(5)
		t.ok(watcher:state().you ~= nil, "다음 판에는 앉는다")
	end
)

test("화면이 늦게 준비돼도 판은 그때 0초에서 시작한다. 준비가 안 오면 15초 뒤 시작한다", function(t)
	local sim = t.sim({})
	sim.dt = 1 / 20
	sim:startServer()
	local client = sim:addClient({ scripts = false })
	sim:run(5)
	local _, phase = service(sim).debug()
	t.eq(phase, "wait", "기다린다")
	client:startScripts()
	sim:run(0.5)
	t.eq(client:state().phase, "run", "준비되자 시작")
	t.between(client:state().t0 - 1000 - sim.sched.now, 0.3, 1.1, "0초에서 시작")
	local sim2 = t.sim({})
	sim2.dt = 1 / 20
	sim2:startServer()
	sim2:addClient({ scripts = false })
	sim2:run(16)
	local m, phase2 = service(sim2).debug()
	t.eq(phase2, "run", "상한 15초")
	t.eq(humansIn(m), 1, "그 사람의 자리가 있다")
end)

test("인스턴스 누수: 네 판을 이어 해도 화면과 서버의 인스턴스가 늘지 않는다", function(t)
	local sim, clients = run(t, 1)
	local client = clients[1]
	local function count()
		sim:run(3) -- 늦게 지우는 소리들이 다 지워지게
		local n = {}
		n.world = #client.world.dm:GetService("Workspace"):GetDescendants()
		n.gui = #client:gui():GetDescendants()
		n.sound = #client.world.dm:GetService("SoundService"):GetDescendants()
		n.server = #sim.server.dm:GetService("Workspace"):GetDescendants()
		return n
	end
	local seen = {}
	for game = 1, 4 do
		sim:runUntil(function()
			return client:state().phase == "result"
		end, 170)
		sim:run(4)
		seen[game] = count()
		client:click("RingHud.Root.Result.Again")
		sim:run(5)
	end
	for _, key in { "world", "gui", "sound", "server" } do
		t.ok(
			math.abs(seen[4][key] - seen[1][key]) <= 25 and seen[4][key] <= seen[2][key] + 25,
			string.format("%s: %d → %d → %d → %d", key, seen[1][key], seen[2][key], seen[3][key], seen[4][key])
		)
	end
	t.ok(seen[4].world < 700, "화면의 월드 인스턴스 " .. seen[4].world)
end)
