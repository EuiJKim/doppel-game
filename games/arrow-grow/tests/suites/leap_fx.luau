-- 대박의 그림: 여러 단계 뛰기의 박자와 크기, 구름, 분신, 한 번씩 터지는 것, 레벨업. 가리지 않고, 많이 안 움직이고, 남지 않는다.

local Bot = require("../harness/Bot")
local Check = require("../harness/Check")
local Sim = require("../harness/Sim")
local View = require("../harness/View")

local R = Sim.R
local Vector3 = R.Vector3
local test = Check.test

Check.group("대박의 그림")

local MODULES = { "LeapFx", "SkillFx", "StormFx", "LevelFx", "ArrowFx", "ClientState", "Banner" }
local DT = 1 / 60

local function visit(t, slot, options)
	options = options or {}
	local sim, client = Bot.start(t, { studio = false, client = { touch = options.touch } })
	local entry = Bot.entryOf(sim, client)
	local best = math.max(3, slot) -- 폭풍은 셋째 성부터 열린다
	for n = 1, best do
		entry.profile.owned[n] = true
		entry.profile.gates[n] = true
	end
	entry.profile.best, entry.profile.tier, entry.profile.equipped = best, best, best
	entry.profile.level = 61
	entry.profile.skills = options.skills or {}
	entry.session.bossHp[slot] = 1e15
	entry.session.charge = options.charge or 0
	local m = { sim = sim, client = client, slot = slot, entry = entry, world = client.world }
	for _, name in MODULES do
		m[name] = client:require("ReplicatedStorage.Client." .. name)
	end
	for _, name in { "Layout", "Config" } do
		m[name] = client:require("ReplicatedStorage.Shared." .. name)
	end
	if options.calm then
		m.ClientState.reduced = function()
			return true
		end
	end
	sim.sched:spawn(function()
		Bot.serverModule(sim, "PlayerService").changed(entry)
	end)
	sim:run(0.5)
	local x, z = m.Layout.startPoint(slot)
	client:moveTo(x, z)
	client:aimAt(Vector3.new(m.Layout.targetCenter(slot, true)))
	client.world.dm:GetService("Workspace").CurrentCamera.CFrame = m.Layout.startView(client:position())
	sim:run(1)
	m.view = View.new(m.Layout, m.Config, slot)
	return m
end

local function loot(arrow, leap)
	return { arrow = arrow, leap = leap, stage = arrow - leap }
end

local function named(m, ...)
	local out = {}
	for _, name in { ... } do
		for _, folder in { m.ArrowFx.folder(), m.world.dm:GetService("Workspace"):FindFirstChild("SkillFx") } do
			for _, part in folder:GetDescendants() do
				if part.Name == name and part:IsA("BasePart") then
					table.insert(out, part)
				end
			end
		end
	end
	return out
end

local function call(m, run)
	m.sim.sched:spawn(run)
end

-- 뛰기를 틀고 한 프레임씩 본다: 단계마다 뚫은 때, 그때 몸통의 크기, 가장 많이 옮긴 파트.
local function leap(m, arrow, steps)
	local out = { at = {}, long = {}, most = 0, seconds = 0, rays = 0 }
	local number = m.ArrowFx.number
	local now = 0
	m.ArrowFx.number = function(at, text, ...)
		local step = string.match(text, "^(%d)단계!$")
		if step then
			out.at[tonumber(step)] = now
		end
		return number(at, text, ...)
	end
	local banner = m.Banner.show
	m.Banner.show = function(text, sub, color, rank)
		if rank == m.Banner.LEAP then
			out.seconds, out.sub = now, sub
		end
		return banner(text, sub, color, rank)
	end
	call(m, function()
		m.LeapFx.play(loot(arrow, steps), Vector3.new(m.Layout.targetCenter(m.slot, true)))
	end)
	while now < 6 do
		m.world.stats.bulkMoved = 0
		m.sim:run(DT)
		now += DT
		local moved = m.world.stats.bulkMoved or 0
		if moved > out.most then
			out.most, out.mostAt = moved, now
		end
		out.rays = math.max(out.rays, #named(m, "LeapRay"))
		local low, high = Vector3.new(1, 1, 1) * 1e9, Vector3.new(1, 1, 1) * -1e9
		local body = named(m, "LeapBody")
		for _, part in body do
			local at, half = part.CFrame.Position, math.max(part.Size.X, part.Size.Y, part.Size.Z) / 2
			low = Vector3.new(math.min(low.X, at.X - half), math.min(low.Y, at.Y - half), math.min(low.Z, at.Z - half))
			high = Vector3.new(math.max(high.X, at.X + half), math.max(high.Y, at.Y + half), math.max(high.Z, at.Z + half))
		end
		local step = #out.at
		if #body > 0 and step > 0 and now - out.at[step] > 0.4 and not out.long[step] then
			out.long[step] = (high - low).Magnitude
		end
	end
	m.ArrowFx.number, m.Banner.show = number, banner
	return out
end

test("3단계는 둘째와 셋째 사이에 숨을 참고, 셋째가 훨씬 크고, 2단계는 짧고 작다", function(t)
	local m = visit(t, 4)
	local three = leap(m, 7, 3)
	t.eq(#three.at, 3, "세 번 뚫는다")
	local first, second = three.at[2] - three.at[1], three.at[3] - three.at[2]
	t.ok(first >= 0.5 and second >= first * 1.5, string.format("박자 %.2f %.2f", first, second))
	t.ok(three.seconds - three.at[3] >= 0.5, "마지막 터짐도 0.5초 뒤")
	t.ok(three.long[3] > three.long[1] * 1.6, string.format("크기 %.1f → %.1f", three.long[1], three.long[3]))
	t.eq(m.LeapFx.count(), 0, "남는 파트가 없다")
	for _, name in { "LeapBody", "LeapRay", "LeapSpark", "LeapColumn" } do
		t.eq(#named(m, name), 0, name)
	end
	local two = leap(m, 6, 2)
	t.eq(#two.at, 2, "두 번 뚫는다")
	t.ok(two.seconds < three.seconds * 0.6, "절반의 길이")
	t.ok(two.rays < three.rays / 2, "햇살도 적다")
	t.eq(#m.sim:errors(), 0, "오류가 없다")
end, 6)

test("휴대전화에서 한 프레임에 200개를 넘게 옮기지 않고, 환생하면 바로 치운다", function(t)
	local m = visit(t, 7, { touch = true, skills = { fire = 15, storm = 15, crush = 15, luck = 15 } })
	m.client:keyPress(R.Enum.KeyCode.T)
	m.sim.sched:delay(m.LeapFx.seconds(3) + 0.5, function()
		m.SkillFx.treasure(7) -- 보물 비까지 함께 온 때
	end)
	local three = leap(m, 10, 3)
	t.ok(three.most <= 200, string.format("옮긴 파트 %d (%.2f초)", three.most, three.mostAt))
	call(m, function()
		m.LeapFx.play(loot(10, 3), m.client:position())
		m.SkillFx.treasure(7)
	end)
	m.sim:run(1.5)
	t.ok(m.LeapFx.count() > 0 and m.SkillFx.acting() > 0, "도는 중")
	m.LeapFx.clear()
	m.SkillFx.clear()
	t.eq(m.LeapFx.count() + m.SkillFx.acting(), 0, "치웠다")
	m.sim:run(4)
	t.eq(#named(m, "LeapBody", "LeapRay", "LeapColumn", "Treasure"), 0, "다시 나오지 않는다")
	t.eq(m.world.dm:GetService("Lighting").LeapShade.Brightness, 0, "화면의 밝기도 돌아온다")
end, 6)

test("움직임 줄이기: 단계는 그대로 알리되 조각이 날지 않고 기둥과 빠른 번개가 없다", function(t)
	local m = visit(t, 4, { calm = true, skills = { storm = 15 } })
	local seen = 0
	local three = nil
	call(m, function()
		for _ = 1, 200 do
			seen = math.max(seen, #named(m, "LeapSpark", "LeapColumn"))
			m.sim.sched:wait(DT)
		end
	end)
	three = leap(m, 7, 3)
	t.eq(#three.at, 3, "세 단계를 모두 알린다")
	t.eq(seen, 0, "날아다니는 것이 없다")
	call(m, function()
		for _, name in { "goldTwin" } do
			m.SkillFx[name](4)
		end
		m.SkillFx.finale(Vector3.new(0, 5, 0), true)
		m.SkillFx.domino(4, 1)
	end)
	m.sim:run(0.1)
	t.eq(m.SkillFx.acting(), 0, "한 번씩 터지는 것도 글과 소리만")
	-- 번개는 흐리게 나와 천천히 사라진다
	call(m, function()
		m.SkillFx.rage(true)
	end)
	m.sim:run(0.05)
	local bolts = named(m, "Lightning")
	t.ok(#bolts > 0, "번개")
	for _, part in bolts do
		t.ok(part.Transparency >= 0.5, "흐리다 " .. part.Transparency)
	end
	m.sim:run(0.2)
	t.ok(bolts[1].Transparency > 0.6 and bolts[1].CFrame.Position.Y > -20, "천천히 사라진다")
	m.sim:run(0.4)
	t.ok(bolts[1].CFrame.Position.Y < -20, "치운다")
end, 6)

test("구름은 시작 화면 안에 있고, 어느 성에서도 보스를 가리지 않는다", function(t)
	for _, slot in { 1, 4, 7, 10 } do
		local m = visit(t, slot, { charge = 0.97 })
		-- 휴대전화의 모습으로 센다: 서 있을 때의 자리는 같다
		m.sim:run(1.5)
		local cloud = named(m, "StormCloud", "StormTip", "CloudFace")
		t.ok(#cloud > 0, "구름이 있다 " .. slot)
		for _, screen in View.SCREENS do
			local share = View.share(m.view, named(m, "StormCloud"), screen[2])
			t.ok(share > 0.85, string.format("%d번 %s 보이는 몫 %.2f", slot, screen[1], share))
		end
		t.ok(View.covered(m.view, cloud) <= 0.02, string.format("%d번 가림 %.2f", slot, View.covered(m.view, cloud)))
	end
end, 10)

test("한 번씩 터지는 것은 보스를 오래 가리지 않고, 남는 파트가 없다", function(t)
	local m = visit(t, 5)
	local shows = {
		treasure = function()
			m.SkillFx.treasure(5)
		end,
		domino = function()
			m.SkillFx.domino(5, 1)
		end,
		goldTwin = function()
			m.SkillFx.goldTwin(5)
		end,
		twin = function()
			local point = Vector3.new(m.Layout.targetCenter(5, true))
			m.SkillFx.finale(point, true)
			m.sim.sched:wait(0.7)
			m.SkillFx.finale(point, false)
		end,
	}
	for name, show in shows do
		local hidden, busy = 0, 0
		call(m, show)
		for _ = 1, 100 do
			m.sim:run(0.05)
			busy = math.max(busy, m.SkillFx.acting())
			local parts = named(m, "Treasure", "DominoRock", "GoldTwin", "GoldRay", "TwinSpoke")
			if View.covered(m.view, parts) > 0.25 then
				hidden += 0.05
			end
		end
		t.ok(busy > 0, name .. " 나온다")
		t.ok(hidden <= 0.5, string.format("%s 가린 시간 %.2f", name, hidden))
		t.eq(m.SkillFx.acting(), 0, name .. " 남지 않는다")
	end
	t.eq(#m.sim:errors(), 0, "오류가 없다")
end, 6)

test("남의 3단계: 내 성 옆에 금빛 기둥이 서고, 보스를 가리지 않고, 저절로 사라진다", function(t)
	for _, slot in { 1, 5, 10 } do
		local m = visit(t, slot)
		call(m, function()
			m.LeapFx.beacon({}, 12) -- 멀리 있어 몸이 안 보이는 사람
		end)
		m.sim:run(1)
		local parts = named(m, "LeapBeacon", "LeapBeaconArrow")
		t.ok(#parts > 1, "기둥과 화살 " .. slot)
		t.ok(View.covered(m.view, parts) == 0, "보스를 안 가린다 " .. slot)
		for _, screen in View.SCREENS do
			local share = View.share(m.view, named(m, "LeapBeaconArrow"), screen[2])
			t.ok(share > 0.3, string.format("%d번 %s 보이는 몫 %.2f", slot, screen[1], share))
		end
		m.sim:run(4)
		t.eq(#named(m, "LeapBeacon", "LeapBeaconArrow"), 0, "사라진다")
	end
end, 10)

test(
	"레벨업은 1초 안에 끝나고 보스를 가리지 않는다. 폭풍 시작은 쏟아지는 동안 되풀이되지 않는다",
	function(t)
		local m = visit(t, 3)
		m.entry.profile.level += 1
		call(m, function()
			Bot.serverModule(m.sim, "PlayerService").changed(m.entry)
		end)
		local seen, hidden = 0, 0
		for _ = 1, 40 do
			m.sim:run(0.05)
			local parts = named(m, "LevelRing")
			if #parts > 0 then
				seen += 0.05
				hidden = math.max(hidden, View.covered(m.view, parts))
			end
		end
		t.ok(seen > 0.3 and seen <= 0.9, "보인 시간 " .. seen)
		t.ok(hidden <= 0.25, string.format("가림 %.2f", hidden))
		local rings = 0
		local Pulse = m.client:require("ReplicatedStorage.Client.Pulse")
		local ring = Pulse.ring
		Pulse.ring = function(...)
			rings += 1
			return ring(...)
		end
		local stormed = m.ClientState.storm
		m.ClientState.storm = function()
			return 1, 5
		end
		call(m, function()
			for _ = 1, 4 do
				m.StormFx.began()
			end
		end)
		m.sim:run(0.2)
		m.ClientState.storm = stormed
		t.eq(rings, 1, "한 번만")
	end,
	6
)

test("폭주의 글은 지금 선 성에 맞고, 새 성으로 가는 단추가 금빛으로 부른다", function(t)
	local m = visit(t, 4)
	local entry = m.entry
	local function push()
		call(m, function()
			Bot.serverModule(m.sim, "PlayerService").changed(entry)
		end)
		m.sim:run(0.5)
	end
	entry.profile.rampage = 3
	push()
	local here = leap(m, 6, 2)
	t.eq(here.sub, "폭주! 앞으로 3번은 한 방에 무너집니다", "새 성 앞")
	for n = 5, 7 do
		entry.profile.owned[n] = true
	end
	entry.profile.best, entry.profile.tier = 7, 7
	push()
	local there = leap(m, 7, 3)
	t.eq(there.sub, "다음 성으로 가면 3번은 한 방에 무너집니다", "지나온 성 앞")
	local button = m.client:find(Bot.HUD .. "NextButton")
	local Theme = m.client:require("ReplicatedStorage.Shared.Theme")
	t.ok(string.find(button.Text, "폭주", 1, true) ~= nil, button.Text)
	t.eq(button.BackgroundColor3, Theme.Gold, "금빛")
	entry.profile.rampage = 0
	push()
	t.ok(string.find(button.Text, "다음 성으로", 1, true) ~= nil, button.Text)
	t.eq(button.BackgroundColor3, Theme.Ui.accent, "제 색으로 돌아온다")
end, 6)

-- 서버가 보낸 것처럼 결과 하나를 보낸다.
local function hit(m, more)
	local result = {
		shotId = 0,
		forks = 1,
		cells = 0,
		crushed = 0,
		gold = 0,
		totalGold = 0,
		charge = 0,
		stormEnd = 0,
		incoming = false,
		finale = false,
		golden = false,
		goldenEnd = 0,
		kind = 2,
		stage = m.slot,
		damage = 1,
		crit = false,
		hp = 1,
		maxHp = 2,
		flag = false,
	}
	for key, value in more do
		result[key] = value
	end
	call(m, function()
		m.sim.engine:requirePath(m.sim.server, "ReplicatedStorage.Shared.Net").Hit:FireClient(m.entry.player, result)
	end)
end

-- 그 표의 함수가 불린 때를 적는다.
local function spy(m, target, name)
	local calls, old = {}, target[name]
	target[name] = function(...)
		table.insert(calls, { at = m.sim.sched.now or 0, args = { ... } })
		return old(...)
	end
	return calls
end

local function bigTexts(m)
	local out = {}
	local show = m.Banner.show
	m.Banner.show = function(text, sub, ...)
		table.insert(out, { text = text, sub = sub })
		return show(text, sub, ...)
	end
	return out
end

test("환생하면 앞 판이 부른 폭풍과 쌍둥이의 둘째는 잊는다", function(t)
	local m = visit(t, 4, { skills = { storm = 15 } })
	local texts, numbers = bigTexts(m), spy(m, m.ArrowFx, "number")
	call(m, function()
		m.StormFx.chain()
		m.SkillFx.finale(m.client:position(), true)
	end)
	m.sim:run(0.1)
	m.entry.profile.rebirths += 1
	call(m, function()
		Bot.serverModule(m.sim, "PlayerService").changed(m.entry)
	end)
	m.sim:run(0.3)
	local before = #numbers
	call(m, function()
		m.StormFx.began()
		m.SkillFx.finale(m.client:position(), false)
	end)
	m.sim:run(0.1)
	for index = before + 1, #numbers do
		t.ok(numbers[index].args[2] ~= "두 번째!", "보통의 큰 한 방")
	end
	local last = texts[#texts]
	t.ok(last == nil or last.text ~= "폭풍이 또 폭풍을!", "보통의 폭풍")
	local tint = m.world.dm:GetService("Lighting").ArrowStorm
	m.sim:run(1)
	t.eq(#m.sim:errors(), 0, "오류가 없다 " .. tint.Name)
end, 6)

test("11번이 넘는 새 성 앞에 서 있으면 '다음 성으로'라고 하지 않는다", function(t)
	local m = visit(t, 10)
	local profile, session = m.entry.profile, m.entry.session
	profile.best, profile.tier, profile.equipped = 12, 12, 12
	profile.rampage = 5
	session.deep, session.climb = 12, false
	call(m, function()
		Bot.serverModule(m.sim, "PlayerService").changed(m.entry)
	end)
	m.sim:run(0.5)
	t.eq(m.ClientState.stageAt(10), 12, "10번 자리에 12번 성")
	local out = leap(m, 12, 3)
	t.eq(out.sub, "폭주! 앞으로 5번은 한 방에 무너집니다", "이미 그 성 앞이다")
end, 6)

test("뛰는 도중 몸이 사라져도 큰 글씨와 폭주의 안내는 나온다. 환생으로 치운 것은 안 나온다", function(t)
	local m = visit(t, 4)
	m.entry.profile.rampage = 3
	call(m, function()
		Bot.serverModule(m.sim, "PlayerService").changed(m.entry)
	end)
	m.sim:run(0.5)
	local texts = bigTexts(m)
	local function play()
		call(m, function()
			m.LeapFx.play(loot(7, 3), Vector3.new(m.Layout.targetCenter(4, true)))
		end)
		m.sim:run(1)
	end
	play()
	m.LeapFx.clear()
	m.sim:run(4)
	t.eq(#texts, 0, "치우면 끝이다")
	play()
	m.client:root():Destroy()
	m.sim:run(0.2)
	t.eq(#texts, 1, "한 번")
	t.ok(string.find(texts[1].text, "3단계 뛰었다! 7.", 1, true) ~= nil, texts[1].text)
	t.eq(texts[1].sub, "폭주! 새 성에서 3번은 한 방에 무너집니다", "안내")
	m.sim:run(4)
	t.eq(#texts, 1, "되풀이하지 않는다")
	t.eq(m.LeapFx.count(), 0, "남는 파트가 없다")
	t.eq(#m.sim:errors(), 0, "오류가 없다")
end, 6)

test("처음 접속해 쏘지 않으면 구름의 뜻을 알리지 않고, 첫 폭풍 뒤 구름이 찰 때 알린다", function(t)
	local sim, client = Bot.start(t, { studio = false })
	local said = 0
	local Hud = client:require("ReplicatedStorage.Client.Hud")
	local State = client:require("ReplicatedStorage.Client.ClientState")
	local toast = Hud.toast
	local function seen()
		return client:sees("맞히면 구름이 차요")
	end
	Hud.toast = function(text, ...)
		if string.find(text, "맞히면 구름이 차요", 1, true) then
			said += 1
		end
		return toast(text, ...)
	end
	for _ = 1, 50 do
		sim:run(0.1)
		said += if seen() then 1 else 0
	end
	t.ok(State.storm() >= 0.15, "게이지는 조금 찬 채로 시작한다")
	t.eq(said, 0, "쏘기 전에는 조용하다")
	local fake = 0
	State.storm = function()
		return fake, 0
	end
	sim:run(0.2)
	fake = 0.2
	sim:run(0.2)
	t.eq(said, 1, "차기 시작하면 알린다")
end, 6)

test("휴대전화에서 빠르게 쏘아도 분신 셋이 모두 쏘고, 합친 화살은 한도를 넘지 않는다", function(t)
	for _, touch in { true, false } do
		for _, storm in { true, false } do
			local label = (if touch then "휴대전화" else "PC") .. (if storm then " 폭풍" else "")
			local m = visit(t, 10, { touch = touch, skills = { fire = 15, storm = 15 } })
			t.eq(m.ArrowFx.clones, 3, "분신 셋")
			m.ClientState.storm = function()
				return 1, if storm then 9 else 0
			end
			-- 한 번 쏘아 화면이 아는 "나"를 얻는다
			local shots = spy(m, m.SkillFx, "shot")
			m.client:keyPress(R.Enum.KeyCode.T)
			m.sim:run(0.5)
			m.client:keyPress(R.Enum.KeyCode.T)
			local me = shots[1].args[1]
			local to = Vector3.new(m.Layout.targetCenter(10, true))
			local served = { 0, 0, 0 }
			local side = m.ArrowFx.side
			m.ArrowFx.side = function(from, at, tier, skin, seconds, own, clone)
				local drawn = side(from, at, tier, skin, seconds, own, clone)
				if drawn and clone then
					local away = from - m.client:position()
					served[if away.X > 0 then 2 elseif away.X < -5 then 3 else 1] += 1
				end
				return drawn
			end
			local SkillFx, ArrowFx = m.SkillFx, m.ArrowFx
			local limit = m.Config.Draw[if touch then "touch" else "desktop"][if storm then "storm" else "own"]
			m.sim:run(1)
			local start = ArrowFx.drawn
			served = { 0, 0, 0 }
			call(m, function()
				for _ = 1, 46 do
					ArrowFx.volley(m.client:position(), to, 10, "default", 14, storm, 10)
					SkillFx.shot(me, to, 10, "default", 0.4)
					m.sim.sched:wait(5 / 46)
				end
			end)
			m.sim:run(5)
			for index, count in served do
				t.ok(count >= (if touch then 7 else 14), string.format("%s %d번 분신 %d발", label, index, count))
			end
			local total = ArrowFx.drawn - start
			t.ok(total <= limit * 5 + 12 + 3, string.format("%s 합 %d발, 한도 1초 %d발", label, total, limit))
			t.ok(total >= limit * 5 * 0.85, string.format("%s 한도를 다 쓴다 %d발", label, total))
		end
	end
end, 12)

test("황금 보스를 바로 잡아 또 나오면 쌍둥이의 그림은 꼭 나오고, 글만 모은다", function(t)
	local m = visit(t, 4)
	local Hud = m.client:require("ReplicatedStorage.Client.Hud")
	local twins, toasts = spy(m, m.SkillFx, "goldTwin"), spy(m, Hud, "toast")
	local ends = 1e9
	hit(m, { golden = true, goldenEnd = ends, flag = true })
	m.sim:run(1)
	t.eq(#twins, 0, "처음 나온 것은 쌍둥이가 아니다")
	hit(m, { golden = true, goldenEnd = ends, flag = true })
	m.sim:run(0.3)
	t.eq(#twins, 1, "1초 만에 잡아도 그림이 나온다")
	hit(m, { golden = true, goldenEnd = ends, flag = true })
	m.sim:run(0.3)
	t.eq(#twins, 1, "그림끼리는 겹치지 않는다")
	m.sim:run(1.2)
	hit(m, { golden = true, goldenEnd = ends, flag = true })
	m.sim:run(0.3)
	t.eq(#twins, 2, "끝난 뒤에는 다시")
	m.sim:run(1.5)
	local LootFx = m.client:require("ReplicatedStorage.Client.LootFx")
	local leaping = LootFx.leaping
	LootFx.leaping = function()
		return true
	end
	hit(m, { golden = true, goldenEnd = ends, flag = true })
	m.sim:run(0.3)
	LootFx.leaping = leaping
	t.eq(#twins, 2, "뛰는 동안에는 덮지 않는다")
	local texts = 0
	for _, one in toasts do
		texts += if string.find(one.args[1], "황금 보스", 1, true) then 1 else 0
	end
	t.eq(texts, 2, "글은 4초에 한 번")
end, 6)

test("보물 비와 함께 뛰면 상자는 뛰기가 끝난 뒤에 떨어지고, 환생하면 버린다", function(t)
	local m = visit(t, 4)
	local LootFx = m.client:require("ReplicatedStorage.Client.LootFx")
	local chests = spy(m, m.SkillFx, "treasure")
	local function give(leapt)
		local one = loot(4 + leapt, leapt)
		for key, value in { gold = 0, mats = 0, matTier = 4, skin = "", nextStage = 0, pity = 0, pityMax = 0, kills = 1, chest = 100 } do
			one[key] = value
		end
		one.golden, one.rain, one.guaranteed, one.rare, one.rareBody = false, false, false, 0, 0
		call(m, function()
			LootFx.play(one)
		end)
	end
	for _, leapt in { 2, 3 } do
		local before = #chests
		give(leapt)
		m.sim:run(m.LeapFx.seconds(leapt) + 0.3)
		t.eq(#chests, before, leapt .. "단계가 도는 동안은 조용하다")
		m.sim:run(0.5)
		t.eq(#chests, before + 1, "끝나면 떨어진다")
		m.sim:run(4)
	end
	give(3)
	m.sim:run(1)
	LootFx.clear()
	m.LeapFx.clear()
	m.sim:run(5)
	t.eq(#chests, 2, "버린 것은 안 나온다")
	give(1)
	m.sim:run(0.1)
	t.eq(#chests, 3, "뛰지 않았으면 바로")
	t.eq(#m.sim:errors(), 0, "오류가 없다")
end, 6)

test("줄줄이 무너지기는 2.5초에 한 번만 보이고, 새 화살의 무너짐과 다른 소리가 난다", function(t)
	local m = visit(t, 4)
	local Sfx = m.client:require("ReplicatedStorage.Client.Sfx")
	local rocks, sounds = spy(m, m.SkillFx, "domino"), spy(m, Sfx, "play")
	for _ = 1, 10 do
		hit(m, { topple = true, flag = true })
		m.sim:run(0.2)
	end
	t.eq(#rocks, 1, "2초 동안 한 번")
	m.sim:run(1)
	hit(m, { topple = true, flag = true })
	m.sim:run(0.2)
	t.eq(#rocks, 2, "쉬고 나면 다시")
	local heard = { domino = 0, collapse = 0 }
	for _, one in sounds do
		if heard[one.args[1]] then
			heard[one.args[1]] += 1
		end
	end
	t.eq(heard, { domino = 2, collapse = 0 }, "소리")
end, 6)

test("뛰기 연출의 길이는 서버가 첫 폭주를 미루는 시간과 같다", function(t)
	local m = visit(t, 1)
	local show = m.Config.Leap.show
	t.ok(type(show) == "table", "Config.Leap.show 가 있다")
	for leapt = 2, 3 do
		t.eq(m.LeapFx.seconds(leapt), if show then show[leapt] else nil, leapt .. "단계")
	end
end)
