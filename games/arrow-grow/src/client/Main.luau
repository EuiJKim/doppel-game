--!strict
-- 클라이언트 시작점. 화면과 조작을 켜고, 서버가 보내는 소식을 각 모듈에 나눠 준다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Layout = require(Shared:WaitForChild("Layout"))
local Net = require(Shared:WaitForChild("Net"))
local Pace = require(Shared:WaitForChild("Pace"))
local Profile = require(Shared:WaitForChild("Profile"))
local Rules = require(Shared:WaitForChild("Rules"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Aura = require(script.Parent:WaitForChild("Aura"))
local Banner = require(script.Parent:WaitForChild("Banner"))
local BowPose = require(script.Parent:WaitForChild("BowPose"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local CodexPanel = require(script.Parent:WaitForChild("CodexPanel"))
local DailyPanel = require(script.Parent:WaitForChild("DailyPanel"))
local FieldHud = require(script.Parent:WaitForChild("FieldHud"))
local FieldInfo = require(script.Parent:WaitForChild("FieldInfo"))
local FieldView = require(script.Parent:WaitForChild("FieldView"))
local FireControl = require(script.Parent:WaitForChild("FireControl"))
local FirstHand = require(script.Parent:WaitForChild("FirstHand"))
local Gear = require(script.Parent:WaitForChild("Gear"))
local GiantHud = require(script.Parent:WaitForChild("GiantHud"))
local GiantView = require(script.Parent:WaitForChild("GiantView"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Look = require(script.Parent:WaitForChild("Look"))
local LookShow = require(script.Parent:WaitForChild("LookShow"))
local LeapFx = require(script.Parent:WaitForChild("LeapFx"))
local LevelFx = require(script.Parent:WaitForChild("LevelFx"))
local LootFx = require(script.Parent:WaitForChild("LootFx"))
local Panels = require(script.Parent:WaitForChild("Panels"))
local RareFx = require(script.Parent:WaitForChild("RareFx"))
local RebirthPanel = require(script.Parent:WaitForChild("RebirthPanel"))
local Rubble = require(script.Parent:WaitForChild("Rubble"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local ShopPanel = require(script.Parent:WaitForChild("ShopPanel"))
local SkillFx = require(script.Parent:WaitForChild("SkillFx"))
local SkillPanel = require(script.Parent:WaitForChild("SkillPanel"))
local Spree = require(script.Parent:WaitForChild("Spree"))
local StageView = require(script.Parent:WaitForChild("StageView"))
local StormFx = require(script.Parent:WaitForChild("StormFx"))
local Together = require(script.Parent:WaitForChild("Together"))
local Trophy = require(script.Parent:WaitForChild("Trophy"))

local Main = {}

local BLOCKED_TOAST_SECONDS = 4 -- "튕김" 안내를 다시 띄우기까지의 간격
local GOLDEN_TOAST_SECONDS = 4 -- 황금 보스 소식을 다시 띄우기까지의 간격
local TWIN_SECONDS = 1.35 -- 황금 쌍둥이의 연출 길이(SkillFx.goldTwin). 겹쳐 틀지 않는다
local TOPPLE_SECONDS = 2.5 -- "옆 성까지 와르르"를 다시 보이기까지의 간격. 그사이의 것은 셈만 하고 조용히 지나간다
local ARRIVED = 12 -- 시작하는 자리에서 이 안이면 그 성 앞에 온 것이다(스터드)
local MAX_WAIT = 1.5 -- 화살이 닿기를 기다리는 한도(초)
local lastBlockedToast = -100
local lastGoldenToast = -100
local lastTwin = -100
local lastTopple = -100

-- 서버의 소식은 내 화살이 닿기 전에 올 수 있다. 온 차례대로 줄을 세우고, 화살이 닿을 때 하나씩 푼다.
-- 전체 상태(Sync)와 전리품도 같은 줄에 선다. 그래야 부서지는 모습보다 먼저 결과가 보이는 일이 없다.
type News = { at: number, run: () -> () }
local queue: { News } = {}
local finaleEnds = 0 -- 떨어지고 있는 큰 한 방이 닿는 때

local function enqueue(at: number, run: () -> ())
	table.insert(queue, { at = math.min(at, os.clock() + MAX_WAIT), run = run })
end

local function drain()
	local now = os.clock()
	while queue[1] and queue[1].at <= now do
		local news = table.remove(queue, 1) :: News
		news.run()
	end
end

-- 결과 하나를 화면에 보여 준다.
local function showHit(result: Types.ShotResult, point: Vector3)
	local stage = result.stage
	local def = Formulas.stageDef(stage)
	local news = ClientState.applyHit(result)
	local field = result.field
	if field then
		FieldView.onHit(result, point)
		FieldHud.onHit(result)
	else
		StageView.onHit(result, point)
	end

	local state = ClientState.get()
	local skin = Look.tail()

	if result.kind == Rules.KIND_BLOCKED then
		ArrowFx.showHit(point, 0, false, true, skin)
		Sfx.play("blocked")
		local now = os.clock()
		if now - lastBlockedToast > BLOCKED_TOAST_SECONDS then
			lastBlockedToast = now
			Hud.toast(
				string.format("화살이 튕겨 나갑니다. %s 이상이 필요합니다", Formulas.arrowDef(stage).name),
				Theme.Ui.bad
			)
		end
		return
	end

	ArrowFx.showHit(point, result.damage, result.crit, false, skin, result.finale)
	if result.finale then
		Sfx.play("finale")
		RareFx.finale(point)
		SkillFx.finale(point, result.again == true)
		LookShow.finale(point)
	else
		Sfx.hit(if state then state.profile.equipped else 1, result.crit)
	end
	if result.daily then
		Hud.gain(result.daily, Formulas.arrowDef(stage).matName, 0) -- 오늘의 일 하나를 끝냈다
	end
	if result.gold > 0 and not field then
		Hud.gain(result.gold, Formulas.arrowDef(stage).matName, 0)
		if result.cells == 0 then
			ArrowFx.burst(point, Theme.Gold, 8) -- 조각은 안 떨어졌어도 금화가 튄다
		end
	end
	if result.flag and not field then
		if result.kind == Rules.KIND_GATE then
			Sfx.play("gateBreak")
			local faster = if state then Pace.gateText(state.profile) else nil
			Hud.banner(def.gateName .. " 돌파!", faster or (def.bossName .. " 등장"), Theme.Ui.accent, Banner.GATE)
		elseif not StageView.fallen(stage) then
			Sfx.play("bossDown")
		end
	end
	if result.rampage then
		LeapFx.fall(result.rampage, point)
	end
	local now = os.clock()
	if result.topple and now - lastTopple >= TOPPLE_SECONDS then
		lastTopple = now
		local side = if math.random() < 0.5 then -1 else 1
		Rubble.topple(Layout.slot(stage), side)
		SkillFx.domino(stage, side)
		ArrowFx.shake(0.5)
		ArrowFx.number(point + Vector3.new(0, 7, 0), "옆 성까지 와르르!", Theme.Ui.accent, true)
		Sfx.play("domino")
	end
	if result.chain then
		StormFx.chain()
	end
	if news.stormBegan then
		StormFx.began()
	end
	-- 황금 쌍둥이의 그림은 글을 모으는 간격에 걸리지 않는다(황금 보스는 4초 안에 쓰러지기 쉽다).
	-- 여러 단계를 뛰는 동안에는 글만 낸다. 그 박자와 고요를 덮지 않는다.
	if news.goldenAgain and now - lastTwin >= TWIN_SECONDS and not LootFx.leaping() then
		lastTwin = now
		Sfx.play("golden", 1.3)
		SkillFx.goldTwin(stage)
	end
	if (news.goldenCame or news.goldenFled) and now - lastGoldenToast < GOLDEN_TOAST_SECONDS then
		return -- 한 발에 한 마리씩 쓰러질 때는 소식도 모은다
	end
	if news.goldenAgain then
		lastGoldenToast = now
		Hud.toast("황금 보스가 또 나왔습니다!", Theme.Gold)
	elseif news.goldenCame then
		lastGoldenToast = now
		Sfx.play("golden")
		Hud.toast(
			if FieldInfo.here() == "castle" and FireControl.zone() == Layout.slot(stage)
				then string.format("황금 보스가 나왔습니다! %d초 안에 잡으세요", Config.Golden.seconds)
				else string.format("떠나온 %d번 성에 황금 보스가 기다리고 있습니다", stage),
			Theme.Gold
		)
	elseif news.goldenFled then
		lastGoldenToast = now
		Sfx.play("goldenFled")
		if Hud.hushLeft() <= 0 then
			Hud.toast("황금 보스가 달아났습니다", Theme.Ui.textDim)
		end
	end
end

local function onHit(result: Types.ShotResult)
	if not Formulas.findStage(result.stage) then
		return
	end
	local now = os.clock()
	local shot = FireControl.shot(result.shotId)
	local place: Types.Place = if result.field then result.field.place else "castle"
	local point = if shot
		then shot.point
		elseif place ~= "castle" then FieldView.aimPoint(place, 0.5)
		else StageView.aimPoint(result.stage, 0.5)
	local at = if shot then shot.at else now
	if result.finale then
		-- 큰 한 방이 닿은 결과. 떨어지는 그림이 끝나는 때에 맞춘다.
		at = finaleEnds
		local from = FireControl.muzzle()
		local state = ClientState.get()
		if result.again then
			-- 쌍둥이 한 방: 첫째가 닿는 때에 맞춰 둘째가 떨어지기 시작한다.
			finaleEnds = math.max(at, now) + Config.Storm.finaleDelay
			if from and state then
				ArrowFx.finale(
					from,
					point,
					state.profile.equipped,
					Look.tail(),
					if result.field then nil else result.stage,
					finaleEnds - now,
					place
				)
			end
		end
	elseif result.incoming then
		-- 큰 한 방은 서버가 정한 뒤에야 알 수 있으므로 여기서 떨어뜨리기 시작한다. 닿은 결과는 서버가 그때 따로 보낸다.
		-- 그동안 보통 화살의 결과는 막히지 않는다.
		local from = FireControl.muzzle()
		local state = ClientState.get()
		finaleEnds = math.max(at, now) + Config.Storm.finaleDelay
		if from and state then
			ArrowFx.finale(
				from,
				point,
				state.profile.equipped,
				Look.tail(),
				if result.field then nil else result.stage,
				finaleEnds - now,
				place
			)
		end
	end
	enqueue(at, function()
		showHit(result, point)
	end)
end

-- 환생 연출: 쏘기와 글자를 치우고 StageView 에 맡긴다. 끝나거나 건너뛰면 별을 쓰는 창을 연다.
-- 소식은 서버가 나를 옮긴 것보다 먼저 보일 수 있으므로, 몸이 새 판의 성 앞에 온 뒤에 시작한다.
local REBIRTH_WAIT = 1 -- 그래도 오지 않으면 이만큼만 기다린다(초)
local rebirthAt: { untilTime: number, x: number, z: number, run: () -> () }? = nil

local function startRebirth(state: Types.PublicState, top: number, stars: number)
	RebirthPanel.showTitle(state.profile.rebirths, stars)
	StageView.rebirth(function()
		RebirthPanel.hideTitle()
		Hud.setHidden(false)
		Hud.hush()
		FireControl.setPaused(false)
		if state.profile.stars > 0 then
			RebirthPanel.open()
		end
	end, top)
end

local function playRebirth(state: Types.PublicState, top: number, stars: number)
	FireControl.setPaused(true)
	Hud.setHidden(true)
	local x, z = Layout.startPoint(Profile.bestOwned(state.profile))
	rebirthAt = {
		untilTime = os.clock() + REBIRTH_WAIT,
		x = x,
		z = z,
		run = function()
			startRebirth(state, top, stars)
		end,
	}
end

-- 새 화살과 빛의 단계가 함께 오르면 빛을 조금 미룬다. 큰 순간이 둘이 된다.
local LIGHT_WAIT = 1.6
local lightTurn = 0
local lightWaits = 0 -- 미뤄 둔 빛이 오를 때
local function raiseLight(level: number, wait: number)
	lightTurn += 1
	local mine = lightTurn
	local function run()
		if mine == lightTurn then
			Aura.levelUp(level)
			Hud.lightUp(level) -- 큰 글씨 대신 화살 카드에 적는다
		end
	end
	if wait > 0 then
		lightWaits = os.clock() + wait
		task.delay(wait, run)
	else
		run()
	end
end

-- 서버가 보낸 상태 전체를 받아들인다.
local function onSync(state: Types.PublicState)
	local before = ClientState.get()
	StageView.setSlotStage(Config.TIERS, state.session.deep)
	ClientState.set(state)
	FieldView.set("wagon", state.session.fields.wagon)
	FieldView.set("rock", state.session.fields.rock)
	if state.session.rushEnd > (if before then before.session.rushEnd else 0) then
		FieldView.rush(state.session.rushEnd)
	end
	FieldHud.onSync(state)
	CodexPanel.onSync(before, state)
	DailyPanel.onSync(before, state)
	GiantHud.onSync(before, state)
	if not before then
		FireControl.setAuto(state.profile.autoFire) -- 저장해 둔 설정은 처음 한 번만 읽는다
	end

	local level = Formulas.lightLevel(state.profile.peak)
	if before and level > Formulas.lightLevel(before.profile.peak) then
		raiseLight(level, if Profile.bestOwned(state.profile) > Profile.bestOwned(before.profile) then LIGHT_WAIT else 0)
	elseif os.clock() >= lightWaits then
		Aura.set(level)
	end
	if before then
		Spree.check(before.profile, state.profile)
	end
	if before and state.profile.rebirths > before.profile.rebirths then
		Look.stop()
		lightTurn += 1 -- 미뤄 둔 빛은 버린다. 단계만 맞춘다
		lightWaits = 0
		Aura.set(level)
		Banner.clear()
		FieldHud.clear()
		LeapFx.clear()
		SkillFx.clear()
		StormFx.clear()
		LootFx.clear()
		Trophy.clear()
		RareFx.clear()
		CodexPanel.clear()
		playRebirth(state, Profile.bestOwned(before.profile), state.profile.stars - before.profile.stars)
	end
end

-- 서버가 나를 성 앞에 세워 주면 시점도 성 쪽으로 돌린다(카메라는 이 방향을 이어받는다).
local seenStarts = 0
local lastPlace: Types.Place = "castle"
local function followStart()
	local player = Players.LocalPlayer
	local starts = player:GetAttribute("ArrowStart")
	if type(starts) ~= "number" or starts == seenStarts then
		return
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local camera = Workspace.CurrentCamera
	if not root or not root:IsA("BasePart") or not camera then
		return
	end
	seenStarts = starts
	local place: Types.Place = Layout.placeOf(root.Position.X, root.Position.Z)
	if place ~= lastPlace then
		lastPlace = place
		FieldView.travel(place)
	end
	camera.CFrame = Layout.startView(root.Position)
end

-- 몸이 새 판의 성 앞에 왔으면 카메라를 그 뒤에 세우고 환생 연출을 시작한다.
local function stepRebirth()
	local waiting = rebirthAt
	if not waiting then
		return
	end
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local here = if root and root:IsA("BasePart") then root.Position else nil
	local arrived = here ~= nil and math.abs(here.X - waiting.x) < ARRIVED and math.abs(here.Z - waiting.z) < ARRIVED
	if not arrived and os.clock() < waiting.untilTime then
		return
	end
	rebirthAt = nil
	local camera = Workspace.CurrentCamera
	if here and camera then
		camera.CFrame = Layout.startView(here)
	end
	waiting.run()
end

function Main.start()
	InputMode.start()
	ClientState.start()
	Hud.start()
	Panels.start(Hud.root())
	RebirthPanel.start(Hud.gui(), StageView.skipRebirth)
	Hud.setHandlers(Panels.toggleUpgrade, Panels.toggleSkins, RebirthPanel.toggle)
	Panels.changed:Connect(Hud.setPanelOpen)
	FieldHud.start()
	CodexPanel.start()
	DailyPanel.start()
	GiantHud.start()
	StageView.start()
	FieldView.start()
	ArrowFx.start()
	GiantView.start()
	Aura.start()
	StormFx.start()
	BowPose.start()
	Gear.start()
	RareFx.start()
	LookShow.start()
	SkillFx.start()
	LeapFx.start()
	LevelFx.start()
	SkillPanel.start()
	ShopPanel.start()
	FireControl.start()
	FirstHand.start()
	Together.start()
	FireControl.bindButton(Hud.fireButton())

	Net.Sync.OnClientEvent:Connect(function(state: Types.PublicState)
		enqueue(0, function()
			onSync(state)
		end)
	end)
	Net.Hit.OnClientEvent:Connect(onHit)
	Net.Giant.OnClientEvent:Connect(GiantHud.onNews)
	Net.Loot.OnClientEvent:Connect(function(loot: Types.Loot)
		enqueue(0, function()
			LootFx.add(loot)
			FieldHud.onBoss(loot.arrow > 0)
			if loot.rare > 0 then
				RareFx.show(loot.rare, loot.rareBody, Vector3.new(Layout.bossFeet(loot.stage)))
			end
		end)
	end)
	StageView.broke:Connect(function(kind: string)
		if kind == "collapse" then
			Sfx.play("collapse")
		else
			Sfx.breaking()
		end
	end)
	FieldView.broke:Connect(function(kind: string)
		if kind == "rock" then
			Sfx.play("collapse")
		elseif kind == "train" then
			Sfx.play("collapse", 0.9)
			Sfx.play("golden")
		elseif kind == "wagon" then
			Sfx.play("bossDown")
			Sfx.play("loot")
		else
			Sfx.breaking()
		end
	end)
	RunService.Heartbeat:Connect(function()
		drain()
		LootFx.flush(false)
		followStart()
		stepRebirth()
	end)
	Net.Notice.OnClientEvent:Connect(function(text: string)
		Hud.toast(text, Theme.Ui.accent)
	end)

	-- 활은 늘 들고 있으므로 도구 칸(배낭) 화면은 끈다. 화면이 준비되기 전에는 실패할 수 있어 몇 번 다시 해 본다.
	task.spawn(function()
		for _ = 1, 10 do
			local ok = pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
			end)
			if ok then
				break
			end
			task.wait(0.5)
		end
	end)

	-- 준비됐다고 알린다. 상태가 올 때까지 몇 번 다시 알린다(서버가 아직 준비 중일 수 있다).
	task.spawn(function()
		for _ = 1, 20 do
			if ClientState.get() then
				return
			end
			Net.Ready:FireServer()
			task.wait(2)
		end
	end)
end

return Main
