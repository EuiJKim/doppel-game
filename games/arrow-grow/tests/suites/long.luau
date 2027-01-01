-- 오래 걸리는 시험: 줄이지 않은 실제 수치로 처음부터 끝까지 플레이한다(가상 시간으로 수십 분).
-- 기본으로는 돌지 않는다:  ARROW_LONG=1 bash tools/test.sh "실제 수치"

local Check = require("../harness/Check")
local test = Check.test

local Bot = require("../harness/Bot")
local Balance = require("../harness/Balance")
local HUD = Bot.HUD
local entryOf, start, faceStage = Bot.entryOf, Bot.start, Bot.faceStage

Check.group("오래 걸리는 시험")

test("실제 수치로 처음부터 끝까지(강화를 사 가며)", function(t)
	local sim, client, store = start(t)
	local _, Config = Bot.layoutOf(client)
	local Profile = client:require("ReplicatedStorage.Shared.Profile")
	local Formulas = client:require("ReplicatedStorage.Shared.Formulas")
	local entry = entryOf(sim, client)
	local workspace = client.world.dm:GetService("Workspace")
	local peakFx, peakToasts, peakInstances, peakEarly = 0, 0, 0, 0
	local marks = {}

	for stage = 1, Config.TIERS do
		client:mouseUp()
		faceStage(client, stage)
		sim:run(8) -- 걸어가는 시간
		client:mouseDown()
		local function done()
			local profile = client:state().profile
			if stage < Config.TIERS then
				return profile.owned[stage + 1] == true
			end
			return Profile.hasEarnedSkin(profile, "meteor")
		end
		local guard = 0
		while not done() and guard < 2000 do
			guard += 1
			faceStage(client, stage)
			sim:runUntil(done, 10)
			if not done() then
				Bot.buyUpgrades(sim, client)
			end
			local fx = workspace:FindFirstChild("ArrowFx")
			peakFx = math.max(peakFx, fx and #fx:GetChildren() or 0)
			peakToasts = math.max(peakToasts, Bot.countChildren(client:find(HUD .. "Toasts"), "Toast"))
			if guard % 20 == 0 then
				local count = #workspace:GetDescendants() + #client:gui():GetDescendants()
				peakInstances = math.max(peakInstances, count)
				if stage <= 7 then
					peakEarly = math.max(peakEarly, count)
				end
			end
		end
		t.ok(done(), stage .. "번 성의 보상을 얻는다")
		marks[stage] = sim.sched.now
		print(
			string.format(
				"        %d번 성 끝: %2d분 %02d초, 보스 %3d마리, 강화 +%d, 속도 Lv%d, 치명타 Lv%d, 폭풍 Lv%d, 골드 %s",
				stage,
				sim.sched.now // 60,
				sim.sched.now % 60,
				entry.profile.kills[stage],
				entry.profile.enh[stage],
				entry.profile.speedLv,
				entry.profile.critLv,
				entry.profile.stormLv,
				Formulas.formatNumber(entry.profile.gold)
			)
		)
	end
	client:mouseUp()
	sim:run(5)

	local profile = entry.profile
	t.eq(table.find(profile.owned, false), nil, "화살을 모두 모았다")
	t.ok(Profile.hasEarnedSkin(profile, "meteor"), "스킨도 얻었다")
	t.eq(client:state().profile, profile, "화면이 아는 자료 = 서버 자료")
	for i = 1, Config.TIERS do
		local pity = if i < Config.TIERS then Config.Stages[i].pity else Config.BossSkins[2].pity
		t.ok(profile.kills[i] >= 1 and profile.kills[i] <= pity, "천장 안 " .. i)
	end

	-- 규칙만으로 계산한 시간과 실제로 돌린 시간이 같은 범위에 있다
	local m = {
		Config = Config,
		Formulas = Formulas,
		Rules = client:require("ReplicatedStorage.Shared.Rules"),
		Profile = Profile,
	}
	local predicted = Balance.summary(m, 300, { efficiency = 1 })
	t.between(
		sim.sched.now,
		predicted.total.p10 * 0.5,
		predicted.total.max * 1.3,
		"계산으로 내다본 시간 범위 안에서 끝난다(초)"
	)

	-- 오래 해도 쌓이는 것이 없다
	t.ok(peakFx <= 80, "화면 효과 수가 한도 안이다(최대 " .. peakFx .. ")")
	t.ok(peakToasts <= 5, "알림 수가 한도 안이다(최대 " .. peakToasts .. ")")
	sim:run(5)
	local fx = workspace:FindFirstChild("ArrowFx")
	-- 빛 조각을 내뿜는 자리 10개는 돌려 쓰려고 남겨 둔 것이다. 그 밖의 효과는 모두 사라져야 한다.
	t.eq(
		fx and #fx:GetChildren() - Bot.countChildren(fx, "Burst") - Bot.countChildren(fx, "Pool"),
		0,
		"멈추면 효과가 모두 사라진다"
	)
	t.eq(fx and Bot.countChildren(fx, "Burst"), 10, "돌려 쓰는 자리는 10개 그대로다(늘지 않는다)")
	t.eq(client.world.stats.lostParticles, 0, "방금 만든 것에서 빛 조각을 내뿜은 적이 없다")
	local final = #workspace:GetDescendants() + #client:gui():GetDescendants()
	print(
		string.format("        끝난 뒤 인스턴스 %d개(플레이 중 최대 %d개), 저장 %d번", final, peakInstances, store.sets)
	)
	t.ok(
		peakEarly > 0 and math.max(final, peakInstances) <= peakEarly * 1.05 + 50,
		"7번 성까지의 최대보다 뒤로 가며 늘지 않는다(앞 최대 " .. peakEarly .. ")"
	)
	t.between(store.sets, math.floor(sim.sched.now / 60) - 2, math.floor(sim.sched.now / 60) + 1, "자동 저장은 1분에 한 번쯤")
	t.ok(store.minInterval >= 55, "저장 간격")

	-- 숫자가 커져도 화면 글자가 멀쩡하다
	t.ok(#client:text(HUD .. "Resources.Gold") <= 12, "골드 표시 길이")
	t.eq(
		client:text(HUD .. "Hint"),
		if Profile.hasEarnedSkin(profile, "ember")
			then "모든 화살을 모았습니다!"
			else "5번 성의 성의 왕이 낮은 확률로 불씨 꼬리 스킨을 떨어뜨립니다",
		"마지막 안내(5번 성의 꼬리를 아직 얻지 못했으면 그것을 알려 준다)"
	)
end)
