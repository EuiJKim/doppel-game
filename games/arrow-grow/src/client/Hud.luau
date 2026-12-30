--!strict
-- 늘 보이는 화면: 가진 것(골드/재료), 지금 쏘는 목표의 체력, 든 화살, 안내 글, 알림, 터치용 발사 버튼.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Korean = require(Shared:WaitForChild("Korean"))
local Layout = require(Shared:WaitForChild("Layout"))
local Net = require(Shared:WaitForChild("Net"))
local Profile = require(Shared:WaitForChild("Profile"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local Hud = {}

local TOAST_SECONDS = 3.2
local MAX_TOASTS = 5
local TOAST_WIDTH = 330
local TOAST_PADDING = 10 -- 알림 글 양옆 여백
local TOAST_TEXT_SIZE = 17
local LEFT_COLUMN_SCALE = 0.38 -- PC에서 알림이 시작하는 높이(화면 높이에 대한 비율). 채팅 창보다 아래다
local RESOURCE_WIDTH = 560
local RESOURCE_HEIGHT = 44
local CARD_HEIGHT = 88
local TARGET_REFRESH = 0.1
local GAIN_SECONDS = 2.5 -- 얻은 것을 한 줄로 모아 보여 주는 시간

local gui: ScreenGui
local root: Frame

local resourceBar: Frame
local goldLabel: TextLabel
local matLabels: { TextLabel } = {}
local matChips: { Frame } = {}
local saveLabel: TextLabel
local gainLabel: TextLabel

local targetFrame: Frame
local targetName: TextLabel
local targetHp: TextLabel
local targetFill: Frame
local targetSub: TextLabel

local arrowCard: Frame
local arrowName: TextLabel
local arrowStats: TextLabel
local upgradeButton: TextButton
local skinButton: TextButton

local hintLabel: TextLabel
local toastList: Frame
local bannerTitle: TextLabel
local bannerSub: TextLabel
local studioTools: Frame
local fireButton: TextButton

local onUpgrade: (() -> ())? = nil
local onSkins: (() -> ())? = nil

local panelOpen = false
local toastOrder = 0
local gainGold = 0
local gainMats = 0
local gainMatName = ""
local gainUntil = 0

local function bossSkinName(): string
	local def = Profile.skinDef(Config.BOSS_SKIN)
	return if def then def.name else "스킨"
end

-- 키보드를 쓰고 있을 때만 단축키를 글에 붙인다(휴대전화나 게임패드에서는 "(E)" 같은 표시가 뜻이 없다).
function Hud.keyHint(key: string): string
	if InputMode.get() == "mouse" then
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
local function toastHeight(text: string): number
	local width = TOAST_WIDTH - TOAST_PADDING * 2
	local ok, bounds = pcall(function()
		return TextService:GetTextSize(text, TOAST_TEXT_SIZE, Ui.FONT_BOLD, Vector2.new(width, 1000))
	end)
	local textHeight
	if ok and typeof(bounds) == "Vector2" then
		textHeight = bounds.Y
	else
		-- 잴 수 없으면 글자 수로 어림한다.
		textHeight = math.ceil(utf8.len(text) :: number * TOAST_TEXT_SIZE / width) * (TOAST_TEXT_SIZE + 3)
	end
	return math.max(34, math.ceil(textHeight) + 14)
end

-- 알림 한 줄을 화면 왼쪽에 잠깐 띄운다.
function Hud.toast(text: string, color: Color3?)
	local toasts: { Instance } = {}
	for _, child in toastList:GetChildren() do
		if child.Name == "Toast" then
			table.insert(toasts, child)
		end
	end
	if #toasts >= MAX_TOASTS then
		-- 가장 오래된 것부터 지운다.
		local oldest = toasts[1]
		for _, child in toasts do
			if child:IsA("TextLabel") and oldest:IsA("TextLabel") and child.LayoutOrder < oldest.LayoutOrder then
				oldest = child
			end
		end
		oldest:Destroy()
	end

	toastOrder += 1
	local label = Ui.label({
		Name = "Toast",
		Size = UDim2.new(1, 0, 0, toastHeight(text)),
		BackgroundTransparency = 0.2,
		BackgroundColor3 = Theme.Ui.panel,
		Font = Ui.FONT_BOLD,
		TextSize = TOAST_TEXT_SIZE,
		TextColor3 = color or Theme.Ui.text,
		Text = text,
		TextWrapped = true,
		LayoutOrder = toastOrder,
		Parent = toastList,
	})
	Ui.corner(label, 8)
	Ui.padding(label, TOAST_PADDING, 0)
	task.delay(TOAST_SECONDS, function()
		if label.Parent then
			label:Destroy()
		end
	end)
end

-- 보스에게서 얻은 골드와 재료. 보스를 빨리 잡을 때 알림이 쏟아지지 않게 한 줄에 모아서 보여 준다.
function Hud.gain(gold: number, matName: string, mats: number)
	local now = os.clock()
	if now > gainUntil or matName ~= gainMatName then
		gainGold = 0
		gainMats = 0
		gainMatName = matName
	end
	gainGold += gold
	gainMats += mats
	gainUntil = now + GAIN_SECONDS
	gainLabel.Text = string.format("골드 +%s · %s +%s", Formulas.formatNumber(gainGold), matName, Formulas.formatNumber(gainMats))
	gainLabel.Visible = true
end

-- 큰 글씨 알림(새 화살을 얻었을 때 등).
function Hud.banner(title: string, sub: string, color: Color3?)
	bannerTitle.Text = title
	bannerTitle.TextColor3 = color or Theme.Ui.accent
	bannerSub.Text = sub
	bannerTitle.TextTransparency = 0
	bannerTitle.TextStrokeTransparency = 0.2
	bannerSub.TextTransparency = 0
	bannerSub.TextStrokeTransparency = 0.4
	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 2.4)
	TweenService:Create(bannerTitle, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	TweenService:Create(bannerSub, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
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

	for tier = 1, Config.TIERS do
		local chip = Ui.frame({
			Name = "Mat" .. tier,
			Size = UDim2.fromOffset(72, 28),
			BackgroundTransparency = 1,
			LayoutOrder = 2 + tier,
			Visible = tier == 1,
			Parent = bar,
		})
		local dot = Ui.frame({
			Position = UDim2.fromOffset(0, 7),
			Size = UDim2.fromOffset(14, 14),
			BackgroundColor3 = Theme.Mats[tier],
			Parent = chip,
		})
		Ui.corner(dot, 3)
		matLabels[tier] = Ui.label({
			Name = "Count",
			Position = UDim2.fromOffset(20, 0),
			Size = UDim2.fromOffset(52, 28),
			Font = Ui.FONT_BOLD,
			TextSize = 17,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "0",
			Parent = chip,
		})
		matChips[tier] = chip
	end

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
		Size = UDim2.fromOffset(520, 78),
		BackgroundTransparency = 0.15,
		Visible = false,
		Parent = root,
	})
	-- 이름과 설명은 가운데에 둔다(작은 창에서는 로블록스 채팅 창이 이 막대의 왼쪽 끝을 가릴 수 있다).
	targetName = Ui.label({
		Name = "Title",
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
		Position = UDim2.fromOffset(14, 52),
		Size = UDim2.new(1, -28, 0, 22),
		TextSize = 15,
		TextColor3 = Theme.Ui.textDim,
		Parent = targetFrame,
	})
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
		Text = withKey("스킨", "K"),
		Parent = card,
	})
	Ui.corner(skinButton, 8)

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

	-- 스튜디오에서 시험할 때만 보이는 버튼들
	-- 왼쪽에는 가진 것과 알림이 있으므로 오른쪽 가운데에 둔다.
	studioTools = Ui.frame({
		Name = "StudioTools",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(150, 130),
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
		{ { "골드·재료 받기", "DebugGold" }, { "다음 화살 받기", "DebugArrow" }, { "처음부터 다시", "DebugReset" } }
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

-- 조작 장치에 맞춰 화면 요소의 자리를 잡는다.
--  · 휴대전화·태블릿: 로블록스 채팅 창이 평소에 닫혀 있으므로 왼쪽 위를 쓴다(아래쪽은 조작에 쓰인다).
--  · PC·게임패드: 왼쪽 위에는 채팅 창, 오른쪽 위에는 접속자 목록이 뜬다. 그 자리를 비워 두고
--    가진 것은 아래 화살 카드 위에, 알림은 채팅 창보다 아래(왼쪽 가운데)에 둔다.
local function placeHud()
	if InputMode.get() == "touch" then
		resourceBar.AnchorPoint = Vector2.new(0, 0)
		resourceBar.Position = UDim2.fromOffset(16, 12)
		gainLabel.Position = UDim2.fromOffset(20, 60)
		toastList.Position = UDim2.fromOffset(16, 92)
		targetFrame.Position = UDim2.new(0.5, 0, 0, 66)
		arrowCard.Size = UDim2.fromOffset(430, CARD_HEIGHT)
		hintLabel.Position = UDim2.new(0.5, 0, 1, -(14 + CARD_HEIGHT + 10))
	else
		local cardTop = 14 + CARD_HEIGHT
		resourceBar.AnchorPoint = Vector2.new(0.5, 1)
		resourceBar.Position = UDim2.new(0.5, 0, 1, -(cardTop + 6))
		gainLabel.Position = UDim2.new(0, 20, LEFT_COLUMN_SCALE, 0)
		toastList.Position = UDim2.new(0, 16, LEFT_COLUMN_SCALE, 30)
		targetFrame.Position = UDim2.new(0.5, 0, 0, 12)
		arrowCard.Size = UDim2.fromOffset(RESOURCE_WIDTH, CARD_HEIGHT)
		hintLabel.Position = UDim2.new(0.5, 0, 1, -(cardTop + 6 + RESOURCE_HEIGHT + 8))
	end
	upgradeButton.Text = withKey("강화", "E")
	skinButton.Text = withKey("스킨", "K")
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

local function canAffordSomething(profile: Types.Profile): boolean
	local enhance = Formulas.enhanceCost(profile.enh[profile.equipped])
	if enhance and profile.mats[profile.equipped] >= enhance then
		return true
	end
	local speed = Formulas.speedCost(profile.speedLv)
	if speed and profile.gold >= speed then
		return true
	end
	local crit = Formulas.critCost(profile.critLv)
	return crit ~= nil and profile.gold >= crit
end

local function neverUpgraded(profile: Types.Profile): boolean
	if profile.speedLv > 0 or profile.critLv > 0 then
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
	if neverUpgraded(profile) and canAffordSomething(profile) then
		return "강화 버튼" .. Hud.keyHint("E") .. "을 눌러 더 세게 만들 수 있습니다"
	end

	local best = Profile.bestOwned(profile)
	if not profile.gates[best] then
		return string.format("%s %d번 성문을 부술 수 있습니다", Korean.by(Config.Arrows[best].name), best)
	end
	if best < Config.TIERS then
		return string.format(
			"%d번 성의 %s 잡으면 확률로 %s 나옵니다",
			best,
			Korean.object(Config.Stages[best].bossName),
			Korean.subject(Config.Arrows[best + 1].name)
		)
	end
	if not Profile.hasEarnedSkin(profile, Config.BOSS_SKIN) then
		return string.format(
			"%s 낮은 확률로 %s 스킨을 떨어뜨립니다",
			Korean.subject(Config.Stages[best].bossName),
			bossSkinName()
		)
	end
	return "모든 화살을 모았습니다!"
end

local function refresh(state: Types.PublicState)
	local profile = state.profile
	goldLabel.Text = Formulas.formatNumber(profile.gold)
	for tier = 1, Config.TIERS do
		matLabels[tier].Text = Formulas.formatNumber(profile.mats[tier])
		matChips[tier].Visible = profile.owned[tier] or profile.mats[tier] > 0
	end
	saveLabel.Visible = not state.saveOk

	local tier = profile.equipped
	local level = profile.enh[tier]
	arrowName.Text = if level > 0 then string.format("%s +%d", Config.Arrows[tier].name, level) else Config.Arrows[tier].name
	arrowName.TextColor3 = Theme.Arrows[tier].shaft:Lerp(Color3.new(1, 1, 1), 0.45)
	arrowStats.Text = string.format(
		"피해 %s · 1초에 %s발\n치명타 %s",
		Formulas.formatNumber(Formulas.arrowDamage(tier, level)),
		string.format("%.2f", Formulas.attackSpeed(profile.speedLv)),
		Formulas.formatPercent(Formulas.critChance(profile.critLv))
	)

	local affordable = canAffordSomething(profile)
	upgradeButton.Text = withKey(if affordable then "강화 가능!" else "강화", "E")
	upgradeButton.BackgroundColor3 = if affordable then Theme.Ui.good else Theme.Ui.accent

	hintLabel.Text = hintFor(profile)
	studioTools.Visible = state.studio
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
	local stage = Layout.zoneOf(rootPart.Position.X, rootPart.Position.Z)
	if not stage or panelOpen then
		targetFrame.Visible = false
		return
	end

	local profile = state.profile
	local def = Config.Stages[stage]
	local hp, maxHp, isBoss = ClientState.target(stage)
	targetFrame.Visible = true
	targetName.Text = if isBoss then def.bossName else string.format("%d. %s", stage, def.gateName)
	targetHp.Text = string.format("%s / %s", Formulas.formatNumber(hp), Formulas.formatNumber(maxHp))
	targetFill.Size = UDim2.fromScale(math.clamp(hp / maxHp, 0, 1), 1)
	targetFill.BackgroundColor3 = if isBoss then Theme.Ui.hpBoss else Theme.Ui.hpGate

	if not Formulas.canDamageStage(profile.equipped, stage) then
		targetSub.Text = string.format("%s 이상이 있어야 피해를 줄 수 있습니다", Config.Arrows[stage].name)
		targetSub.TextColor3 = Theme.Ui.bad
		return
	end
	targetSub.TextColor3 = Theme.Ui.textDim
	if not isBoss then
		targetSub.Text = "성문을 부수면 보스가 나옵니다"
		return
	end

	local nextArrow = stage + 1
	local rewardName: string? = nil
	if nextArrow <= Config.TIERS then
		if not profile.owned[nextArrow] then
			rewardName = Config.Arrows[nextArrow].name
		end
	elseif not Profile.hasEarnedSkin(profile, Config.BOSS_SKIN) then
		rewardName = bossSkinName() .. " 스킨"
	end
	if rewardName then
		local text = string.format("%s 확률 %s", rewardName, Formulas.formatPercent(def.dropChance))
		if def.pity > 0 then
			text ..= string.format(" · 앞으로 %d마리 안에는 반드시", math.max(1, def.pity - profile.pity[stage]))
		end
		targetSub.Text = text
	else
		targetSub.Text =
			string.format("%s 골드를 줍니다(특별 보상은 이미 얻음)", Korean.conjunction(Config.Arrows[stage].matName))
	end
end

function Hud.setHandlers(upgrade: () -> (), skins: () -> ())
	onUpgrade = upgrade
	onSkins = skins
end

-- 강화 창이나 스킨 창이 열려 있는 동안에는 창과 겹치는 것들(안내 글, 가진 것, 목표 체력)을 감춘다.
-- 가진 골드는 강화 창 머리에 따로 나온다.
function Hud.setPanelOpen(open: boolean)
	panelOpen = open
	hintLabel.Visible = not open
	resourceBar.Visible = not open
	refreshTarget()
end

function Hud.root(): Frame
	return root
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
	buildArrowCard()
	buildOverlays()
	buildFireButton()
	placeHud()

	ClientState.changed:Connect(refresh)
	local state = ClientState.get()
	if state then
		refresh(state)
	end

	-- 조작 장치가 바뀌면(예: 터치 노트북에서 마우스를 잡았을 때) 버튼과 안내 글을 다시 맞춘다.
	InputMode.changed:Connect(function(mode: InputMode.Mode)
		fireButton.Visible = mode == "touch"
		placeFireButton()
		placeHud()
		local now = ClientState.get()
		if now then
			refresh(now)
		end
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= TARGET_REFRESH then
			elapsed = 0
			refreshTarget()
			if gainLabel.Visible and os.clock() > gainUntil then
				gainLabel.Visible = false
			end
		end
	end)
end

return Hud
