--!strict
-- 보스가 쓰러졌을 때: 조각들이 튀어나와 내게 날아오고, 얻은 것을 알려 준다.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Korean = require(Shared:WaitForChild("Korean"))
local Layout = require(Shared:WaitForChild("Layout"))
local Profile = require(Shared:WaitForChild("Profile"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local StageView = require(script.Parent:WaitForChild("StageView"))

local LootFx = {}

local BURST_SECONDS = 0.28
local FLY_SECONDS = 0.38

local function flyPiece(from: Vector3, color: Color3, size: number)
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

function LootFx.play(loot: Types.Loot)
	local stage = Config.Stages[loot.stage]
	if not stage then
		return
	end
	local x, y, z = Layout.bossFeet(loot.stage)
	local from = Vector3.new(x, y + stage.bossH * 0.5, z)

	for _ = 1, if loot.golden then 16 else 4 do
		flyPiece(from, Theme.Gold, 0.9)
	end
	for _ = 1, math.min(loot.mats, 6) do
		flyPiece(from, Theme.Mats[loot.matTier] or Theme.Gold, 1.1)
	end

	Hud.gain(loot.gold, Config.Arrows[loot.matTier].matName, loot.mats)

	if loot.arrow > 0 then
		StageView.collapse(loot.stage) -- 새 화살을 얻은 순간 그 성이 통째로 무너진다
		local arrow = Config.Arrows[loot.arrow]
		flyPiece(from, Theme.Arrows[loot.arrow].shaft, 2.4)
		Hud.banner(
			arrow.name .. " 획득!",
			string.format("%d번 성문을 부술 수 있습니다", loot.arrow),
			Theme.Arrows[loot.arrow].shaft:Lerp(Color3.new(1, 1, 1), 0.3)
		)
		Hud.toast(Korean.object(arrow.name) .. " 얻어 바로 장착했습니다", Theme.Ui.good)
		Sfx.fanfare()
	elseif loot.skin ~= "" then
		local def = Profile.skinDef(loot.skin)
		local name = if def then def.name else "새"
		Hud.banner(name .. " 스킨 획득!", "스킨 버튼" .. Hud.keyHint("K") .. "에서 바꿀 수 있습니다", Theme.Ui.accent)
		Sfx.fanfare()
	elseif loot.golden then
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
