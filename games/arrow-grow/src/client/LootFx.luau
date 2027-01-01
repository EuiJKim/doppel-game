--!strict
-- 보스가 쓰러졌을 때: 조각들이 튀어나와 내게 날아오고, 얻은 것을 알려 준다.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Korean = require(Shared:WaitForChild("Korean"))
local Layout = require(Shared:WaitForChild("Layout"))
local Profile = require(Shared:WaitForChild("Profile"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local StageView = require(script.Parent:WaitForChild("StageView"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local LootFx = {}

local BURST_SECONDS = 0.28
local FLY_SECONDS = 0.38
local PIECES = 40 -- 한꺼번에 날아다니는 조각의 한도
local GOLDEN_BANNER_GAP = 4 -- 황금 보스를 연달아 잡을 때 큰 글씨를 다시 띄우기까지의 시간(초)

local waiting: Types.Loot? = nil -- 모으고 있는 보통 보상
local shownAt = -100 -- 보통 보상을 마지막으로 보인 때
local goldenAt = -100
local flying = 0 -- 지금 날아다니는 조각 수

local function flyPiece(from: Vector3, color: Color3, size: number)
	if flying >= PIECES then
		return
	end
	flying += 1
	task.delay(BURST_SECONDS + FLY_SECONDS, function()
		flying -= 1
	end)
	local piece = Instance.new("Part")
	piece.Name = "Loot"
	piece.Anchored = true
	piece.CanCollide = false
	piece.CanQuery = false
	piece.CanTouch = false
	piece.CastShadow = false
	piece.Size = Vector3.new(size, size, size)
	piece.Color = color
	piece.Material = Enum.Material.Neon
	piece.Position = from
	piece.Parent = ArrowFx.folder()

	local spread = Vector3.new(math.random(-60, 60) / 10, math.random(10, 70) / 10, math.random(10, 80) / 10)
	TweenService:Create(piece, TweenInfo.new(BURST_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = from + spread })
		:Play()

	task.delay(BURST_SECONDS, function()
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if piece.Parent and root and root:IsA("BasePart") then
			TweenService:Create(piece, TweenInfo.new(FLY_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = root.Position,
				Size = Vector3.new(0.2, 0.2, 0.2),
			}):Play()
		end
	end)
	Debris:AddItem(piece, BURST_SECONDS + FLY_SECONDS + 0.05)
end

-- 보상을 보여 준다. 화살, 꼬리, 황금 보스는 바로 보이고, 보통 보상은 정한 간격으로 모아서 보인다
-- (세지면 1초에 여러 마리가 쓰러진다).
function LootFx.add(loot: Types.Loot)
	if loot.arrow > 0 or loot.skin ~= "" or loot.golden then
		LootFx.flush(true)
		LootFx.play(loot)
		return
	end
	local sum = waiting
	if sum and sum.stage == loot.stage then
		sum.gold += loot.gold
		sum.mats += loot.mats
		sum.kills = loot.kills
	else
		LootFx.flush(true)
		waiting = table.clone(loot)
	end
	LootFx.flush(false)
end

-- 모아 둔 것을 때가 됐으면 보인다. now 면 바로.
function LootFx.flush(now: boolean)
	local sum = waiting
	if sum and (now or os.clock() - shownAt >= Config.BATCH_SECONDS) then
		waiting = nil
		shownAt = os.clock()
		LootFx.play(sum)
	end
end

function LootFx.play(loot: Types.Loot)
	local stage = Formulas.findStage(loot.stage)
	if not stage then
		return
	end
	local x, y, z = Layout.bossFeet(loot.stage)
	local from = Vector3.new(x, y + stage.bossH * 0.5, z)

	for _ = 1, if loot.golden then 16 else 4 do
		flyPiece(from, Theme.Gold, 0.9)
	end
	for _ = 1, math.min(loot.mats, 6) do
		flyPiece(from, Theme.Mats[loot.matTier] or Ui.arrowColor(loot.matTier), 1.1)
	end

	Hud.gain(loot.gold, Formulas.arrowDef(loot.matTier).matName, loot.mats)

	if loot.arrow > 0 then
		StageView.collapse(loot.stage) -- 새 화살을 얻은 순간 그 성이 통째로 무너진다
		local arrow = Formulas.arrowDef(loot.arrow)
		flyPiece(from, Ui.arrowColor(loot.arrow), 2.4)
		Hud.banner(
			string.format("%d. %s!", loot.arrow, arrow.name),
			if loot.nextStage > 0 then "새 성이 섰습니다" else string.format("%d번 성문을 부술 수 있습니다", loot.arrow),
			Ui.arrowColor(loot.arrow):Lerp(Color3.new(1, 1, 1), 0.3)
		)
		Hud.toast(Korean.object(arrow.name) .. " 얻어 바로 장착했습니다", Theme.Ui.good)
		Sfx.fanfare()
	end
	if loot.skin ~= "" then
		local def = Profile.skinDef(loot.skin)
		local name = if def then def.name else "새"
		if loot.arrow > 0 then
			Hud.toast(name .. " 스킨도 얻었습니다!", Theme.Ui.accent)
			return
		end
		Hud.banner(name .. " 스킨 획득!", "스킨 버튼" .. Hud.keyHint("K") .. "에서 바꿀 수 있습니다", Theme.Ui.accent)
		Sfx.fanfare()
	elseif loot.arrow > 0 then
		return
	elseif loot.golden and os.clock() - goldenAt >= GOLDEN_BANNER_GAP then
		goldenAt = os.clock()
		Hud.banner(
			"황금 보스 격파!",
			string.format("골드 %d배 · 재료 +%d", Config.Golden.goldScale, Config.Golden.matBonus),
			Theme.Gold
		)
		Sfx.fanfare()
	else
		Sfx.play("loot")
	end
end

return LootFx
