-- 서버와 화면을 함께 돌려 한 판을 처음부터 끝까지 본다(흉내 엔진. 물리는 없고 조종사가 운동 모델로 몸을 옮긴다).

local Check = require("../harness/Check")
local Pilot = require("../harness/Pilot")
local test = Check.test

Check.group("한 판")

local function start(t, options, pilotOptions)
	options = options or {}
	local sim = t.sim({ latency = options.latency })
	sim.dt = 1 / 30
	sim.sched.now = options.at or 0
	sim:startServer()
	local client = sim:addClient(options.client or {})
	local pilot = if pilotOptions ~= false then Pilot.new(sim, client, pilotOptions or { policy = "safe", ride = 1 }) else nil
	return sim, client, pilot
end

local function service(sim)
	return sim.engine:requirePath(sim.server, "ServerScriptService.Server.MatchService")
end

local function untilPhase(sim, client, phase, timeout)
	return sim:runUntil(function()
		return client:state().phase == phase
	end, timeout)
end

local function record(client)
	local log = {}
	client:require("ReplicatedStorage.Client.ClientState").listen(function(event)
		table.insert(log, { at = client.sim.sched.now, e = event.e, event = event })
	end)
	return log
end

test("혼자 + 로봇 일곱: 준비되면 시작하고, 150초 뒤 결과, '다시' 3초 뒤 새 판", function(t)
	local sim, client, pilot = start(t)
	local log = record(client)
	t.ok(untilPhase(sim, client, "run", 2), "화면이 준비되면 바로 시작한다")
	local st = client:state()
	local bots = 0
	for _, seat in st.seats do
		bots += if seat.bot then 1 else 0
	end
	t.eq(bots, 7, "로봇 일곱")
	t.ok(client:sees("문 셋 중 하나로"), "첫 안내")
	local began = sim.sched.now
	t.ok(untilPhase(sim, client, "result", 160), "판이 끝난다")
	t.between(sim.sched.now - began, 149.5, 152.5, "판 길이")
	t.ok(pilot.stats.cells >= 40, "마흔 칸 넘게 달렸다: " .. pilot.stats.cells)
	t.ok(st.stats.collects >= 1, "거둔 적이 있다: " .. st.stats.collects)
	t.eq(st.stats.rejects, 0, "서버가 거절한 것이 없다")
	t.eq(pilot.stats.surpriseHits, 0, "길을 따라갔는데 맞은 적이 없다")
	-- 서버와 화면의 점수가 같다
	local m = service(sim).debug()
	for _, seat in m.seats do
		t.near(st.seats[seat.id].score, seat.score, 1e-6, "점수 " .. seat.id)
	end
	t.ok(client:sees("판 끝!") and client:sees("1위"), "결과 화면")
	t.ok(client:click("RingHud.Root.Result.Again"), "'다시'를 누른다")
	local pressed = sim.sched.now
	t.ok(untilPhase(sim, client, "run", 5), "새 판")
	t.between(sim.sched.now - pressed, 2.5, 3.3, "3초 안에 다시 시작")
	t.ok(not client:find("RingHud.Root.Result").Visible, "결과 화면이 닫힌다")
	local first = nil
	for _, item in log do
		if item.e == "state" and item.event.fresh and item.at > pressed then
			first = item
		end
	end
	t.ok(first ~= nil, "새 판을 받았다")
	sim:run(8)
	t.ok(pilot.stats.cells > 40 and client:require("ReplicatedStorage.Client.Runner").cell() ~= nil, "새 판에서도 달린다")
end)

test(
	"첫 60초: 문을 지나면 솟고, 첫 걸렸다가 20초 안, 첫 함정에는 옆길이 없고, 둘째에는 열린다",
	function(t)
		local firstHits, firstFace, second = {}, {}, 0
		for round = 1, 5 do
			local sim, client = start(t, { at = round * 5.3 }, { policy = "safe", ride = 1, door = round % 3 + 1 })
			local log = record(client)
			untilPhase(sim, client, "run", 3)
			local st = client:state()
			local t0 = st.t0 - 1000
			sim:run(75)
			local lay, hit, collect, ride
			for _, item in log do
				local e = item.event
				if e.e == "lay" and e.seat == st.you then
					lay = lay or item.at - t0
				elseif e.e == "hit" and e.owner == st.you then
					hit = hit or item.at - t0
				elseif (e.e == "collect" or e.e == "boom") and e.seat == st.you then
					collect = collect or item.at - t0
				elseif e.e == "level" and e.seat == st.you then
					ride = ride or item.at - t0
				end
			end
			t.between(lay or 99, 0, 6, "깔았다(초)")
			t.ok(hit ~= nil, "첫 걸렸다가 있다")
			table.insert(firstHits, hit or 99)
			t.between(collect or 99, 20, 36, "첫 내 함정(초)")
			table.insert(firstFace, collect or 99)
			t.ok(ride == nil or ride > collect, "옆길은 첫 함정 뒤에만")
			second += if ride then 1 else 0
		end
		table.sort(firstHits)
		t.ok(firstHits[5] <= 20, "첫 걸렸다가 늦어도 20초: " .. string.format("%.1f %.1f %.1f %.1f %.1f", table.unpack(firstHits)))
		t.ok(second >= 4, "75초 안에 둘째 함정에서 옆길을 타 보았다: " .. second)
	end
)

test("맞음: 뛰지 않고 달리면 막대·망치에 맞아 구르고, 그 칸 끝 발판에서 다시 달린다", function(t)
	local flings, booms = 0, 0
	for round = 1, 3 do
		local sim, client, pilot = start(t, { at = round * 3.1 }, { policy = "blind", ride = 0 })
		local Runner = client:require("ReplicatedStorage.Client.Runner")
		local Config = client:require("ReplicatedStorage.Shared.Config")
		local Track = client:require("ReplicatedStorage.Shared.Track")
		local at, cell
		Runner.listen(function(what, info)
			if what == "fling" then
				at, cell = sim.sched.now, info.cell
				t.ok(client:root().AssemblyAngularVelocity.Magnitude > 0 or client:root().Anchored, "몸이 구른다")
			elseif what == "land" and at then
				t.between(sim.sched.now - at, 0.8, 4.6, "다시 서기까지")
				local x, y, z = client:feet()
				local c, along = Track.locate(x, z)
				t.eq(c, cell, "떨어진 그 칸")
				t.between(along, 42, 48, "칸 끝의 안전 발판")
				t.near(y, Config.TOP_Y, 0.6, "발판 위")
				t.ok(not client:root().Anchored, "몸이 풀려 있다")
			end
		end)
		untilPhase(sim, client, "result", 160)
		local st = client:state()
		flings += pilot.stats.flings
		booms += st.stats.booms
		t.eq(pilot.stats.missedHits, 0, "맞아야 할 때 안 맞은 적이 없다")
		t.eq(st.stats.rejects, 0, "거절 없음")
		t.eq(st.stats.falls, pilot.stats.flings, "서버가 센 떨어짐 = 화면이 본 떨어짐")
	end
	t.ok(flings >= 15, "충분히 떨어졌다: " .. flings)
	t.ok(booms >= 3, "자폭도 했다: " .. booms)
end)

test("간판 순간: 가까워지면 심장이 뛰고, 거뒀다/자폭 글자와 멈춤·흔들림·소리가 나온다", function(t)
	for _, policy in { "safe", "blind" } do
		local own = policy
		local sim, client = start(t, { at = 2.2 }, {
			ride = 0,
			decide = function(_, mine)
				return if mine then own else "safe"
			end,
		})
		local Runner = client:require("ReplicatedStorage.Client.Runner")
		local Juice = client:require("ReplicatedStorage.Client.Juice")
		local Sfx = client:require("ReplicatedStorage.Client.Sfx")
		local peak, seen = 0, {}
		local stopped = false
		Runner.listen(function(what, info)
			if (what == "clear" or what == "fling") and info.own then
				seen[what] = true
				stopped = stopped or Juice.stopping()
				if what == "clear" then
					t.ok(client:sees("거뒀다!"), "거뒀다 글자")
				else
					t.ok(client:sees("자폭!"), "자폭 글자")
				end
			end
		end)
		for _ = 1, 100 do
			sim:run(1)
			peak = math.max(peak, Juice.tension())
			if (own == "safe" and seen.clear) or (own == "blind" and seen.fling) then
				break
			end
		end
		t.ok(peak > 0.3, "떨림: " .. peak)
		t.ok((Sfx.counts().heart or 0) >= 4, "심장 소리")
		t.ok(stopped, "짧은 멈춤")
		if own == "safe" then
			t.ok(seen.clear, "거뒀다")
			sim:run(1)
			t.ok((Sfx.counts().collect or 0) >= 3, "거둔 가락")
		else
			t.ok(seen.fling, "자폭")
			t.ok((Sfx.counts().boom or 0) >= 1, "자폭 소리")
		end
		sim:run(1)
		t.ok(not Juice.stopping(), "멈춤이 풀린다")
	end
end)

test(
	"갈림길: 옆길이 내 화면에만 열리고, 옆길로 들어가면 끝에서 길로 돌아와도 거두지 못한다",
	function(t)
		local sim, client, pilot = start(t, { at = 1.5 }, { policy = "safe", ride = 1 })
		local TrapView = client:require("ReplicatedStorage.Client.TrapView")
		local Runner = client:require("ReplicatedStorage.Client.Runner")
		local st = client:state()
		-- 첫 함정을 넘기고 둘째 함정 앞까지 간다
		local rides = 0
		Runner.listen(function(what)
			if what == "ride" then
				rides += 1
			end
		end)
		local opened, others = false, 0
		for _ = 1, 120 do
			sim:run(1)
			for _, view in TrapView.views() do
				if view.owner == st.you and view.sideOpen then
					opened = true
				elseif view.owner ~= st.you and view.sideOpen then
					others += 1
				end
			end
			if rides > 0 then
				break
			end
		end
		t.ok(opened, "내 함정에 옆길이 열렸다")
		t.eq(others, 0, "남의 함정에는 옆길이 없다")
		t.ok(rides >= 1, "옆길로 갔다")
		-- 시간이 모자라 옆길이 닫히지 않게 판을 늘린다
		service(sim).debug().endT += 300
		st.endT += 300
		-- 속임수: 옆길로 들어가 끝 발판에서 곧장 길 위로 올라선다
		pilot.active = false
		local Config = client:require("ReplicatedStorage.Shared.Config")
		local Track = client:require("ReplicatedStorage.Shared.Track")
		local me = st.seats[st.you]
		local before = st.stats.collects
		local trap = st.traps[me.mine]
		t.ok(trap ~= nil and trap.owner == me.id, "함정이 아직 있다")
		-- 칸 하나씩 걸음으로 옮긴다(남의 함정 자리는 끝 발판만 밟는다)
		local cell = Runner.cell()
		sim:run(3)
		while true do
			cell = Track.nextCell(cell)
			local function put(x, z)
				local wx, wz = Track.toWorld(cell, x, z)
				client:standAt(wx, Config.TOP_Y, wz)
			end
			put(1, 0)
			sim:run(0.1)
			if cell == me.mine then
				for _, spot in { { 8, 10 }, { 14, 14 }, { 24, 14 }, { 34, 14 }, { 38, 8 }, { 41, 4 }, { 43, 3 } } do
					put(spot[1], spot[2])
					sim:run(0.5)
				end
				break
			end
			put(45, 0)
			sim:run(4.2)
		end
		sim:run(0.3)
		t.eq(st.stats.collects, before, "옆길로 갔으면 거둔 것이 아니다")
		t.eq(st.stats.rides, 2, "두 번째 옆길로 친다")
		local view = TrapView.views()[me.mine]
		t.ok(view and view.sideOpen, "두 번을 다 썼어도 내가 칸을 벗어날 때까지 옆길이 발밑에 남는다")
	end
)

test("캐릭터가 다시 생기면(재설정) 기다리는 발판에 갇히지 않고 그 칸 끝에서 다시 달린다", function(t)
	local sim, client = start(t, {}, false)
	untilPhase(sim, client, "run", 3)
	sim:run(0.5)
	local Config = client:require("ReplicatedStorage.Shared.Config")
	local _, y = client:feet()
	t.near(y, Config.TOP_Y, 0.6, "내 문 앞에 섰다")
	-- 문을 지나기 전에 다시 생김
	client:spawnCharacter()
	sim:run(0.5)
	local x2, y2 = client:feet()
	t.near(y2, Config.TOP_Y, 0.6, "들어오는 길로 돌아온다")
	t.ok(math.abs(x2) > 120, "문 앞이다")
	-- 문을 지난 뒤 다시 생김
	local Track = client:require("ReplicatedStorage.Shared.Track")
	local st = client:state()
	local wx, wz = Track.toWorld(st.seats[st.you].gate, 2, 0)
	client:standAt(wx, Config.TOP_Y, wz)
	sim:run(0.3)
	t.ok(client:require("ReplicatedStorage.Client.Runner").cell() ~= nil, "칸에 들어섰다")
	client:spawnCharacter()
	sim:run(5.5)
	local x3, y3, z3 = client:feet()
	local cell, along = Track.locate(x3, z3)
	t.eq(cell, st.seats[st.you].gate, "그 칸")
	t.between(along, 42, 48, "끝 발판")
	t.near(y3, Config.TOP_Y, 0.6, "길 위")
	t.eq(st.stats.rejects, 0, "거절 없음")
end)

test("통신이 밀렸다가 몰려 와도 칸이 어긋나지 않는다", function(t)
	local sim, client, pilot = start(t, { latency = 0.08 }, { policy = "safe", ride = 1 })
	untilPhase(sim, client, "run", 3)
	local st = client:state()
	for beat = 1, 24 do
		-- 1초 가까이 막혔다가 풀린다
		sim.engine.latency = if beat % 2 == 0 then 0.9 else 0.05
		sim:run(3.7)
	end
	sim.engine.latency = 0.05
	sim:run(3)
	local m = service(sim).debug()
	local seat = m.seats[st.you]
	t.ok(seat.pos == pilot.cell or (seat.pos + 1) % 10 == pilot.cell, "서버와 화면이 아는 칸이 같다")
	t.ok(pilot.stats.cells >= 22, "달렸다: " .. pilot.stats.cells)
	t.ok(st.stats.rejects <= 1, "거절: " .. st.stats.rejects)
end)

test("이상한 요청: 순서 건너뛰기, 너무 빠름, 두 번 거두기, 모양이 틀린 것", function(t)
	local sim, client = start(t, {}, false)
	untilPhase(sim, client, "run", 3)
	sim:run(1)
	local Net = client:require("ReplicatedStorage.Shared.Net")
	local MatchService = service(sim)
	local st = client:state()
	local function seat()
		return MatchService.debug().seats[st.you]
	end
	local gate = seat().gate
	local function send(...)
		Net.Report:FireServer(...)
		sim:run(0.2)
	end
	send("cell", (gate + 3) % 10)
	t.eq(seat().pos, nil, "문이 아닌 칸에서 시작하지 못한다")
	send("trap", gate, "clear")
	send("cell", 0 / 0)
	send("cell", -1)
	send("cell", 1e9)
	send("cell", gate + 0.5)
	send("뭐", gate)
	Net.Report:FireServer()
	Net.Report:FireServer({}, {}, {})
	Net.Report:FireServer("cell", "0")
	sim:run(0.2)
	t.eq(seat().score, 0, "점수가 없다")
	send("cell", gate, 99)
	t.eq(seat().pos, gate, "문을 지났다(문 번호는 1~3 으로 고친다)")
	-- 열 칸을 한꺼번에: 걸을 수 있는 빠르기로만 받는다
	local before = sim.sched.now
	for step = 1, 10 do
		Net.Report:FireServer("cell", (gate + step) % 10)
	end
	sim:run(2)
	t.eq(seat().pos, gate, "2초 만에 다음 칸에 갈 수 없다")
	sim:run(8)
	t.ok((seat().pos - gate) % 10 <= math.floor((sim.sched.now - before) / 2.4), "서버가 받은 칸은 걸음보다 빠르지 않다")
	-- 두 번 거두기
	local m = MatchService.debug()
	local own = seat()
	own.pos, own.posT = (own.mine + 9) % 10, m.t0 - 100
	local trap = nil
	for _, item in m.cells do
		if item.owner == own.id then
			trap = item
		end
	end
	if trap then
		send("cell", own.mine)
		sim:run(3)
		local score = own.score
		for _ = 1, 5 do
			Net.Report:FireServer("trap", own.mine, "clear")
		end
		sim:run(0.3)
		t.eq(own.stats.collects, 1, "한 번만 거둔다")
		t.near(own.score - score, own.stats.bestPot, 1e-9, "항아리 하나만큼만")
	else
		t.fail("내 함정이 없다")
	end
	-- 퍼붓기: 1초에 20개까지만 본다
	local rejects = st.stats.rejects
	for _ = 1, 300 do
		Net.Report:FireServer("trap", 3, "clear")
	end
	sim:run(0.5)
	t.ok(st.stats.rejects - rejects <= 41, "퍼부은 요청은 버린다: " .. st.stats.rejects - rejects)
	Net.Again:FireServer()
	sim:run(0.3)
	t.eq(st.phase, "run", "판 도중의 '다시'는 듣지 않는다")
end)

test("서버가 내 칸을 받지 않으면 서버가 아는 칸으로 돌아와 계속 달린다", function(t)
	local sim, client, pilot = start(t, {}, { policy = "safe" })
	untilPhase(sim, client, "run", 3)
	sim:run(12)
	local st = client:state()
	local seat = service(sim).debug().seats[st.you]
	-- 서버만 두 칸 뒤에 있다고 한다(실제로 일어나면 안 되지만, 일어나도 갇히지 않아야 한다)
	seat.pos = (seat.pos + 8) % 10
	sim:run(8)
	pilot.resync = true
	t.ok(st.stats.rejects >= 1, "거절이 왔다")
	local cells = pilot.stats.cells
	sim:run(16)
	local again = st.stats.rejects
	sim:run(10)
	t.eq(st.stats.rejects, again, "그 뒤로는 거절이 없다")
	t.ok(pilot.stats.cells > cells + 3, "계속 달린다")
end)
