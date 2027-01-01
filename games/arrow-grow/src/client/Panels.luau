--!strict
-- 강화 창과 스킨 창. 버튼을 누르면 서버에 요청만 보내고, 결과는 서버가 보내 주는 상태로 다시 그린다.

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Korean = require(Shared:WaitForChild("Korean"))
local Net = require(Shared:WaitForChild("Net"))
local Profile = require(Shared:WaitForChild("Profile"))
local Rules = require(Shared:WaitForChild("Rules"))
local Signal = require(Shared:WaitForChild("Signal"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local FieldInfo = require(script.Parent:WaitForChild("FieldInfo"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local Panels = {}

-- 창이 열리거나 닫힐 때 알린다(값: 지금 열린 창이 있는지).
Panels.changed = Signal.new() :: Signal.Signal<boolean>

local ROW_HEIGHT = 58
local ROW_STEP = ROW_HEIGHT + 4
local VISIBLE_ROWS = 7 -- 강화 창에 한꺼번에 보이는 줄 수. 나머지는 굴려서 본다
local GOLD_REFRESH = 0.25 -- 쏘는 동안 골드가 바뀔 때 창을 다시 그리는 간격(초)

local DEEP = Config.TIERS + 1 -- 10번을 넘긴 지금 화살의 줄

type Row = {
	frame: Frame,
	name: TextLabel,
	info: TextLabel,
	cost: TextLabel,
	primary: TextButton,
	secondary: TextButton?,
}

local upgradePanel: Frame
local upgradeGold: TextLabel
local upgradeList: ScrollingFrame
local buyAllButton: TextButton
local skinPanel: Frame
local arrowRows: { Row } = {}
local goldRows: { [string]: Row } = {}
local windows: { Frame } = {}

-- 골드나 수정으로 올리는 줄. id 는 서버에 보내는 요청 이름이기도 하다.
type GoldRow = {
	id: string,
	color: Color3,
	cost: (Types.Profile) -> number?,
	title: (Types.Profile) -> string,
	info: (Types.Profile, boolean) -> string, -- 둘째 값: 더 올릴 수 있는가
	crystal: boolean?, -- 골드가 아니라 수정으로 산다
}
local GOLD_ROWS: { GoldRow } = {
	{
		id = "Speed",
		color = Theme.Ui.good,
		cost = function(profile)
			return Formulas.speedCost(profile.speedLv)
		end,
		title = function(profile)
			return string.format("공격 속도 Lv %d/%d", profile.speedLv, Config.Speed.maxLevel)
		end,
		info = function(profile, more)
			local now = Formulas.attackSpeed(profile.speedLv)
			if not more then
				return string.format("1초에 %.2f발 (최고)", now)
			end
			return string.format("1초에 %.2f발 → %.2f발", now, Formulas.attackSpeed(profile.speedLv + 1))
		end,
	},
	{
		id = "Crit",
		color = Theme.Ui.crit,
		cost = function(profile)
			return Formulas.critCost(profile.critLv)
		end,
		title = function(profile)
			return string.format("치명타 Lv %d/%d", profile.critLv, Config.Crit.maxLevel)
		end,
		info = function(profile, more)
			local now = Formulas.formatPercent(Formulas.critChance(profile.critLv))
			if not more then
				return string.format("확률 %s (최고)", now)
			end
			return string.format(
				"확률 %s → %s (맞으면 피해 %d배)",
				now,
				Formulas.formatPercent(Formulas.critChance(profile.critLv + 1)),
				Config.Crit.multiplier
			)
		end,
	},
	{
		id = "Power",
		color = Theme.Ui.hpBoss,
		cost = function(profile)
			return Formulas.powerCost(profile.powerLv)
		end,
		title = function(profile)
			return string.format("화살 힘 Lv %d", profile.powerLv)
		end,
		info = function()
			return string.format("모든 화살의 피해 +%d%%", math.floor((Config.Power.perLevel - 1) * 100 + 0.5))
		end,
	},
	{
		id = "Magnet",
		color = Theme.Gold,
		cost = function(profile)
			return Formulas.magnetCost(profile.magnetLv)
		end,
		title = function(profile)
			return string.format("골드 자석 Lv %d", profile.magnetLv)
		end,
		info = function(profile)
			local step = Config.Magnet.perLevel * 100
			return string.format("얻는 골드 +%d%% → +%d%%", profile.magnetLv * step + 0.5, (profile.magnetLv + 1) * step + 0.5)
		end,
	},
	{
		id = "Storm",
		color = Theme.Ui.accent,
		cost = function(profile)
			return Formulas.stormCost(profile.stormLv)
		end,
		title = function(profile)
			return string.format("폭풍 길이 Lv %d/%d", profile.stormLv, Config.Storm.maxLevel)
		end,
		info = function(profile, more)
			local now = Formulas.stormSeconds(profile.stormLv)
			if not more then
				return string.format("%.1f초 (최고)", now)
			end
			return string.format("%.1f초 → %.1f초", now, Formulas.stormSeconds(profile.stormLv + 1))
		end,
	},
	{
		id = "Blast",
		color = FieldInfo.CRYSTAL,
		crystal = true,
		cost = function(profile)
			return Formulas.blastCost(profile.blastLv)
		end,
		title = function(profile)
			return string.format("폭발 Lv %d", profile.blastLv)
		end,
		info = function(profile)
			local step = Config.Blast.perLevel * 100
			return string.format(
				"피해 +%d%% → +%d%% · 환생해도 남음",
				profile.blastLv * step + 0.5,
				(profile.blastLv + 1) * step + 0.5
			)
		end,
	},
	{
		id = "Eye",
		color = FieldInfo.CRYSTAL,
		crystal = true,
		cost = function(profile)
			return Formulas.eyeCost(profile.eyeLv)
		end,
		title = function(profile)
			return string.format("재료 눈썰미 Lv %d", profile.eyeLv)
		end,
		info = function(profile)
			local step = Config.Eye.perLevel * 100
			return string.format(
				"재료·수정 +%d%% → +%d%% · 환생해도 남음",
				profile.eyeLv * step + 0.5,
				(profile.eyeLv + 1) * step + 0.5
			)
		end,
	},
	{
		id = "Finale",
		color = FieldInfo.CRYSTAL,
		crystal = true,
		cost = function(profile)
			return Formulas.finaleCost(profile.finaleLv)
		end,
		title = function(profile)
			return string.format("큰 한 방 Lv %d/%d", profile.finaleLv, Config.Finale.maxLevel)
		end,
		info = function(profile, more)
			local now = Formulas.finaleSeconds(profile.finaleLv)
			if not more then
				return string.format("%.1f초만큼의 피해 (최고)", now)
			end
			return string.format(
				"%.1f초 → %.1f초만큼의 피해 · 환생해도 남음",
				now,
				Formulas.finaleSeconds(profile.finaleLv + 1)
			)
		end,
	},
}
local ROWS = Config.TIERS + 1 + #GOLD_ROWS -- 화살 열, 10번을 넘긴 지금 화살, 골드 줄
local skinButtons: { [string]: TextButton } = {}
local skinPrices: { [string]: number } = {} -- 로블록스에서 읽어 온 실제 판매 가격
local closeButtons: { [Frame]: TextButton } = {}

function Panels.isOpen(): boolean
	for _, window in windows do
		if window.Visible then
			return true
		end
	end
	return false
end

-- 창을 열거나 닫는다.
-- 열려 있는 동안에는 닫기 버튼을 Modal 로 둔다: 1인칭이나 시프트 고정에서는 마우스가 화면 가운데에
-- 묶여 있는데, 보이는 Modal 버튼이 있으면 로블록스가 마우스를 풀어 줘서 창의 버튼을 누를 수 있다.
local function setOpen(window: Frame, open: boolean)
	if open then
		for _, other in windows do
			if other ~= window and other.Visible then
				setOpen(other, false)
			end
		end
	end
	window.Visible = open
	local close = closeButtons[window]
	if close then
		close.Modal = open
	end
end

-- 창을 열거나 닫고 알린다. open 이 없으면 뒤집는다.
function Panels.show(window: Frame, open: boolean?)
	setOpen(window, if open == nil then not window.Visible else open)
	Panels.changed:Fire(Panels.isOpen())
end

local function makeWindow(parent: Instance, name: string, title: string, width: number, height: number): Frame
	local window = Ui.panel({
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.47),
		Size = UDim2.fromOffset(width, height),
		Visible = false,
		Active = true, -- 창 위를 눌렀을 때 화살이 나가지 않게 입력을 받아 둔다
		Parent = parent,
	})
	Ui.label({
		Name = "Title",
		Position = UDim2.fromOffset(20, 10),
		Size = UDim2.fromOffset(300, 30),
		Font = Ui.FONT_BLACK,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = title,
		Parent = window,
	})
	local close = Ui.button({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 10),
		Size = UDim2.fromOffset(34, 30),
		BackgroundColor3 = Theme.Ui.panelLight,
		TextColor3 = Theme.Ui.text,
		Text = "X",
		Parent = window,
	})
	Ui.corner(close, 6)
	closeButtons[window] = close
	table.insert(windows, window)
	close.Activated:Connect(function()
		Sfx.play("click")
		setOpen(window, false)
		Panels.changed:Fire(Panels.isOpen())
	end)
	return window
end

local function makeRow(parent: Instance, name: string, order: number, barColor: Color3, primaryText: string, withSecondary: boolean): Row
	local frame = Ui.frame({
		Name = name,
		Size = UDim2.new(1, -14, 0, ROW_HEIGHT), -- 오른쪽은 굴림 막대 자리
		BackgroundColor3 = Theme.Ui.panelLight,
		LayoutOrder = order,
		Parent = parent,
	})
	Ui.corner(frame, 8)
	local bar = Ui.frame({
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(6, ROW_HEIGHT - 16),
		BackgroundColor3 = barColor,
		Parent = frame,
	})
	Ui.corner(bar, 3)

	local title = Ui.label({
		Name = "Title",
		Position = UDim2.fromOffset(24, 7),
		Size = UDim2.fromOffset(if withSecondary then 200 else 250, 22),
		Font = Ui.FONT_BOLD,
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = frame,
	})
	local info = Ui.label({
		Name = "Info",
		Position = UDim2.fromOffset(24, 30),
		Size = UDim2.fromOffset(330, 20),
		TextSize = 14,
		TextColor3 = Theme.Ui.textDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = frame,
	})
	local cost = Ui.label({
		Name = "Cost",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, if withSecondary then -196 else -108, 0, if withSecondary then 7 else 0),
		-- 재료 이름이 길면("얼음 통나무 조각 12/20") 피해 글과 겹치므로 화살 줄에서는 이름과 같은 높이에 둔다.
		Size = if withSecondary then UDim2.fromOffset(174, 22) else UDim2.fromOffset(130, ROW_HEIGHT),
		Font = Ui.FONT_BOLD,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = frame,
	})
	local primary = Ui.button({
		Name = "Primary",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, if withSecondary then -100 else -12, 0.5, 0),
		Size = UDim2.fromOffset(84, 36),
		Text = primaryText,
		Parent = frame,
	})
	Ui.corner(primary, 8)

	local secondary: TextButton? = nil
	if withSecondary then
		local button = Ui.button({
			Name = "Secondary",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(82, 36),
			Text = "장착",
			Parent = frame,
		})
		Ui.corner(button, 8)
		secondary = button
	end

	return { frame = frame, name = title, info = info, cost = cost, primary = primary, secondary = secondary }
end

-- 화면 배율(UIScale)이 굴림 길이에 함께 걸리는지 엔진에서 확인하지 못했다.
-- 그래서 실제로 그려진 길이를 재서, 모자라면 마지막 줄까지 굴러가게 늘린다.
local function fitCanvas()
	local wanted = upgradeList.AbsoluteSize.Y * ROWS / VISIBLE_ROWS
	local drawn = upgradeList.AbsoluteCanvasSize.Y
	if wanted > 0 and drawn > 0 and drawn < wanted - 1 then
		upgradeList.CanvasSize = UDim2.fromOffset(0, math.ceil(upgradeList.CanvasSize.Y.Offset * wanted / drawn))
	end
end

-- 살 수 있는 것을 위로, 그다음 아직 못 사는 것, 맨 아래에 들고 있지 않은 화살.
-- 누르려던 줄이 손 밑에서 움직이지 않도록 창을 열 때만 다시 정한다.
local function orderRows()
	local state = ClientState.get()
	if not state then
		return
	end
	local profile = state.profile
	local held = math.min(profile.equipped, DEEP)
	for index, row in arrowRows do
		row.frame.LayoutOrder = if index ~= held then 200 + index elseif row.primary.Active then 1 else 101
	end
	for order, def in GOLD_ROWS do
		local row = goldRows[def.id]
		local can = row.primary.Visible and row.primary.Active
		row.frame.LayoutOrder = (if can then 1 else 101) + order
	end
	upgradeList.CanvasPosition = Vector2.new(0, 0)
	fitCanvas()
end

local function buildUpgradePanel(parent: Instance)
	upgradePanel = makeWindow(parent, "UpgradePanel", "강화", 640, 50 + VISIBLE_ROWS * ROW_STEP + 12)
	upgradeList = Ui.apply(Instance.new("ScrollingFrame"), {
		Name = "List",
		Position = UDim2.fromOffset(14, 50),
		Size = UDim2.new(1, -28, 0, VISIBLE_ROWS * ROW_STEP),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.fromOffset(0, ROWS * ROW_STEP),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Ui.textDim,
		Active = true,
		Parent = upgradePanel,
	})
	Ui.list(upgradeList, Enum.FillDirection.Vertical, ROW_STEP - ROW_HEIGHT)
	upgradeList:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitCanvas)
	-- 창이 열려 있는 동안에는 화면의 "가진 것" 표시가 가려지므로, 가진 골드를 창 머리에 보여 준다.
	-- (재료는 줄마다 "가진 수/드는 수"로 나온다.)
	upgradeGold = Ui.label({
		Name = "Gold",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -58, 0, 10),
		Size = UDim2.fromOffset(260, 30),
		Font = Ui.FONT_BOLD,
		TextSize = 18,
		TextColor3 = Theme.Gold,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		Parent = upgradePanel,
	})

	-- 환생한 뒤에는 1분에 몇십 번씩 사게 되므로 한 번에 사는 단추를 둔다(무료).
	buyAllButton = Ui.button({
		Name = "BuyAll",
		Position = UDim2.fromOffset(96, 9),
		Size = UDim2.fromOffset(130, 32),
		Text = "모두 사기",
		Parent = upgradePanel,
	})
	Ui.corner(buyAllButton, 8)
	buyAllButton.Activated:Connect(function()
		if buyAllButton.Active then
			Sfx.play("click")
			Net.Action:FireServer("BuyAll")
		end
	end)

	-- 줄의 화살 번호. 마지막 줄은 10번을 넘긴 지금 화살이라 번호가 바뀐다.
	local function numberOf(index: number): number
		local state = ClientState.get()
		return if index == DEEP and state then state.profile.tier else index
	end
	for tier = 1, DEEP do
		local color = if tier == DEEP then Theme.Ui.accent else Theme.Arrows[tier].shaft
		local row = makeRow(upgradeList, "Arrow" .. tier, 10 + tier, color, "강화", true)
		arrowRows[tier] = row
		row.primary.Activated:Connect(function()
			if row.primary.Active then
				Sfx.play("click")
				Net.Action:FireServer("Enhance", numberOf(tier))
			end
		end)
		local equip = row.secondary
		if equip then
			equip.Activated:Connect(function()
				if equip.Active then
					Sfx.play("click")
					Net.Action:FireServer("Equip", numberOf(tier))
				end
			end)
		end
	end

	for order, def in GOLD_ROWS do
		local row = makeRow(upgradeList, def.id, 1 + order, def.color, "올리기", false)
		goldRows[def.id] = row
		row.primary.Activated:Connect(function()
			if row.primary.Active then
				Sfx.play("click")
				Net.Action:FireServer(def.id)
			end
		end)
	end
end

local function buildSkinPanel(parent: Instance)
	skinPanel = makeWindow(parent, "SkinPanel", "스킨", 560, 50 + #Config.Skins * (ROW_HEIGHT + 4) + 40)

	for order, def in Config.Skins do
		local frame = Ui.frame({
			Name = "Skin_" .. def.id,
			Position = UDim2.fromOffset(14, 50 + (order - 1) * (ROW_HEIGHT + 4)),
			Size = UDim2.new(1, -28, 0, ROW_HEIGHT),
			BackgroundColor3 = Theme.Ui.panelLight,
			Parent = skinPanel,
		})
		Ui.corner(frame, 8)

		local swatch = Ui.frame({
			Position = UDim2.fromOffset(10, 11),
			Size = UDim2.fromOffset(64, 36),
			BackgroundColor3 = Color3.new(1, 1, 1),
			Parent = frame,
		})
		Ui.corner(swatch, 6)
		local gradient = Instance.new("UIGradient")
		gradient.Color = Theme.skin(def.id).trail
		gradient.Parent = swatch

		Ui.label({
			Position = UDim2.fromOffset(86, 7),
			Size = UDim2.fromOffset(260, 22),
			Font = Ui.FONT_BOLD,
			TextSize = 17,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = def.name,
			Parent = frame,
		})
		Ui.label({
			Position = UDim2.fromOffset(86, 30),
			Size = UDim2.fromOffset(300, 20),
			TextSize = 14,
			TextColor3 = Theme.Ui.textDim,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = def.desc,
			Parent = frame,
		})

		local button = Ui.button({
			Name = "Button",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(110, 36),
			Parent = frame,
		})
		Ui.corner(button, 8)
		skinButtons[def.id] = button
		button.Activated:Connect(function()
			if not button.Active then
				return
			end
			Sfx.play("click")
			local state = ClientState.get()
			if state and Rules.ownsSkin(state.profile, state.paidSkins, def.id) then
				Net.Action:FireServer("Skin", def.id)
			else
				Net.Action:FireServer("BuySkin", def.id)
			end
		end)
	end

	Ui.label({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 20, 1, -10),
		Size = UDim2.new(1, -40, 0, 22),
		TextSize = 13,
		TextColor3 = Theme.Ui.textDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "스킨은 화살의 꼬리 빛만 바꿉니다. 세기는 달라지지 않습니다.",
		Parent = skinPanel,
	})
end

local function refreshUpgrade(profile: Types.Profile)
	upgradeGold.Text = "가진 골드 " .. Formulas.formatNumber(profile.gold)
	local scale = Formulas.powerScale(profile)
	arrowRows[DEEP].frame.Visible = profile.tier > 0
	for index, row in arrowRows do
		local tier = if index == DEEP then math.max(DEEP, profile.tier) else index
		local def = Formulas.arrowDef(tier)
		local equip = row.secondary
		if Profile.owns(profile, tier) then
			local level = Formulas.enhOf(profile, tier)
			local mats = Formulas.matsOf(profile, tier)
			local cost = Formulas.enhanceCost(level)
			local damage = Formulas.arrowDamage(tier, level) * scale
			local name = if index == DEEP then string.format("%d. %s", tier, def.name) else def.name
			row.name.Text = if level > 0 then string.format("%s +%d", name, level) else name
			row.name.TextColor3 = Theme.Ui.text
			if cost then
				row.info.Text = string.format(
					"피해 %s → %s (×%d갈래)",
					Formulas.formatNumber(damage),
					Formulas.formatNumber(Formulas.arrowDamage(tier, level + 1) * scale),
					Formulas.forks(tier, false, profile.rebirths)
				)
				row.cost.Text = string.format("%s %s/%d", def.matName, Formulas.formatNumber(mats), cost)
				row.cost.TextColor3 = if mats >= cost then Theme.Ui.good else Theme.Ui.textDim
				row.primary.Text = "강화"
				Ui.setEnabled(row.primary, mats >= cost)
			else
				row.info.Text = string.format("피해 %s (최고 강화)", Formulas.formatNumber(damage))
				row.cost.Text = ""
				row.primary.Text = "최고"
				Ui.setEnabled(row.primary, false)
			end
			row.primary.Visible = true
			if equip then
				equip.Visible = true
				local equipped = profile.equipped == tier
				equip.Text = if equipped then "장착 중" else "장착"
				Ui.setEnabled(equip, not equipped, Theme.Ui.good)
			end
		else
			local source = Config.Stages[tier - 1]
			row.name.Text = def.name .. " (아직 없음)"
			row.name.TextColor3 = Theme.Ui.textDim
			row.info.Text = if source
				then string.format(
					"%d번 성의 %s %s 확률로 떨어뜨립니다",
					tier - 1,
					Korean.subject(source.bossName),
					Formulas.formatPercent(source.dropChance)
				)
				else ""
			row.cost.Text = ""
			row.primary.Visible = false
			if equip then
				equip.Visible = false
			end
		end
	end

	for _, def in GOLD_ROWS do
		local row = goldRows[def.id]
		local cost = def.cost(profile)
		local purse = if def.crystal then profile.crystals else profile.gold
		row.frame.Visible = not def.crystal or Rules.placeOpen(profile, "rock") -- 수정을 얻을 수 있을 때부터 보인다
		row.name.Text = def.title(profile)
		row.info.Text = def.info(profile, cost ~= nil)
		row.cost.Text = ""
		row.primary.Visible = true
		if def.id == "Storm" and not Rules.stormUnlocked(profile) then
			row.info.Text = string.format(
				"%d번 성문을 부수면 열립니다 (지금 %.1f초)",
				Config.Storm.unlockStage,
				Formulas.stormSeconds(profile.stormLv)
			)
			row.primary.Visible = false
		elseif cost then
			row.cost.Text = if def.crystal
				then string.format("수정 %s/%s", Formulas.formatNumber(purse), Formulas.formatNumber(cost))
				else "골드 " .. Formulas.formatNumber(cost)
			row.cost.TextColor3 = if purse >= cost then Theme.Ui.good else Theme.Ui.textDim
			row.primary.Text = "올리기"
			Ui.setEnabled(row.primary, purse >= cost)
		else
			row.primary.Text = "최고"
			Ui.setEnabled(row.primary, false)
		end
	end
	Ui.setEnabled(buyAllButton, Rules.canBuyAny(profile), Theme.Ui.good)
end

local function refreshSkins(state: Types.PublicState)
	for _, def in Config.Skins do
		local button = skinButtons[def.id]
		if state.profile.skin == def.id then
			button.Text = "사용 중"
			Ui.setEnabled(button, false)
		elseif Rules.ownsSkin(state.profile, state.paidSkins, def.id) then
			button.Text = "사용"
			Ui.setEnabled(button, true, Theme.Ui.good)
		elseif def.source == "pass" then
			if def.passId > 0 then
				button.Text = string.format("R$ %d", skinPrices[def.id] or def.price)
				Ui.setEnabled(button, true)
			else
				button.Text = "준비 중"
				Ui.setEnabled(button, false)
			end
		else
			button.Text = "보스 보상"
			Ui.setEnabled(button, false)
		end
	end
end

local function refresh(state: Types.PublicState)
	-- 닫힌 창은 그리지 않는다. 열 때 그린다.
	if upgradePanel.Visible then
		refreshUpgrade(state.profile)
	end
	if skinPanel.Visible then
		refreshSkins(state)
	end
end

-- 게임패스의 실제 가격을 읽어 와서 버튼에 쓴다. 읽기 전이나 읽지 못했을 때는 설정의 price 를 보여 준다.
local function fetchPrices()
	for _, def in Config.Skins do
		if def.source == "pass" and def.passId > 0 then
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfoAsync(def.passId, Enum.InfoType.GamePass)
				end)
				if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
					skinPrices[def.id] = info.PriceInRobux
					local state = ClientState.get()
					if state then
						refreshSkins(state)
					end
				end
			end)
		end
	end
end

Panels.makeWindow = makeWindow
Panels.makeRow = makeRow

function Panels.toggleUpgrade()
	local state = ClientState.get()
	if not upgradePanel.Visible then
		if state then
			refreshUpgrade(state.profile)
		end
		orderRows()
	end
	Panels.show(upgradePanel)
end

function Panels.toggleSkins()
	local state = ClientState.get()
	if not skinPanel.Visible and state then
		refreshSkins(state)
	end
	Panels.show(skinPanel)
end

function Panels.start(parent: Instance)
	buildUpgradePanel(parent)
	buildSkinPanel(parent)

	ClientState.changed:Connect(refresh)
	local state = ClientState.get()
	if state then
		refresh(state)
	end
	fetchPrices()

	-- 쏘는 동안 조각이 주는 골드는 전체 상태 없이 들어오므로, 창이 열려 있으면 가끔 다시 그린다.
	local elapsed = 0
	local shownGold = -1
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < GOLD_REFRESH or not upgradePanel.Visible then
			return
		end
		elapsed = 0
		local now = ClientState.get()
		if now and now.profile.gold ~= shownGold then
			shownGold = now.profile.gold
			refresh(now)
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or not (parent :: GuiObject).Visible then
			return -- 환생 연출 중에는 화면을 치워 두었으므로 창도 열지 않는다
		end
		if input.KeyCode == Enum.KeyCode.E then
			Panels.toggleUpgrade()
		elseif input.KeyCode == Enum.KeyCode.K then
			Panels.toggleSkins()
		end
	end)
end

return Panels
