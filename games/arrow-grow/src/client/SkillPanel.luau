--!strict
-- 스킬 창과 단추. 기둥이 넷이고 기둥마다 단추가 하나다: 다음 칸의 이름과 달라질 것을 크게 적는다.
-- 점수는 쌓인다. 바로 찍지 않아도 되고, 창이 열려 있어도 계속 쏜다. 다시 찍기는 무료다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Net = require(Shared:WaitForChild("Net"))
local Skills = require(Shared:WaitForChild("Skills"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local LevelFx = require(script.Parent:WaitForChild("LevelFx"))
local Panels = require(script.Parent:WaitForChild("Panels"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local SkillPanel = {}

local KEY = Enum.KeyCode.Q
local WIDTH, HEIGHT = 800, 492
local GAP = 8
local NARROW = 1248 -- 이보다 좁으면 오른쪽 아래 구석이 환생 단추와 겹친다(배율을 나눈 너비)
local FOOT = 26
local DARK = Color3.fromRGB(30, 24, 10)
local SURE_SECONDS = 3 -- "다시 찍기"를 한 번 누른 뒤 정말인지 기다리는 시간

-- 갈래의 색.
SkillPanel.COLORS = {
	fire = Color3.fromRGB(255, 142, 74),
	storm = Color3.fromRGB(110, 178, 255),
	crush = Color3.fromRGB(226, 108, 98),
	luck = Color3.fromRGB(112, 214, 120),
} :: { [string]: Color3 }

type Cell = { frame: Frame, name: TextLabel, pips: { Frame } }
type Pillar = {
	frame: Frame,
	title: TextLabel,
	say: TextLabel,
	cells: { Cell },
	nextName: TextLabel,
	nextText: TextLabel,
	take: TextButton,
}

local button: TextButton
local buttonScale: UIScale
local buttonText: TextLabel
local xpFill: Frame
local glow: UIStroke
local window: Frame
local pointsLabel: TextLabel
local resetButton: TextButton
local foot: TextLabel
local pillars: { Pillar } = {}
local sureUntil = 0

local function colorOf(branch: Types.SkillBranch): Color3
	return SkillPanel.COLORS[branch.id] or Theme.Ui.accent
end

local function odds(value: number): string
	return "1/" .. Formulas.formatNumber(math.floor(1 / value + 0.5))
end

local function refreshButton(profile: Types.Profile)
	local points = Skills.points(profile)
	local hint = if InputMode.get() == "touch" then "" else Hud.keyHint(KEY.Name)
	buttonText.Text = if points > 0
		then string.format("스킬 %d점!%s", points, if hint == "" then "" else " " .. hint)
		else string.format("레벨 %d%s", profile.level, if hint == "" then "" else " " .. hint)
	button.BackgroundColor3 = if points > 0 then Theme.Gold else Theme.Ui.panel
	buttonText.TextColor3 = if points > 0 then DARK else Theme.Ui.text
	xpFill.Size = UDim2.fromScale(math.clamp(profile.xp / Skills.need(profile.level), 0, 1), 1)
	xpFill.BackgroundColor3 = if points > 0 then DARK else Theme.Gold
end

local function refreshPillar(profile: Types.Profile, index: number)
	local branch, pillar = Config.Skills[index], pillars[index]
	local color = colorOf(branch)
	local spent = Skills.spent(profile, branch.id)
	local points = Skills.points(profile)
	local at = Skills.nextCell(profile, branch)
	local touch = InputMode.get() == "touch"
	pillar.title.Text = string.format("%s %d/%d", branch.name, spent, Skills.size(branch))
	for order, view in pillar.cells do
		local cell = branch.cells[order]
		local rank = Skills.rankAt(branch, order, spent)
		local full = rank >= cell.ranks
		view.frame.BackgroundColor3 = if order == at
			then Theme.Ui.panel:Lerp(color, 0.35)
			elseif full then Theme.Ui.panel:Lerp(color, if touch then 0.9 elseif cell.big then 0.6 else 0.25)
			else Theme.Ui.panel
		view.name.TextColor3 = if full and cell.big then Theme.Gold elseif full or order == at then Theme.Ui.text else Theme.Ui.textDim
		for n, pip in view.pips do
			pip.BackgroundColor3 = if n <= rank then color else Theme.Ui.panelLight
		end
	end
	if at then
		local cell = branch.cells[at]
		pillar.nextName.Text = (if cell.big then "★ " else "") .. cell.name
		pillar.nextName.TextColor3 = if cell.big then Theme.Gold else color
		pillar.nextText.Text = cell.text
		pillar.take.Text = if points > 0 then "찍기" else string.format("레벨 %d에", profile.level + 1)
		Ui.setEnabled(pillar.take, points > 0, color)
	else
		pillar.nextName.Text = "다 찍었습니다"
		pillar.nextName.TextColor3 = Theme.Gold
		pillar.nextText.Text = ""
		pillar.take.Text = "끝"
		Ui.setEnabled(pillar.take, false)
	end
end

local function refresh()
	local state = ClientState.get()
	if not state then
		return
	end
	local profile = state.profile
	refreshButton(profile)
	if not window.Visible then
		return
	end
	local points = Skills.points(profile)
	local touch = InputMode.get() == "touch"
	pointsLabel.Text = if touch
		then string.format("레벨 %d · 점수 %d", profile.level, points)
		else string.format(
			"레벨 %d · %d/%d · 남은 점수 %d",
			profile.level,
			math.floor(profile.xp),
			Skills.need(profile.level),
			points
		)
	pointsLabel.TextColor3 = if points > 0 then Theme.Gold else Theme.Ui.text
	resetButton.Visible = Skills.total(profile) > 0
	resetButton.Text = if os.clock() < sureUntil then "정말? 다시 누르기" else "다시 찍기 · 무료"
	for index in Config.Skills do
		refreshPillar(profile, index)
	end
	local two, three = Formulas.leapChance(profile)
	if touch then
		foot.Text = string.format("새 화살이 2단계 뛸 확률 %s · 3단계 %s", odds(two), odds(three))
		return
	end
	foot.Text = string.format(
		"새 화살이 나올 때 2단계를 뛸 확률 %s, 3단계 %s · 많아야 새 화살 %d개, %d개 안에 한 번 · 이제까지 %d번, %d번",
		odds(two),
		odds(three),
		Config.Leap.twoMost,
		Config.Leap.threeMost,
		profile.leaps[1],
		profile.leaps[2]
	)
end

local function makeCell(parent: Instance, branch: Types.SkillBranch, order: number): Cell
	local cell = branch.cells[order]
	local frame = Ui.frame({ Name = "Cell" .. order, BackgroundColor3 = Theme.Ui.panel, Parent = parent })
	Ui.corner(frame, 5)
	local name = Ui.label({
		Name = "Name",
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -52, 1, 0),
		Font = if cell.big then Ui.FONT_BOLD else nil,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = (if cell.big then "★ " else "") .. cell.name,
		Parent = frame,
	})
	local pips: { Frame } = {}
	for n = 1, cell.ranks do
		local size = if cell.big then 12 else 9
		local pip = Ui.frame({
			Name = "Pip" .. n,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8 - (cell.ranks - n) * 13, 0.5, 0),
			Size = UDim2.fromOffset(size, size),
			Parent = frame,
		})
		Ui.corner(pip, size // 2)
		pips[n] = pip
	end
	return { frame = frame, name = name, pips = pips }
end

local function makePillar(index: number): Pillar
	local branch = Config.Skills[index]
	local color = colorOf(branch)
	local frame = Ui.frame({ Name = "Branch_" .. branch.id, BackgroundColor3 = Theme.Ui.panelLight, Parent = window })
	Ui.corner(frame, 8)
	Ui.stroke(frame, color, 1.5)
	local function label(name: string, size: number, tint: Color3): TextLabel
		return Ui.label({
			Name = name,
			TextSize = size,
			TextColor3 = tint,
			TextWrapped = true,
			Parent = frame,
		})
	end
	local title = label("Title", 19, color)
	title.Font = Ui.FONT_BLACK
	local say = label("Say", 13, Theme.Ui.textDim)
	say.Text = branch.say
	local cells: { Cell } = {}
	for order = 1, #branch.cells do
		cells[order] = makeCell(frame, branch, order)
	end
	local nextName = label("NextName", 17, color)
	nextName.Font = Ui.FONT_BOLD
	local nextText = label("NextText", 14, Theme.Ui.text)
	nextText.TextYAlignment = Enum.TextYAlignment.Top
	local take = Ui.button({ Name = "Take", TextSize = 18, Parent = frame })
	Ui.corner(take, 8)
	take.Activated:Connect(function()
		local state = ClientState.get()
		if not state or Skills.points(state.profile) < 1 or not Skills.nextCell(state.profile, branch) then
			return
		end
		Sfx.play("click")
		-- 몇 번째 점수인지까지 보낸다. 두 번 눌려도 서버는 한 번만 찍는다.
		local request: { any } = { branch.id, Skills.spent(state.profile, branch.id) + 1 }
		Net.Action:FireServer("Skill", request)
	end)
	return { frame = frame, title = title, say = say, cells = cells, nextName = nextName, nextText = nextText, take = take }
end

-- PC: 기둥 넷. 위에 이름과 한마디, 가운데에 칸 일곱, 아래에 다음 칸의 내용과 단추.
local function layDesk(high: number)
	local head, press = 48, 42
	local height = math.min(HEIGHT, high)
	window.Size = UDim2.fromOffset(WIDTH, height)
	window.Position = UDim2.fromScale(0.5, 0.47)
	pointsLabel.Position = UDim2.new(1, -58, 0, 10)
	pointsLabel.Size = UDim2.fromOffset(360, 30)
	pointsLabel.TextSize = 16
	resetButton.Position = UDim2.fromOffset(84, 9)
	resetButton.Size = UDim2.fromOffset(190, 32)
	resetButton.TextSize = 15
	foot.Size = UDim2.new(1, -28, 0, FOOT - 6)
	foot.TextSize = 13
	local wide = (WIDTH - 28 - 3 * GAP) / 4
	local room = height - head - FOOT - 4
	local top, below = 46, 22 + 50 + press + 14
	for index, pillar in pillars do
		pillar.frame.Position = UDim2.fromOffset(14 + (index - 1) * (wide + GAP), head)
		pillar.frame.Size = UDim2.fromOffset(wide, room)
		pillar.title.Position = UDim2.fromOffset(4, 4)
		pillar.title.Size = UDim2.new(1, -8, 0, 22)
		pillar.title.TextSize = 19
		pillar.title.TextXAlignment = Enum.TextXAlignment.Center
		pillar.say.Visible = true
		pillar.say.Position = UDim2.fromOffset(4, 25)
		pillar.say.Size = UDim2.new(1, -8, 0, 16)
		local line = math.clamp((room - top - below) / #pillar.cells, 14, 32)
		for order, view in pillar.cells do
			local cell = Config.Skills[index].cells[order]
			view.frame.Position = UDim2.fromOffset(6, top + (order - 1) * line)
			view.frame.Size = UDim2.new(1, -12, 0, line - 2)
			view.name.Position = UDim2.fromOffset(8, 0)
			view.name.Size = UDim2.new(1, -52, 1, 0)
			view.name.TextSize = 14
			view.name.TextXAlignment = Enum.TextXAlignment.Left
			view.name.Text = (if cell.big then "★ " else "") .. cell.name
			for _, pip in view.pips do
				pip.Visible = true
			end
		end
		pillar.nextName.Position = UDim2.new(0, 4, 1, -below + 4)
		pillar.nextName.Size = UDim2.new(1, -8, 0, 20)
		pillar.nextName.TextSize = 17
		pillar.nextName.TextXAlignment = Enum.TextXAlignment.Center
		pillar.nextText.Position = UDim2.new(0, 6, 1, -below + 25)
		pillar.nextText.Size = UDim2.new(1, -12, 0, 50)
		pillar.nextText.TextSize = 14
		pillar.nextText.TextXAlignment = Enum.TextXAlignment.Center
		pillar.take.Position = UDim2.new(0, 6, 1, -press - 6)
		pillar.take.Size = UDim2.new(1, -12, 0, press)
		pillar.take.TextSize = 18
	end
end

-- 휴대전화: 두 줄에 둘씩. 글자가 11픽셀보다 작아지지 않게, 칸 일곱은 이름 없이 한 줄의 눈금으로만 두고
-- 지금 고를 것(다음 칸의 이름과 내용)에 자리를 다 준다. 창은 발사 단추의 왼쪽에 들어간다.
local function layTouch(tall: number, high: number)
	local size = Hud.touchText()
	local line = math.ceil(size * 1.2)
	local head = tall + 12
	local width = math.min(WIDTH, Panels.limit() - 4)
	window.Size = UDim2.fromOffset(width, high)
	window.Position = UDim2.fromScale(0.5, 0.5)
	local resetWide = math.max(size * 8, 150) + 40
	resetButton.Position = UDim2.fromOffset(84, 6)
	resetButton.Size = UDim2.fromOffset(resetWide, tall)
	resetButton.TextSize = size
	pointsLabel.Position = UDim2.new(1, -tall - 16, 0, (tall - line) / 2 + 6)
	pointsLabel.Size = UDim2.fromOffset(width - 84 - resetWide - tall - 28, line)
	pointsLabel.TextSize = size
	foot.Size = UDim2.new(1, -28, 0, line)
	foot.TextSize = size
	local wide, room = (width - 20 - GAP) / 2, (high - head - line - 10 - GAP) / 2
	local takeWide = math.max(tall + 8, size * 4)
	for index, pillar in pillars do
		local column, row = (index - 1) % 2, (index - 1) // 2
		pillar.frame.Position = UDim2.fromOffset(10 + column * (wide + GAP), head + row * (room + GAP))
		pillar.frame.Size = UDim2.fromOffset(wide, room)
		pillar.say.Visible = false
		local titled = size * 5
		pillar.title.Position = UDim2.fromOffset(8, 4)
		pillar.title.Size = UDim2.fromOffset(titled, line)
		pillar.title.TextSize = size
		pillar.title.TextXAlignment = Enum.TextXAlignment.Left
		local step = (wide - titled - 20) / #pillar.cells
		for order, view in pillar.cells do
			view.frame.Position = UDim2.fromOffset(12 + titled + (order - 1) * step, 6)
			view.frame.Size = UDim2.fromOffset(step - 3, line - 4)
			view.name.Position = UDim2.new()
			view.name.Size = UDim2.fromScale(1, 1)
			view.name.TextSize = size
			view.name.TextXAlignment = Enum.TextXAlignment.Center
			view.name.Text = if Config.Skills[index].cells[order].big then "★" else ""
			for _, pip in view.pips do
				pip.Visible = false
			end
		end
		local reads = wide - takeWide - 22
		pillar.nextName.Position = UDim2.fromOffset(8, line + 8)
		pillar.nextName.Size = UDim2.fromOffset(reads, line)
		pillar.nextName.TextSize = size
		pillar.nextName.TextXAlignment = Enum.TextXAlignment.Left
		pillar.nextText.Position = UDim2.fromOffset(8, line * 2 + 9)
		pillar.nextText.Size = UDim2.fromOffset(reads, room - line * 2 - 12)
		pillar.nextText.TextSize = size
		pillar.nextText.TextXAlignment = Enum.TextXAlignment.Left
		pillar.take.Position = UDim2.new(1, -takeWide - 6, 1, -tall - 6)
		pillar.take.Size = UDim2.fromOffset(takeWide, tall)
		pillar.take.TextSize = size
	end
end

local function build()
	button = Ui.button({ Name = "SkillButton", Text = "", Visible = false, Parent = Hud.root() })
	Ui.corner(button, 8)
	glow = Ui.stroke(button, Theme.Gold, 1.5)
	buttonScale = Instance.new("UIScale")
	buttonScale.Parent = button
	buttonText = Ui.label({
		Name = "Label",
		Size = UDim2.new(1, 0, 1, -8),
		Font = Ui.FONT_BOLD,
		TextSize = 15,
		TextWrapped = true,
		Parent = button,
	})
	local track = Ui.frame({
		Name = "Track",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 8, 1, -5),
		Size = UDim2.new(1, -16, 0, 5),
		BackgroundColor3 = Theme.Ui.panelLight,
		Parent = button,
	})
	Ui.corner(track, 3)
	xpFill = Ui.frame({ Name = "Fill", Size = UDim2.fromScale(0, 1), Parent = track })
	Ui.corner(xpFill, 3)
	button.Activated:Connect(function()
		Sfx.play("click")
		SkillPanel.toggle()
	end)

	window = Panels.makeWindow(Hud.root(), "SkillPanel", "스킬", WIDTH, HEIGHT)
	pointsLabel = Ui.label({
		Name = "Points",
		AnchorPoint = Vector2.new(1, 0),
		Font = Ui.FONT_BOLD,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = window,
	})
	resetButton = Ui.button({
		Name = "Reset",
		BackgroundColor3 = Theme.Ui.panelLight,
		TextColor3 = Theme.Ui.text,
		TextSize = 15,
		Visible = false,
		Parent = window,
	})
	Ui.corner(resetButton, 6)
	resetButton.Activated:Connect(function()
		Sfx.play("click")
		if os.clock() < sureUntil then
			sureUntil = 0
			Net.Action:FireServer("SkillReset")
		else
			sureUntil = os.clock() + SURE_SECONDS
			task.delay(SURE_SECONDS + 0.05, refresh)
		end
		refresh()
	end)
	foot = Ui.label({
		Name = "Foot",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -4),
		Size = UDim2.new(1, -28, 0, FOOT - 6),
		TextSize = 13,
		TextColor3 = Theme.Ui.textDim,
		Parent = window,
	})
	for index in Config.Skills do
		pillars[index] = makePillar(index)
	end
	Panels.onArrange(function(tall: number?, high: number)
		if tall then
			layTouch(tall, high)
		else
			layDesk(high)
		end
		refresh()
	end)
end

local function arrange()
	if InputMode.get() == "touch" then
		Hud.lastCell(button)
		buttonText.TextSize = Hud.touchText()
	else
		button.AnchorPoint = Vector2.new(1, 1)
		button.Position = UDim2.new(1, -16, 1, -20)
		if Hud.width() < NARROW then -- 작은 창에서는 환생 단추와 겹치므로 계속 쏘기 단추의 위로
			button.AnchorPoint = Vector2.new(0, 1)
			button.Position = UDim2.new(0.5, 288, 1, -108)
		end
		button.Size = UDim2.fromOffset(150, 40)
		buttonText.TextSize = 15
	end
	refresh()
end

function SkillPanel.toggle()
	sureUntil = 0
	Panels.show(window)
	refresh()
end

-- 첫 레벨업에 단추가 처음 나타난다. 그 전에는 누를 것이 없다.
local function isOpen(): boolean
	local state = ClientState.get()
	return state ~= nil and state.profile.level > 1
end

function SkillPanel.start()
	build()
	arrange()
	Hud.placed:Connect(arrange)
	ClientState.changed:Connect(refresh)
	LevelFx.up:Connect(function()
		refresh()
		if not ClientState.reduced() then
			buttonScale.Scale = 1.4
			TweenService:Create(buttonScale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not processed and input.KeyCode == KEY and Hud.root().Visible and isOpen() then
			SkillPanel.toggle()
		end
	end)
	local shown = -1
	RunService.Heartbeat:Connect(function()
		button.Visible = isOpen() and not Hud.panelOpen()
		local state = ClientState.get()
		if state then
			-- 경험치는 맞힐 때마다 오른다. 전체 상태를 기다리지 않고 막대만 고친다.
			local now = state.profile.level * 1e6 + state.profile.xp
			if now ~= shown then
				shown = now
				refreshButton(state.profile)
			end
			glow.Thickness = if Skills.points(state.profile) > 0 and not ClientState.reduced()
				then 2.5 + 1.5 * math.sin(os.clock() * math.pi * 2)
				else 1.5
		end
	end)
end

return SkillPanel
