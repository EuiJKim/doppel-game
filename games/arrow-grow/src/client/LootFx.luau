--!strict
-- 보스가 쓰러졌을 때: 조각들이 튀어나와 내게 날아오고, 얻은 것을 알려 준다.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Layout = require(Shared:WaitForChild("Layout"))
local Pace = require(Shared:WaitForChild("Pace"))
local Profile = require(Shared:WaitForChild("Profile"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Banner = require(script.Parent:WaitForChild("Banner"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local LeapFx = require(script.Parent:WaitForChild("LeapFx"))
local Lens = require(script.Parent:WaitForChild("Lens"))
local Prize = require(script.Parent:WaitForChild("Prize"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local SkillFx = require(script.Parent:WaitForChild("SkillFx"))
local StageView = require(script.Parent:WaitForChild("StageView"))
local Trophy = require(script.Parent:WaitForChild("Trophy"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local LootFx = {}

local leapEnds = 0
local CHEST_AFTER = 0.5 -- 뛰기와 함께 온 보물 비는 뛰기가 끝나고 이만큼 뒤에 떨어진다(초)
local turn = 0 -- 바뀌면 걸어 둔 보물 비를 버린다

local BURST_SECONDS = 0.28
local FLY_SECONDS = 0.38
local PIECES = 40 -- 한꺼번에 날아다니는 조각의 한도
local GOLDEN_BANNER_GAP = 4 -- 황금 보스를 연달아 잡을 때 큰 글씨를 다시 띄우기까지의 시간(초)

local NEAR = 5 -- 천장까지 이만큼 남으면 쓰러뜨릴 때마다 음이 오른다
local NEAR_NOTES = { 1, 1.12, 1.26, 1.33, 1.5 }
local RAIN_COINS, RAIN_WAVES = 8, 3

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

-- 여러 단계를 뚫고 오르는 중인가. 레벨업의 축하는 그 뒤에 이어진다(둘 다 머리 위라 겹치면 둘 다 안 보인다).
function LootFx.leaping(): boolean
	return os.clock() < leapEnds
end

-- 보상을 보여 준다. 화살, 꼬리, 황금 보스는 바로 보이고, 보통 보상은 정한 간격으로 모아서 보인다
-- (세지면 1초에 여러 마리가 쓰러진다).
function LootFx.add(loot: Types.Loot)
	Prize.jolt(loot.stage)
	if loot.arrow > 0 or loot.skin ~= "" or loot.golden or loot.rain or loot.nextStage > 0 then
		LootFx.flush(true)
		LootFx.play(loot)
		return
	end
	local sum = waiting
	if sum and sum.stage == loot.stage then
		sum.gold += loot.gold
		sum.mats += loot.mats
		sum.kills = loot.kills
		sum.pity = loot.pity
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

-- 조각과 금화가 세 번에 나눠 쏟아진다.
local function pour(from: Vector3, color: Color3)
	for wave = 1, RAIN_WAVES do
		task.delay((wave - 1) * 0.3, function()
			for index = 1, RAIN_COINS do
				flyPiece(from + Vector3.new(math.random(-50, 50) / 10, 6, 0), if index % 2 == 0 then Theme.Gold else color, 1.1)
			end
		end)
	end
end

-- 조각 비: 골드와 재료가 쏟아진다.
local function rain(loot: Types.Loot, from: Vector3)
	pour(from, Theme.Mats[loot.matTier] or Ui.arrowColor(loot.matTier))
	for index, ratio in { 2, 1.5, 1.26, 1, 1.26, 1.5, 2 } do
		task.delay((index - 1) * 0.1, function()
			Sfx.note(ratio, 0.45)
		end)
	end
	Hud.banner(
		"조각 비!",
		string.format("골드 +%s · %s +%d", Formulas.formatNumber(loot.gold), Formulas.arrowDef(loot.matTier).matName, loot.mats),
		Theme.Gold,
		Banner.PRIZE
	)
end

-- 미뤄 둔 것을 버린다(환생 연출을 시작할 때).
function LootFx.clear()
	turn += 1
	leapEnds = 0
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

	local left = loot.pityMax - loot.pity
	if loot.arrow == 0 and loot.pityMax > 0 and left >= 1 and left <= NEAR then
		Sfx.note(NEAR_NOTES[NEAR - left + 1], 0.5)
	end

	Hud.gain(loot.gold, Formulas.arrowDef(loot.matTier).matName, loot.mats)

	if loot.chest > 0 then
		-- 보물 비: 새 화살과 함께 보물 상자가 떨어져 금화를 뿜는다.
		-- 뛰었으면 그 박자와 고요를 덮지 않게 뒤로 미룬다. 골드는 이미 받았다.
		local mine = turn
		local function drop()
			if mine == turn then
				SkillFx.treasure(loot.stage)
				Hud.toast("보물 비! 골드 +" .. Formulas.formatNumber(loot.chest), Theme.Gold)
			end
		end
		if loot.leap > 1 then
			task.delay(LeapFx.SECONDS + CHEST_AFTER, drop)
		else
			drop()
		end
	end
	local hung = if loot.arrow > 0 then Prize.take(loot.stage) else nil -- 성벽에 매달려 있었으면 거기서 날아온다
	if loot.leap > 1 then
		StageView.collapse(loot.stage)
		LeapFx.play(loot, hung or from)
		leapEnds = os.clock() + LeapFx.SECONDS
	elseif loot.arrow == 0 and loot.nextStage > 0 then
		StageView.collapse(loot.stage) -- 뛰어넘은 성이 무너지고 그다음 성이 선다
		Sfx.play("loot")
		return
	elseif loot.arrow > 0 then
		StageView.collapse(loot.stage) -- 새 화살을 얻은 순간 그 성이 통째로 무너진다
		local arrow = Formulas.arrowDef(loot.arrow)
		Trophy.show(loot.arrow, hung or from, Ui.arrowColor(loot.arrow), nil, if hung then Prize.scale(loot.stage) else nil)
		local state = ClientState.get()
		if loot.stage > 1 or (state and state.profile.rebirths > 0) then
			Lens.pull() -- 처음 온 사람의 첫 성에서는 물러나지 않는다. 고래와 무너짐만 본다
		end
		local pace = if state then Pace.arrowText(state.profile, loot.arrow) else nil
		Hud.banner(
			string.format("%d. %s!", loot.arrow, arrow.name),
			if pace
				then pace
				elseif loot.nextStage > 0 then "새 성이 섰습니다"
				else string.format("%d번 성문을 부술 수 있습니다", loot.arrow),
			Ui.arrowColor(loot.arrow):Lerp(Color3.new(1, 1, 1), 0.3),
			Banner.ARROW
		)
		Sfx.fanfare(true)
	end
	if loot.skin ~= "" then
		local def = Profile.skinDef(loot.skin)
		local name = if def then def.name else "새"
		if loot.arrow > 0 then
			Hud.toast(name .. " 스킨도 얻었습니다!", Theme.Ui.accent)
			return
		end
		Hud.banner(
			name .. " 스킨 획득!",
			(if InputMode.get() == "touch" then "강화 창의 스킨·설정" else "스킨 버튼" .. Hud.keyHint("K"))
				.. "에서 바꿀 수 있습니다",
			Theme.Ui.accent,
			Banner.GOLDEN
		)
		Sfx.fanfare()
	elseif loot.arrow > 0 then
		return
	elseif loot.golden and os.clock() - goldenAt >= GOLDEN_BANNER_GAP then
		goldenAt = os.clock()
		Hud.banner(
			"황금 보스 격파!",
			string.format("골드 %d배 · 재료 +%d", Config.Golden.goldScale, Config.Golden.matBonus),
			Theme.Gold,
			Banner.GOLDEN
		)
		Sfx.fanfare()
	elseif loot.rain then
		rain(loot, from)
	elseif StageView.fallen(loot.stage) then
		return -- 이긴 자리는 잠깐 조용하다
	else
		Sfx.play("loot")
	end
end

return LootFx
