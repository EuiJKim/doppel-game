--!strict
-- 클라이언트 시작점. 화면과 조작을 켜고, 서버가 보내는 소식을 각 모듈에 나눠 준다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Rules = require(Shared:WaitForChild("Rules"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local FireControl = require(script.Parent:WaitForChild("FireControl"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local LootFx = require(script.Parent:WaitForChild("LootFx"))
local Panels = require(script.Parent:WaitForChild("Panels"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local StageView = require(script.Parent:WaitForChild("StageView"))

local Main = {}

local BLOCKED_TOAST_SECONDS = 4 -- "튕김" 안내를 다시 띄우기까지의 간격
local lastBlockedToast = -100

local function onHit(shotId: number, stage: number, kind: number, damage: number, crit: boolean, hp: number, maxHp: number, flag: boolean)
	local def = Config.Stages[stage]
	if not def then
		return
	end
	ClientState.applyHit(stage, kind, hp, flag)
	StageView.onHit(stage, kind, hp, maxHp, flag)

	local state = ClientState.get()
	local skin = if state then state.profile.skin else "default"
	local point = FireControl.shotPoint(shotId) or StageView.aimPoint(stage, 0.5)

	if kind == Rules.KIND_BLOCKED then
		ArrowFx.showHit(point, 0, false, true, skin)
		Sfx.play("blocked")
		local now = os.clock()
		if now - lastBlockedToast > BLOCKED_TOAST_SECONDS then
			lastBlockedToast = now
			Hud.toast(string.format("화살이 튕겨 나갑니다. %s 이상이 필요합니다", Config.Arrows[stage].name), Theme.Ui.bad)
		end
		return
	end

	ArrowFx.showHit(point, damage, crit, false, skin)
	Sfx.play(if crit then "crit" else "hit")
	if flag then
		if kind == Rules.KIND_GATE then
			Sfx.play("gateBreak")
			Hud.banner(def.gateName .. " 돌파!", def.bossName .. " 등장", Theme.Ui.accent)
		else
			Sfx.play("bossDown")
		end
	end
end

function Main.start()
	InputMode.start()
	Hud.start()
	Panels.start(Hud.root())
	Hud.setHandlers(Panels.toggleUpgrade, Panels.toggleSkins)
	Panels.changed:Connect(Hud.setPanelOpen)
	StageView.start()
	ArrowFx.start()
	FireControl.start()
	FireControl.bindButton(Hud.fireButton())

	Net.Sync.OnClientEvent:Connect(function(state: Types.PublicState)
		ClientState.set(state)
	end)
	Net.Hit.OnClientEvent:Connect(onHit)
	Net.Loot.OnClientEvent:Connect(function(loot: Types.Loot)
		LootFx.play(loot)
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
