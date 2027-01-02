--!strict
-- 강화를 산 순간: 얼마나 세졌는지 글자로 떠오르고, 산 수만큼 음이 오르고, 몸 둘레에 고리가 퍼지고, 다음 한 발이 굵다.

local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local Pulse = require(script.Parent:WaitForChild("Pulse"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local Spree = {}

local GAP = 1 -- 1초에 한 번까지
local RATIOS = { 1, 1.19, 1.41 }

local lastAt = -math.huge
local label: TextLabel? = nil

local function bought(profile: Types.Profile): number
	local sum = profile.speedLv + profile.critLv + profile.stormLv + profile.powerLv + profile.magnetLv + profile.tierEnh
	sum += profile.blastLv + profile.eyeLv + profile.finaleLv
	for _, level in profile.enh do
		sum += level
	end
	return sum
end

-- 산 뒤에 달라진 것 한 줄. 산 것이 없으면 nil.
function Spree.text(before: Types.Profile, after: Types.Profile): (string?, number)
	local count = bought(after) - bought(before)
	if count <= 0 or after.rebirths ~= before.rebirths or after.tier ~= before.tier then
		return nil, 0
	end
	-- 같은 화살로 견준다(새 화살을 얻은 때와 겹쳐도 산 것만 센다).
	local same = table.clone(after)
	same.equipped = before.equipped
	same.leapPower = before.leapPower
	same.skills = before.skills
	local gain = Formulas.dps(same) / math.max(1e-9, Formulas.dps(before)) - 1
	if gain >= 0.005 then
		return string.format("힘 +%d%%", math.max(1, math.floor(gain * 100 + 0.5))), count
	elseif after.magnetLv > before.magnetLv then
		return string.format("골드 +%d%%", math.floor((after.magnetLv - before.magnetLv) * Config.Magnet.perLevel * 100 + 0.5)), count
	elseif after.eyeLv > before.eyeLv then
		return string.format("재료·수정 +%d%%", math.floor((after.eyeLv - before.eyeLv) * Config.Eye.perLevel * 100 + 0.5)), count
	elseif after.finaleLv > before.finaleLv then
		return string.format("큰 한 방 +%.1f초", Formulas.finaleSeconds(after.finaleLv) - Formulas.finaleSeconds(before.finaleLv)),
			count
	elseif after.stormLv > before.stormLv then
		return string.format("폭풍 +%.1f초", Formulas.stormSeconds(after.stormLv) - Formulas.stormSeconds(before.stormLv)), count
	end
	return "강화!", count
end

-- 상태가 새로 올 때마다 부른다.
function Spree.check(before: Types.Profile, after: Types.Profile)
	local text, count = Spree.text(before, after)
	local now = os.clock()
	if not text or now - lastAt < GAP then
		return
	end
	lastAt = now
	for index = 1, math.min(count, #RATIOS) do
		task.delay((index - 1) * 0.07, function()
			Sfx.note(RATIOS[index], 0.5)
		end)
	end
	Pulse.ring(Theme.Ui.good, 3, 9, 0.35)
	ArrowFx.swell()

	if not label then
		label = Ui.label({
			Name = "BuyPop",
			AnchorPoint = Vector2.new(0.5, 1),
			Size = UDim2.fromOffset(190, 32),
			Font = Ui.FONT_BLACK,
			TextSize = 26,
			TextColor3 = Theme.Ui.good,
			ZIndex = 6,
			Parent = Hud.root(),
		})
	end
	local pop = label :: TextLabel
	local from = Hud.buyPopAt()
	pop.Text = text
	pop.Position = from
	pop.TextTransparency, pop.TextStrokeTransparency = 0, 0.3
	TweenService
		:Create(pop, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = from - UDim2.fromOffset(0, 24) })
		:Play()
	TweenService:Create(
		pop,
		TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.6),
		{ TextTransparency = 1, TextStrokeTransparency = 1 }
	):Play()
end

return Spree
