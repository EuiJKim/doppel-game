--!strict
-- 강화 창과 스킨 창. 버튼을 누르면 서버에 요청만 보내고, 결과는 서버가 보내 주는 상태로 다시 그린다.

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
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Prices = require(script.Parent:WaitForChild("Prices"))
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

local WIDTH = 640 -- 강화 창
local FINGER = 46 -- 손가락으로 누르는 단추의 실제 높이(픽셀). 44보다 작아지면 안 된다

-- 창마다 다시 놓는 법. 화면 크기나 조작 장치가 바뀌면 부른다. tall 은 손가락 단추의 높이(PC 면 nil), high 는 화면의 높이.
type Arrange = (tall: number?, high: number) -> ()
local arranges: { Arrange } = {}
local rowHeight = ROW_HEIGHT
local finger: number? = nil -- 지금 강화 창의 손가락 단추 높이(컴퓨터면 nil)
local visibleRows = VISIBLE_ROWS

local upgradePanel: Frame
local upgradeGold: TextLabel
local upgradeList: ScrollingFrame
local buyAllButton: TextButton
local toSkins: TextButton
local skinPanel: Frame
local skinList: ScrollingFrame
local calmButton: TextButton
local toShop: TextButton
local onShop: (() -> ())? = nil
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
			local now = Formulas.rate(profile)
			if not more then
				return string.format("1초에 %.2f발 (최고)", now)
			end
			return string.format(
				"1초에 %.2f발 → %.2f발",
				now,
				now * Formulas.attackSpeed(profile.speedLv + 1) / Formulas.attackSpeed(profile.speedLv)
			)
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
				"확률 %s → %s (맞으면 피해 %g배)",
				now,
				Formulas.formatPercent(Formulas.critChance(profile.critLv + 1)),
				Formulas.critPower(profile)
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
			local now = Formulas.stormLength(profile)
			if not more then
				return string.format("%.1f초 (최고)", now)
			end
			return string.format("%.1f초 → %.1f초", now, now + Config.Storm.perLevel)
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

-- 발사 단추는 창 위에 뜬다. 휴대전화에서는 창의 오른쪽 끝을 그 왼쪽에 두어, 창의 단추가 가리지 않게 한다.
local FIRE_GAP = 12
local function clearFire(window: Frame, limit: number, width: number)
	local anchor, size = window.AnchorPoint.X, window.Size.X.Offset
	local at = window.Position
	local right = width * at.X.Scale + at.X.Offset + size * (1 - anchor)
	local move = math.min(right - limit, right - size - 4) -- 왼쪽 끝은 화면 안에
	if move > 0 then
		window.Position = UDim2.new(at.X.Scale, at.X.Offset - move, at.Y.Scale, at.Y.Offset)
	end
end

-- 휴대전화에서 창이 쓸 수 있는 오른쪽 끝.
function Panels.limit(): number
	return Hud.fireLeft() - FIRE_GAP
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
	local heading = Ui.label({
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
	local pressSize = close.TextSize
	table.insert(arranges, function(tall: number?)
		heading.TextSize = if tall then math.max(22, Hud.touchText()) else 22
		heading.Position = UDim2.fromOffset(20, if tall then (tall + 12 - 30) / 2 else 10) -- 옆의 단추와 같은 높이
		close.TextSize = if tall then Hud.touchText() else pressSize
		close.Size = if tall then UDim2.fromOffset(tall, tall) else UDim2.fromOffset(34, 30)
		close.Position = if tall then UDim2.new(1, -6, 0, 6) else UDim2.new(1, -12, 0, 10)
	end)
	close.Activated:Connect(function()
		Sfx.play("click")
		setOpen(window, false)
		Panels.changed:Fire(Panels.isOpen())
	end)
	return window
end

-- 휴대전화의 줄: 글은 단추의 왼쪽을 다 쓴다. 단추가 없는 줄(아직 없는 화살)은 끝까지 쓴다.
local function stretchRow(row: Row, tall: number?)
	if not tall then
		return
	end
	local used = 24
	local buttons: { TextButton? } = { row.primary, row.secondary }
	for _, button in buttons do
		if button and button.Visible then
			used += button.Size.X.Offset + 10
		end
	end
	for _, label in { row.name, row.info, row.cost } do
		label.Size = UDim2.new(1, -24 - used, 0, label.Size.Y.Offset)
	end
end

-- 줄 하나를 지금의 손가락 크기에 맞춘다. 돌려주는 값은 줄의 높이.
-- 휴대전화에서는 이름, 내용, 값을 11픽셀보다 크게 세 줄로 적는다. 컴퓨터에서는 값이 오른쪽에 있다.
local function fitRow(row: Row, tall: number?): number
	local textSize = Hud.touchText()
	local line = textSize + 4
	local height = if tall then math.max(ROW_HEIGHT, tall + 6, line * 3 + 6) else ROW_HEIGHT
	local wide = if tall then math.max(84, tall) else 84
	local two = row.secondary ~= nil
	row.frame.Size = UDim2.new(1, -14, 0, height)
	row.name.Position = UDim2.fromOffset(24, (height - 44) / 2)
	row.info.Position = UDim2.fromOffset(24, (height - 44) / 2 + 23)
	local bar = row.frame:FindFirstChild("Bar")
	if bar and bar:IsA("Frame") then
		bar.Size = UDim2.fromOffset(6, height - 16)
	end
	row.primary.Size = UDim2.fromOffset(wide, tall or 36)
	row.primary.Position = UDim2.new(1, if two then -18 - wide else -12, 0.5, 0)
	local second = row.secondary
	if second then
		second.Size = UDim2.fromOffset(if tall then wide else 82, tall or 36)
	end
	row.cost.Position = UDim2.new(1, if two then -28 - wide * 2 else -24 - wide, 0, if two then (height - 44) / 2 else 0)
	row.cost.Size = if two then UDim2.fromOffset(174, 22) else UDim2.fromOffset(130, height)
	row.cost.AnchorPoint = Vector2.new(if tall then 0 else 1, 0)
	row.cost.TextXAlignment = if tall then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
	row.name.TextSize = if tall then textSize else 17
	row.info.TextSize = if tall then textSize else 14
	row.cost.TextSize = if tall then textSize else 14
	row.primary.TextSize = if tall then textSize else 16
	if second then
		second.TextSize = if tall then textSize else 16
	end
	row.name.Size = UDim2.fromOffset(if two then 200 else 250, 22)
	row.info.Size = UDim2.fromOffset(330, 20)
	if tall then
		for order, label in { row.name, row.info, row.cost } do
			label.Position = UDim2.fromOffset(24, (height - line * 3) / 2 + (order - 1) * line)
			label.Size = UDim2.fromOffset(330, line)
		end
		stretchRow(row, tall)
	end
	return height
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
		Name = "Bar",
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
	local wanted = upgradeList.AbsoluteSize.Y * ROWS / visibleRows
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

	-- 휴대전화에서는 화살 카드에 강화 단추만 두고, 스킨과 설정은 여기서 연다.
	toSkins = Ui.button({
		Name = "ToSkins",
		BackgroundColor3 = Theme.Ui.panelLight,
		TextColor3 = Theme.Ui.text,
		TextSize = 20,
		Text = "스킨·설정",
		Visible = false,
		Parent = upgradePanel,
	})
	Ui.corner(toSkins, 8)
	toSkins.Activated:Connect(function()
		Sfx.play("click")
		Panels.toggleSkins()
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
	skinPanel = makeWindow(parent, "SkinPanel", "스킨·설정", 560, 500)
	toShop = Ui.button({
		Name = "ToShop",
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = Theme.Ui.panelLight,
		TextColor3 = Theme.Ui.text,
		TextSize = 16,
		Text = "꾸미기 상점",
		Parent = skinPanel,
	})
	Ui.corner(toShop, 8)
	toShop.Activated:Connect(function()
		Sfx.play("click")
		if onShop then
			onShop()
		end
	end)
	skinList = Ui.apply(Instance.new("ScrollingFrame"), {
		Name = "List",
		Position = UDim2.fromOffset(14, 50),
		Size = UDim2.new(1, -28, 1, -90),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Ui.textDim,
		Active = true,
		Parent = skinPanel,
	})
	Ui.list(skinList, Enum.FillDirection.Vertical, 4)

	for order, def in Config.Skins do
		local frame = Ui.frame({
			Name = "Skin_" .. def.id,
			Size = UDim2.new(1, -14, 0, ROW_HEIGHT),
			BackgroundColor3 = Theme.Ui.panelLight,
			LayoutOrder = order,
			Parent = skinList,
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

	-- 번쩍임과 화면 흔들림을 끄는 단추. 기기에서 움직임 줄이기를 켠 사람은 누르지 않아도 줄어 있다.
	local setting = Ui.frame({
		Name = "Setting_Calm",
		Size = UDim2.new(1, -14, 0, ROW_HEIGHT),
		BackgroundColor3 = Theme.Ui.panelLight,
		LayoutOrder = #Config.Skins + 1,
		Parent = skinList,
	})
	Ui.corner(setting, 8)
	Ui.label({
		Position = UDim2.fromOffset(16, 7),
		Size = UDim2.fromOffset(330, 22),
		Font = Ui.FONT_BOLD,
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "번쩍임과 흔들림",
		Parent = setting,
	})
	Ui.label({
		Position = UDim2.fromOffset(16, 30),
		Size = UDim2.fromOffset(330, 20),
		TextSize = 14,
		TextColor3 = Theme.Ui.textDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "눈이 피곤하면 끄세요. 세기는 같습니다",
		Parent = setting,
	})
	calmButton = Ui.button({
		Name = "EffectsButton",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(110, 36),
		Text = "번쩍임 켬",
		Parent = setting,
	})
	Ui.corner(calmButton, 8)
	calmButton.Activated:Connect(function()
		Sfx.play("click")
		ClientState.setCalm(not ClientState.calm())
		Net.Action:FireServer("Calm", ClientState.calm()) -- 다음에 접속해도 그대로이게
	end)
	ClientState.calmChanged:Connect(function(calm: boolean)
		calmButton.Text = if calm then "번쩍임 끔" else "번쩍임 켬"
	end)

	table.insert(arranges, function(tall: number?, high: number)
		local height = if tall then math.max(ROW_HEIGHT, tall + 6) else ROW_HEIGHT
		local head = if tall then tall + 12 else 50
		local count = #Config.Skins + 1
		for _, item in skinList:GetChildren() do
			if item:IsA("Frame") then
				item.Size = UDim2.new(1, -14, 0, height)
				for _, button in item:GetChildren() do
					if button:IsA("TextButton") then
						button.Size = UDim2.fromOffset(if tall then 130 else 110, tall or 36)
					end
				end
			end
		end
		local rows = math.min(count, math.floor((high - head - 50) / (height + 4)))
		skinList.Position = UDim2.fromOffset(14, head)
		skinList.Size = UDim2.new(1, -28, 0, rows * (height + 4))
		skinList.CanvasSize = UDim2.fromOffset(0, count * (height + 4))
		toShop.Size = UDim2.fromOffset(140, tall or 30)
		toShop.Position = UDim2.new(1, if tall then -tall - 18 else -58, 0, if tall then 6 else 10)
		skinPanel.Size = UDim2.fromOffset(560, head + rows * (height + 4) + 40)
		skinPanel.Position = UDim2.fromScale(0.5, if tall then 0.5 else 0.47)
	end)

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
	upgradeGold.Text = (if finger then "골드 " else "가진 골드 ") .. Formulas.formatNumber(profile.gold)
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
					"%d번 성의 %s %s 떨어뜨립니다",
					tier - 1,
					Korean.subject(source.bossName),
					if tier == 2 and Rules.isFirst(profile)
						then "처음에는 꼭"
						else Formulas.formatPercent(Rules.arrowChance(profile, tier - 1)) .. " 확률로"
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
	for _, row in arrowRows do
		stretchRow(row, finger)
	end
	for _, row in goldRows do
		stretchRow(row, finger)
	end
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
		elseif state.waitSkins[def.id] then
			button.Text = "확인하는 중"
			Ui.setEnabled(button, false)
		elseif def.source == "pass" then
			button.Text = Prices.text(def.id)
			Ui.setEnabled(button, Prices.onSale(def.id))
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

-- 강화 창을 지금의 화면에 맞춘다.
local function arrangeUpgrade(tall: number?, high: number)
	local head = if tall then tall + 12 else 50
	finger = tall
	for _, row in arrowRows do
		rowHeight = fitRow(row, tall)
	end
	for _, row in goldRows do
		fitRow(row, tall)
	end
	local step = rowHeight + 4
	visibleRows = math.clamp(math.floor((high - head - 12) / step), 2, VISIBLE_ROWS)
	upgradePanel.Size = UDim2.fromOffset(if tall then math.min(760, Panels.limit() - 4) else WIDTH, head + visibleRows * step + 12)
	upgradePanel.Position = UDim2.fromScale(0.5, if tall then 0.5 else 0.47)
	upgradeList.Position = UDim2.fromOffset(14, head)
	upgradeList.Size = UDim2.new(1, -28, 0, visibleRows * step)
	upgradeList.CanvasSize = UDim2.fromOffset(0, ROWS * step)
	buyAllButton.Position = UDim2.fromOffset(96, if tall then 6 else 9)
	buyAllButton.Size = UDim2.fromOffset(if tall then 150 else 130, tall or 32)
	buyAllButton.TextSize = if tall then Hud.touchText() else 16
	toSkins.TextSize = if tall then Hud.touchText() else 20
	upgradeGold.TextSize = if tall then Hud.touchText() else 18
	toSkins.Visible = tall ~= nil
	toSkins.Position = UDim2.fromOffset(256, 6)
	toSkins.Size = UDim2.fromOffset(150, tall or 32)
	upgradeGold.Position = UDim2.new(1, if tall then -tall - 20 else -58, 0, if tall then (tall - 18) / 2 else 10)
	upgradeGold.Size = UDim2.fromOffset(if tall then 230 else 260, 30)
end

-- 모든 창을 지금의 화면 크기와 조작 장치에 맞춘다.
local function arrange(parent: Instance)
	local scale = parent:FindFirstChildOfClass("UIScale")
	local gui = parent:FindFirstAncestorOfClass("ScreenGui")
	local factor = if scale then scale.Scale else 1
	local high = if gui then gui.AbsoluteSize.Y / factor else 720
	local tall = if InputMode.get() == "touch" then math.max(48, math.ceil(FINGER / factor)) else nil
	for _, run in arranges do
		run(tall, high - 8)
	end
	if tall and gui then
		for _, window in windows do
			clearFire(window, Panels.limit(), gui.AbsoluteSize.X / factor)
		end
	end
end

-- 창을 만든 쪽이 자기 것을 놓는 법을 맡긴다. 바로 한 번 부르고, 화면이 바뀔 때마다 다시 부른다.
local home: Instance? = nil
function Panels.onArrange(run: Arrange)
	table.insert(arranges, run)
	if home then
		arrange(home)
	end
end

Panels.makeWindow = makeWindow
Panels.makeRow = makeRow
Panels.fitRow = fitRow

-- 상점은 ShopPanel 이 만든다. 스킨·설정 창의 단추가 그것을 연다.
function Panels.setShop(open: () -> ())
	onShop = open
end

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
	table.insert(arranges, arrangeUpgrade)
	home = parent
	arrange(parent)
	Hud.placed:Connect(function()
		arrange(parent) -- 점프 단추가 늦게 나타나면 발사 단추가 옮겨진다
	end)
	InputMode.changed:Connect(function()
		arrange(parent)
	end)
	local gui = parent:FindFirstAncestorOfClass("ScreenGui")
	if gui then
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			task.defer(arrange, parent) -- 배율이 먼저 바뀐 뒤에
		end)
	end

	ClientState.changed:Connect(refresh)
	local state = ClientState.get()
	if state then
		refresh(state)
	end
	Prices.changed:Connect(function()
		local now = ClientState.get()
		if now then
			refreshSkins(now)
		end
	end)
	Prices.ask()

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
