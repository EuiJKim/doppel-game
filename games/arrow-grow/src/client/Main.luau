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
local Profile = require(Shared:WaitForChild("Profile"))
local Rules = require(Shared:WaitForChild("Rules"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Aura = require(script.Parent:WaitForChild("Aura"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local CodexPanel = require(script.Parent:WaitForChild("CodexPanel"))
local DailyPanel = require(script.Parent:WaitForChild("DailyPanel"))
local FieldHud = require(script.Parent:WaitForChild("FieldHud"))
local FieldView = require(script.Parent:WaitForChild("FieldView"))
local FireControl = require(script.Parent:WaitForChild("FireControl"))
local GiantHud = require(script.Parent:WaitForChild("GiantHud"))
local GiantView = require(script.Parent:WaitForChild("GiantView"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local LootFx = require(script.Parent:WaitForChild("LootFx"))
local Panels = require(script.Parent:WaitForChild("Panels"))
local RareFx = require(script.Parent:WaitForChild("RareFx"))
local RebirthPanel = require(script.Parent:WaitForChild("RebirthPanel"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local StageView = require(script.Parent:WaitForChild("StageView"))

local Main = {}

local BLOCKED_TOAST_SECONDS = 4 -- "튕김" 안내를 다시 띄우기까지의 간격
local GOLDEN_TOAST_SECONDS = 4 -- 황금 보스 소식을 다시 띄우기까지의 간격
local MAX_WAIT = 1.5 -- 화살이 닿기를 기다리는 한도(초)
local lastBlockedToast = -100
local lastGoldenToast = -100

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
	local skin = if state then state.profile.skin else "default"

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

	ArrowFx.showHit(point, result.damage, result.crit, false, skin)
	if result.finale then
		Sfx.play("finale")
		RareFx.finale(point)
	else
		Sfx.play(if result.crit then "crit" else "hit")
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
			Hud.banner(def.gateName .. " 돌파!", def.bossName .. " 등장", Theme.Ui.accent)
		else
			Sfx.play("bossDown")
		end
	end
	if news.stormBegan then
		Sfx.play("stormStart")
	end
	local now = os.clock()
	if (news.goldenCame or news.goldenFled) and now - lastGoldenToast < GOLDEN_TOAST_SECONDS then
		return -- 한 발에 한 마리씩 쓰러질 때는 소식도 모은다
	end
	if news.goldenCame then
		lastGoldenToast = now
		Sfx.play("golden")
		Hud.toast(string.format("황금 보스가 나왔습니다! %d초 안에 잡으세요", Config.Golden.seconds), Theme.Gold)
	elseif news.goldenFled then
		lastGoldenToast = now
		Sfx.play("goldenFled")
		Hud.toast("황금 보스가 달아났습니다", Theme.Ui.textDim)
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
				state.profile.skin,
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
local function playRebirth(state: Types.PublicState, top: number, stars: number)
	FireControl.setPaused(true)
	Hud.setHidden(true)
	RareFx.clear()
	RebirthPanel.showTitle(state.profile.rebirths, stars)
	StageView.rebirth(function()
		RebirthPanel.hideTitle()
		Hud.setHidden(false)
		FireControl.setPaused(false)
		if state.profile.stars > 0 then
			RebirthPanel.open()
		end
	end, top)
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
		Aura.levelUp(level)
		Hud.banner(Config.Light[level].name, string.format("빛의 단계 %d", level), Theme.Ui.accent)
	else
		Aura.set(level)
	end
	if before and state.profile.rebirths > before.profile.rebirths then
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
	local focus = Vector3.new(root.Position.X, Layout.CAMERA_FOCUS, root.Position.Z)
	local place: Types.Place = Layout.placeOf(root.Position.X, root.Position.Z)
	local pitch = if place == "castle"
		then Layout.startPitch(Layout.zoneOf(root.Position.X, root.Position.Z) or 1)
		elseif place == "giant" then Layout.giantPitch()
		else Layout.fieldPitch(place)
	if place ~= lastPlace then
		lastPlace = place
		FieldView.travel(place)
	end
	local flat = Vector3.new(0, 0, -1)
	if place == "giant" then
		-- 옆자리에 선 사람도 거인의 가운데를 본다
		flat = Vector3.new(Layout.Giant.x - focus.X, 0, Layout.Giant.targetZ - focus.Z).Unit
	end
	local look = flat * math.cos(pitch) + Vector3.new(0, math.sin(pitch), 0)
	camera.CFrame = CFrame.lookAt(focus - look * Layout.CAMERA_ZOOM, focus)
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
	RareFx.start()
	FireControl.start()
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
