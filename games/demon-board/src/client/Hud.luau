--!strict
-- 판 둘레의 표시: 골드·성 체력·습격, 탑 고르기 줄, "덤벼!" 단추와 남은 시간, 마왕의 얼굴과 선언,
-- 다음 습격 미리 보기, 탑 창(강화·판매), 카드 고르기, 결과 화면(기억 조각과 나무), 처음 안내, 알림.
-- 기준 화면은 1280×720 이고 Ui.scaledRoot 가 화면 크기에 맞춰 줄이거나 키운다.
-- 화면 GUI 는 로블록스 기본 여백(위쪽 단추 줄과 기기의 홈을 피한다)을 그대로 쓴다.
-- 넓은 배치: 판은 가운데, 마왕과 선언은 오른쪽 기둥, 골드·성·습격은 오른쪽 위 줄.
--   왼쪽 위는 채팅 창의 자리라 비워 둔다(3D 마왕이 그 뒤에 선다). 탑 창과 자리 목록은 왼쪽 기둥의 아래쪽.
-- 좁은 배치(휴대전화): 위쪽 줄이 없다. 골드·성·습격·덤벼 단추는 왼쪽 기둥, 탑 단추는 오른쪽 기둥에 세로로,
--   마왕의 말은 로블록스 단추 줄의 빈 곳(GuiService.TopbarInset)에 한 줄 띠로, 탑 창은 고른 칸의 반대쪽에 겹쳐 뜬다.
-- 접속자 목록은 Main 이 끈다.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Signal = require(Shared:WaitForChild("Signal"))
local Theme = require(Shared:WaitForChild("Theme"))
local SimFolder = Shared:WaitForChild("Sim")
local Cards = require(SimFolder:WaitForChild("Cards"))
local Data = require(SimFolder:WaitForChild("Data"))
local Grid = require(SimFolder:WaitForChild("Grid"))
local Meta = require(SimFolder:WaitForChild("Meta"))
local Mods = require(SimFolder:WaitForChild("Mods"))

local Client = script.Parent
local BoardView = require(Client:WaitForChild("BoardView"))
local ClientState = require(Client:WaitForChild("ClientState"))
local InputMode = require(Client:WaitForChild("InputMode"))
local Layout = require(Client:WaitForChild("Layout"))
local MosaicView = require(Client:WaitForChild("MosaicView"))
local Ui = require(Client:WaitForChild("Ui"))

local Hud = {}

-- 단추가 눌렸다: (이름, 값). 이름: "tower" 종류 / "ready" / "card" 몇째 / "upgrade" / "sell" / "close" / "again" / "tree" 칸id
-- / "confirm" / "cancel" / "buy" 꾸미기id / "equip" 꾸미기id
Hud.action = Signal.new() :: Signal.Signal<string, any>

local PHASE_TEXT: { [string]: string } = {
	raid = "습격 중",
	card = "강화 고르기",
	declare = "마왕이 판을 읽는다",
	prep = "준비",
	result = "결과",
}

local PORTRAITS = { calm = "DemonCalm", smirk = "DemonSmirk", angry = "DemonAngry", defeated = "DemonDefeated", flinch = "DemonFlinch" }
local COLUMN = 236

local gui: ScreenGui = nil :: any
local root: Frame = nil :: any
local refit: () -> () = nil :: any
local layoutNow: Layout.Result? = nil
-- 로블록스 단추 줄의 빈 곳에 놓는 띠(좁은 배치에서 마왕의 말이 여기로 간다). 누르는 것은 두지 않는다.
local topGui: ScreenGui = nil :: any
local topHolder: Frame = nil :: any
local topRoot: Frame = nil :: any
local topScale: UIScale = nil :: any
local dim: Frame = nil :: any -- 카드 고르기·결과 화면 뒤에서 판을 어둡게 덮는 깔개
local cardScale: UIScale = nil :: any
local resultScale: UIScale = nil :: any
local portraitPx = 2

local goldLabel: TextLabel = nil :: any
local heartLabel: TextLabel = nil :: any
local waveLabel: TextLabel = nil :: any
local phaseLabel: TextLabel = nil :: any
local comboLabel: TextLabel = nil :: any
local seatList: Frame = nil :: any

local demonPanel: Frame = nil :: any
local portraitHolder: Frame = nil :: any
local portraits: { [string]: Frame } = {}
local bubble: TextLabel = nil :: any
local previewRow: Frame = nil :: any
local answerLabel: TextLabel = nil :: any
local previewKey = ""
local flinchUntil = 0

local towerBar: Frame = nil :: any
local towerButtons: { [string]: TextButton } = {}
local towerCosts: { [string]: TextLabel } = {}
local selected: string? = nil
local readyButton: TextButton = nil :: any
local confirmBar: Frame = nil :: any

local towerPanel: Frame = nil :: any
local panelTitle: TextLabel = nil :: any
local panelStats: TextLabel = nil :: any
local upgradeButton: TextButton = nil :: any
local sellButton: TextButton = nil :: any
local panelCell: number? = nil

local cardPanel: Frame = nil :: any
local cardSlots: { TextButton } = {}
local cardKey = ""
local cardFocus = 1
local cardTab: TextButton = nil :: any -- 카드가 와 있다는 단추(카드 창을 접어 둔 동안 보인다)
local cardsWanted = false -- 카드 창을 펼쳐 두는가
local cardsSeen = "" -- 이 카드 묶음을 한 번 저절로 펼쳤다

local resultPanel: Frame = nil :: any
local resultTitle: TextLabel = nil :: any
local resultLine: TextLabel = nil :: any
local shardLabel: TextLabel = nil :: any
local goalLabel: TextLabel = nil :: any
local againButton: TextButton = nil :: any
local treeRows: { [string]: { level: TextLabel, buy: TextButton } } = {}
local shopRow: Frame = nil :: any
local shopKey = ""

local guideLabel: TextLabel = nil :: any
local guideStep = 0
local noticeLabel: TextLabel = nil :: any
local noticeUntil = 0
local bannerLabel: TextLabel = nil :: any
local bannerUntil = 0
local stamp: Frame = nil :: any
local saveLabel: TextLabel = nil :: any

local place: () -> ()
local syncSelection: () -> ()

-- 표시에 쓰는 작은 그림의 사각형 한도(Frame 수를 줄인다).
local ICON_RECTS = 28
-- 결과 창의 그림은 창이 처음 뜰 때 만든다(판을 하는 동안에는 없다).
local resultArt: { () -> () } = {}

local function icon(name: string, px: number, parent: Instance, w: number?, h: number?): Frame
	local bundle = MosaicView.create(name, { px = px, w = w, h = h, maxRects = ICON_RECTS })
	bundle.Parent = parent
	return bundle
end

local function chip(name: string, iconName: string, x: number, width: number, parent: Instance): TextLabel
	local frame = Ui.panel({ Name = name, Size = UDim2.fromOffset(width, 40), Position = UDim2.fromOffset(x, 8), Parent = parent })
	local art = icon(iconName, 2, frame)
	art.Position = UDim2.fromOffset(6, 4)
	return Ui.label({
		Name = "Value",
		Font = Ui.FONT_BOLD,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(44, 0),
		Size = UDim2.new(1, -48, 1, 0),
		TextScaled = true,
		Parent = frame,
	})
end

local function limitText(label: any, max: number, min: number?)
	label.TextScaled = true
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = max
	constraint.MinTextSize = min or 9
	constraint.Parent = label
end

----------------------------------------------------------------------------------------------------
-- 만들기

local function buildTop()
	-- 자리는 place() 가 배치에 맞춰 정한다.
	goldLabel = chip("Gold", "IconGold", 196, 120, root)
	heartLabel = chip("Castle", "IconHeart", 322, 110, root)
	waveLabel = chip("Wave", "IconWave", 438, 130, root)
	phaseLabel = Ui.label({
		Name = "Phase",
		Font = Ui.FONT_BOLD,
		TextSize = 20,
		Position = UDim2.fromOffset(576, 8),
		Size = UDim2.fromOffset(300, 40),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeTransparency = 0.4,
		Parent = root,
	})
	limitText(phaseLabel, 20)
	seatList = Ui.frame({
		Name = "Seats",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(COLUMN, 40),
		Parent = root,
	})
	local layout = Ui.list(seatList, Enum.FillDirection.Horizontal, 4)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	saveLabel = Ui.label({
		Name = "SaveWarning",
		Text = "저장 안 됨",
		TextColor3 = Theme.Ui.bad,
		TextSize = 13,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 50),
		Size = UDim2.fromOffset(120, 16),
		TextXAlignment = Enum.TextXAlignment.Right,
		Visible = false,
		Parent = root,
	})
end

local function buildDemon()
	demonPanel = Ui.panel({
		Name = "Demon",
		Position = UDim2.fromOffset(8, 66),
		Size = UDim2.fromOffset(COLUMN, 330),
		Visible = false,
		Parent = root,
	})
	portraitHolder = Ui.frame({
		Name = "Portrait",
		BackgroundColor3 = Theme.Ui.stroke,
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(96, 96),
		Parent = demonPanel,
	})
	Ui.label({
		Name = "Name",
		Text = "마왕",
		Font = Ui.FONT_BLACK,
		TextSize = 20,
		TextColor3 = Theme.Ui.accent,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(112, 8),
		Size = UDim2.fromOffset(COLUMN - 120, 24),
		Parent = demonPanel,
	})
	comboLabel = Ui.label({
		Name = "Combo",
		Font = Ui.FONT_BLACK,
		TextSize = 18,
		TextColor3 = Theme.Ui.gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(112, 36),
		Size = UDim2.fromOffset(COLUMN - 120, 60),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = demonPanel,
	})
	bubble = Ui.label({
		Name = "Bubble",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Position = UDim2.fromOffset(10, 112),
		Size = UDim2.fromOffset(COLUMN - 20, 118),
		Parent = demonPanel,
	})
	limitText(bubble, 16, 10)
	previewRow = Ui.frame({
		Name = "Preview",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 236),
		Size = UDim2.fromOffset(COLUMN - 20, 44),
		Parent = demonPanel,
	})
	Ui.list(previewRow, Enum.FillDirection.Horizontal, 4)
	answerLabel = Ui.label({
		Name = "Answer",
		Font = Ui.FONT_BOLD,
		TextColor3 = Theme.Ui.gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Position = UDim2.fromOffset(10, 284),
		Size = UDim2.fromOffset(COLUMN - 20, 38),
		Parent = demonPanel,
	})
	limitText(answerLabel, 15, 10)
end

local function buildTowerBar()
	towerBar = Ui.frame({
		Name = "TowerBar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.fromOffset(#Data.TOWER_ORDER * 96, 84),
		Parent = root,
	})
	for index, kind in Data.TOWER_ORDER do
		local def = Data.Towers[kind]
		local button = Ui.button({
			Name = "Tower_" .. kind,
			BackgroundColor3 = Theme.Ui.panel,
			Position = UDim2.fromOffset((index - 1) * 96 + 2, 0),
			Size = UDim2.fromOffset(92, 84),
			Parent = towerBar,
		})
		Ui.corner(button, 8)
		local stroke = Ui.stroke(button, Theme.Ui.stroke, 2)
		stroke.Name = "Line"
		local art = icon(BoardView.towerSprite(kind, 1), 2, button)
		art.Position = UDim2.fromOffset(30, 4)
		Ui.label({
			Name = "Name",
			Text = def.name,
			TextSize = 14,
			Position = UDim2.fromOffset(2, 38),
			Size = UDim2.fromOffset(88, 18),
			Parent = button,
		})
		towerCosts[kind] = Ui.label({
			Name = "Cost",
			Font = Ui.FONT_BOLD,
			TextColor3 = Theme.Ui.gold,
			TextSize = 16,
			Position = UDim2.fromOffset(2, 58),
			Size = UDim2.fromOffset(88, 20),
			Parent = button,
		})
		Ui.label({
			Name = "Key",
			Text = def.key,
			TextSize = 12,
			TextColor3 = Theme.Ui.textDim,
			Position = UDim2.fromOffset(4, 2),
			Size = UDim2.fromOffset(16, 14),
			Parent = button,
		})
		button.Activated:Connect(function()
			Hud.action:Fire("tower", kind)
		end)
		towerButtons[kind] = button
	end
	readyButton = Ui.button({
		Name = "Ready",
		Text = "덤벼!",
		Font = Ui.FONT_BLACK,
		TextSize = 24,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -8, 1, -8),
		Size = UDim2.fromOffset(170, 76),
		Visible = false,
		Parent = root,
	})
	Ui.corner(readyButton, 10)
	limitText(readyButton, 24, 12)
	readyButton.Activated:Connect(function()
		Hud.action:Fire("ready", nil)
	end)
	-- 손가락으로 고른 칸에 놓을지 묻는 줄.
	confirmBar = Ui.frame({
		Name = "Confirm",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 8, 1, -8),
		Size = UDim2.fromOffset(236, 60),
		Visible = false,
		Parent = root,
	})
	local yes = Ui.button({
		Name = "Yes",
		Text = "여기에 놓기",
		TextSize = 18,
		BackgroundColor3 = Theme.Ui.good,
		Size = UDim2.fromOffset(150, 60),
		Parent = confirmBar,
	})
	Ui.corner(yes, 8)
	yes.Activated:Connect(function()
		Hud.action:Fire("confirm", nil)
	end)
	local no = Ui.button({
		Name = "No",
		Text = "취소",
		TextSize = 18,
		BackgroundColor3 = Theme.Ui.buttonOff,
		Position = UDim2.fromOffset(156, 0),
		Size = UDim2.fromOffset(80, 60),
		Parent = confirmBar,
	})
	Ui.corner(no, 8)
	no.Activated:Connect(function()
		Hud.action:Fire("cancel", nil)
	end)
end

local function buildTowerPanel()
	towerPanel = Ui.panel({
		Name = "TowerPanel",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 76),
		Size = UDim2.fromOffset(COLUMN, 210),
		Visible = false,
		Parent = root,
	})
	panelTitle = Ui.label({
		Name = "Title",
		Font = Ui.FONT_BOLD,
		TextSize = 20,
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.fromOffset(COLUMN - 60, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = towerPanel,
	})
	limitText(panelTitle, 20)
	local close = Ui.button({
		Name = "Close",
		Text = "닫기",
		TextSize = 13,
		BackgroundColor3 = Theme.Ui.buttonOff,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(44, 26),
		Parent = towerPanel,
	})
	Ui.corner(close, 6)
	close.Activated:Connect(function()
		Hud.action:Fire("close", nil)
	end)
	panelStats = Ui.label({
		Name = "Stats",
		TextSize = 14,
		TextColor3 = Theme.Ui.textDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Position = UDim2.fromOffset(10, 40),
		Size = UDim2.fromOffset(COLUMN - 20, 58),
		Parent = towerPanel,
	})
	upgradeButton = Ui.button({
		Name = "Upgrade",
		TextSize = 17,
		BackgroundColor3 = Theme.Ui.good,
		Position = UDim2.fromOffset(10, 104),
		Size = UDim2.fromOffset(COLUMN - 20, 44),
		Parent = towerPanel,
	})
	Ui.corner(upgradeButton, 8)
	limitText(upgradeButton, 17)
	upgradeButton.Activated:Connect(function()
		Hud.action:Fire("upgrade", nil)
	end)
	sellButton = Ui.button({
		Name = "Sell",
		TextSize = 17,
		BackgroundColor3 = Theme.Ui.accent,
		Position = UDim2.fromOffset(10, 156),
		Size = UDim2.fromOffset(COLUMN - 20, 44),
		Parent = towerPanel,
	})
	Ui.corner(sellButton, 8)
	limitText(sellButton, 17)
	sellButton.Activated:Connect(function()
		Hud.action:Fire("sell", nil)
	end)
end

local function buildCards()
	-- 판을 어둡게 덮는 깔개. 창의 글자가 벽·탑과 겹쳐 보이지 않게 하고, 그동안 판이 눌리지 않게 한다.
	dim = Ui.frame({
		Name = "Dim",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.25,
		Position = UDim2.fromScale(-0.5, -0.5),
		Size = UDim2.fromScale(2, 2),
		Active = true,
		Visible = false,
		ZIndex = 19,
		Parent = root,
	})
	cardPanel = Ui.panel({
		Name = "Cards",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(700, 400),
		Visible = false,
		ZIndex = 20,
		Parent = root,
	})
	cardScale = Instance.new("UIScale")
	cardScale.Parent = cardPanel
	Ui.label({
		Name = "Title",
		Text = "강화를 하나 고르세요",
		Font = Ui.FONT_BLACK,
		TextSize = 24,
		Position = UDim2.fromOffset(20, 10),
		Size = UDim2.fromOffset(300, 34),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 21,
		Parent = cardPanel,
	})
	Ui.label({
		Name = "Timer",
		Font = Ui.FONT_BOLD,
		TextSize = 20,
		TextColor3 = Theme.Ui.gold,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -150, 0, 10),
		Size = UDim2.fromOffset(220, 34),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "다음 습격 전까지",
		ZIndex = 21,
		Parent = cardPanel,
	})
	-- 판은 멈추지 않는다. 창을 접고 먼저 지어도 된다.
	local later = Ui.button({
		Name = "Later",
		Text = "나중에",
		Font = Ui.FONT_BOLD,
		TextSize = 18,
		BackgroundColor3 = Theme.Ui.panelLight,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 8),
		Size = UDim2.fromOffset(120, 38),
		ZIndex = 21,
		Parent = cardPanel,
	})
	Ui.corner(later, 8)
	later.Activated:Connect(function()
		Hud.showCards(false)
	end)
	cardTab = Ui.button({
		Name = "CardTab",
		Text = "카드 3장!",
		Font = Ui.FONT_BLACK,
		TextSize = 20,
		BackgroundColor3 = Theme.Ui.gold,
		TextColor3 = Color3.fromRGB(40, 28, 10),
		Visible = false,
		ZIndex = 12,
		Parent = root,
	})
	Ui.corner(cardTab, 8)
	cardTab.Activated:Connect(function()
		Hud.showCards(true)
	end)
	for index = 1, 3 do
		local slot = Ui.button({
			Name = "Card" .. index,
			BackgroundColor3 = Theme.Ui.panelLight,
			Position = UDim2.fromOffset(20 + (index - 1) * 224, 54),
			Size = UDim2.fromOffset(212, 332),
			ZIndex = 21,
			Parent = cardPanel,
		})
		Ui.corner(slot, 10)
		local stroke = Ui.stroke(slot, Theme.Ui.stroke, 3)
		stroke.Name = "Line"
		slot.Activated:Connect(function()
			Hud.action:Fire("card", index)
		end)
		cardSlots[index] = slot
	end
end

local function buildResult()
	resultPanel = Ui.panel({
		Name = "Result",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(720, 520),
		Visible = false,
		ZIndex = 20,
		Parent = root,
	})
	resultScale = Instance.new("UIScale")
	resultScale.Parent = resultPanel
	resultTitle = Ui.label({
		Name = "Title",
		Font = Ui.FONT_BLACK,
		TextSize = 32,
		Position = UDim2.fromOffset(20, 12),
		Size = UDim2.fromOffset(680, 40),
		ZIndex = 21,
		Parent = resultPanel,
	})
	resultLine = Ui.label({
		Name = "Line",
		TextSize = 16,
		TextColor3 = Theme.Ui.textDim,
		Position = UDim2.fromOffset(20, 54),
		Size = UDim2.fromOffset(680, 22),
		ZIndex = 21,
		Parent = resultPanel,
	})
	limitText(resultLine, 16)
	table.insert(resultArt, function()
		local shardIcon = icon("Shard", 2, resultPanel)
		shardIcon.Position = UDim2.fromOffset(24, 84)
		shardIcon.ZIndex = 21
	end)
	shardLabel = Ui.label({
		Name = "Shards",
		Font = Ui.FONT_BOLD,
		TextSize = 20,
		TextColor3 = Theme.Ui.shard,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(64, 84),
		Size = UDim2.fromOffset(630, 32),
		ZIndex = 21,
		Parent = resultPanel,
	})
	limitText(shardLabel, 20)
	Ui.label({
		Name = "TreeTitle",
		Text = "기억의 나무 (다음 판부터 든다)",
		Font = Ui.FONT_BOLD,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(24, 124),
		Size = UDim2.fromOffset(400, 22),
		ZIndex = 21,
		Parent = resultPanel,
	})
	for index, node in Meta.NODES do
		local row = Ui.frame({
			Name = "Node_" .. node.id,
			BackgroundColor3 = Theme.Ui.panelLight,
			Position = UDim2.fromOffset(20, 150 + (index - 1) * 50),
			Size = UDim2.fromOffset(680, 44),
			ZIndex = 21,
			Parent = resultPanel,
		})
		Ui.corner(row, 6)
		local iconName = string.format("TreeIcon%02d", node.icon)
		table.insert(resultArt, function()
			local art = icon(iconName, 2, row)
			art.Position = UDim2.fromOffset(6, 6)
			art.ZIndex = 22
		end)
		Ui.label({
			Name = "Name",
			Text = node.name,
			Font = Ui.FONT_BOLD,
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(48, 2),
			Size = UDim2.fromOffset(150, 20),
			ZIndex = 22,
			Parent = row,
		})
		Ui.label({
			Name = "Text",
			Text = node.text,
			TextSize = 13,
			TextColor3 = Theme.Ui.textDim,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(48, 22),
			Size = UDim2.fromOffset(330, 18),
			ZIndex = 22,
			Parent = row,
		})
		local level = Ui.label({
			Name = "Level",
			Font = Ui.FONT_BOLD,
			TextSize = 16,
			Position = UDim2.fromOffset(390, 0),
			Size = UDim2.fromOffset(90, 44),
			ZIndex = 22,
			Parent = row,
		})
		local buy = Ui.button({
			Name = "Buy",
			TextSize = 15,
			BackgroundColor3 = Theme.Ui.good,
			Position = UDim2.fromOffset(490, 5),
			Size = UDim2.fromOffset(182, 34),
			ZIndex = 22,
			Parent = row,
		})
		Ui.corner(buy, 6)
		limitText(buy, 15)
		buy.Activated:Connect(function()
			Hud.action:Fire("tree", node.id)
		end)
		treeRows[node.id] = { level = level, buy = buy }
	end
	goalLabel = Ui.label({
		Name = "Goal",
		Font = Ui.FONT_BOLD,
		TextSize = 17,
		TextColor3 = Theme.Ui.gold,
		Position = UDim2.fromOffset(20, 404),
		Size = UDim2.fromOffset(680, 24),
		ZIndex = 21,
		Parent = resultPanel,
	})
	limitText(goalLabel, 17)
	shopRow = Ui.frame({
		Name = "Shop",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(20, 432),
		Size = UDim2.fromOffset(440, 30),
		ZIndex = 21,
		Visible = false,
		Parent = resultPanel,
	})
	Ui.list(shopRow, Enum.FillDirection.Horizontal, 6)
	againButton = Ui.button({
		Name = "Again",
		Text = "다시!",
		Font = Ui.FONT_BLACK,
		TextSize = 24,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromOffset(260, 48),
		ZIndex = 21,
		Parent = resultPanel,
	})
	Ui.corner(againButton, 10)
	limitText(againButton, 24, 12)
	againButton.Activated:Connect(function()
		Hud.action:Fire("again", nil)
	end)
end

local function buildTexts()
	guideLabel = Ui.label({
		Name = "Guide",
		Font = Ui.FONT_BOLD,
		TextSize = 20,
		TextColor3 = Theme.Ui.gold,
		TextStrokeTransparency = 0.2,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -98),
		Size = UDim2.fromOffset(620, 28),
		Visible = false,
		Parent = root,
	})
	limitText(guideLabel, 20, 11)
	noticeLabel = Ui.label({
		Name = "Notice",
		TextSize = 17,
		BackgroundTransparency = 0.2,
		BackgroundColor3 = Theme.Ui.stroke,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 62),
		Size = UDim2.fromOffset(460, 32),
		Visible = false,
		ZIndex = 30,
		Parent = root,
	})
	limitText(noticeLabel, 17, 10)
	Ui.corner(noticeLabel, 8)
	bannerLabel = Ui.label({
		Name = "Banner",
		Font = Ui.FONT_BLACK,
		TextSize = 40,
		TextColor3 = Theme.Ui.gold,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 110),
		Size = UDim2.fromOffset(620, 52),
		Visible = false,
		ZIndex = 15,
		Parent = root,
	})
	limitText(bannerLabel, 40, 14)
end

----------------------------------------------------------------------------------------------------
-- 배치

-- 로블록스 단추 줄에서 비어 있는 곳(화면 픽셀): x, y, 너비, 높이.
local function topbarRect(): (number, number, number, number)
	local ok, rect = pcall(function()
		return GuiService.TopbarInset
	end)
	if ok and typeof(rect) == "Rect" and rect.Width >= 160 and rect.Height >= 24 then
		return rect.Min.X, rect.Min.Y, rect.Width, rect.Height
	end
	-- 값을 읽지 못하면 왼쪽 단추 자리를 넉넉히 비운다.
	local view = topGui.AbsoluteSize
	return 200, 0, math.max(160, view.X - 208), 48
end

local function setBox(object: GuiObject, anchorX: number, anchorY: number, position: UDim2, size: UDim2)
	object.AnchorPoint = Vector2.new(anchorX, anchorY)
	object.Position = position
	object.Size = size
end

-- 지금의 배치(넓은·좁은)에 맞춰 모든 표시를 놓는다. 판이 다시 그려질 때마다 부른다.
function place()
	local l = BoardView.layout()
	layoutNow = l
	refit()
	local compact = l ~= nil and l.compact
	local chips: { GuiObject } = { goldLabel.Parent :: any, heartLabel.Parent :: any, waveLabel.Parent :: any }
	local yes = confirmBar:FindFirstChild("Yes") :: GuiObject
	local no = confirmBar:FindFirstChild("No") :: GuiObject
	local name = demonPanel:FindFirstChild("Name") :: GuiObject
	local seatLayout = seatList:FindFirstChildOfClass("UIListLayout")
	local px = if compact then 1 else 2
	if px ~= portraitPx then
		portraitPx = px
		for _, frame in portraits do
			frame:Destroy()
		end
		table.clear(portraits)
	end
	if compact then
		for index, box in chips do
			setBox(box, 0, 0, UDim2.fromOffset(4, 4 + (index - 1) * 44), UDim2.fromOffset(116, 40))
		end
		setBox(phaseLabel, 0, 0, UDim2.fromOffset(4, 136), UDim2.fromOffset(116, 44))
		phaseLabel.TextXAlignment = Enum.TextXAlignment.Left
		setBox(seatList, 0, 0, UDim2.fromOffset(4, 184), UDim2.fromOffset(116, 40))
		setBox(saveLabel, 0, 0, UDim2.fromOffset(4, 228), UDim2.fromOffset(116, 16))
		saveLabel.TextXAlignment = Enum.TextXAlignment.Left
		setBox(readyButton, 0, 1, UDim2.new(0, 4, 1, -4), UDim2.fromOffset(116, 56))
		setBox(cardTab, 0, 0, UDim2.fromOffset(4, 248), UDim2.fromOffset(116, 40))
		setBox(confirmBar, 0, 1, UDim2.new(0, 4, 1, -64), UDim2.fromOffset(116, 84))
		setBox(yes, 0, 0, UDim2.fromOffset(0, 0), UDim2.fromOffset(116, 48))
		setBox(no, 0, 0, UDim2.fromOffset(0, 52), UDim2.fromOffset(116, 32))
		setBox(towerBar, 1, 0.5, UDim2.new(1, -4, 0.5, 0), UDim2.fromOffset(92, #Data.TOWER_ORDER * 84))
		for index, kind in Data.TOWER_ORDER do
			towerButtons[kind].Position = UDim2.fromOffset(0, (index - 1) * 84 + 2)
			towerButtons[kind].Size = UDim2.fromOffset(92, 80)
		end
		setBox(guideLabel, 0.5, 1, UDim2.new(0.5, 0, 1, -6), UDim2.fromOffset(420, 24))
		setBox(noticeLabel, 0.5, 0, UDim2.new(0.5, 0, 0, 6), UDim2.fromOffset(420, 30))
		setBox(bannerLabel, 0.5, 0, UDim2.new(0.5, 0, 0, 44), UDim2.fromOffset(460, 48))
		-- 마왕의 말은 단추 줄의 빈 곳으로.
		local x, y, w, h = topbarRect()
		local s = math.clamp((h - 6) / 52, 0.5, 1.5)
		topHolder.Position = UDim2.fromOffset(x + 4, y + 3)
		topHolder.Size = UDim2.fromOffset(w - 8, h - 6)
		topScale.Scale = s
		topRoot.Size = UDim2.fromScale(1 / s, 1 / s)
		demonPanel.Parent = topRoot
		setBox(demonPanel, 0, 0, UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1))
		setBox(portraitHolder, 0, 0, UDim2.fromOffset(2, 2), UDim2.fromOffset(48, 48))
		name.Visible = false
		comboLabel.Visible = false
		setBox(bubble, 0, 0, UDim2.fromOffset(56, 2), UDim2.new(1, -238, 0, 30))
		setBox(answerLabel, 0, 0, UDim2.fromOffset(56, 32), UDim2.new(1, -238, 0, 18))
		setBox(previewRow, 1, 0, UDim2.new(1, -4, 0, 4), UDim2.fromOffset(174, 44))
	else
		-- 오른쪽 위 줄: 단계 글, 골드, 성, 습격. 왼쪽 위는 채팅 창의 자리라 비운다.
		setBox(phaseLabel, 1, 0, UDim2.new(1, -388, 0, 8), UDim2.fromOffset(240, 40))
		phaseLabel.TextXAlignment = Enum.TextXAlignment.Right
		setBox(chips[1], 0, 0, UDim2.new(1, -380, 0, 8), UDim2.fromOffset(120, 40))
		setBox(chips[2], 0, 0, UDim2.new(1, -254, 0, 8), UDim2.fromOffset(110, 40))
		setBox(chips[3], 0, 0, UDim2.new(1, -138, 0, 8), UDim2.fromOffset(130, 40))
		setBox(saveLabel, 1, 0, UDim2.new(1, -636, 0, 20), UDim2.fromOffset(120, 16))
		saveLabel.TextXAlignment = Enum.TextXAlignment.Right
		-- 왼쪽 기둥의 아래쪽: 자리 목록, 그 위에 탑 창.
		setBox(seatList, 0, 1, UDim2.new(0, 8, 1, -76), UDim2.fromOffset(COLUMN, 40))
		setBox(towerPanel, 0, 1, UDim2.new(0, 8, 1, -124), UDim2.fromOffset(COLUMN, 210))
		setBox(readyButton, 1, 1, UDim2.new(1, -8, 1, -8), UDim2.fromOffset(170, 76))
		setBox(cardTab, 1, 1, UDim2.new(1, -8, 1, -92), UDim2.fromOffset(170, 48))
		setBox(confirmBar, 0, 1, UDim2.new(0, 8, 1, -8), UDim2.fromOffset(236, 60))
		setBox(yes, 0, 0, UDim2.fromOffset(0, 0), UDim2.fromOffset(150, 60))
		setBox(no, 0, 0, UDim2.fromOffset(156, 0), UDim2.fromOffset(80, 60))
		setBox(towerBar, 0.5, 1, UDim2.new(0.5, 0, 1, -6), UDim2.fromOffset(#Data.TOWER_ORDER * 96, 84))
		for index, kind in Data.TOWER_ORDER do
			towerButtons[kind].Position = UDim2.fromOffset((index - 1) * 96 + 2, 0)
			towerButtons[kind].Size = UDim2.fromOffset(92, 84)
		end
		setBox(guideLabel, 0.5, 1, UDim2.new(0.5, 0, 1, -98), UDim2.fromOffset(620, 28))
		setBox(noticeLabel, 0.5, 0, UDim2.new(0.5, 0, 0, 62), UDim2.fromOffset(460, 32))
		setBox(bannerLabel, 0.5, 0, UDim2.new(0.5, 0, 0, 110), UDim2.fromOffset(620, 52))
		-- 마왕 창은 오른쪽 기둥.
		demonPanel.Parent = root
		setBox(demonPanel, 1, 0, UDim2.new(1, -8, 0, 56), UDim2.fromOffset(COLUMN, 330))
		setBox(portraitHolder, 0, 0, UDim2.fromOffset(8, 8), UDim2.fromOffset(96, 96))
		name.Visible = true
		comboLabel.Visible = true
		setBox(bubble, 0, 0, UDim2.fromOffset(10, 112), UDim2.fromOffset(COLUMN - 20, 118))
		setBox(previewRow, 0, 0, UDim2.fromOffset(10, 236), UDim2.fromOffset(COLUMN - 20, 44))
		setBox(answerLabel, 0, 0, UDim2.fromOffset(10, 284), UDim2.fromOffset(COLUMN - 20, 38))
	end
	if seatLayout then
		seatLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	end
	-- 가운데 창(카드·결과)은 화면보다 크면 줄인다.
	local size = gui.AbsoluteSize
	local factor = if l then l.hud else Layout.hudScale(size.X, size.Y)
	local w, h = size.X / factor, size.Y / factor
	cardScale.Scale = math.clamp(math.min((w - 8) / 700, (h - 8) / 400), 0.3, 1)
	resultScale.Scale = math.clamp(math.min((w - 8) / 720, (h - 8) / 520), 0.3, 1)
	if ClientState.get().live then
		Hud.refresh()
	end
end

-- 게임패드: 창(결과·탑 창)이 뜨면 그 안의 단추를 고른 상태로 만들어, 십자키와 A 로 누를 수 있게 한다.
-- 고른 단추가 있는 동안 Input 은 판 조작을 쉰다. 창이 닫히면 고른 것을 푼다.
function syncSelection()
	local want: GuiObject? = nil
	local within: Instance? = nil
	if InputMode.get() == "pad" then
		if resultPanel.Visible then
			want, within = againButton, resultPanel
		elseif towerPanel.Visible then
			want = if upgradeButton.Visible and upgradeButton.Active then upgradeButton else sellButton
			within = towerPanel
		end
	end
	local current = GuiService.SelectedObject
	local ours = current ~= nil and (current:IsDescendantOf(gui) or current:IsDescendantOf(topGui))
	if not want then
		if ours then
			GuiService.SelectedObject = nil
		end
	elseif not (current and within and current:IsDescendantOf(within)) then
		GuiService.SelectedObject = want
	end
end

----------------------------------------------------------------------------------------------------
-- 바뀐 것을 그린다

local function showPortrait(mood: string)
	local name = PORTRAITS[mood] or PORTRAITS.smirk
	for key, frame in portraits do
		frame.Visible = key == name
	end
	if not portraits[name] then
		local art = MosaicView.create(name, { px = portraitPx, maxRects = if portraitPx > 1 then 110 else 70, w = 48, h = 48 })
		art.Parent = portraitHolder
		portraits[name] = art
	end
end

local function refreshSeats(state: ClientState.State)
	for _, child in seatList:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	for slot = 1, Data.MAX_PLAYERS do
		local seat = state.seats[slot]
		if seat then
			local mark = if state.phase == "prep" and seat.ready
				then " ✓"
				elseif state.phase == "result" and seat.again then " ↻"
				else ""
			local label = Ui.label({
				Name = "Seat" .. slot,
				Text = seat.name .. mark,
				TextSize = 13,
				TextColor3 = Theme.Ui.stroke,
				BackgroundTransparency = 0,
				BackgroundColor3 = Theme.Seats[slot],
				Size = UDim2.fromOffset(56, 22),
				TextTruncate = Enum.TextTruncate.AtEnd,
				LayoutOrder = slot,
				Parent = seatList,
			})
			Ui.corner(label, 6)
		end
	end
end

local function refreshPreview(state: ClientState.State)
	local plan = state.plan
	local key = ""
	if plan and plan.counts then
		for _, kind in Data.UNIT_ORDER do
			if plan.counts[kind] then
				key ..= kind .. plan.counts[kind] .. ","
			end
		end
	end
	if key == previewKey then
		return
	end
	previewKey = key
	for _, child in previewRow:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	if not plan or not plan.counts then
		return
	end
	local order = 0
	for _, kind in Data.UNIT_ORDER do
		local n = plan.counts[kind]
		if n then
			order += 1
			local declared = table.find(plan.declared, kind) ~= nil
			local holder = Ui.frame({
				Name = "Unit_" .. kind,
				BackgroundColor3 = if declared then Theme.Ui.accent else Theme.Ui.panelLight,
				Size = UDim2.fromOffset(40, 44),
				LayoutOrder = if declared then 0 else order,
				Parent = previewRow,
			})
			Ui.corner(holder, 6)
			local art = MosaicView.create(BoardView.ENEMY_SPRITE[kind] or "EnemyGrunt", { px = 1, maxRects = 24, w = 16, h = 16 })
			art.Position = UDim2.fromOffset(20 - art.Size.X.Offset / 2, 2)
			art.Parent = holder
			Ui.label({
				Name = "Count",
				Text = "×" .. n,
				Font = Ui.FONT_BOLD,
				TextSize = 13,
				Position = UDim2.fromOffset(0, 26),
				Size = UDim2.fromOffset(40, 16),
				Parent = holder,
			})
		end
	end
end

local function refreshDemon(state: ClientState.State)
	local plan = state.plan
	local show = state.live and state.phase ~= ""
	demonPanel.Visible = show
	if not show then
		return
	end
	local mood = "calm"
	if state.phase == "result" then
		mood = if state.result and state.result.won then "defeated" else "smirk"
	elseif os.clock() < flinchUntil then
		mood = "flinch"
	elseif plan then
		mood = plan.mood
	end
	showPortrait(mood)
	if state.wave == 0 then
		bubble.Text = "정찰대가 먼저 간다. 어디 막아 보아라."
	elseif plan then
		bubble.Text = plan.text
	else
		bubble.Text = ""
	end
	refreshPreview(state)
	local names = {}
	if plan and plan.answers and state.phase ~= "result" then
		for _, kind in plan.answers do
			table.insert(names, state.rules.towers[kind].name)
		end
	end
	if #names > 0 and plan then
		local unit = state.rules.units[plan.boss or plan.primary]
		answerLabel.Text = string.format("%s에게는 %s!", unit.name, table.concat(names, "·"))
	else
		answerLabel.Text = ""
	end
	comboLabel.Text = if state.combo >= 3 and state.phase == "raid" then tostring(state.combo) .. "연속!" else ""
end

local function refreshTowers(state: ClientState.State)
	local seat = ClientState.mySeat()
	local playing = seat ~= nil and state.phase ~= "result" and state.phase ~= ""
	towerBar.Visible = playing
	for kind, button in towerButtons do
		local def = state.rules.towers[kind]
		local free = seat ~= nil and seat.free == kind
		local cost = towerCosts[kind]
		cost.Text = if free then "공짜!" else tostring(def.cost)
		cost.TextColor3 = if free or state.gold >= def.cost then Theme.Ui.gold else Theme.Ui.bad
		local line = button:FindFirstChild("Line")
		if line and line:IsA("UIStroke") then
			local hinted = state.advice ~= nil and state.advice.action == "place" and state.advice.kind == kind
			line.Color = if selected == kind then Theme.Ui.text elseif hinted then Theme.Ui.gold else Theme.Ui.stroke
			line.Thickness = if selected == kind or hinted then 3 else 2
		end
		button.BackgroundColor3 = if selected == kind then Theme.Ui.panelLight else Theme.Ui.panel
	end
	local canReady = seat ~= nil and state.phase == "prep"
	readyButton.Visible = canReady
	if canReady and seat then
		Ui.setEnabled(
			readyButton,
			not seat.ready,
			if state.advice and state.advice.action == "ready" then Theme.Ui.gold else Theme.Ui.accent
		)
	end
end

local function refreshPanel(state: ClientState.State)
	local s = if panelCell then state.grid[panelCell] else nil
	if not s or state.phase == "result" then
		towerPanel.Visible = false
		return
	end
	towerPanel.Visible = true
	if layoutNow and layoutNow.compact and panelCell then
		-- 좁은 배치: 고른 칸의 반대쪽에 겹쳐 띄운다(고른 탑을 가리지 않게).
		local col = Grid.colRow(state.g, panelCell)
		local onLeft = col > state.g.cols / 2
		towerPanel.AnchorPoint = Vector2.new(if onLeft then 0 else 1, 1)
		towerPanel.Position = if onLeft
			then UDim2.new(0, Layout.COMPACT_LEFT + 4, 1, -4)
			else UDim2.new(1, -(Layout.COMPACT_RIGHT + 4), 1, -4)
	end
	local rules = state.rules
	local def = rules.towers[s.kind]
	if s.kind == "wall" then
		panelTitle.Text = def.name
		panelStats.Text = "적의 길을 막는다. 파괴병은 벽을 부순다."
		upgradeButton.Visible = false
	else
		panelTitle.Text = string.format("%s %d단계", def.name, s.level)
		panelStats.Text = string.format(
			"피해 %s · 사거리 %.1f칸 · %.1f초마다",
			tostring(math.floor(Mods.damage(rules, s.kind, s.level) * 10 + 0.5) / 10),
			Mods.range(rules, s.kind, s.level),
			def.cooldown
		)
		upgradeButton.Visible = true
		if s.level >= rules.maxLevel then
			upgradeButton.Text = "끝까지 올렸다"
			Ui.setEnabled(upgradeButton, false)
		else
			local cost = Mods.upgradeCost(rules, s.kind, s.level)
			upgradeButton.Text = string.format("강화 (골드 %d)", cost)
			Ui.setEnabled(upgradeButton, state.gold >= cost, Theme.Ui.good)
		end
	end
	local mine = s.owner == state.you or s.owner == 0
	local value = if s.owner == state.you then math.floor(def.cost * rules.econ.sellRate) else 0 -- 나간 사람의 것은 치울 수만 있다
	if s.owner < 0 then
		sellButton.Text = "처음부터 있던 것"
		Ui.setEnabled(sellButton, false)
	elseif not mine then
		sellButton.Text = "남이 놓은 것"
		Ui.setEnabled(sellButton, false)
	elseif state.phase == "raid" then
		sellButton.Text = "습격 중에는 못 판다"
		Ui.setEnabled(sellButton, false)
	else
		sellButton.Text = if s.level > 1 then "팔기" else string.format("팔기 (골드 +%d)", value)
		Ui.setEnabled(sellButton, true)
	end
end

local function cardIndex(id: string): number
	for index, card in Cards.LIST do
		if card.id == id then
			return index
		end
	end
	return 0
end

local function refreshCards(state: ClientState.State)
	local offers = state.offers
	if not offers or state.phase == "result" then
		cardPanel.Visible = false
		cardTab.Visible = false
		cardKey = ""
		cardsWanted = false
		return
	end
	local key = table.concat(offers, ",")
	-- 카드는 습격 끝 무렵에 온다. 싸우는 동안에는 단추만 띄우고, 습격이 끝나면 한 번 저절로 펼친다.
	if cardsSeen ~= key and state.phase ~= "raid" then
		cardsSeen = key
		cardsWanted = true
	end
	cardPanel.Visible = cardsWanted
	cardTab.Visible = not cardsWanted
	if key == cardKey then
		return
	end
	cardKey = key
	cardFocus = 1
	for index, slot in cardSlots do
		for _, child in slot:GetChildren() do
			if not child:IsA("UICorner") and not child:IsA("UIStroke") then
				child:Destroy()
			end
		end
		local card = Cards.get(offers[index])
		slot.Visible = card ~= nil
		if card then
			local color = Theme.Rarity[card.rarity] or Theme.Rarity.common
			local line = slot:FindFirstChild("Line")
			if line and line:IsA("UIStroke") then
				line.Color = color
			end
			local frameName = if card.rarity == "epic" then "CardEpic" elseif card.rarity == "rare" then "CardRare" else "CardCommon"
			local art = MosaicView.create(frameName, { px = 3, maxRects = 60, w = 32, h = 44 })
			art.Position = UDim2.fromOffset(58, 8)
			art.ZIndex = 22
			art.Parent = slot
			local number = cardIndex(card.id)
			local pic = MosaicView.create(
				if number > 0 then string.format("CardIcon%02d", number) else "IconGold",
				{ px = 3, maxRects = 60, w = 16, h = 16 }
			)
			pic.Position = UDim2.fromOffset(82, 40)
			pic.ZIndex = 23
			pic.Parent = slot
			Ui.label({
				Name = "Rarity",
				Text = Cards.RARITY_NAME[card.rarity] or "",
				Font = Ui.FONT_BOLD,
				TextSize = 14,
				TextColor3 = color,
				Position = UDim2.fromOffset(6, 146),
				Size = UDim2.fromOffset(200, 18),
				ZIndex = 23,
				Parent = slot,
			})
			local nameLabel = Ui.label({
				Name = "Name",
				Text = card.name,
				Font = Ui.FONT_BLACK,
				TextSize = 22,
				TextColor3 = color, -- 희귀도는 틀의 색과 글자 색이 함께 갈린다
				Position = UDim2.fromOffset(6, 166),
				Size = UDim2.fromOffset(200, 30),
				ZIndex = 23,
				Parent = slot,
			})
			limitText(nameLabel, 22)
			local text = Ui.label({
				Name = "Text",
				Text = card.text,
				TextSize = 16,
				TextWrapped = true,
				TextYAlignment = Enum.TextYAlignment.Top,
				Position = UDim2.fromOffset(12, 202),
				Size = UDim2.fromOffset(188, 92),
				ZIndex = 23,
				Parent = slot,
			})
			limitText(text, 16, 10)
			Ui.label({
				Name = "Key",
				Text = if InputMode.get() == "mouse" then "[" .. index .. "]" else "",
				TextSize = 14,
				TextColor3 = Theme.Ui.textDim,
				Position = UDim2.fromOffset(6, 304),
				Size = UDim2.fromOffset(200, 20),
				ZIndex = 23,
				Parent = slot,
			})
		end
	end
end

-- 팔고 있는 꾸미기(번호가 들어간 것)만 낸다. 없으면 줄 자체가 보이지 않는다.
local function refreshShop(state: ClientState.State)
	local key = ""
	for _, def in Config.Cosmetics do
		local owned = def.source == "free" or state.passes[def.id] == true
		if owned or def.passId > 0 then
			key ..= def.id .. (if owned then "1" else "0") .. (if state.profile and state.profile.frame == def.id then "*" else "") .. ","
		end
	end
	if key == shopKey then
		return
	end
	shopKey = key
	for _, child in shopRow:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local shown = 0
	for index, def in Config.Cosmetics do
		local owned = def.source == "free" or state.passes[def.id] == true
		if owned or def.passId > 0 then
			shown += 1
			local using = state.profile and state.profile.frame == def.id
			local button = Ui.button({
				Name = "Frame_" .. def.id,
				Text = def.name .. (if using then " ✓" elseif owned then "" else " (구매)"),
				TextSize = 13,
				BackgroundColor3 = Color3.fromRGB(def.color[1], def.color[2], def.color[3]),
				Size = UDim2.fromOffset(140, 30),
				LayoutOrder = index,
				ZIndex = 22,
				Parent = shopRow,
			})
			Ui.corner(button, 6)
			button.Activated:Connect(function()
				Hud.action:Fire(if owned then "equip" else "buy", def.id)
			end)
		end
	end
	shopRow.Visible = shown > 1 -- 기본 테두리 하나뿐이면 고를 것이 없다
end

local function refreshResult(state: ClientState.State)
	local result = state.result
	if state.phase ~= "result" or not result then
		resultPanel.Visible = false
		return
	end
	resultPanel.Visible = true
	for _, make in resultArt do
		make()
	end
	table.clear(resultArt)
	local waves = state.rules.waves
	if result.won then
		resultTitle.Text = "마왕의 부관을 막아냈다!"
		resultTitle.TextColor3 = Theme.Ui.gold
	else
		resultTitle.Text = string.format("성이 무너졌다 (습격 %d/%d)", result.wave, waves)
		resultTitle.TextColor3 = Theme.Ui.bad
	end
	resultLine.Text = string.format(
		"막은 습격 %d · 받아침 %d · 완벽 방어 %d",
		result.cleared or 0,
		result.counters or 0,
		result.perfects or 0
	)
	local profile = state.profile
	local shards = if profile then profile.shards else 0
	local tree = if profile then profile.tree else {}
	shardLabel.Text = string.format("기억 조각 +%d  (가진 것 %d)", result.shards or 0, shards)
	for _, node in Meta.NODES do
		local row = treeRows[node.id]
		local level = Meta.level(tree, node.id)
		row.level.Text = string.format("%d / %d", level, node.levels)
		local cost = Meta.cost(tree, node.id)
		if not cost then
			row.buy.Text = "다 찍었다"
			Ui.setEnabled(row.buy, false)
		else
			row.buy.Text = string.format("찍기 (조각 %d)", cost)
			Ui.setEnabled(row.buy, shards >= cost, Theme.Ui.good)
		end
	end
	-- 다음 목표 한 줄.
	local buy, goal, short = Meta.next(tree, shards)
	if buy then
		goalLabel.Text = string.format('지금 찍을 수 있다: "%s"', buy.name)
	elseif goal and short then
		goalLabel.Text = string.format('조각 %d개만 더 모으면 "%s"', short, goal.name)
	elseif result.won then
		goalLabel.Text = "나무를 다 찍었다. 다음엔 성을 하나도 안 내주고 막아 보자."
	else
		goalLabel.Text = "마왕의 선언을 읽고, 금빛 칸에 받아칠 탑을 지어 보자."
	end
	refreshShop(state)
	local seat = ClientState.mySeat()
	if seat and seat.again then
		againButton.Text = "곧 시작한다…"
		Ui.setEnabled(againButton, false)
	else
		againButton.Text = "다시!"
		Ui.setEnabled(againButton, seat ~= nil)
	end
end

local function refreshGuide(state: ClientState.State)
	local profile = state.profile
	local text: string? = nil
	if profile and not profile.guide and state.live and state.you > 0 then
		local seat = ClientState.mySeat()
		local touch = InputMode.get() == "touch"
		if state.phase == "raid" and state.wave == 0 and seat and seat.free then
			text = if touch
				then "금빛 칸을 두 번 눌러 공짜 대포를 놓아요!"
				else "금빛 칸을 눌러 공짜 대포를 놓아요!"
			guideStep = math.max(guideStep, 1)
		elseif state.offers and state.wave == 0 then
			text = "카드가 왔어요! 한 장을 골라요. 판 전체가 세져요."
			guideStep = math.max(guideStep, 2)
		elseif (state.phase == "declare" or state.phase == "prep") and state.wave == 1 then
			text = "마왕이 보낼 것을 말했어요. 선발대가 먼저 와요. 금빛 칸에 받아칠 탑을 지어요!"
			guideStep = math.max(guideStep, 3)
		elseif state.phase == "raid" and state.wave == 1 then
			text = '선언된 적을 맞는 탑으로 잡으면 "받아침"! 골드를 더 받아요.'
			guideStep = math.max(guideStep, 4)
		elseif state.wave >= 2 and guideStep >= 3 then
			guideStep = 5
			Hud.action:Fire("guide", nil)
		end
	end
	guideLabel.Visible = text ~= nil
	if text then
		guideLabel.Text = text
	end
end

function Hud.refresh()
	local state = ClientState.get()
	if not state.live then
		return
	end
	goldLabel.Text = tostring(state.gold)
	heartLabel.Text = string.format("%d/%d", state.castle, state.rules.board.castleHp)
	waveLabel.Text = if state.wave == 0 then "정찰대" else string.format("%d/%d", state.wave, state.rules.waves)
	saveLabel.Visible = state.synced and not state.saveOk
	refreshSeats(state)
	refreshDemon(state)
	refreshTowers(state)
	refreshPanel(state)
	refreshCards(state)
	refreshResult(state)
	refreshGuide(state)
	dim.Visible = cardPanel.Visible or resultPanel.Visible
	syncSelection()
end

----------------------------------------------------------------------------------------------------
-- 밖에서 부르는 것

function Hud.setSelected(kind: string?)
	selected = kind
	Hud.refresh()
end

function Hud.selected(): string?
	return selected
end

-- 탑 창을 연다(cell 이 nil 이면 닫는다).
function Hud.showPanel(cell: number?)
	panelCell = cell
	Hud.refresh()
end

function Hud.panelCell(): number?
	return panelCell
end

function Hud.setConfirm(visible: boolean)
	confirmBar.Visible = visible
end

-- 카드 창을 펼치거나 접는다(카드가 와 있을 때만 펼쳐진다).
function Hud.showCards(open: boolean)
	local state = ClientState.get()
	cardsWanted = open and state.offers ~= nil
	if state.offers then
		cardsSeen = table.concat(state.offers, ",")
	end
	Hud.refresh()
end

function Hud.cardsOpen(): boolean
	return cardPanel.Visible
end

-- 카드 고르기에서 게임패드로 가리키는 카드.
function Hud.focusCard(delta: number): number
	cardFocus = math.clamp(cardFocus + delta, 1, 3)
	for index, slot in cardSlots do
		local line = slot:FindFirstChild("Line")
		if line and line:IsA("UIStroke") then
			line.Thickness = if index == cardFocus and InputMode.get() == "pad" then 6 else 3
		end
	end
	return cardFocus
end

function Hud.notice(text: string, seconds: number?)
	noticeLabel.Text = text
	noticeLabel.Visible = true
	noticeUntil = os.clock() + (seconds or 2.5)
end

function Hud.banner(text: string, color: Color3?, seconds: number?)
	bannerLabel.Text = text
	bannerLabel.TextColor3 = color or Theme.Ui.gold
	bannerLabel.Visible = true
	bannerUntil = os.clock() + (seconds or 1.2)
end

local function onEvent(event: { any })
	local name = event[1]
	if name == "combo" then
		Hud.banner(tostring(event[4]) .. "연속 처치!  +" .. tostring(math.floor(event[3] + 0.5)), Theme.Ui.gold)
	elseif name == "perfect" then
		Hud.banner("완벽 방어!  +" .. tostring(math.floor(event[3] + 0.5)), Theme.Ui.good, 1.6)
		if not stamp then
			local made = MosaicView.create("PerfectStamp", { px = 4, w = 32, h = 16 })
			stamp = made
			made.AnchorPoint = Vector2.new(0.5, 0)
			made.Position = UDim2.new(0.5, 0, 0, 166)
			made.ZIndex = 15
			made.Parent = root
		end
		stamp.Visible = true
	elseif name == "clear" then
		if event[2] == 0 then
			Hud.banner("막았다!  +" .. tostring(math.floor(event[3] + 0.5)), Theme.Ui.text)
		end
	elseif name == "early" then
		Hud.notice('마왕: "성급하군."  골드 +' .. tostring(math.floor(event[2] + 0.5)), 2)
	elseif name == "frozen" then
		Hud.notice("선언이 굳었다. 이제 지어도 바뀌지 않는다!", 2.5)
	elseif name == "stagger" then
		Hud.banner("부관이 휘청인다!  +" .. tostring(math.floor(event[3] + 0.5)), Theme.Ui.accent, 0.9)
	elseif name == "kill" and event[6] == true then
		flinchUntil = os.clock() + 0.5
	end
end

function Hud.update(_dt: number)
	local state = ClientState.get()
	if not state.live then
		return
	end
	local now = os.clock()
	local left = ClientState.timeLeft()
	local text = PHASE_TEXT[state.phase] or ""
	if state.phase == "prep" or state.phase == "result" then
		text ..= string.format("  %d초", math.ceil(left))
	end
	phaseLabel.Text = text
	if cardTab.Visible then
		-- 눈에 띄게 천천히 깜박인다.
		cardTab.BackgroundTransparency = if now % 1 < 0.5 then 0 else 0.25
	end
	if readyButton.Visible then
		local seat = ClientState.mySeat()
		local bonus = math.floor(left) * state.rules.econ.earlyCall
		readyButton.Text = if seat and seat.ready
			then "기다리는 중"
			elseif bonus > 0 then string.format("덤벼!  +%d", bonus)
			else "덤벼!"
	end
	if noticeLabel.Visible and now >= noticeUntil then
		noticeLabel.Visible = false
	end
	if bannerLabel.Visible and now >= bannerUntil then
		bannerLabel.Visible = false
		if stamp then
			stamp.Visible = false
		end
	end
end

function Hud.gui(): ScreenGui
	return gui
end

function Hud.topGui(): ScreenGui
	return topGui
end

function Hud.start(playerGui: Instance)
	gui = Instance.new("ScreenGui")
	gui.Name = "DemonHud"
	gui.ResetOnSpawn = false
	-- 여백은 기본값(CoreUISafeInsets)을 둔다: 로블록스 위쪽 단추 줄과 기기의 홈을 엔진이 피해 준다.
	gui.DisplayOrder = 5
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	root, refit = Ui.scaledRoot(gui, function(_size: Vector2): number?
		return if layoutNow then layoutNow.hud else nil
	end)
	-- 단추 줄의 빈 곳에 놓는 띠. 화면 전체 좌표를 쓴다(여백 없음). 보여 주기만 하고 누르는 것은 없다.
	topGui = Instance.new("ScreenGui")
	topGui.Name = "DemonTop"
	topGui.ResetOnSpawn = false
	topGui.ScreenInsets = Enum.ScreenInsets.None
	topGui.DisplayOrder = 4
	topGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	topGui.Parent = playerGui
	topHolder = Ui.frame({ Name = "Strip", BackgroundTransparency = 1, Parent = topGui })
	topRoot = Ui.frame({ Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = topHolder })
	topScale = Instance.new("UIScale")
	topScale.Parent = topRoot
	buildTop()
	buildDemon()
	buildTowerBar()
	buildTowerPanel()
	buildCards()
	buildResult()
	buildTexts()
	-- 창이 떠 있는 동안 마우스가 풀려 있도록 하는 단추(1인칭·마우스 잠금에서도 누를 수 있게).
	local modal = Ui.button({
		Name = "Modal",
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 0),
		Modal = true,
		Selectable = false,
		Parent = root,
	})
	modal.AutoButtonColor = false
	place()
	BoardView.rebuilt:Connect(place)
	pcall(function()
		GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(place)
	end)

	ClientState.changed:Connect(Hud.refresh)
	ClientState.profileChanged:Connect(Hud.refresh)
	ClientState.reset:Connect(function()
		panelCell = nil
		selected = nil
		previewKey = ""
		Hud.refresh()
	end)
	ClientState.event:Connect(onEvent)
	InputMode.changed:Connect(function()
		cardKey = ""
		Hud.refresh()
	end)
end

return Hud
