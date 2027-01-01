--!strict
-- 화면: 보스 체력, 목숨, 폭풍, 공격마다의 한마디, 맞았을 때의 붉은 테두리, 진 화면과 이긴 화면, 구르기 버튼, 시험용 단추와 숫자.
-- 로블록스 위쪽 메뉴 줄 아래(안전한 영역)에만 글을 둔다. 크기는 화면에 맞춰 매번 픽셀로 정한다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local DuelConfig = require(Shared:WaitForChild("DuelConfig"))
local DuelRules = require(Shared:WaitForChild("DuelRules"))
local Signal = require(Shared:WaitForChild("Signal"))
local Theme = require(Shared:WaitForChild("Theme"))

local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local DuelHud = {}

DuelHud.rolled = Signal.new() :: Signal.Signal<>
DuelHud.again = Signal.new() :: Signal.Signal<>
DuelHud.arrowPicked = Signal.new() :: Signal.Signal<number>

export type Numbers = {
	tries: number,
	wins: number,
	hits: { [DuelConfig.Kind]: number },
	lastSeconds: number,
	lastWait: number?, -- 지고 나서 다시 누르기까지의 초
	waits: { number },
}

local C, U = Theme.Duel, Theme.Ui
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)

local gui: ScreenGui? = nil
local edgeGui: ScreenGui? = nil
local item: { [string]: any } = {}
local hearts: { TextLabel } = {}
local edges: { Frame } = {}
local icons: { [string]: Frame } = {}
local arrowButtons: { [number]: TextButton } = {}

local clock = 0
local callTill = 0
local toastTill = 0
local hurtTill = 0
local goldTill = 0
local shownHp = 1
local idle = 0
local screen = "fight" -- "fight" | "lost" | "won"
local screenAge = 0
local readyAgain = false
local trialOpen = false

----------------------------------------------------------------------------------------------------
-- 그림: 네모 몇 개로 그린 네 가지 답

local function bar(parent: Instance, x: number, y: number, w: number, h: number, turn: number, color: Color3)
	local piece = Ui.frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(w, h),
		Rotation = turn,
		BackgroundColor3 = color,
		Parent = parent,
	})
	Ui.corner(piece, 4)
end

-- ">" 모양. way 가 -1 이면 "<"
local function chevron(parent: Instance, x: number, way: number, color: Color3)
	bar(parent, x, 0.38, 0.34, 0.1, 45 * way, color)
	bar(parent, x, 0.6, 0.34, 0.1, -45 * way, color)
end

local function dot(parent: Instance, x: number, y: number, size: number, color: Color3)
	local piece = Ui.frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(size, size),
		BackgroundColor3 = color,
		Parent = parent,
	})
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = piece
end

local function circle(parent: Instance, size: number, color: Color3, thick: number)
	local piece = Ui.frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(size, size),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = piece
	Ui.stroke(piece, color, thick)
end

local function buildIcons(parent: Instance)
	for _, kind in DuelConfig.KINDS do
		local home =
			Ui.frame({ Name = "Icon_" .. kind, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = parent })
		local color = (C :: any)[kind] :: Color3
		if kind == "train" then
			chevron(home, 0.2, -1, color) -- 양옆으로
			chevron(home, 0.8, 1, color)
			dot(home, 0.5, 0.49, 0.2, WHITE)
		elseif kind == "boulder" then
			circle(home, 0.66, color, 5) -- 과녁
			dot(home, 0.5, 0.5, 0.2, WHITE)
			bar(home, 0.5, 0.1, 0.08, 0.2, 0, color)
			bar(home, 0.5, 0.9, 0.08, 0.2, 0, color)
			bar(home, 0.1, 0.5, 0.2, 0.08, 0, color)
			bar(home, 0.9, 0.5, 0.2, 0.08, 0, color)
		elseif kind == "arm" then
			circle(home, 0.6, WHITE, 6) -- 구르는 바퀴와 가로지르는 막대
			chevron(home, 0.56, 1, WHITE)
			bar(home, 0.06, 0.5, 0.1, 0.95, 0, color)
		else
			chevron(home, 0.2, 1, color) -- 계속 앞으로
			chevron(home, 0.5, 1, color)
			chevron(home, 0.8, 1, color)
		end
		icons[kind] = home
	end
end

----------------------------------------------------------------------------------------------------

local function text(name: string, parent: Instance, size: number, color: Color3, font: Enum.Font?): TextLabel
	return Ui.label({
		Name = name,
		Parent = parent,
		TextSize = size,
		TextColor3 = color,
		Font = font or Ui.FONT_BLACK,
		TextStrokeColor3 = BLACK,
		TextStrokeTransparency = 0.25,
		AnchorPoint = Vector2.new(0.5, 0),
	})
end

local function place(object: GuiObject, x: UDim, y: UDim, w: number, h: number)
	object.Position = UDim2.new(x, y)
	object.Size = UDim2.fromOffset(math.floor(w), math.floor(h))
end

local function jumpButton(): GuiObject?
	local touchGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local found = touchGui and touchGui:FindFirstChild("TouchGui")
	local jump = found and found:FindFirstChild("JumpButton", true)
	return if jump and jump:IsA("GuiObject") then jump else nil
end

-- 화면 크기에 맞춰 모두 다시 놓는다.
local function layout()
	local home = gui
	if not home then
		return
	end
	local view = home.AbsoluteSize
	if view.X <= 0 or view.Y <= 0 then
		return
	end
	local k = math.clamp(math.min(view.X / 1180, view.Y / 640), 0.56, 1.35)
	local mid, top, zero = UDim.new(0.5, 0), UDim.new(0, 4), UDim.new(0, 0)
	local small = math.max(12, 15 * k)

	-- 왼쪽 위: 시험용 단추 한 줄
	local buttonW, buttonH = math.max(44, 58 * k), math.max(26, 30 * k)
	local rowW = (buttonW + 4) * 4
	place(item.trial, UDim.new(0, 6), top, rowW, buttonH)
	for index, button in item.trialButtons do
		button.Position = UDim2.fromOffset((index - 1) * (buttonW + 4), 0)
		button.Size = UDim2.fromOffset(buttonW, buttonH)
		button.TextSize = small
	end
	local tall = math.max(150, 178 * k)
	-- 끝 화면에서는 큰 글자와 겹치지 않게 왼쪽 아래로 내려간다
	local down = if screen == "fight" then UDim.new(0, buttonH + 10) else UDim.new(1, -tall - 6)
	place(item.numbers, UDim.new(0, 6), down, math.max(190, 230 * k), tall)
	item.numbersText.TextSize = math.max(12, 14 * k)

	-- 가운데 위: 보스 체력, 목숨. 오른쪽 위의 로블록스 순위표 자리는 비워 둔다.
	local barW = math.min(520 * k, view.X - 2 * (rowW + 20))
	place(item.hp, mid, top, barW, 22 * k)
	item.hpText.TextSize = math.max(12, 15 * k)
	place(item.hearts, mid, UDim.new(0, 4 + 26 * k), (item.heartCount * 28 + 16) * k, 28 * k)
	for index, heart in hearts do
		heart.TextSize = 26 * k
		heart.Size = UDim2.fromOffset(28 * k, 28 * k)
		heart.Position = UDim2.new(0.5, (index - 0.5 - item.heartCount / 2) * 28 * k, 0, 0)
	end

	-- 한마디: 보스 얼굴 아래, 내 자리 위
	local iconSize = 84 * k
	place(item.call, mid, UDim.new(0.2, 0), 420 * k, iconSize + 26 * k)
	place(item.icon, UDim.new(0, 30 * k), zero, iconSize, iconSize)
	item.callWord.Position = UDim2.fromOffset(250 * k, 0)
	item.callWord.Size = UDim2.fromOffset(260 * k, iconSize)
	item.callWord.TextSize = 76 * k
	item.callKey.Position = UDim2.fromOffset(210 * k, iconSize)
	item.callKey.Size = UDim2.fromOffset(400 * k, 26 * k)
	item.callKey.TextSize = math.max(13, 20 * k)
	place(item.toast, mid, UDim.new(0.4, 0), math.min(view.X * 0.9, 640 * k), 44 * k)
	item.toast.TextSize = 32 * k

	-- 가운데 아래: 폭풍
	place(item.storm, mid, UDim.new(1, -14 * k - 12), 250 * k, 12 * k)
	item.stormText.TextSize = math.max(12, 14 * k)
	item.stormText.Size = UDim2.new(1, 0, 0, 18 * k)
	item.stormText.Position = UDim2.new(0.5, 0, 0, -19 * k)
	place(item.hint, mid, UDim.new(0.72, 0), math.min(view.X * 0.9, 520 * k), 34 * k)
	item.hint.TextSize = math.max(14, 22 * k)

	-- 구르기 버튼: 기본 점프 버튼이 있던 자리. 엄지가 바로 닿게 더 크게.
	local phone = math.min(view.X, view.Y) <= 500
	local size = if phone then 96 else 136
	local center = Vector2.new(view.X - (if phone then 60 else 110), view.Y - (if phone then 55 else 150))
	local jump = jumpButton()
	if jump and jump.AbsoluteSize.X > 0 then
		center = jump.AbsolutePosition - home.AbsolutePosition + jump.AbsoluteSize / 2
	end
	center = Vector2.new(math.min(center.X, view.X - size / 2 - 10), math.min(center.Y, view.Y - size / 2 - 8))
	item.roll.Position = UDim2.fromOffset(center.X - size / 2, center.Y - size / 2)
	item.roll.Size = UDim2.fromOffset(size, size)
	item.roll.TextSize = size * 0.23

	-- 끝 화면
	local wide = math.min(view.X * 0.94, 720 * k)
	place(item.endTitle, mid, UDim.new(0.12, 0), wide, 62 * k)
	item.endTitle.TextSize = 54 * k
	place(item.endBar, mid, UDim.new(0.12, 74 * k), 480 * k, 26 * k)
	place(item.endNote, mid, UDim.new(0.12, 108 * k), wide, 28 * k)
	item.endNote.TextSize = math.max(14, 21 * k)
	place(item.again, mid, UDim.new(0.12, 156 * k), 330 * k, 116 * k)
	item.again.TextSize = 62 * k
	place(item.againKey, mid, UDim.new(0.12, 276 * k), 360 * k, 26 * k)
	item.againKey.TextSize = math.max(13, 19 * k)
	place(item.pause, mid, UDim.new(0.4, 0), wide, 50 * k)
	item.pause.TextSize = 38 * k
end
DuelHud.layout = layout

local function buildEdges(parent: Instance)
	for index = 1, 4 do
		local frame = Ui.frame({ Name = "Edge" .. index, BackgroundColor3 = C.train, BackgroundTransparency = 1, Parent = parent })
		frame.AnchorPoint = Vector2.new(if index == 2 then 1 else 0, if index == 4 then 1 else 0)
		frame.Position = UDim2.fromScale(if index == 2 then 1 else 0, if index == 4 then 1 else 0)
		frame.Size = if index <= 2 then UDim2.fromScale(0.09, 1) else UDim2.fromScale(1, 0.13)
		local fade = Instance.new("UIGradient")
		fade.Rotation = if index <= 2 then 0 else 90
		fade.Transparency = if index == 1 or index == 3 then NumberSequence.new(0, 1) else NumberSequence.new(1, 0)
		fade.Parent = frame
		edges[index] = frame
	end
end

local function hideCore()
	-- 화면 준비 전에는 실패하므로 될 때까지 몇 번 해 본다.
	task.spawn(function()
		for _ = 1, 20 do
			local ok = pcall(function()
				for _, kind in { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Health, Enum.CoreGuiType.Backpack, Enum.CoreGuiType.Chat } do
					StarterGui:SetCoreGuiEnabled(kind, false)
				end
			end)
			if ok then
				return
			end
			task.wait(0.5)
		end
	end)
end

function DuelHud.start()
	if gui then
		return
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local back = Instance.new("ScreenGui")
	back.Name = "DuelEdge"
	back.IgnoreGuiInset = true
	back.ResetOnSpawn = false
	back.DisplayOrder = 1
	back.Parent = playerGui
	edgeGui = back
	buildEdges(back)
	item.shade =
		Ui.frame({ Name = "Shade", BackgroundColor3 = BLACK, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = back })

	local home = Instance.new("ScreenGui")
	home.Name = "DuelHud"
	home.ResetOnSpawn = false
	home.DisplayOrder = 2
	home.Parent = playerGui
	gui = home

	-- 보스 체력
	item.hp = Ui.frame({
		Name = "BossHp",
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = U.panel,
		BackgroundTransparency = 0.15,
		Parent = home,
	})
	Ui.corner(item.hp, 6)
	Ui.stroke(item.hp, BLACK, 2)
	item.hpLag =
		Ui.frame({ Name = "Lag", BackgroundColor3 = Color3.fromRGB(255, 214, 190), Size = UDim2.fromScale(1, 1), Parent = item.hp })
	Ui.corner(item.hpLag, 6)
	item.hpFill = Ui.frame({ Name = "Fill", BackgroundColor3 = U.hpBoss, Size = UDim2.fromScale(1, 1), Parent = item.hp })
	Ui.corner(item.hpFill, 6)
	for _, at in { DuelConfig.Boss.phase2, DuelConfig.Boss.phase3 } do
		Ui.frame({
			Name = "Mark",
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 0.3,
			Position = UDim2.new(at, -1, 0, 0),
			Size = UDim2.new(0, 2, 1, 0),
			Parent = item.hp,
		})
	end
	item.hpText = text("Label", item.hp, 15, WHITE)
	item.hpText.Position = UDim2.fromScale(0.5, 0)
	item.hpText.Size = UDim2.fromScale(1, 1)

	-- 목숨
	item.hearts = Ui.frame({
		Name = "Hearts",
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = U.panel,
		BackgroundTransparency = 0.2,
		Parent = home,
	})
	Ui.corner(item.hearts, 8)
	item.heartCount = DuelConfig.Player.lives
	for index = 1, DuelConfig.Player.maxLives do
		local heart = text("Heart" .. index, item.hearts, 26, U.hpBoss)
		heart.Text = "♥"
		heart.Visible = false
		hearts[index] = heart
	end

	-- 한마디
	item.call = Ui.frame({ Name = "Call", AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1, Visible = false, Parent = home })
	item.icon = Ui.frame({ Name = "Icon", BackgroundTransparency = 1, Parent = item.call })
	buildIcons(item.icon)
	item.callWord = text("Word", item.call, 76, WHITE)
	item.callKey = text("Key", item.call, 20, WHITE, Ui.FONT_BOLD)
	item.toast = text("Toast", home, 32, WHITE)
	item.toast.Visible = false
	item.hint = text("Hint", home, 22, WHITE, Ui.FONT_BOLD)
	item.hint.Visible = false

	-- 폭풍
	item.storm = Ui.frame({
		Name = "Storm",
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = U.panel,
		BackgroundTransparency = 0.25,
		Parent = home,
	})
	Ui.corner(item.storm, 6)
	item.stormFill = Ui.frame({ Name = "Fill", BackgroundColor3 = C.gold, Size = UDim2.fromScale(0.5, 1), Parent = item.storm })
	Ui.corner(item.stormFill, 6)
	item.stormText = text("Label", item.storm, 14, C.gold)

	-- 구르기 버튼(터치)
	local roll = Ui.button({
		Name = "Roll",
		Text = "구르기",
		Font = Ui.FONT_BLACK,
		BackgroundColor3 = U.panel,
		BackgroundTransparency = 0.25,
		TextColor3 = WHITE,
		AutoButtonColor = false,
		Visible = false,
		ZIndex = 5,
		Parent = home,
	})
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = roll
	item.rollStroke = Ui.stroke(roll, Color3.fromRGB(96, 226, 255), 4)
	item.roll = roll
	-- 손가락이 닿는 순간 구른다. 다른 곳에서 미끄러져 들어온 손가락은 세지 않는다.
	roll.InputBegan:Connect(function(input: InputObject)
		local touch = input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
		if touch and input.UserInputState == Enum.UserInputState.Begin then
			DuelHud.rolled:Fire()
		end
	end)

	-- 끝 화면
	item.endTitle = text("EndTitle", home, 54, WHITE)
	item.endBar = Ui.frame({ Name = "EndBar", AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = U.panel, Parent = home })
	Ui.corner(item.endBar, 8)
	Ui.stroke(item.endBar, WHITE, 2)
	item.endFill = Ui.frame({ Name = "Fill", BackgroundColor3 = U.hpBoss, Size = UDim2.fromScale(0.5, 1), Parent = item.endBar })
	Ui.corner(item.endFill, 8)
	item.endBest = Ui.frame({
		Name = "Best",
		BackgroundColor3 = C.gold,
		Size = UDim2.new(0, 4, 1, 10),
		Position = UDim2.new(0.5, -2, 0, -5),
		Parent = item.endBar,
	})
	item.endNote = text("EndNote", home, 21, WHITE, Ui.FONT_BOLD)
	item.again = Ui.button({
		Name = "Again",
		AnchorPoint = Vector2.new(0.5, 0),
		Text = "다시",
		Font = Ui.FONT_BLACK,
		BackgroundColor3 = U.accent,
		Parent = home,
	})
	Ui.corner(item.again, 18)
	Ui.stroke(item.again, WHITE, 3)
	item.again.Activated:Connect(function()
		DuelHud.again:Fire()
	end)
	item.againKey = text("AgainKey", home, 19, WHITE, Ui.FONT_BOLD)
	item.pause = text("Pause", home, 38, WHITE)
	item.pause.Text = "잠깐 멈춤"
	item.pause.Visible = false

	-- 시험용
	item.trial = Ui.frame({ Name = "Trial", BackgroundTransparency = 1, Parent = home })
	item.trialButtons = {} :: { TextButton }
	for _, tier in Config.Trial do
		local button =
			Ui.button({ Name = "Arrow" .. tier, Text = Config.Arrows[tier].short, Parent = item.trial, BackgroundTransparency = 0.15 })
		Ui.corner(button, 6)
		button.Activated:Connect(function()
			DuelHud.arrowPicked:Fire(tier)
		end)
		arrowButtons[tier] = button
		table.insert(item.trialButtons, button)
	end
	local toggle = Ui.button({
		Name = "Toggle",
		Text = "숫자",
		Parent = item.trial,
		BackgroundColor3 = U.buttonOff,
		TextColor3 = WHITE,
		BackgroundTransparency = 0.15,
	})
	Ui.corner(toggle, 6)
	table.insert(item.trialButtons, toggle)
	item.numbers = Ui.frame({ Name = "Numbers", BackgroundTransparency = 0.2, Visible = false, Parent = home })
	Ui.corner(item.numbers, 8)
	item.numbersText = Ui.label({
		Name = "Lines",
		Size = UDim2.new(1, -16, 1, -12),
		Position = UDim2.fromOffset(8, 6),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = item.numbers,
	})
	toggle.Activated:Connect(function()
		trialOpen = not trialOpen
		item.numbers.Visible = trialOpen
	end)
	-- 단추를 누른 채 게임패드나 Space 가 단추를 다시 누르지 않게
	for _, button in item.trialButtons do
		button.Selectable = false
	end
	item.again.Selectable = false
	roll.Selectable = false

	home:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()
	hideCore()
	DuelHud.pickArrow(Config.Trial[1])
	DuelHud.fight(DuelConfig.Player.lives)
end

----------------------------------------------------------------------------------------------------

local function words(mouse: string, touch: string, pad: string): string
	local mode = InputMode.get()
	return if mode == "touch" then touch elseif mode == "pad" then pad else mouse
end

-- 공격의 답을 그림과 한마디로.
function DuelHud.call(kind: DuelConfig.Kind, seconds: number)
	for name, icon in icons do
		icon.Visible = name == kind
	end
	item.callWord.Text = DuelConfig.Words[kind].call
	item.callWord.TextColor3 = (C :: any)[kind]
	local key = ""
	if kind == "arm" then
		key = words("Space", "구르기 버튼", "B")
	elseif kind == "boulder" then
		key = words("왼쪽 버튼 누르고 있기", "", "R2 누르고 있기")
	elseif kind == "train" then
		key = words("A  D", "", "")
	end
	item.callKey.Text = key
	item.call.Visible = true
	callTill = clock + seconds
end

function DuelHud.toast(message: string, color: Color3, seconds: number)
	item.toast.Text = message
	item.toast.TextColor3 = color
	item.toast.Visible = true
	toastTill = clock + seconds
end

-- 맞음: 붉은 테두리와 무엇에 맞았는지.
function DuelHud.hurt(kind: DuelConfig.Kind, practice: boolean)
	local word = DuelConfig.Words[kind]
	hurtTill = clock + 0.9
	goldTill = 0
	if practice then
		DuelHud.toast("괜찮아! 다음엔 " .. word.call, WHITE, 1.6)
	else
		DuelHud.toast(word.lost, C.train, 1.3)
	end
end

function DuelHud.lives(count: number, most: number)
	item.heartCount = most
	for index, heart in hearts do
		heart.Visible = index <= most
		heart.Text = if index <= count then "♥" else "♡"
		heart.TextColor3 = if index <= count then U.hpBoss else U.textDim
	end
	layout()
end

-- 주저앉았다: 금빛 테두리와 "쏟아부어!"
function DuelHud.pour(seconds: number)
	goldTill = clock + seconds
	hurtTill = 0
	item.call.Visible = false
	DuelHud.toast("쏟아부어!", C.gold, seconds)
end

local function showEnd(on: boolean)
	for _, name in { "endTitle", "endNote", "again", "againKey" } do
		item[name].Visible = on
	end
	item.endBar.Visible = on and screen == "lost"
	item.storm.Visible = not on
	item.hp.Visible = not on
	item.hearts.Visible = not on
	layout()
	if on then
		item.call.Visible = false
		item.toast.Visible = false
		item.hint.Visible = false
	end
end

function DuelHud.fight(lives: number)
	screen = "fight"
	screenAge = 0
	shownHp = 1
	callTill, toastTill, hurtTill, goldTill, idle = 0, 0, 0, 0, 0
	item.call.Visible = false
	item.toast.Visible = false
	item.hint.Visible = false
	showEnd(false)
	DuelHud.lives(lives, lives)
end

-- 진 화면: 보스 체력 몇 % 남음, 커다란 "다시" 하나.
function DuelHud.lost(percent: number, best: number, record: boolean, cause: string, nextLives: number, lives: number)
	screen = "lost"
	screenAge = 0
	item.endTitle.Text = string.format("보스 체력 %d%% 남음", percent)
	item.endTitle.TextColor3 = if record then C.gold else WHITE
	item.endFill.Size = UDim2.fromScale(percent / 100, 1)
	item.endBest.Position = UDim2.new(best / 100, -2, 0, -5)
	local note = cause .. (if record then " · 가장 좋은 기록!" else string.format(" · 가장 좋음 %d%%", best))
	if nextLives > lives then
		note ..= string.format(" · 다음 판은 목숨 %d", nextLives)
	end
	item.endNote.Text = note
	item.againKey.Text = words("Space 또는 아무 데나 누르기", "아무 데나 누르기", "B")
	showEnd(true)
end

function DuelHud.won(seconds: number, hits: number)
	screen = "won"
	screenAge = 0
	item.endTitle.Text = "이겼다!"
	item.endTitle.TextColor3 = C.gold
	item.endNote.Text =
		string.format("%d초 · %s", math.floor(seconds + 0.5), if hits == 0 then "한 번도 안 맞았다!" else hits .. "번 맞음")
	item.againKey.Text = words("Space 또는 아무 데나 누르기", "아무 데나 누르기", "B")
	showEnd(true)
end

function DuelHud.pause(on: boolean)
	item.pause.Visible = on
end

function DuelHud.pickArrow(tier: number)
	for each, button in arrowButtons do
		button.BackgroundColor3 = if each == tier then U.accent else U.buttonOff
		button.TextColor3 = if each == tier then Color3.fromRGB(30, 24, 10) else WHITE
	end
end

-- 시험용 숫자.
function DuelHud.numbers(n: Numbers)
	local quick = 0
	for _, wait in n.waits do
		if wait <= 3 then
			quick += 1
		end
	end
	item.numbersText.Text = table.concat({
		string.format("도전 %d · 승리 %d", n.tries, n.wins),
		string.format("마지막 판 %.0f초", n.lastSeconds),
		"맞은 원인",
		string.format("  열차 %d · 바위 %d", n.hits.train, n.hits.boulder),
		string.format("  팔 %d · 증기 %d", n.hits.arm, n.hits.steam),
		"지고 나서 다시 누르기까지",
		if n.lastWait then string.format("  마지막 %.1f초", n.lastWait) else "  아직 없음",
		string.format("  3초 안에 누름 %d / %d", quick, #n.waits),
	}, "\n")
end

-- 매 프레임. ready 는 지금 "다시"를 받을 수 있는가.
function DuelHud.step(dt: number, state: DuelRules.State, firing: boolean, ready: boolean)
	clock += dt
	screenAge += dt
	if not gui then
		return
	end
	local ratio = math.clamp(state.hp / DuelConfig.Boss.hp, 0, 1)
	shownHp = math.max(ratio, shownHp - dt * 0.35)
	item.hpFill.Size = UDim2.fromScale(ratio, 1)
	item.hpLag.Size = UDim2.fromScale(shownHp, 1)
	item.hpText.Text = string.format("%s  %d%%", DuelConfig.BossName, DuelRules.percent(state))

	local storming = state.storm > 0
	item.stormFill.Size = UDim2.fromScale(if storming then state.storm / DuelConfig.Storm.seconds else math.min(1, state.charge), 1)
	item.stormFill.BackgroundColor3 = if storming then C.fire else C.gold
	item.stormText.Text = if storming then "폭풍!" else "폭풍"

	-- 한마디와 알림 글은 깜빡이지 않고 스르르 사라진다.
	if item.call.Visible then
		local left = callTill - clock
		if left <= 0 then
			item.call.Visible = false
		else
			item.callWord.TextTransparency = 1 - math.min(1, left / 0.25)
		end
	end
	if item.toast.Visible then
		local left = toastTill - clock
		if left <= 0 then
			item.toast.Visible = false
		else
			item.toast.TextTransparency = 1 - math.min(1, left / 0.3)
		end
	end

	-- 안 쏘고 있으면 알려 준다(글 설명 창은 없다).
	idle = if firing or screen ~= "fight" then 0 else idle + dt
	local hinting = idle > 1.2 and InputMode.get() ~= "touch"
	if hinting then
		item.hint.Text = words("왼쪽 버튼을 누르고 있어!", "", "R2를 누르고 있어!")
	end
	item.hint.Visible = hinting

	-- 테두리
	local hurt = math.clamp((hurtTill - clock) / 0.9, 0, 1)
	local gold = if goldTill > clock then math.min(1, (goldTill - clock) / 0.5) * 0.55 else 0
	for _, edge in edges do
		edge.BackgroundColor3 = if hurt > 0 then C.train else C.gold
		edge.BackgroundTransparency = 1 - math.max(hurt * 0.75, gold)
	end
	item.shade.BackgroundTransparency = if screen == "lost" then 1 - math.min(0.45, screenAge * 1.5) else 1

	-- 다시 시작을 받기 전에는 단추가 흐리다.
	if ready ~= readyAgain then
		readyAgain = ready
		item.again.BackgroundTransparency = if ready then 0 else 0.5
	end

	-- 구르기 버튼은 터치일 때만. 기본 점프 버튼은 늘 숨긴다.
	local touch = InputMode.get() == "touch"
	local show = touch and screen == "fight"
	if item.roll.Visible ~= show then
		item.roll.Visible = show
		layout()
	end
	if touch then
		local wait = math.clamp((state.rollReady - DuelRules.now(state)) / DuelConfig.Player.rollEvery, 0, 1)
		item.roll.BackgroundTransparency = 0.25 + 0.45 * wait
		item.rollStroke.Transparency = 0.8 * math.min(1, wait * 4)
		local jump = jumpButton()
		if jump and jump.Visible then
			jump.Visible = false
			layout()
		end
	end
end

-- 이 자리가 시험용 단추나 숫자판 위인가(거기를 누른 것은 "다시"가 아니다).
function DuelHud.onTrial(at: Vector3): boolean
	for _, object in { item.trial, item.numbers } :: { GuiObject } do
		local from, size = object.AbsolutePosition, object.AbsoluteSize
		if object.Visible and at.X >= from.X - 6 and at.X <= from.X + size.X + 6 and at.Y >= from.Y - 6 and at.Y <= from.Y + size.Y + 6 then
			return true
		end
	end
	return false
end

-- 나갈 때 화면을 치운다. 본 게임에 옮기면 쓴다.
function DuelHud.stop()
	for _, each in { gui, edgeGui } :: { ScreenGui? } do
		if each then
			each:Destroy()
		end
	end
	gui, edgeGui = nil, nil
end

return DuelHud
