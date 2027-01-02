-- 세 줄기가 만나는 곳: 여러 단계 뛰기·폭주·레벨·스킬, 11~20번 새 보스, 1·3·5번 성의 장치.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")

local R = Sim.R
local Vector3 = R.Vector3
local test = Check.test
local serverModule, entryOf = Bot.serverModule, Bot.entryOf

Check.group("뛰기·스킬과 새 보스와 성의 장치가 만날 때")

local function modules(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local m = {}
	for _, name in { "Config", "Formulas", "Rules", "Profile", "Layout", "Skills", "Codex" } do
		m[name] = sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return m
end

local function constant(value)
	return function()
		return value
	end
end

local function holding(m, n)
	local profile = m.Profile.new()
	for i = 1, math.min(n, 10) do
		profile.owned[i], profile.gates[i] = true, true
	end
	if n > 10 then
		profile.tier, profile.tierGate = n, n
	end
	profile.equipped, profile.best, profile.rebirths = n, n, 1
	return profile
end

-- steps 단계를 꼭 뛰는 한 발.
local function leap(m, profile, session, steps, now)
	local slot = math.min(m.Profile.bestOwned(profile), 10)
	profile.leapWait[steps - 1] = 1e6
	profile.gates[slot] = true
	session.bossHp[slot] = 1
	m.Rules.nextIsSure(profile)
	return m.Rules.resolveShot(profile, session, slot, constant(0.5), now, "castle")
end

test("뛰어넘은 성의 장치도 비고, 분신·번개는 장치를 더 채우지 않는다", function(t)
	local m = modules(t)
	local profile = holding(m, 2)
	local session = m.Rules.newSession(profile)
	profile.owned[3], profile.gates[3], session.bossHp[3], profile.equipped = true, true, 1e9, 3 -- 3번에 가 본 사람
	m.Rules.resolveShot(profile, session, 3, constant(0.5), 1000, "castle")
	m.Rules.resolveShot(profile, session, 3, constant(0.5), 1001, "castle")
	t.ok(session.toys[3].fill > 0, "3번 장치가 차는 중")
	profile.owned[3], profile.equipped = false, 2
	local _, loot = leap(m, profile, session, 3, 1002)
	t.eq({ loot.arrow, loot.leap }, { 5, 3 }, "2번에서 5번으로")
	t.eq({ session.toys[3].fill, session.toys[3].down }, { 0, true }, "지나친 3번의 장치도 함께 무너졌다")

	local fills = {}
	for index, skills in { {}, { fire = 15, storm = 15 } } do
		profile = holding(m, 5)
		profile.level, profile.skills = 61, skills
		session = m.Rules.newSession(profile)
		session.bossHp[5] = 1e15
		for shot = 0, 10 do
			m.Rules.resolveShot(profile, session, 5, constant(0.5), 1000 + shot * 0.5, "castle")
		end
		fills[index] = session.toys[5].fill
	end
	t.near(fills[1], fills[2], 1e-9, "같은 시간이면 같은 만큼 찬다")
end)

test("파괴 갈래의 튀는 돌은 11~20번 보스도 깎고, 뛴 기록은 도감의 줄에 그대로 든다", function(t)
	local m = modules(t)
	for n = 11, 20 do
		local profile = holding(m, n)
		profile.level, profile.skills = 61, { crush = 15 }
		local session = m.Rules.newSession(profile)
		session.bossHp[10] = 1
		local result = m.Rules.resolveShot(profile, session, 10, constant(0.9), 1000, "castle")
		local full = m.Formulas.bossHp(n, false)
		t.ok(
			result.flag and result.nextHp and result.nextHp < full * 0.9 and result.nextHp > 0,
			n .. "번 보스 " .. tostring(result.nextHp)
		)
		t.eq(profile.codex.far[n - 10], 1, n .. "번 보스를 잡은 것이 새 칸에")
		t.eq(m.Codex.bossKills(profile, n - 10), 1, "짝인 칸에서 함께 센다")
	end
	local profile = holding(m, 12)
	local session = m.Rules.newSession(profile)
	leap(m, profile, session, 3, 1000)
	t.eq({ profile.best, profile.tier }, { 15, 15 }, "지나친 13, 14번도 가진 것으로 친다")
	t.eq({ profile.codex.far[3], profile.codex.far[4] }, { 0, 0 }, "잡지 않은 보스는 세지 않는다")
	local now = 1001
	for _ = 1, 40 do
		now += 3
		m.Rules.resolveShot(profile, session, 10, constant(0.9), now, "castle")
	end
	t.eq(profile.rampage, 0, "폭주가 끝났다")
	t.ok(profile.codex.far[3] >= 1 and profile.codex.far[4] >= 1, "폭주로 무너뜨린 13, 14번 보스도 센다")
	t.eq(m.Rules.stageAt(session, 10), 15, "15번 성에 선다")
end)

test("뛴 판에서는 더 일찍 보장한다: 2분 30초. 안 뛴 판은 9분", function(t)
	local m = modules(t)
	t.eq({ m.Config.Leap.patience, m.Config.Deep.patience }, { 150, 540 }, "숫자")
	for _, case in { { 0, 540 }, { 3, 150 } } do
		local profile = holding(m, 15)
		profile.leapt, profile.tierAt = case[1], 0
		local first = nil
		for second = 1, 700 do
			m.Rules.wear(profile, 1)
			if m.Rules.sureNext(profile, 15) then
				first = second
				break
			end
		end
		t.ok(first and math.abs(first - case[2]) <= 1, "보장이 켜지는 때 " .. tostring(first))
	end
end)

-- 서버의 사람을 n번 화살까지 가진 사람으로 바꾼다. 먼저 환생 연출을 흘려보낸다.
local function visit(t, n, options)
	local sim, client = Bot.start(t, { studio = false, client = { touch = options.touch, viewport = options.viewport } })
	local entry = entryOf(sim, client)
	local function shared(name)
		return sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared." .. name)
	end
	local Rules, p = shared("Rules"), entry.profile
	p.rebirths, p.kills[1] = options.rebirths or 1, 5
	for i = 1, math.min(n, 10) do
		p.owned[i], p.gates[i] = true, true
	end
	p.best, p.equipped = n, n
	if n > 10 then
		p.tier, p.tierGate = n, n
		assert(Rules.goStage(p, entry.session, n))
	end
	p.level, p.skills = 60, { fire = 15, storm = 15, crush = 15, luck = 14 }
	local slot = math.min(n, 10)
	entry.session.bossHp[slot] = 1e300
	local function push()
		sim.sched:spawn(function()
			serverModule(sim, "PlayerService").changed(entry)
		end)
		sim:run(0.3)
	end
	serverModule(sim, "PlayerService").sync(entry)
	local L = Bot.layoutOf(client)
	local x, z = L.startPoint(slot)
	client:moveTo(x, z)
	sim:run(17)
	client:moveTo(x, z)
	client:aimAt(Vector3.new(L.targetCenter(slot, true)))
	sim:run(1)
	local m = { sim = sim, client = client, entry = entry, slot = slot, L = L, Rules = Rules, push = push }
	for _, name in { "StageView", "CastleToy", "Rubble", "ArrowFx", "LeapFx", "LevelFx", "LootFx", "Hud", "ClientState", "DebrisPool" } do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	m.Formulas = client:require("ReplicatedStorage.Shared.Formulas")
	return m
end

-- 몸은 맞히지 않아도 되게, 다음에 맞는 한 발이 꼭 steps 단계를 뛴다.
local function arm(m, steps, xp)
	local p = m.entry.profile
	p.leapWait[steps - 1] = 1e6
	p.gates[m.slot] = true
	if m.slot == 10 then
		p.tierGate = p.tier
	end
	m.entry.session.bossHp[m.slot] = 1
	m.Rules.nextIsSure(p)
	if xp then
		p.xp = xp
	end
	m.push()
end

local function overhead(m, text)
	for _, item in m.ArrowFx.folder():GetDescendants() do
		if item:IsA("TextLabel") and string.find(item.Text, text, 1, true) then
			return true
		end
	end
	return false
end

test("11~20번으로 뛰면 큰 글씨와 남에게 가는 알림에 새 화살의 이름이 바르게 적힌다", function(t)
	local m = visit(t, 12, {})
	local other = m.sim:addClient({})
	m.sim:runUntil(function()
		return other:state() ~= nil
	end, 20)
	local Korean = m.client:require("ReplicatedStorage.Shared.Korean")
	m.sim:run(25) -- 막 들어온 사람에게는 잠깐 알리지 않는다
	local character = m.client.serverPlayer
	for n = 13, 20 do
		local steps = if n % 2 == 0 then 2 else 3
		local name = m.Formulas.arrowDef(n).name
		m.LeapFx.play({ leap = steps, arrow = n, stage = n - steps } :: any, m.client:position())
		character:SetAttribute("LeapShow", n * 1000 + steps * 200 + n)
		local mine, theirs = false, false
		for _ = 1, math.ceil((m.LeapFx.SECONDS + 1) * 10) do
			m.sim:run(0.1)
			mine = mine or m.client:sees(string.format("%d단계 뛰었다! %d. %s", steps, n, name))
			theirs = theirs or other:sees(string.format("%d단계를 한 번에 뛰어 %d번 화살 %s", steps, n, Korean.object(name)))
		end
		t.ok(mine, n .. "번 큰 글씨 " .. name)
		t.ok(theirs, n .. "번 알림 " .. name)
		m.sim:run(3)
	end
	t.eq(m.sim:errors(), {}, "오류 없음")
end, 6)

test(
	"장치 터짐, 3단계 뛰기, 레벨업이 겹치면 뛰기가 끝난 뒤에 레벨업이 오고, 장치는 성과 함께 거둔다",
	function(t)
		local m = visit(t, 5, { rebirths = 80 })
		local need = m.client:require("ReplicatedStorage.Shared.Skills").need(60)
		m.entry.session.bossHp[5] = 1e300
		m.StageView.onHit({
			kind = 2,
			stage = 5,
			toy = 1,
			flag = false,
			finale = true,
			hp = 1,
			maxHp = 2,
			golden = false,
			cells = 0,
			crit = false,
		}, Vector3.new(m.L.targetCenter(5, true)))
		arm(m, 3, need - 1)
		local sched = m.sim.engine.sched
		local leapt, banner, up = nil, nil, nil
		m.LevelFx.up:Connect(function()
			up = up or sched.now
		end)
		m.client:mouseDown()
		for _ = 1, 160 do
			m.sim:run(0.05)
			leapt = leapt or (overhead(m, "1단계!") and sched.now or nil)
			banner = banner or (m.client:sees("3단계 뛰었다! 8.") and sched.now or nil)
		end
		m.client:mouseUp()
		t.ok(leapt and banner and up, "셋 다 보인다")
		t.ok(leapt < banner and banner <= up + 0.1, string.format("차례: 뛰기 %.2f, 이름 %.2f, 레벨 %.2f", leapt, banner, up))
		t.eq(m.Rubble.isRuined(5), true, "성이 무너졌다")
		t.eq(m.CastleToy.ready(5), false, "장치도 없다")
		t.ok(m.entry.profile.best >= 8, "8번까지")
		t.eq(m.sim:errors(), {}, "오류 없음")
	end,
	6
)

test(
	"휴대전화: 새 보스 앞에서 분신·번개·큰 한 방·뛰기·폭주가 겹쳐도 한 프레임에 옮기는 파트 200 아래, 번쩍임 1초에 두 번까지",
	function(t)
		for _, n in { 5, 12, 17 } do
			local m = visit(t, n, { rebirths = 80, touch = true })
			arm(m, 3, nil)
			m.entry.session.stormEnd = m.sim.engine:wrap(m.client.world.dm:GetService("Workspace")):GetServerTimeNow() + 6
			m.entry.profile.rampage = math.max(m.entry.profile.rampage, 0)
			m.push()
			local stats = m.client.world.stats
			local aim = Vector3.new(m.L.targetCenter(m.slot, true))
			local bow = m.client:position() + Vector3.new(1, 1.5, -1.5)
			local most, chips, tick = 0, 0, 0
			local glows, shown, flashes = {}, {}, {}
			m.client:touchDown(m.client:find("ArrowHud.FireButton"))
			m.ArrowFx.finale(bow, aim, n, "default", n, 0.6)
			-- 지나친 성이 다 다시 설 때까지 본다(다 서는 순간에 덩이를 한꺼번에 놓지 않는지).
			local fell, rose = false, false
			for frame = 1, 780 do
				if frame == 37 then
					m.StageView.onHit({
						kind = 2,
						stage = n,
						toy = if n == 5 then 1 else nil,
						flag = false,
						finale = true,
						hp = 1,
						maxHp = 2,
						golden = false,
						cells = 2,
						crit = false,
					}, aim)
				end
				local before = stats.bulkMoved or 0
				m.sim:run(1 / 60)
				local moved = (stats.bulkMoved or 0) - before
				-- 번쩍임: 몸을 덮는 빛(Highlight)이 갑자기 짙어진 프레임. 한 프레임에 여럿이면 하나로 친다.
				if frame % 10 == 1 then
					glows = {}
					for _, item in m.client.world.dm:GetService("Workspace"):GetDescendants() do
						if item:IsA("Highlight") then
							table.insert(glows, item)
						end
					end
				end
				local lit = false
				for _, glow in glows do
					local now = if glow.Enabled then 1 - glow.FillTransparency else 0
					lit = lit or now > (shown[glow] or 0) + 0.05
					shown[glow] = now
				end
				if lit then
					table.insert(flashes, frame)
					t.ok(#flashes < 3 or frame - flashes[#flashes - 2] >= 58, n .. "번: 번쩍임 " .. frame .. "번째 프레임")
				end
				if moved > most then
					most, tick = moved, frame
				end
				if n == 5 then
					local ruined = m.Rubble.isRuined(6)
					fell = fell or ruined
					rose = rose or (fell and not ruined)
				end
				chips = math.max(chips, m.DebrisPool.active())
			end
			m.client:touchUp()
			print(
				string.format(
					"        %d번: 옮긴 파트 %d(%d번째 프레임), 파편 %d, 닿은 화살 %d번",
					n,
					most,
					tick,
					chips,
					m.entry.profile.best
				)
			)
			t.ok(m.entry.profile.best > n, n .. "번에서 뛰었다")
			t.ok(most > 20 and most < 200, n .. "번: 옮긴 파트 " .. most)
			t.ok(chips <= 40, n .. "번: 파편 " .. chips)
			t.ok(n ~= 5 or rose, "지나친 6번 성이 무너졌다가 다시 섰다")
			t.ok(#flashes >= 1, n .. "번: 번쩍임을 세었다 " .. #flashes)
			t.eq(m.sim:errors(), {}, "오류 없음")
		end
	end,
	6
)

-- 휴대전화로 n번 성에서 옆 사람 다섯과 함께 쏘다가 steps 단계를 뛴다. 프레임마다 옮긴 파트 수를 돌려준다.
--   gap: 이웃의 한 방이 떨어지기 시작하고 이만큼 뒤에 뛴다. walk: 터진 뒤 새 성으로 걸어간다.
--   own: 내 폭풍이 끝나 떨어지는 내 큰 한 방이 새 화살을 준다.
local function crossfire(t, n: number, steps: number, seconds: number, options: { gap: number?, walk: boolean?, own: boolean? })
	local m = visit(t, n, { touch = true, viewport = R.Vector2.new(812, 375) })
	local sim, client, p, session = m.sim, m.client, m.entry.profile, m.entry.session
	local x, z = m.L.startPoint(m.slot)
	local aim = Vector3.new(m.L.targetCenter(m.slot, true))
	p.speedLv = 20
	client.world.dm:GetService("Workspace").CurrentCamera.CFrame = m.L.startView(client:position())
	local first
	for i = 1, 5 do
		local other = sim:addClient({ scripts = false })
		other:moveTo(x + (i - 3) * 5, z + 3)
		first = first or other
		for key, value in
			{
				ArrowFiring = true,
				ArrowAim = aim,
				ArrowRate = 8,
				ArrowTier = n,
				ArrowSkin = "default",
				ArrowForks = 6,
				ArrowStorm = true,
				Place = "castle",
				SkillLook = 3333,
				LightLevel = 8,
				FinaleShow = 1001,
			}
		do
			other.serverPlayer:SetAttribute(key, value)
		end
	end
	local leapt = false
	m.Rules.rollLeap = function()
		local now = if leapt then 1 else steps
		leapt = true
		return now
	end
	sim:run(4)
	session.stormEnd = sim.engine:wrap(client.world.dm:GetService("Workspace")):GetServerTimeNow() + (if options.own then 3.5 else 30)
	m.push()
	client:touchDown(client:find("ArrowHud.FireButton"))
	sim:run(if options.own then 2.7 else 3)
	local function ready()
		p.pity[m.slot], p.tierPity = 1000, 1000
		session.bossHp[m.slot] = 1
	end
	local stats, armed, rows = client.world.stats, false, {}
	local start = if options.gap then math.floor(options.gap * 60) else 2
	for frame = 1, seconds * 60 do
		if options.gap and frame == 1 then
			first.serverPlayer:SetAttribute("FinaleShow", 2013)
		end
		if options.own then
			if not armed and session.finale then
				armed = true
				session.bossHp[m.slot] = 1e9
				sim.sched:delay(0.5, ready)
			end
		elseif frame == start then
			ready()
		elseif options.walk and frame == start + 150 then
			local to = math.min(10, p.best)
			client:moveTo(m.L.startPoint(to))
			client:aimAt(Vector3.new(m.L.targetCenter(to, true)))
			client.world.dm:GetService("Workspace").CurrentCamera.CFrame = m.L.startView(client:position())
		end
		local before = stats.bulkMoved or 0
		sim:run(1 / 60)
		rows[frame] = (stats.bulkMoved or 0) - before
	end
	client:touchUp()
	t.ok(p.best >= n + steps, n .. "번에서 뛰었다 " .. p.best)
	t.eq(sim:errors(), {}, "오류 없음")
	return rows
end

test(
	"휴대전화: 옆 사람 다섯이 쏘고 이웃의 한 방이 떠 있고 폐허가 다시 서도 한 프레임에 옮기는 파트 200까지",
	function(t)
		for _, case in
			{
				{ 8, 3, 12, { walk = true }, 0 }, -- 떠난 성이 다시 선다
				{ 7, 2, 9, { gap = 0.3, walk = true }, 0 }, -- 이웃의 것이 떠 있을 때
				{ 10, 3, 5, { own = true }, 2 }, -- 두 탑이 넘어간다. 내 큰 한 방의 조각까지 겹친 한두 프레임만 봐준다
			}
		do
			local most, over = 0, 0
			for _, moved in crossfire(t, case[1], case[2], case[3], case[4]) do
				most = math.max(most, moved)
				over += if moved > 200 then 1 else 0
			end
			local label = string.format("%d번 %d단계: 옮긴 파트 %d, 200을 넘은 프레임 %d", case[1], case[2], most, over)
			print("        " .. label)
			t.ok(most > 20 and most < 200 + case[5] * 5, label)
			t.ok(over <= case[5], label)
		end
	end,
	6
)
