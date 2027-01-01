-- 오래 걸리는 시험: 줄이지 않은 실제 수치로 처음부터 첫 환생, 그리고 다음 판의 5분까지 화면째로 플레이한다.
-- 기본으로는 돌지 않는다:  ARROW_LONG=1 bash tools/test.sh "실제 수치"

local Check = require("../harness/Check")
local test = Check.test

local Bot = require("../harness/Bot")
local Journey = require("../harness/Journey")
local HUD = Bot.HUD
local entryOf, start = Bot.entryOf, Bot.start

Check.group("오래 걸리는 시험")

test("실제 수치로 처음부터 첫 환생과 그다음 판까지(강화를 사 가며)", function(t)
	local sim, client, store = start(t)
	local Layout, Config = Bot.layoutOf(client)
	local function shared(name)
		return client:require("ReplicatedStorage.Shared." .. name)
	end
	local m = { Config = Config, Layout = Layout, Formulas = shared("Formulas"), Rules = shared("Rules"), Profile = shared("Profile") }
	local entry = entryOf(sim, client)
	local action = shared("Net").Action
	local workspace = client.world.dm:GetService("Workspace")
	local peakFx, peakToasts, peakEarly, peakLate = 0, 0, 0, 0

	-- seconds 초 동안 가장 높은 성에서 쏘며 살 것을 산다. 환생할 수 있게 되면 멈춘다.
	local best = 0
	local function play(seconds, stopAtRebirth)
		local ends = sim.sched.now + seconds
		while sim.sched.now < ends and not (stopAtRebirth and m.Rules.canRebirth(entry.profile)) do
			local now = m.Profile.bestOwned(client:state().profile)
			if now ~= best then
				best = now
				client:mouseUp()
				sim:run(if entry.profile.rebirths == 0 then 8 else 3)
			end
			Bot.faceStage(client, Layout.slot(now))
			client:mouseDown()
			sim:run(5)
			action:FireServer("BuyAll")
			local fx = workspace:FindFirstChild("ArrowFx")
			peakFx = math.max(peakFx, fx and #fx:GetChildren() or 0)
			peakToasts = math.max(peakToasts, Bot.countChildren(client:find(HUD .. "Toasts"), "Toast"))
			local count = #workspace:GetDescendants() + #client:gui():GetDescendants()
			if sim.sched.now < 1200 and entry.profile.rebirths == 0 then
				peakEarly = math.max(peakEarly, count)
			else
				peakLate = math.max(peakLate, count)
			end
		end
		client:mouseUp()
		sim:run(3)
	end

	play(3600, true)
	local first = sim.sched.now
	print(string.format("        첫 환생: %d분 %02d초, %d번 화살", first // 60, first % 60, entry.profile.best))
	t.ok(m.Rules.canRebirth(entry.profile), "환생할 수 있게 됐다")
	Bot.sameProfile(t, client, entry, "환생 앞: 화면이 아는 자료 = 서버 자료")
	local times = {}
	for seed = 1, 60 do
		local me = Journey.new(m, seed, { efficiency = 1, rebirth = "early" })
		Journey.play(me, 7200)
		table.insert(times, me.runs[1].time)
	end
	t.between(
		first,
		Journey.percentile(times, 0) * 0.7,
		Journey.percentile(times, 1) * 1.3,
		"규칙만으로 내다본 시간 범위 안이다(초)"
	)

	t.ok(store.minInterval >= 55, "환생 전의 저장 간격")
	local sets, rebornAt = store.sets, sim.sched.now
	action:FireServer("Rebirth")
	sim:run(20) -- 연출을 끝까지 본다
	t.eq({ entry.profile.rebirths, entry.profile.equipped }, { 1, 1 }, "환생했다")
	action:FireServer("StarAll")
	client:keyPress(require("../harness/Sim").R.Enum.KeyCode.R) -- 별을 쓰는 창을 닫는다
	sim:run(1)
	best = 0
	play(300, false)
	t.ok(entry.profile.best >= 4 and m.Profile.bestOwned(entry.profile) >= 4, "5분이면 네 번째 화살을 넘는다")
	Bot.sameProfile(t, client, entry, "화면이 아는 자료 = 서버 자료")

	-- 오래 해도 쌓이는 것이 없다
	t.ok(peakFx <= 120, "화면 효과 수가 한도 안이다(최대 " .. peakFx .. ")")
	t.ok(peakToasts <= 5, "알림 수가 한도 안이다(최대 " .. peakToasts .. ")")
	t.eq(client.world.stats.lostParticles, 0, "방금 만든 것에서 빛 조각을 내뿜은 적이 없다")
	t.ok(peakLate <= peakEarly * 1.1 + 100, string.format("뒤로 가며 늘지 않는다(앞 %d, 뒤 %d)", peakEarly, peakLate))
	-- 환생은 바로 저장한다(서버가 곧 죽어도 남는다). 더 쓰는 것은 그 한 번뿐이다.
	t.ok(store.sets - sets <= (sim.sched.now - rebornAt) // 60 + 2, "환생 뒤의 저장 횟수")
end)
