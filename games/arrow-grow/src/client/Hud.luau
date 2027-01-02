--!strict
-- 늘 보이는 화면: 가진 것(골드/재료), 지금 쏘는 목표의 체력, 든 화살, 안내 글, 알림, 터치용 발사 버튼.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Korean = require(Shared:WaitForChild("Korean"))
local Layout = require(Shared:WaitForChild("Layout"))
local Net = require(Shared:WaitForChild("Net"))
local Profile = require(Shared:WaitForChild("Profile"))
local Rain = require(Shared:WaitForChild("Rain"))
local Rules = require(Shared:WaitForChild("Rules"))
local Signal = require(Shared:WaitForChild("Signal"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local Banner = require(script.Parent:WaitForChild("Banner"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local FieldInfo = require(script.Parent:WaitForChild("FieldInfo"))
local FireControl = require(script.Parent:WaitForChild("FireControl"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local Hud = {}

-- 화면의 자리를 새로 잡았을 때 알린다(화면 크기나 조작 장치가 바뀌면). 오른쪽 위의 단추들이 따라 옮긴다.
Hud.placed = Signal.new() :: Signal.Signal<boolean>

local FINGER = 46 -- 손가락으로 누르는 단추의 실제 높이(픽셀). 44보다 작아지면 안 된다
local CELL_WIDTH = 90 -- 그 단추의 실제 너비
local REBIRTH_FROM = 5 -- 처음 하는 사람에게 환생 단추를 보이기 시작하는 화살 번호
local SLOW_LOAD = 5 -- 이만큼 기다려도 진행이 안 오면 까닭을 적는다(초)
local LIGHT_NEWS = 4 -- 빛의 단계가 올랐다고 카드에 적어 두는 시간(초)
local TOAST_SECONDS = 3.2
local MAX_TOASTS = 5
local TOAST_WIDTH = 330
local TOAST_PADDING = 10 -- 알림 글 양옆 여백
local TOAST_TEXT_SIZE = 17 -- 휴대전화에서는 11픽셀보다 작아지지 않게 키운다(toastText)
local LEFT_COLUMN_SCALE = 0.38 -- PC에서 알림이 시작하는 높이(화면 높이에 대한 비율). 채팅 창보다 아래다
local RESOURCE_WIDTH = 560
local RESOURCE_HEIGHT = 44
local TOUCH_RESOURCES = 322 -- 휴대전화: 골드와 재료 둘
local CARD_HEIGHT = 104
local TARGET_HEIGHT = 86
local COUNT_SECONDS = 0.25 -- 골드가 세어 오르는 시간
local STORM_HEIGHT = 20
local MAX_MATS = 3 -- 한꺼번에 보여 주는 재료 종류 수
local TARGET_REFRESH = 0.1
local DEEP = Config.TIERS + 1 -- 10번을 넘긴 화살의 재료를 보여 주는 칸
local STRIP_WIDTH, STRIP_HEIGHT = 220, 16 -- 휴대전화의 이름판: 보스를 가리지 않는 얇은 띠(픽셀)
local STRIP_SUB = 3 -- 휴대전화에서 보스가 처음 나온 뒤 확률 글을 보이는 시간(초)
local HUSH = 30 -- 환생한 뒤 이만큼은 글을 뺀다(초). 강화 창을 보는 동안은 세지 않는다
local AUTO_AFTER = 20 -- 처음 온 사람이 이만큼 누르고 있었으면 "계속 쏘기"가 금빛이 된다(초)
local GAIN_SECONDS = 2.5 -- 얻은 것을 한 줄로 모아 보여 주는 시간

local gui: ScreenGui
local root: Frame

local resourceBar: Frame
local goldLabel: TextLabel
local matLabels: { TextLabel } = {}
local matChips: { Frame } = {}
local crystalChip: Frame
local crystalLabel: TextLabel
local saveLabel: TextLabel
local gainLabel: TextLabel

local stormFrame: Frame
local stormFill: Frame
local stormLabel: TextLabel

local targetFrame: Frame
local targetName: TextLabel
local targetHp: TextLabel
local targetTrack: Frame
local targetFill: Frame
local targetSub: TextLabel
local pityTrack: Frame
local pityFill: Frame
local rainLabel: TextLabel
local stormEdge: UIStroke
local lightLabel: TextLabel
local lightFill: Frame
local goldScale: UIScale

local arrowCard: Frame
local arrowName: TextLabel
local arrowStats: TextLabel
local upgradeButton: TextButton
local lightNews = "" -- 방금 오른 빛의 단계
local lightNewsUntil = -math.huge
local skinButton: TextButton

local autoButton: TextButton
local buyAllButton: TextButton
local rebirthButton: TextButton
local wearFill: Frame
local wearLabel: TextLabel
local glow: UIStroke
local nextButton: TextButton
local backButton: TextButton

local hintLabel: TextLabel
local toastList: Frame
local bannerTitle: TextLabel
local bannerSub: TextLabel
local studioTools: Frame
local fireButton: TextButton

local onUpgrade: (() -> ())? = nil
local onSkins: (() -> ())? = nil
local held = false -- 뛰기의 쉼. 안내 글과 "다음 성으로"를 치운다
local saying: string? = nil -- 안내 글 대신 적을 글(입어 보는 중)
local onRebirth: (() -> ())? = nil

local panelOpen = false
local toastOrder = 0
local hushLeft = 0
local heldSeconds = 0 -- 처음 온 사람이 쏘고 있은 시간
local knowsAuto = false -- "계속 쏘기"를 한 번이라도 썼다
local subStage, subUntil = 0, 0 -- 확률 글을 보인 성과 그 글을 거둘 때
local gainGold = 0
local gainMats = 0
local gainMatName = ""
local gainCrystals = 0
local gainFrag = 0
local gainUntil = 0
local countFrom, countTo, countAt = -1, -1, 0 -- 화면의 골드가 세어 오르는 처음과 끝, 시작한 때
local jumpedAt = -math.huge -- 골드 글자가 마지막으로 튄 때
local shownGold = -1 -- 지금 화면에 적힌 골드
local shownCrystals = -1
local shownMats = -1
local shownStorm = false -- 지금 화면이 폭풍 중으로 그려져 있는가
local shownZone = 0 -- 지금 서 있는 성의 자리(없으면 0)
local rebirthShown = false -- 환생 단추를 보일 때가 됐는가(창이 열려 가린 것은 빼고)
local couldRebirth: boolean? = nil -- 조금 전에 환생할 수 있었는가(켜질 때 한 번만 빛나게)

local function skinName(id: string): string
	local def = Profile.skinDef(id)
	return if def then def.name else "스킨"
end

-- 키보드를 쓰고 있을 때만 단축키를 글에 붙인다(휴대전화나 게임패드에서는 "(E)" 같은 표시가 뜻이 없다).
function Hud.keyHint(key: string): string
	if key ~= "" and InputMode.get() == "mouse" then
		return "(" .. key .. ")"
	end
	return ""
end

-- 버튼 글 뒤에 단축키를 붙인다: "강화" -> "강화 (E)".
local function withKey(text: string, key: string): string
	local hint = Hud.keyHint(key)
	if hint == "" then
		return text
	end
	return text .. " " .. hint
end

-- 알림 글이 한 줄에 다 들어가지 않으면 줄을 바꿔 보여 주도록 높이를 잰다.
local function toastText(): number
	return if InputMode.get() == "touch" then math.max(TOAST_TEXT_SIZE, Hud.touchText()) else TOAST_TEXT_SIZE
end

local function toastHeight(text: string): number
	local size = toastText()
	local width = math.max(120, toastList.Size.X.Offset) - TOAST_PADDING * 2
	local ok, bounds = pcall(function()
		return TextService:GetTextSize(text, size, Ui.FONT_BOLD, Vector2.new(width, 1000))
	end)
	local textHeight
	if ok and typeof(bounds) == "Vector2" then
		textHeight = bounds.Y
	else
		-- 잴 수 없으면 글자 수로 어림한다.
		textHeight = math.ceil(utf8.len(text) :: number * size / width) * (size + 3)
	end
	return math.max(34, math.ceil(textHeight) + 14)
end

local toastLeft: { [Instance]: number } = {} -- 알림마다 남은 시간
local toastRoom = math.huge -- 알림이 쓸 수 있는 높이

-- 알림을 늙힌다. 휴대전화에서는 큰 글씨와 같은 자리를 쓰므로, 큰 글씨가 떠 있는 동안에는 숨어서 기다린다.
local function stepToasts(dt: number)
	local show = InputMode.get() ~= "touch" or bannerTitle.TextTransparency >= 0.95
	toastList.Visible = show
	for toast, left in toastLeft do
		if toast.Parent == nil then
			toastLeft[toast] = nil
		elseif show then
			toastLeft[toast] = left - dt
			if left <= dt then
				toastLeft[toast] = nil
				toast:Destroy()
			end
		end
	end
end

-- 오래된 것부터 지워서 자리에 들어가게 한다. need 는 새 알림의 높이.
local function trimToasts(need: number)
	local list: { TextLabel } = {}
	local tall = need + (if saveLabel.Visible then 40 else 0)
	for _, child in toastList:GetChildren() do
		if child.Name == "Toast" and child:IsA("TextLabel") then
			table.insert(list, child)
			tall += child.Size.Y.Offset + 6
		end
	end
	table.sort(list, function(a: TextLabel, b: TextLabel): boolean
		return a.LayoutOrder < b.LayoutOrder
	end)
	while list[1] and (#list >= MAX_TOASTS or tall > toastRoom) do
		local oldest = table.remove(list, 1) :: TextLabel
		tall -= oldest.Size.Y.Offset + 6
		oldest:Destroy()
	end
end

-- 알림 한 줄을 화면 왼쪽에 잠깐 띄운다. seconds 를 안 주면 3.2초.
function Hud.toast(text: string, color: Color3?, seconds: number?)
	local height = toastHeight(text)
	trimToasts(height)
	toastOrder += 1
	local label = Ui.label({
		Name = "Toast",
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 0.2,
		BackgroundColor3 = Theme.Ui.panel,
		Font = Ui.FONT_BOLD,
		TextSize = toastText(),
		TextColor3 = color or Theme.Ui.text,
		Text = text,
		TextWrapped = true,
		LayoutOrder = toastOrder,
		Parent = toastList,
	})
	Ui.corner(label, 8)
	Ui.padding(label, TOAST_PADDING, 0)
	toastLeft[label] = seconds or TOAST_SECONDS
end

-- 조각과 보스에게서 얻은 골드와 재료. 알림이 쏟아지지 않게 한 줄에 모아서 보여 준다.
function Hud.gain(gold: number, matName: string, mats: number, crystals: number?, frag: number?)
	local now = os.clock()
	if now > gainUntil or matName ~= gainMatName then
		gainGold = 0
		gainMats = 0
		gainCrystals = 0
		gainFrag = 0
		gainMatName = matName
	end
	gainGold += gold
	gainMats += mats
	gainCrystals += crystals or 0
	gainFrag += frag or 0
	gainUntil = now + GAIN_SECONDS
	local parts = {}
	if gainGold > 0 or gainMats + gainCrystals == 0 then
		table.insert(parts, "골드 +" .. Formulas.formatNumber(gainGold))
	end
	if gainMats > 0 then
		table.insert(parts, string.format("%s +%s", matName, Formulas.formatNumber(gainMats)))
	end
	if gainCrystals > 0 then
		table.insert(parts, "수정 +" .. Formulas.formatNumber(gainCrystals))
	end
	if gainFrag > 0 then
		table.insert(parts, string.format("별 조각 +%d", gainFrag))
	end
	gainLabel.Text = table.concat(parts, " · ")
	gainLabel.Visible = true
end

-- 큰 글씨 알림(새 화살을 얻었을 때 등).
-- rank 는 Banner 의 차례. 큰 소식이 작은 소식에 덮이지 않는다.
function Hud.banner(title: string, sub: string, color: Color3?, rank: number?)
	if Hud.hushLeft() > 0 and (rank or Banner.PRIZE) < Banner.GOLDEN then
		return
	end
	Banner.show(title, sub, color or Theme.Ui.accent, rank or Banner.PRIZE)
end

-- 강화를 샀을 때 글자가 떠오르는 자리: 화살 카드의 강화 단추 위.
function Hud.buyPopAt(): UDim2
	if panelOpen then
		return UDim2.new(0.5, 0, 0, 64)
	end
	local at = arrowCard.Position.X
	return UDim2.new(at.Scale, at.Offset + arrowCard.Size.X.Offset / 2 - 84, 1, -arrowCard.Size.Y.Offset - 14)
end

-- 가진 골드를 적는다. 늘면 세어 오르고, 한꺼번에 많이 늘면 한 번 튄다. 줄면 바로 적는다.
local function showGold(gold: number)
	if gold == countTo then
		return
	end
	local now = os.clock()
	if countTo < 0 or gold < countTo then
		countFrom = gold
	else
		countFrom += (countTo - countFrom) * math.clamp((now - countAt) / COUNT_SECONDS, 0, 1)
		if gold - countTo > countTo * 0.05 and now - jumpedAt > 1 and not ClientState.reduced() then
			jumpedAt = now
			goldScale.Scale = 1.15
			TweenService:Create(goldScale, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end
	end
	countTo = gold
	countAt = now
end

local function stepGold()
	if countTo < 0 then
		return
	end
	local t = (os.clock() - countAt) / COUNT_SECONDS
	local value = if t >= 1 then countTo else math.floor(countFrom + (countTo - countFrom) * t)
	local text = Formulas.formatNumber(value)
	if goldLabel.Text ~= text then
		goldLabel.Text = text
	end
end

local function buildResources()
	local bar = Ui.panel({
		Name = "Resources",
		Size = UDim2.fromOffset(RESOURCE_WIDTH, RESOURCE_HEIGHT),
		BackgroundTransparency = 0.15,
		Parent = root,
	})
	resourceBar = bar
	Ui.padding(bar, 12, 0)
	local layout = Ui.list(bar, Enum.FillDirection.Horizontal, 14)
	layout.VerticalAlignment = Enum.VerticalAlignment.Center

	local goldDot = Ui.frame({ Size = UDim2.fromOffset(16, 16), BackgroundColor3 = Theme.Gold, LayoutOrder = 1, Parent = bar })
	Ui.corner(goldDot, 8)
	goldLabel = Ui.label({
		Name = "Gold",
		Size = UDim2.fromOffset(96, 28),
		Font = Ui.FONT_BOLD,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "0",
		LayoutOrder = 2,
		Parent = bar,
	})

	goldScale = Instance.new("UIScale")
	goldScale.Parent = goldLabel

	local function makeChip(name: string, order: number, color: Color3): (Frame, TextLabel)
		local chip = Ui.frame({
			Name = name,
			Size = UDim2.fromOffset(72, 28),
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Visible = false,
			Parent = bar,
		})
		local dot = Ui.frame({
			Position = UDim2.fromOffset(0, 7),
			Size = UDim2.fromOffset(14, 14),
			Name = "Dot",
			BackgroundColor3 = color,
			Parent = chip,
		})
		Ui.corner(dot, 3)
		local count = Ui.label({
			Name = "Count",
			Position = UDim2.fromOffset(20, 0),
			Size = UDim2.fromOffset(52, 28),
			Font = Ui.FONT_BOLD,
			TextSize = 17,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "0",
			Parent = chip,
		})
		return chip, count
	end
	for tier = 1, DEEP do
		matChips[tier], matLabels[tier] = makeChip("Mat" .. tier, 2 + tier, Theme.Mats[tier] or Theme.Gold)
	end
	matChips[1].Visible = true
	crystalChip, crystalLabel = makeChip("Crystals", 3 + DEEP, FieldInfo.CRYSTAL)

	gainLabel = Ui.label({
		Name = "Gain",
		Size = UDim2.fromOffset(420, 24),
		Font = Ui.FONT_BOLD,
		TextSize = 17,
		TextColor3 = Theme.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeTransparency = 0.4,
		Visible = false,
		Parent = root,
	})
end

local function buildTarget()
	targetFrame = Ui.panel({
		Name = "Target",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 66),
		Size = UDim2.fromOffset(520, TARGET_HEIGHT),
		BackgroundTransparency = 0.15,
		Visible = false,
		Parent = root,
	})
	-- 이름과 설명은 가운데에 둔다(작은 창에서는 로블록스 채팅 창이 이 막대의 왼쪽 끝을 가릴 수 있다).
	targetName = Ui.label({
		Name = "Title",
		ZIndex = 2,
		Position = UDim2.fromOffset(14, 6),
		Size = UDim2.new(1, -28, 0, 24),
		Font = Ui.FONT_BLACK,
		TextSize = 19,
		Parent = targetFrame,
	})
	targetHp = Ui.label({
		Name = "Hp",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 6),
		Size = UDim2.fromOffset(170, 24),
		Font = Ui.FONT_BOLD,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = targetFrame,
	})
	local track = Ui.frame({
		Name = "Track",
		Position = UDim2.fromOffset(14, 34),
		Size = UDim2.new(1, -28, 0, 16),
		BackgroundColor3 = Theme.Ui.panelLight,
		Parent = targetFrame,
	})
	targetTrack = track
	Ui.corner(track, 8)
	targetFill = Ui.frame({
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Ui.hpGate,
		Parent = track,
	})
	Ui.corner(targetFill, 8)
	targetSub = Ui.label({
		Name = "Sub",
		Position = UDim2.fromOffset(14, 61),
		Size = UDim2.new(1, -28, 0, 22),
		TextSize = 16,
		TextColor3 = Theme.Ui.textDim,
		TextStrokeTransparency = 0.5,
		Parent = targetFrame,
	})
	-- 둘째 막대: 다음 화살이 반드시 나오는 때까지 얼마나 왔는가.
	pityTrack = Ui.frame({
		Name = "PityTrack",
		Position = UDim2.fromOffset(14, 53),
		Size = UDim2.new(1, -28, 0, 6),
		BackgroundColor3 = Theme.Ui.panelLight,
		Visible = false,
		Parent = targetFrame,
	})
	Ui.corner(pityTrack, 3)
	pityFill = Ui.frame({ Name = "Pity", Size = UDim2.fromScale(0, 1), Parent = pityTrack })
	Ui.corner(pityFill, 3)
	rainLabel = Ui.label({
		Name = "Rain",
		Position = UDim2.fromOffset(14, 6),
		Size = UDim2.fromOffset(130, 24),
		Font = Ui.FONT_BOLD,
		TextSize = 14,
		TextColor3 = Theme.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
		Parent = targetFrame,
	})
end

-- 폭풍 게이지: 맞힐수록 차오르고, 폭풍 동안에는 남은 시간만큼 줄어든다.
local function buildStorm()
	stormFrame = Ui.frame({
		Name = "Storm",
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(RESOURCE_WIDTH, STORM_HEIGHT),
		BackgroundColor3 = Theme.Ui.panelLight,
		BackgroundTransparency = 0.15,
		Parent = root,
	})
	Ui.corner(stormFrame, 8)
	stormEdge = Ui.stroke(stormFrame, Theme.Ui.crit, 3)
	stormEdge.Transparency = 1
	stormFill = Ui.frame({
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Ui.accent,
		Parent = stormFrame,
	})
	Ui.corner(stormFill, 8)
	stormLabel = Ui.label({
		Name = "Label",
		Size = UDim2.fromScale(1, 1),
		Font = Ui.FONT_BOLD,
		TextSize = 14,
		TextStrokeTransparency = 0.5,
		ZIndex = 2,
		Parent = stormFrame,
	})
	-- 막대가 차오르는 끝에는 구름과 거기서 떨어지는 화살 둘을 그린다. 다 차면 무엇이 오는지 글 없이 안다.
	local icon = Ui.frame({
		Name = "Cloud",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(34, 20),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = stormFrame,
	})
	for index, puff in { { 2, 4, 11 }, { 10, 0, 14 }, { 21, 4, 11 } } do
		local part = Ui.frame({
			Name = "Puff" .. index,
			Position = UDim2.fromOffset(puff[1], puff[2]),
			Size = UDim2.fromOffset(puff[3], puff[3]),
			BackgroundColor3 = Color3.fromRGB(214, 222, 240),
			ZIndex = 2,
			Parent = icon,
		})
		Ui.corner(part, puff[3] // 2)
	end
	for index, x in { 11, 21 } do
		Ui.frame({
			Name = "Arrow" .. index,
			Position = UDim2.fromOffset(x, 13),
			Size = UDim2.fromOffset(3, 7),
			BackgroundColor3 = Theme.Ui.crit,
			ZIndex = 3,
			Parent = icon,
		})
	end
end

local function buildArrowCard()
	local card = Ui.panel({
		Name = "ArrowCard",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(430, CARD_HEIGHT),
		BackgroundTransparency = 0.15,
		Parent = root,
	})
	arrowCard = card
	arrowName = Ui.label({
		Name = "ArrowName",
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.fromOffset(240, 26),
		Font = Ui.FONT_BLACK,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = card,
	})
	arrowStats = Ui.label({
		Name = "ArrowStats",
		Position = UDim2.fromOffset(16, 36),
		Size = UDim2.fromOffset(250, 44),
		TextSize = 15,
		TextColor3 = Theme.Ui.textDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Parent = card,
	})
	upgradeButton = Ui.button({
		Name = "UpgradeButton",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 10),
		Size = UDim2.fromOffset(140, 32),
		Text = withKey("강화", "E"),
		Parent = card,
	})
	Ui.corner(upgradeButton, 8)
	skinButton = Ui.button({
		Name = "SkinButton",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 48),
		Size = UDim2.fromOffset(140, 30),
		BackgroundColor3 = Theme.Ui.panelLight,
		TextColor3 = Theme.Ui.text,
		Text = withKey("스킨·설정", "K"),
		Parent = card,
	})
	Ui.corner(skinButton, 8)
	-- 다음 빛까지 얼마나 왔는가.
	lightLabel = Ui.label({
		Name = "NextLight",
		Position = UDim2.fromOffset(16, 80),
		Size = UDim2.new(1, -32, 0, 15),
		TextSize = 13,
		TextColor3 = Theme.Ui.textDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = card,
	})
	local lightTrack = Ui.frame({
		Name = "LightTrack",
		Position = UDim2.fromOffset(14, 96),
		Size = UDim2.new(1, -28, 0, 4),
		BackgroundColor3 = Theme.Ui.panelLight,
		Parent = card,
	})
	Ui.corner(lightTrack, 2)
	lightFill = Ui.frame({ Name = "Fill", Size = UDim2.fromScale(0, 1), Parent = lightTrack })
	Ui.corner(lightFill, 2)

	upgradeButton.Activated:Connect(function()
		Sfx.play("click")
		if onUpgrade then
			onUpgrade()
		end
	end)
	skinButton.Activated:Connect(function()
		Sfx.play("click")
		if onSkins then
			onSkins()
		end
	end)

	hintLabel = Ui.label({
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -112),
		Size = UDim2.fromOffset(820, 30),
		Font = Ui.FONT_BOLD,
		TextSize = 20,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.35,
		Text = "불러오는 중…",
		Parent = root,
	})
end

-- 손이 자주 가는 단추들: 계속 쏘기, 모두 사기, 환생(활시위), 성 옮기기.
local function buildSideButtons()
	local function side(name: string, text: string, key: string, run: () -> ()): TextButton
		local button = Ui.button({
			Name = name,
			BackgroundColor3 = Theme.Ui.panelLight,
			TextColor3 = Theme.Ui.text,
			TextSize = 16,
			Text = withKey(text, key),
			Parent = root,
		})
		Ui.corner(button, 8)
		button.Activated:Connect(function()
			Sfx.play("click")
			run()
		end)
		return button
	end

	autoButton = side("AutoButton", "계속 쏘기", "T", Hud.toggleAuto)
	buyAllButton = side("BuyAllButton", "모두 사기", "F", Hud.buyAll)
	buyAllButton.BackgroundColor3 = Theme.Ui.good
	buyAllButton.TextColor3 = Color3.fromRGB(30, 24, 10)
	buyAllButton.Visible = false
	nextButton = side("NextButton", "다음 성으로", "G", Hud.goNext)
	nextButton.BackgroundColor3 = Theme.Ui.accent
	nextButton.TextColor3 = Color3.fromRGB(30, 24, 10)
	nextButton.Visible = false
	backButton = side("BackButton", "앞 성으로", "", Hud.goBack)
	backButton.TextSize = 14
	backButton.Visible = false

	-- 환생 단추. 아래쪽 줄이 활시위가 닳은 정도다.
	rebirthButton = side("RebirthButton", "", "R", function()
		if onRebirth then
			onRebirth()
		end
	end)
	rebirthButton.ClipsDescendants = true
	wearLabel = Ui.label({
		Name = "Wear",
		Size = UDim2.new(1, 0, 1, -8),
		Font = Ui.FONT_BOLD,
		TextSize = 15,
		ZIndex = 2,
		Parent = rebirthButton,
	})
	local track = Ui.frame({
		Name = "Track",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 8, 1, -5),
		Size = UDim2.new(1, -16, 0, 5),
		BackgroundColor3 = Theme.Ui.panel,
		Parent = rebirthButton,
	})
	Ui.corner(track, 3)
	wearFill = Ui.frame({
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Ui.accent,
		Parent = track,
	})
	Ui.corner(wearFill, 3)
	glow = Ui.stroke(rebirthButton, Theme.Gold, 6)
	glow.Transparency = 1

	FireControl.autoChanged:Connect(function(on: boolean, idle: boolean)
		autoButton.Text = withKey(if on then "쏘는 중 · 멈추기" else "계속 쏘기", "T")
		autoButton.BackgroundColor3 = if on then Theme.Ui.good else Theme.Ui.panelLight
		autoButton.TextColor3 = if on then Color3.fromRGB(30, 24, 10) else Theme.Ui.text
		if idle then
			Hud.toast("한동안 조작이 없어 쏘기를 멈췄습니다", Theme.Ui.textDim)
			return -- 저절로 멈춘 것은 사람이 고른 설정이 아니다. 저장해 둔 설정은 그대로 둔다
		end
		knowsAuto = true
		Net.Action:FireServer("Auto", on)
	end)
end

-- 처음 온 사람이 한참 누르고 있었으면 "계속 쏘기" 단추를 금빛으로 알려 준다. 한 번 써 보면 다시 안 한다.
local function stepAuto(dt: number)
	local state = ClientState.get()
	if knowsAuto or not state or state.profile.rebirths > 0 or FireControl.auto() then
		return
	end
	if FireControl.isFiring() then
		heldSeconds += dt
	end
	if heldSeconds >= AUTO_AFTER then
		autoButton.BackgroundColor3 = Theme.Gold
		autoButton.TextColor3 = Color3.fromRGB(30, 24, 10)
	end
end

function Hud.toggleAuto()
	FireControl.setAuto(not FireControl.auto())
end

function Hud.buyAll()
	local state = ClientState.get()
	if state and Rules.canBuyAny(state.profile) then
		Net.Action:FireServer("BuyAll")
	end
end

-- 지금 서 있는 성의 번호. 성 앞이 아니면 0.
local function standing(): number
	return if shownZone > 0 then ClientState.stageAt(shownZone) else 0
end

function Hud.goNext()
	local state = ClientState.get()
	local best = if state then Profile.bestOwned(state.profile) else 0
	if best > 0 and standing() ~= best and not held then
		Net.Action:FireServer("Go", best)
	end
end

-- 바로 앞 번호의 성으로. 막혔을 때 골드를 모으러 갈 수 있다.
function Hud.goBack()
	local at = standing()
	if at > 1 then
		Net.Action:FireServer("Go", at - 1)
	end
end

local function buildOverlays()
	-- 오른쪽 위에는 로블록스 순위표가 있으므로 알림은 왼쪽에 둔다.
	toastList = Ui.frame({
		Name = "Toasts",
		Size = UDim2.fromOffset(TOAST_WIDTH, 200),
		BackgroundTransparency = 1,
		Parent = root,
	})
	Ui.list(toastList, Enum.FillDirection.Vertical, 6)

	-- 저장이 안 되는 접속이면 알림 목록 맨 위에 계속 띄워 둔다.
	saveLabel = Ui.label({
		Name = "SaveWarning",
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 0.2,
		BackgroundColor3 = Theme.Ui.panel,
		Font = Ui.FONT_BOLD,
		TextSize = 15,
		TextColor3 = Theme.Ui.bad,
		Text = "이번 접속의 진행은 저장되지 않습니다",
		LayoutOrder = -1,
		Visible = false,
		Parent = toastList,
	})
	Ui.corner(saveLabel, 8)

	bannerTitle = Ui.label({
		Name = "BannerTitle",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(900, 64),
		Font = Ui.FONT_BLACK,
		TextSize = 52,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		Parent = root,
	})
	bannerSub = Ui.label({
		Name = "BannerSub",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.3, 50),
		Size = UDim2.fromOffset(900, 32),
		Font = Ui.FONT_BOLD,
		TextSize = 24,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		Parent = root,
	})
	Banner.start(bannerTitle, bannerSub)

	-- 스튜디오에서 시험할 때만 보이는 버튼들
	-- 왼쪽에는 가진 것과 알림이 있으므로 오른쪽 가운데에 둔다.
	studioTools = Ui.frame({
		Name = "StudioTools",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(150, 274),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = root,
	})
	Ui.list(studioTools, Enum.FillDirection.Vertical, 6)
	Ui.label({
		Size = UDim2.new(1, 0, 0, 20),
		TextSize = 13,
		TextColor3 = Theme.Ui.textDim,
		TextStrokeTransparency = 0.5,
		Text = "시험 도구(스튜디오 전용)",
		LayoutOrder = 0,
		Parent = studioTools,
	})
	for order, item in
		{
			{ "골드·재료 받기", "DebugGold" },
			{ "다음 화살 받기", "DebugArrow" },
			{ "폭풍·황금 보스", "DebugStorm" },
			{ "3단계 뛰기", "DebugLeap" },
			{ "레벨 올리기", "DebugLevel" },
			{ "거인 부르기", "DebugGiant" },
			{ "처음부터 다시", "DebugReset" },
		}
	do
		local button = Ui.button({
			Name = item[2],
			Size = UDim2.new(1, 0, 0, 30),
			BackgroundColor3 = Theme.Ui.panelLight,
			TextColor3 = Theme.Ui.text,
			TextSize = 14,
			Text = item[1],
			LayoutOrder = order,
			Parent = studioTools,
		})
		Ui.corner(button, 6)
		button.Activated:Connect(function()
			Net.Action:FireServer(item[2])
		end)
	end
end

-- 지금의 배율.
local function factorOf(): number
	local drawn = root:FindFirstChildOfClass("UIScale")
	return if drawn then drawn.Scale else 1
end

-- 손가락으로 누르는 단추의 높이와 사이(배율을 나눈 값).
function Hud.finger(): (number, number)
	local factor = factorOf()
	return math.max(48, math.ceil(FINGER / factor)), math.max(6, math.ceil(6 / factor))
end

-- 휴대전화 단추의 글자 크기. 작은 화면에서도 실제로 11픽셀은 넘는다.
local function touchText(): number
	return math.max(16, math.ceil(11.5 / factorOf()))
end
Hud.touchText = touchText

-- 배율을 나눈 화면의 너비.
function Hud.width(): number
	return gui.AbsoluteSize.X / factorOf()
end

-- 휴대전화의 오른쪽 위에는 단추를 세 칸씩 세 줄로 놓고, 넷째 줄에는 스킬 단추 하나만 둔다. column 1 이 맨 오른쪽이다.
local GRID_TOP = 8
local function cellWidth(): number
	return math.max(150, math.ceil(CELL_WIDTH / factorOf()))
end

function Hud.cell(button: GuiObject, column: number, row: number)
	local tall, gap = Hud.finger()
	local wide = cellWidth()
	button.AnchorPoint = Vector2.new(1, 0)
	button.Size = UDim2.fromOffset(wide, tall)
	button.Position = UDim2.new(1, -16 - (column - 1) * (wide + gap), 0, GRID_TOP + (row - 1) * (tall + gap))
end

-- 휴대전화에서 발사 단추의 왼쪽 끝(배율을 나눈 값). 창은 이보다 왼쪽에 둔다.
function Hud.fireLeft(): number
	return fireButton.Position.X.Offset / factorOf()
end

-- 넷째 줄이 발사와 점프 단추에 닿는 아주 작은 화면에서는 넷째 줄의 단추를 단추들의 왼쪽, 이름판의 글 아래에 둔다.
local function lastBlocked(): boolean
	local tall, gap = Hud.finger()
	return GRID_TOP + 3 * (tall + gap) + tall > (fireButton.Position.Y.Offset - 4) / factorOf()
end

function Hud.lastCell(button: GuiObject)
	Hud.cell(button, 1, 4)
	local factor = factorOf()
	local _, gap = Hud.finger()
	if lastBlocked() then
		button.Position = UDim2.new(1, -16 - 3 * (cellWidth() + gap), 0, math.ceil((STRIP_HEIGHT + 2) / factor) + touchText() * 2 + 8)
	end
end

-- 휴대전화. 맨 위에 가진 것과 얇은 목표 체력 띠가 나란히, 그 아래 왼쪽에 성을 옮기는 단추, 얻은 것 한 줄, 알림과 큰 글씨가 번갈아 쓰는 자리.
-- 오른쪽 위는 단추 아홉 칸, 오른쪽 아래는 점프와 발사, 아래 가운데는 화살 카드와 폭풍 게이지와 안내 글이다.
local function placeTouch()
	local factor = factorOf()
	local width, height = gui.AbsoluteSize.X / factor, gui.AbsoluteSize.Y / factor
	local tall, gap = Hud.finger()
	local right = width - 16 - 3 * cellWidth() - 3 * gap -- 단추 아홉 칸의 왼쪽 끝
	local room = right - 16

	Hud.cell(autoButton, 1, 2)
	Hud.cell(rebirthButton, 2, 2)
	Hud.cell(buyAllButton, 1, 3)

	resourceBar.AnchorPoint = Vector2.new(0, 0)
	resourceBar.Position = UDim2.fromOffset(16, GRID_TOP)
	resourceBar.Size = UDim2.fromOffset(math.min(TOUCH_RESOURCES, room), RESOURCE_HEIGHT)
	-- 이름판은 얇은 띠다. 체력 막대 위에 이름을 적는다. 설명은 그 아래에 잠깐만 뜬다.
	local stripLeft = 16 + resourceBar.Size.X.Offset + 6
	local stripWidth = math.max(60, math.min(math.ceil(STRIP_WIDTH / factor), right - stripLeft))
	local stripHeight = math.ceil(STRIP_HEIGHT / factor)
	targetFrame.Size = UDim2.fromOffset(stripWidth, stripHeight)
	targetFrame.Position = UDim2.fromOffset(stripLeft + stripWidth / 2, 2)
	targetName.Position = UDim2.fromOffset(4, 0)
	targetName.Size = UDim2.new(1, -8, 1, 0)
	targetName.TextSize = touchText()
	targetHp.Visible = false
	targetTrack.Position = UDim2.new()
	targetTrack.Size = UDim2.fromScale(1, 1)
	targetSub.Position = UDim2.fromOffset(0, stripHeight + 2)
	targetSub.Size = UDim2.new(1, 0, 0, touchText() * 2 + 6)
	targetSub.TextSize = touchText()
	targetSub.TextWrapped = true
	local travelTop = GRID_TOP + RESOURCE_HEIGHT + 6
	local nextWide, backWide = math.max(170, math.ceil(84 / factor)), math.max(130, math.ceil(64 / factor))
	local apart = math.ceil(12 / factor)
	local from = 16
	backButton.Position = UDim2.fromOffset(from + backWide, travelTop)
	backButton.Size = UDim2.fromOffset(backWide, tall)
	nextButton.Position = UDim2.fromOffset(from + backWide + apart + nextWide / 2, travelTop)
	nextButton.Size = UDim2.fromOffset(nextWide, tall)
	gainLabel.Position = UDim2.fromOffset(20, travelTop + tall + 2)
	gainLabel.Size = UDim2.fromOffset(if lastBlocked() then math.min(420, right - cellWidth() - 26) else 420, 24)

	-- 아래. 카드와 안내 글은 발사 단추의 왼쪽에 둔다.
	local limit = fireButton.Position.X.Offset / factor - 12
	local cardHeight = math.max(CARD_HEIGHT, tall + 12)
	local center = math.min(width / 2, limit - 215)
	arrowCard.Size = UDim2.fromOffset(430, cardHeight)
	arrowCard.Position = UDim2.new(0, center, 1, -14)
	upgradeButton.Size = UDim2.fromOffset(150, tall)
	upgradeButton.Position = UDim2.new(1, -8, 0, (cardHeight - tall) / 2)
	lightLabel.Size = UDim2.fromOffset(246, 15);
	(lightFill.Parent :: Frame).Size = UDim2.fromOffset(246, 4)
	local stormTop = 14 + cardHeight + 6
	stormFrame.Position = UDim2.new(0, center, 1, -stormTop)
	stormFrame.Size = UDim2.fromOffset(430, STORM_HEIGHT)
	local hintTall = touchText() + 10
	local hintWide = math.min(if width / 2 + 360 <= limit then 720 else 620, limit - 16)
	hintLabel.TextSize = math.max(20, touchText() - 1)
	hintLabel.Size = UDim2.fromOffset(hintWide, hintTall)
	hintLabel.Position = UDim2.new(0, math.min(width / 2, limit - hintWide / 2), 1, -(stormTop + STORM_HEIGHT + 6))

	-- 남은 가운데 왼쪽: 알림과 큰 글씨.
	local top = travelTop + tall + 28
	toastRoom = math.max(40, height - stormTop - STORM_HEIGHT - 6 - hintTall - 4 - top)
	toastList.Position = UDim2.fromOffset(16, top)
	toastList.Size = UDim2.fromOffset(math.min(TOAST_WIDTH, room), toastRoom)
	local wide = math.min(700, room)
	local size = math.min(1, wide / 700, toastRoom / 100)
	local bannerTop = math.max(top, height - stormTop - STORM_HEIGHT - 10 - hintTall - 110 * size) -- 큰 글씨는 보스의 얼굴 아래에 뜬다
	local x = math.min(width / 2, right - wide / 2)
	Banner.size = size
	bannerTitle.Size = UDim2.fromOffset(wide, 62 * size)
	bannerTitle.Position = UDim2.fromOffset(x, bannerTop + 31 * size)
	bannerSub.Size = UDim2.fromOffset(wide, 30 * size)
	bannerSub.TextSize = math.floor(24 * size)
	bannerSub.Position = UDim2.fromOffset(x, bannerTop + 79 * size)
end

-- 조작 장치에 맞춰 화면 요소의 자리를 잡는다.
--  · 휴대전화·태블릿: 로블록스 채팅 창이 평소에 닫혀 있으므로 왼쪽 위를 쓴다(아래쪽은 조작에 쓰인다).
--  · PC·게임패드: 왼쪽 위에는 채팅 창, 오른쪽 위에는 접속자 목록이 뜬다. 그 자리를 비워 두고
--    가진 것은 아래 화살 카드 위에, 알림은 채팅 창보다 아래(왼쪽 가운데)에 둔다.
local function placeHud()
	local touch = InputMode.get() == "touch"
	skinButton.Visible = not touch
	for _, button in { autoButton, buyAllButton, nextButton, backButton, upgradeButton } do
		button.TextSize = if touch then touchText() elseif button == backButton then 14 else 16
		button.TextWrapped = touch
	end
	wearLabel.TextSize = if touch then touchText() else 15
	wearLabel.TextWrapped = touch
	if touch then
		placeTouch()
	else
		local cardTop = 14 + CARD_HEIGHT
		resourceBar.AnchorPoint = Vector2.new(0.5, 1)
		resourceBar.Position = UDim2.new(0.5, 0, 1, -(cardTop + 6))
		gainLabel.Position = UDim2.new(0, 20, LEFT_COLUMN_SCALE, 0)
		-- 화살 카드의 오른쪽에 환생과 계속 쏘기, 왼쪽에 모두 사기.
		local side = RESOURCE_WIDTH / 2 + 8
		rebirthButton.AnchorPoint = Vector2.new(0, 1)
		rebirthButton.Size = UDim2.fromOffset(170, 46)
		rebirthButton.Position = UDim2.new(0.5, side, 1, -14)
		autoButton.AnchorPoint = Vector2.new(0, 1)
		autoButton.Size = UDim2.fromOffset(170, 36)
		autoButton.Position = UDim2.new(0.5, side, 1, -66)
		buyAllButton.AnchorPoint = Vector2.new(1, 1)
		buyAllButton.Size = UDim2.fromOffset(130, 46)
		buyAllButton.Position = UDim2.new(0.5, -side, 1, -14)
		nextButton.Position = UDim2.new(0.5, 0, 0, 104)
		nextButton.Size = UDim2.fromOffset(180, 36)
		backButton.Position = UDim2.new(0.5, -98, 0, 104)
		backButton.Size = UDim2.fromOffset(100, 36)
		bannerTitle.Position = UDim2.fromScale(0.5, 0.3)
		bannerSub.Position = UDim2.new(0.5, 0, 0.3, 50)
		toastList.Position = UDim2.new(0, 16, LEFT_COLUMN_SCALE, 30)
		targetFrame.Position = UDim2.new(0.5, 0, 0, 12)
		targetFrame.Size = UDim2.fromOffset(520, TARGET_HEIGHT)
		targetName.Position = UDim2.fromOffset(14, 6)
		targetName.Size = UDim2.new(1, -28, 0, 24)
		targetName.TextSize = 19
		targetHp.Visible = true
		targetTrack.Position = UDim2.fromOffset(14, 34)
		targetTrack.Size = UDim2.new(1, -28, 0, 16)
		targetSub.Position = UDim2.fromOffset(14, 61)
		targetSub.Size = UDim2.new(1, -28, 0, 22)
		targetSub.TextSize = 16
		targetSub.TextWrapped = false
		targetSub.Visible = true
		resourceBar.Size = UDim2.fromOffset(RESOURCE_WIDTH, RESOURCE_HEIGHT)
		arrowCard.Size = UDim2.fromOffset(RESOURCE_WIDTH, CARD_HEIGHT)
		arrowCard.Position = UDim2.new(0.5, 0, 1, -14)
		upgradeButton.Size = UDim2.fromOffset(140, 32)
		upgradeButton.Position = UDim2.new(1, -14, 0, 10)
		lightLabel.Size = UDim2.new(1, -32, 0, 15);
		(lightFill.Parent :: Frame).Size = UDim2.new(1, -28, 0, 4)
		toastRoom = math.huge
		toastList.Size = UDim2.fromOffset(TOAST_WIDTH, 200)
		Banner.size = 1
		bannerTitle.Size = UDim2.fromOffset(900, 64)
		bannerSub.Size = UDim2.fromOffset(900, 32)
		bannerSub.TextSize = 24
		hintLabel.TextSize = 20
		local stormTop = cardTop + 6 + RESOURCE_HEIGHT + 6
		stormFrame.Position = UDim2.new(0.5, 0, 1, -stormTop)
		stormFrame.Size = UDim2.fromOffset(RESOURCE_WIDTH, STORM_HEIGHT)
		hintLabel.Size = UDim2.fromOffset(820, 30)
		hintLabel.Position = UDim2.new(0.5, 0, 1, -(stormTop + STORM_HEIGHT + 6))
	end
	nextButton.AnchorPoint = Vector2.new(0.5, 0)
	backButton.AnchorPoint = Vector2.new(1, 0)
	autoButton.Text = withKey(if FireControl.auto() then "쏘는 중 · 멈추기" else "계속 쏘기", "T")
	buyAllButton.Text = withKey("모두 사기", "F")
	nextButton.Text = withKey("다음 성으로", "G")
	upgradeButton.Text = withKey("강화", "E")
	skinButton.Text = withKey("스킨·설정", "K")
	Hud.placed:Fire(touch)
end

local watchedJump: GuiObject? = nil

-- 터치용 발사 버튼을 점프 버튼 바로 왼쪽에 둔다.
local function placeFireButton()
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local touchGui = playerGui and playerGui:FindFirstChild("TouchGui")
	local jump = touchGui and touchGui:FindFirstChild("JumpButton", true)
	if jump and jump:IsA("GuiObject") and jump.AbsoluteSize.X > 0 then
		-- 화면을 돌리거나 창 크기가 바뀌어 점프 버튼이 옮겨지면 따라간다.
		if watchedJump ~= jump then
			watchedJump = jump
			jump:GetPropertyChangedSignal("AbsolutePosition"):Connect(placeFireButton)
			jump:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeFireButton)
		end
		local size = jump.AbsoluteSize.X
		local offset = jump.AbsolutePosition - gui.AbsolutePosition
		fireButton.Size = UDim2.fromOffset(size, size)
		fireButton.Position = UDim2.fromOffset(offset.X - size - 18, offset.Y)
		placeHud()
		return
	end
	-- 점프 버튼을 찾지 못하면 로블록스 기본 배치와 같은 식으로 자리를 잡는다.
	local view = gui.AbsoluteSize
	local small = math.min(view.X, view.Y) <= 500
	local size = if small then 70 else 120
	local jumpX = view.X - (size * 1.5 - 10)
	local jumpY = if small then view.Y - size - 20 else view.Y - size * 1.75
	fireButton.Size = UDim2.fromOffset(size, size)
	fireButton.Position = UDim2.fromOffset(jumpX - size - 18, jumpY)
	placeHud()
end

local function buildFireButton()
	fireButton = Ui.button({
		Name = "FireButton",
		BackgroundColor3 = Theme.Ui.accent,
		BackgroundTransparency = 0.25,
		Font = Ui.FONT_BLACK,
		TextSize = 20,
		Text = "발사",
		Visible = InputMode.get() == "touch",
		Parent = gui,
	})
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = fireButton
	Ui.stroke(fireButton, Color3.new(1, 1, 1), 2)

	placeFireButton()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeFireButton)
	-- 점프 버튼은 캐릭터가 생긴 뒤에 나타나므로 조금 뒤에 다시 맞춘다.
	for _, seconds in { 1, 3, 6 } do
		task.delay(seconds, placeFireButton)
	end
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if playerGui then
		playerGui.ChildAdded:Connect(function(child: Instance)
			if child.Name == "TouchGui" then
				task.delay(0.5, placeFireButton)
			end
		end)
	end
end

local function neverUpgraded(profile: Types.Profile): boolean
	if profile.speedLv + profile.critLv + profile.stormLv + profile.powerLv + profile.magnetLv + profile.rebirths > 0 then
		return false
	end
	for tier = 1, Config.TIERS do
		if profile.enh[tier] > 0 then
			return false
		end
	end
	return true
end

-- 화면 아래에 띄우는 "지금 할 일" 한 줄.
local function hintFor(profile: Types.Profile): string
	if profile.rebirths > 0 then
		-- 한 번 환생한 사람은 할 일을 안다. 막혔을 때만 알려 준다.
		return if Rules.rebirthPays(profile) then "다음 화살까지 멉니다. 지금 환생하면 더 빨리 세집니다" else ""
	end
	if not profile.gates[1] then
		local mode = InputMode.get()
		if mode == "touch" then
			return "1번 성문 앞에서 발사 버튼을 누르고 있으세요"
		elseif mode == "pad" then
			return "1번 성문 앞에서 오른쪽 트리거(R2)를 누르고 있으세요"
		end
		return "1번 성문을 겨누고 마우스 왼쪽 버튼을 누르고 있으세요"
	end
	if profile.kills[1] == 0 then
		return "성문에서 나온 보스를 쓰러뜨리세요"
	end
	if neverUpgraded(profile) and Rules.canBuyAny(profile) then
		return "강화 버튼" .. Hud.keyHint("E") .. "을 눌러 더 세게 만들 수 있습니다"
	end

	local best = Profile.bestOwned(profile)
	if Rules.canRebirth(profile) then
		return "환생하면 별을 받고 더 빨리 세집니다"
	end
	local broken = if best <= Config.TIERS then profile.gates[best] else profile.tierGate >= best
	if not broken then
		return string.format("%s %d번 성문을 부술 수 있습니다", Korean.by(Formulas.arrowDef(best).name), best)
	end
	if best < Config.MAX_STAGE then
		return string.format(
			"%d번 성의 %s 잡으면 확률로 %s 나옵니다",
			best,
			Korean.object(Formulas.stageDef(best).bossName),
			Korean.subject(Formulas.arrowDef(best + 1).name)
		)
	end
	for _, def in Config.BossSkins do
		if not Profile.hasEarnedSkin(profile, def.id) then
			return string.format(
				"%d번 성의 %s 낮은 확률로 %s 스킨을 떨어뜨립니다",
				def.stage,
				Korean.subject(Config.Stages[def.stage].bossName),
				skinName(def.id)
			)
		end
	end
	return "모든 화살을 모았습니다!"
end

-- 재료 열 가지를 다 늘어놓을 자리가 없으므로 지금 쓰는 것만 보여 준다:
-- 든 화살을 강화하는 재료, 서 있는 성에서 나오는 재료, 가장 좋은 화살의 재료. (모두 보려면 강화 창)
local function matsToShow(profile: Types.Profile, most: number): { [number]: boolean }
	local show: { [number]: boolean } = {}
	local count = 0
	for _, number in { profile.equipped, standing(), Profile.bestOwned(profile) } do
		local tier = math.min(number, DEEP)
		local have = if tier == DEEP then profile.tier > 0 else tier >= 1 and (profile.owned[tier] or profile.mats[tier] > 0)
		if tier >= 1 and not show[tier] and count < most and have then
			show[tier] = true
			count += 1
		end
	end
	return show
end

local function refresh(state: Types.PublicState)
	local profile = state.profile
	shownGold, shownCrystals = profile.gold, profile.crystals
	shownMats = Formulas.matsOf(profile, profile.equipped)
	showGold(profile.gold)
	stepGold()
	-- 수정은 채석장이 열린 뒤부터 보인다. 그만큼 재료 칸을 하나 줄인다.
	local crystals = Rules.placeOpen(profile, "rock")
	crystalChip.Visible = crystals
	crystalLabel.Text = Formulas.formatNumber(profile.crystals)
	local most = if InputMode.get() == "touch" then MAX_MATS - 1 else MAX_MATS
	local show = matsToShow(profile, if crystals then most - 1 else most)
	for tier = 1, Config.TIERS do
		matLabels[tier].Text = Formulas.formatNumber(profile.mats[tier])
		matChips[tier].Visible = show[tier] == true
	end
	matLabels[DEEP].Text = Formulas.formatNumber(profile.tierMats)
	matChips[DEEP].Visible = show[DEEP] == true
	local dot = matChips[DEEP]:FindFirstChild("Dot")
	if dot and dot:IsA("Frame") and profile.tier > 0 then
		dot.BackgroundColor3 = Ui.arrowColor(profile.tier)
	end
	saveLabel.Visible = not state.saveOk

	local tier = profile.equipped
	local level = Formulas.enhOf(profile, tier)
	local name = string.format("%d. %s", tier, Formulas.arrowDef(tier).name)
	arrowName.Text = if level > 0 then string.format("%s +%d", name, level) else name
	arrowName.TextColor3 = Ui.arrowColor(tier):Lerp(Color3.new(1, 1, 1), 0.45)
	arrowStats.Text = string.format(
		"피해 %s × %d갈래\n1초에 %s번 · 치명타 %s",
		-- 스킬이 더한 갈래는 보이기만 한다. 피해를 나누어 적어 곱이 진짜와 맞게 한다.
		Formulas.formatNumber(
			Formulas.shotDamage(profile) * Formulas.forks(tier, shownStorm, profile.rebirths) / Formulas.drawnForks(profile, shownStorm)
		),
		Formulas.drawnForks(profile, shownStorm),
		string.format("%.2f", Formulas.rate(profile)),
		Formulas.formatPercent(Formulas.critChance(profile.critLv))
	)

	arrowStats.Visible = not neverUpgraded(profile) -- 숫자는 강화를 한 번 사 본 뒤에 보인다

	local affordable = Rules.canBuyAny(profile)
	upgradeButton.Text = withKey(if affordable then "강화 가능!" else "강화", "E")
	upgradeButton.BackgroundColor3 = if affordable then Theme.Ui.good else Theme.Ui.accent

	buyAllButton.Visible = affordable and not panelOpen
	local here: Types.Place = FieldInfo.here()
	hintLabel.Text = if held then "" else saying or (if here == "castle" then hintFor(profile) else FieldInfo.hint(here))
	hintLabel.Visible = not panelOpen and hintLabel.Text ~= ""
	studioTools.Visible = state.studio
end

-- 환생할 수 있게 된 순간, 단추 테두리가 한 번 빛난다.
local function shine()
	Sfx.play("golden")
	glow.Transparency = 0
	local seconds = if ClientState.reduced() then 3 else 1.6
	TweenService:Create(glow, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
end

-- 1초에 한 번 부드럽게 오가는 값(0~1). 움직임을 줄인 사람에게는 멈춰 있다.
local function breathe(): number
	return if ClientState.reduced() then 0.5 else 0.5 + 0.5 * math.sin(os.clock() * math.pi * 2)
end

-- 빛의 단계가 올랐다. 큰 글씨 대신 화살 카드에 적는다.
function Hud.lightUp(level: number)
	lightNews = string.format("빛의 단계 %d · %s!", level, Config.Light[level].name)
	lightNewsUntil = os.clock() + LIGHT_NEWS
end

-- 다음 빛까지: 지금 단계의 힘과 다음 단계의 힘 사이를 배수로 잰다.
local function refreshLight()
	local state = ClientState.get()
	if not state then
		return
	end
	local track = lightFill.Parent :: Frame
	if os.clock() < lightNewsUntil then
		lightLabel.Visible, track.Visible = true, true
		lightLabel.Text = lightNews
		lightLabel.TextColor3 = Theme.Ui.accent
		lightFill.Size = UDim2.fromScale(1, 1)
		lightFill.BackgroundColor3 = Theme.Ui.accent:Lerp(Color3.new(1, 1, 1), breathe() * 0.5)
		return
	end
	lightLabel.TextColor3 = Theme.Ui.textDim
	local peak = state.profile.peak
	local level = Formulas.lightLevel(peak)
	local coming = if level < Config.LIGHT_MAX then Config.Light[level + 1] else nil
	local show = coming ~= nil and not neverUpgraded(state.profile)
	lightLabel.Visible = show
	track.Visible = show
	if not coming then
		return
	end
	local floor = math.max(Config.Light[level].need, 10)
	local ratio = math.clamp(math.log(math.max(peak, floor) / floor) / math.log(coming.need / floor), 0, 1)
	local color = Theme.light(level + 1).color
	lightLabel.Text = string.format("다음 빛 %s %d%%", coming.name, math.floor(ratio * 100))
	lightFill.Size = UDim2.fromScale(ratio, 1)
	lightFill.BackgroundColor3 = if ratio >= 0.9 then color:Lerp(Color3.new(1, 1, 1), breathe() * 0.5) else color
end

-- 활시위가 닳은 정도와 환생 단추.
-- 뛰기의 쉼에는 그대로 둔다: 별의 수나 단추가 몇 단계인지 먼저 말하지 않는다. 터질 때 한 번에 고친다(Hud.hold).
local function refreshRebirth()
	if held then
		rebirthButton.Visible = rebirthShown and not panelOpen
		return
	end
	local state = ClientState.get()
	rebirthButton.Visible, rebirthShown = false, false
	if not state then
		return
	end
	local profile = state.profile
	-- 처음 하는 사람에게는 환생이 가까워진 뒤에 보인다.
	rebirthShown = profile.rebirths > 0 or Profile.bestOwned(profile) >= REBIRTH_FROM
	rebirthButton.Visible = rebirthShown and not panelOpen
	local worn = math.clamp(profile.wear / Formulas.wearNeed(profile.rebirths), 0, 1)
	local ready = Rules.canRebirth(profile)
	wearFill.Size = UDim2.fromScale(worn, 1)
	wearFill.BackgroundColor3 = if ready then Theme.Gold else Theme.Ui.accent
	if ready then
		local reached = Profile.bestOwned(profile)
		local stars = Formulas.rebirthStars(reached, Formulas.ownReach(profile, reached), profile.record, profile.frag)
		wearLabel.Text = withKey(string.format("환생 · 별 %d개", stars), "R")
		wearLabel.TextColor3 = Theme.Gold
	elseif worn >= 1 then
		-- 시위는 다 닳았고 화살만 모자라다.
		local need = Formulas.arrowDef(Config.Rebirth.tier).name
		wearLabel.Text = Korean.object(need) .. " 얻으면 환생!"
		wearLabel.TextColor3 = Theme.Gold
		wearFill.BackgroundColor3 = Theme.Gold
	else
		wearLabel.Text = string.format("활시위 %d%% 닳음", math.floor(worn * 100))
		wearLabel.TextColor3 = Theme.Ui.textDim
	end
	if ready and couldRebirth == false then
		shine()
	end
	wearFill.BackgroundTransparency = if worn >= 1 and not ready then 0.4 else 0
	couldRebirth = ready
end

-- 성을 옮기는 단추. 가장 높은 성 앞에 서 있으면 "다음 성으로"는 필요 없다.
local function refreshTravel()
	local state = ClientState.get()
	local best = if state then Profile.bestOwned(state.profile) else 0
	local at = standing()
	nextButton.Visible = state ~= nil and not panelOpen and at ~= best and not held
	nextButton.Text = withKey(if FieldInfo.here() == "castle" then "다음 성으로" else "성으로", "G")
	backButton.Visible = state ~= nil and not panelOpen and at > 1
	-- 두고 온 황금 보스는 달아나지 않고 기다린다. 그리로 가는 단추가 금빛이 된다.
	local here = FieldInfo.here() == "castle"
	local behind, ahead = here and at > 1 and ClientState.golden(at - 1), at ~= best and best > 0 and ClientState.golden(best)
	backButton.Text = if behind then "황금 보스!" else "앞 성으로"
	backButton.BackgroundColor3 = if behind then Theme.Gold else Theme.Ui.panelLight
	backButton.TextColor3 = if behind then Color3.fromRGB(30, 24, 10) else Theme.Ui.text
	if ahead then
		nextButton.Text = withKey("황금 보스!", "G")
	end
	-- 폭주는 새 성에서만 이어진다. 아직 안 갔으면 단추가 금빛으로 부른다.
	local wild = ClientState.rampage() > 0 and not (state and state.session.climb)
	if wild then
		nextButton.Text = withKey("폭주! 새 성", "G")
	end
	nextButton.BackgroundColor3 = if wild then Theme.Gold else Theme.Ui.accent
end

-- 폭풍 게이지를 그린다.
local function refreshStorm()
	local charge, left = ClientState.storm()
	local state = ClientState.get()
	stormFrame.Visible = state ~= nil and not panelOpen
	if not state then
		return
	end
	local wild = ClientState.rampage()
	if wild > 0 and FieldInfo.here() == "castle" and (standing() == Profile.bestOwned(state.profile) or state.session.climb) then
		stormFill.Size = UDim2.fromScale(1, 1)
		stormFill.BackgroundColor3 = Theme.Gold
		stormLabel.Text = string.format("폭주! 앞으로 %d번 한 방에!", wild)
	elseif left > 0 then
		local rush = FieldInfo.rushLeft() > 0
		local total = if rush then Config.Field.wagon.rushSeconds else Formulas.stormLength(state.profile)
		stormFill.Size = UDim2.fromScale(math.clamp(left / total, 0, 1), 1)
		-- 번쩍임을 껐으면 색이 오가지 않는다.
		local bright = not ClientState.reduced() and math.floor(left * 2) % 2 == 0 -- 1초에 한 번만 오간다
		stormFill.BackgroundColor3 = if bright then Theme.Ui.accent else Theme.Ui.crit
		stormLabel.Text = string.format("화살 폭풍! %.1f초", left)
	elseif ClientState.finaleReady() then
		stormFill.Size = UDim2.fromScale(1, 1)
		stormFill.BackgroundColor3 = Theme.Ui.crit
		stormLabel.Text = "큰 한 방!"
	else
		stormFill.Size = UDim2.fromScale(math.clamp(charge, 0, 1), 1)
		stormFill.BackgroundColor3 = Theme.Ui.accent
		stormLabel.Text = string.format("폭풍 %d%%", math.floor(charge * 100))
			.. (if Players.LocalPlayer:GetAttribute("Together") == true then " · 함께 쏴서 더 빨리!" else "")
	end
	-- 거의 찼으면 테두리가 밝아진다.
	stormEdge.Transparency = if left <= 0 and charge >= 0.85 then 0.55 - 0.45 * math.clamp((charge - 0.85) / 0.15, 0, 1) else 1
end

-- 서 있는 성 구역의 목표 체력을 보여 준다.
local function refreshTarget()
	local state = ClientState.get()
	local character = Players.LocalPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if not state or not rootPart or not rootPart:IsA("BasePart") then
		targetFrame.Visible = false
		return
	end
	local slot = Layout.zoneOf(rootPart.Position.X, rootPart.Position.Z)
	shownZone = slot or 0
	local field = FieldInfo.view()
	local touch = InputMode.get() == "touch"
	targetSub.Visible = not touch or field ~= nil
	if field and not panelOpen then
		targetFrame.Visible = true
		targetName.Text = field.title
		targetHp.Text = string.format("%s / %s", Formulas.formatNumber(field.hp), Formulas.formatNumber(field.maxHp))
		targetFill.Size = UDim2.fromScale(math.clamp(field.hp / field.maxHp, 0, 1), 1)
		targetFill.BackgroundColor3 = field.color
		targetSub.Text = field.sub
		pityTrack.Visible = false
		rainLabel.Visible = false
		targetSub.TextColor3 = Theme.Ui.textDim
		return
	end
	if not slot or panelOpen then
		targetFrame.Visible = false
		return
	end
	local stage = ClientState.stageAt(slot)

	local profile = state.profile
	local def = Formulas.stageDef(stage)
	local hp, maxHp, isBoss = ClientState.target(stage)
	targetFrame.Visible = true
	local golden, goldenLeft = ClientState.golden(stage)
	targetName.Text = if golden and isBoss
		then "황금 보스! " .. def.bossName
		elseif isBoss then string.format("%d. %s", stage, def.bossName)
		else string.format("%d. %s", stage, def.gateName)
	targetHp.Text = string.format("%s / %s", Formulas.formatNumber(hp), Formulas.formatNumber(maxHp))
	targetFill.Size = UDim2.fromScale(math.clamp(hp / maxHp, 0, 1), 1)
	targetFill.BackgroundColor3 = if golden and isBoss then Theme.Gold elseif isBoss then Theme.Ui.hpBoss else Theme.Ui.hpGate

	pityTrack.Visible = false
	local rainAt = if isBoss
			and not golden
			and stage >= Config.Rain.fromStage
		then Rain.ratio(state.session.rain, Workspace:GetServerTimeNow())
		else 0
	rainLabel.Visible = rainAt > 0 and not touch
	local sure = isBoss and Rules.sureNext(profile, stage)
	if touch then
		-- 보스가 처음 나온 잠깐만 확률을 적는다. 꼭 알아야 하는 말은 띠 안에 짧게 적는다.
		if isBoss and subStage ~= stage then
			subStage, subUntil = stage, os.clock() + STRIP_SUB
		elseif not isBoss then
			subStage = 0
		end
		targetSub.Visible = isBoss and os.clock() < subUntil
		if golden and isBoss then
			targetName.Text = if goldenLeft > Config.Golden.seconds
				then "황금 보스!"
				else string.format("황금 보스! %d초", math.ceil(goldenLeft))
		elseif sure then
			targetName.Text = string.format("%d. %s · 꼭 준다!", stage, def.bossName)
		end
	end
	rainLabel.Text = if rainAt >= 1 then "곧 조각 비!" else string.format("조각 비 %d%%", math.floor(rainAt * 100))

	if not Formulas.canDamageStage(profile.equipped, stage) then
		targetSub.Text = string.format("%s 이상이 있어야 피해를 줄 수 있습니다", Formulas.arrowDef(stage).name)
		targetSub.TextColor3 = Theme.Ui.bad
		targetSub.Visible = true
		return
	end
	targetSub.TextColor3 = Theme.Ui.textDim
	if not isBoss then
		targetSub.Text = "성문을 부수면 보스가 나옵니다"
		return
	end

	if golden then
		targetSub.Text = if goldenLeft > Config.Golden.seconds
			then string.format("기다리고 있습니다 · 골드 %d배", Config.Golden.goldScale)
			else string.format("%d초 뒤 달아납니다 · 골드 %d배", math.ceil(goldenLeft), Config.Golden.goldScale)
		targetSub.TextColor3 = Theme.Gold
		return
	end

	local special = Rules.specialDrop(profile, stage)
	local tail = Rules.tailDrop(profile, stage)
	if special then
		local rewardName = if special.arrow > 0 then Formulas.arrowDef(special.arrow).name else skinName(special.skin) .. " 스킨"
		local text = string.format("%s 확률 %s", rewardName, Formulas.formatPercent(special.chance))
		if sure then
			-- 못 얻은 횟수가 찼거나, 깊은 성에서 9분을 쏘았거나, 처음 온 사람의 첫 보스다.
			text = string.format(
				"%s 보스가 꼭 %s 줍니다!",
				if Rules.isFirst(profile) then "첫" else "다음",
				Korean.object(rewardName)
			)
			targetSub.TextColor3 = Theme.Gold
			pityTrack.Visible = not touch
			pityFill.Size = UDim2.fromScale(1, 1)
			pityFill.BackgroundColor3 = Theme.Gold:Lerp(Color3.new(1, 1, 1), breathe() * 0.6)
		elseif special.pity > 0 then
			local pity = Rules.pityOf(profile, stage)
			text ..= string.format(" · 앞으로 %d마리 안에는 반드시", math.max(1, special.pity - pity))
			local ratio = math.clamp(pity / special.pity, 0, 1)
			local color = if special.arrow > 0 then Ui.arrowColor(special.arrow) else Theme.Ui.accent
			color = color:Lerp(Color3.new(1, 1, 1), 0.3)
			pityTrack.Visible = not touch
			pityFill.Size = UDim2.fromScale(ratio, 1)
			pityFill.BackgroundColor3 = if ratio >= 0.75 then color:Lerp(Color3.new(1, 1, 1), breathe() * 0.6) else color
		end
		targetSub.Text = text
	elseif tail then
		targetSub.Text = string.format("%s 스킨 확률 %s", skinName(tail.skin), Formulas.formatPercent(tail.chance))
	elseif stage > Config.TIERS then
		targetSub.Text = "골드를 줍니다(새 화살은 더 높은 성에서 나옵니다)"
	else
		targetSub.Text =
			string.format("%s 골드를 줍니다(특별 보상은 이미 얻음)", Korean.conjunction(Formulas.arrowDef(stage).matName))
	end
end

function Hud.setHandlers(upgrade: () -> (), skins: () -> (), rebirth: () -> ())
	onRebirth = rebirth
	onUpgrade = upgrade
	onSkins = skins
end

-- 강화 창이나 스킨 창이 열려 있는 동안에는 창과 겹치는 것들(안내 글, 가진 것, 목표 체력)을 감춘다.
-- 가진 골드는 강화 창 머리에 따로 나온다.
function Hud.setPanelOpen(open: boolean)
	panelOpen = open
	hintLabel.Visible = not open and hintLabel.Text ~= ""
	resourceBar.Visible = not open
	autoButton.Visible = not open
	local state = ClientState.get()
	buyAllButton.Visible = not open and state ~= nil and Rules.canBuyAny(state.profile)
	refreshStorm()
	refreshTarget()
	refreshRebirth()
	refreshTravel()
end

-- 안내 글 자리에 이 글을 적어 둔다. nil 이면 원래의 안내 글로 돌아간다.
function Hud.say(text: string?)
	saying = text
	local state = ClientState.get()
	if state then
		refresh(state)
	end
end

-- 여러 단계를 뛰고 쉬는 동안: 얻은 화살을 아직 다 말하지 않았으므로 새 성으로 보내지 않는다. 부르면 화살 카드도 다시 적는다.
function Hud.hold(on: boolean)
	held = on
	local state = ClientState.get()
	if state then
		refresh(state)
	end
	refreshTravel()
	refreshRebirth()
end

-- 환생 연출이 나오는 동안에는 글자와 단추를 모두 치운다.
function Hud.setHidden(hidden: boolean)
	root.Visible = not hidden
	fireButton.Visible = not hidden and InputMode.get() == "touch"
end

-- 환생 연출이 끝났다: 30초 동안은 새 화살, 별난 화살, 황금 보스만 글로 알린다.
function Hud.hush()
	hushLeft = HUSH
end

-- 글을 빼는 동안 남은 시간. 성을 떠나 있으면 0이다(마차 길과 거인의 소식은 그대로 나온다).
function Hud.hushLeft(): number
	return if FieldInfo.here() == "castle" then math.max(0, hushLeft) else 0
end

function Hud.gui(): ScreenGui
	return gui
end

function Hud.root(): Frame
	return root
end

function Hud.panelOpen(): boolean
	return panelOpen
end

function Hud.fireButton(): TextButton
	return fireButton
end

function Hud.start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	gui = Instance.new("ScreenGui")
	gui.Name = "ArrowHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 5
	gui.Parent = playerGui

	root = Ui.scaledRoot(gui)
	buildResources()
	buildTarget()
	buildStorm()
	buildArrowCard()
	buildSideButtons()
	buildOverlays()
	buildFireButton()
	placeHud()

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or not root.Visible then
			return
		end
		if input.KeyCode == Enum.KeyCode.T then
			Hud.toggleAuto()
		elseif input.KeyCode == Enum.KeyCode.F then
			Hud.buyAll()
		elseif input.KeyCode == Enum.KeyCode.G then
			Hud.goNext()
		end
	end)

	ClientState.changed:Connect(refresh)
	local state = ClientState.get()
	if state then
		refresh(state)
	end

	-- 조작 장치가 바뀌면(예: 터치 노트북에서 마우스를 잡았을 때) 버튼과 안내 글을 다시 맞춘다.
	InputMode.changed:Connect(function(mode: InputMode.Mode)
		fireButton.Visible = mode == "touch" and root.Visible
		placeFireButton()
		placeHud()
		local now = ClientState.get()
		if now then
			refresh(now)
		end
	end)

	task.delay(SLOW_LOAD, function()
		if not ClientState.get() then
			hintLabel.Text = "앞 서버의 저장을 기다리는 중입니다. 잠시만요…"
		end
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		stepGold()
		stepToasts(dt)
		stepAuto(dt)
		if hushLeft > 0 and root.Visible and not panelOpen then
			hushLeft -= dt
		end
		elapsed += dt
		if elapsed >= TARGET_REFRESH then
			elapsed = 0
			local zone = shownZone
			refreshTarget()
			refreshStorm()
			refreshRebirth()
			refreshTravel()
			refreshLight()
			-- 골드, 폭풍, 서 있는 성은 전체 상태가 오지 않아도 바뀐다.
			local _, left = ClientState.storm()
			local now = ClientState.get()
			if
				now
				and (
					now.profile.gold ~= shownGold
					or now.profile.crystals ~= shownCrystals
					or Formulas.matsOf(now.profile, now.profile.equipped) ~= shownMats
					or (left > 0) ~= shownStorm
					or zone ~= shownZone
				)
			then
				shownStorm = left > 0
				refresh(now)
			end
			if gainLabel.Visible and os.clock() > gainUntil then
				gainLabel.Visible = false
			end
		end
	end)
end

return Hud
