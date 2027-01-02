--!strict
-- 오늘의 일 창과 단추. 남은 시간을 보이지 않고, 재촉하지 않는다. 상은 누르지 않아도 그 자리에서 들어온다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Daily = require(Shared:WaitForChild("Daily"))
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local Banner = require(script.Parent:WaitForChild("Banner"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local LeapFx = require(script.Parent:WaitForChild("LeapFx"))
local Panels = require(script.Parent:WaitForChild("Panels"))
local RareFx = require(script.Parent:WaitForChild("RareFx"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local DailyPanel = {}

local KEY = Enum.KeyCode.B
local WIDTH, HEIGHT = 790, 470
local CARD = 130
local PER_ROW = 7
local DOT = 44

type JobRow = { text: TextLabel, count: TextLabel, fill: Frame }
type Card = { frame: Frame, title: TextLabel, dot: Frame, jobs: { JobRow } }

local button: TextButton
local buttonScale: UIScale
local window: Frame
local cards: { Card } = {}
local dots: { TextButton } = {}
local rings: { UIStroke } = {}
local flameLabel: TextLabel
local flameList: ScrollingFrame
local note: TextLabel

local function refresh()
	local state = ClientState.get()
	if not state then
		return
	end
	local daily = state.profile.daily
	local have, all = 0, 0
	for _, card in daily.cards do
		for _, job in card.jobs do
			all += 1
			have += if job.have >= job.need then 1 else 0
		end
	end
	local hint = Hud.keyHint(KEY.Name)
	button.Text = string.format("오늘의 일 %d/%d%s", have, all, if hint == "" or InputMode.get() == "touch" then "" else " " .. hint)
	if not window.Visible then
		return
	end
	for index, view in cards do
		local card = daily.cards[index]
		view.frame.Visible = card ~= nil
		if not card then
			continue
		end
		local color = Daily.colorOf(card.day)
		view.title.Text = string.format(
			"%s · 셋 다 하면 %s 불꽃%s",
			if card.day == daily.day then "오늘" else "기다리던 카드",
			Daily.colorName(color),
			if Daily.finished(card) then " (얻음)" else ""
		)
		view.dot.BackgroundColor3 = RareFx.flame(color)
		for j, row in view.jobs do
			local job = card.jobs[j]
			local done = job.have >= job.need
			row.text.Text = Daily.text(job)
			row.text.TextColor3 = if done then Theme.Ui.good else Theme.Ui.text
			row.count.Text = if done then "끝" else string.format("%d/%d", job.have, job.need)
			row.fill.Size = UDim2.fromScale(job.have / job.need, 1)
			row.fill.BackgroundColor3 = if done then Theme.Ui.good else Theme.Ui.accent
		end
	end
	local owned = 0
	for color, dot in dots do
		local has = Daily.hasColor(daily, color)
		owned += if has then 1 else 0
		dot.BackgroundColor3 = if has then RareFx.flame(color) else Theme.Ui.panelLight
		dot.Active = has
		rings[color].Thickness = if daily.flame == color then 4 else 0
	end
	flameLabel.Text = if daily.flame > 0
		then string.format("큰 한 방에 켠 불꽃: %s (%d/%d)", Daily.colorName(daily.flame), owned, Daily.COLORS)
		else string.format("모은 불꽃 %d/%d · 누르면 큰 한 방에 켜집니다", owned, Daily.COLORS)
end

local function makeCard(index: number): Card
	local frame = Ui.frame({
		Name = "Card" .. index,
		Position = UDim2.fromOffset(16, 50 + (index - 1) * (CARD + 8)),
		Size = UDim2.fromOffset(410, CARD),
		BackgroundColor3 = Theme.Ui.panelLight,
		Visible = false,
		Parent = window,
	})
	Ui.corner(frame, 8)
	local dot = Ui.frame({
		Name = "Color",
		Position = UDim2.fromOffset(12, 9),
		Size = UDim2.fromOffset(18, 18),
		Parent = frame,
	})
	Ui.corner(dot, 9)
	local title = Ui.label({
		Name = "Title",
		Position = UDim2.fromOffset(38, 6),
		Size = UDim2.fromOffset(360, 24),
		Font = Ui.FONT_BOLD,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = frame,
	})
	local jobs: { JobRow } = {}
	for j = 1, 3 do
		local y = 34 + (j - 1) * 31
		local text = Ui.label({
			Name = "Job" .. j,
			Position = UDim2.fromOffset(14, y),
			Size = UDim2.fromOffset(300, 20),
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = frame,
		})
		local count = Ui.label({
			Name = "Count" .. j,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -14, 0, y),
			Size = UDim2.fromOffset(70, 20),
			Font = Ui.FONT_BOLD,
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = frame,
		})
		local bar = Ui.frame({
			Position = UDim2.fromOffset(14, y + 21),
			Size = UDim2.new(1, -28, 0, 5),
			Parent = frame,
		})
		jobs[j] = { text = text, count = count, fill = Ui.frame({ Name = "Fill", Size = UDim2.fromScale(0, 1), Parent = bar }) }
	end
	return { frame = frame, title = title, dot = dot, jobs = jobs }
end

local function build()
	button = Ui.button({
		Name = "DailyButton",
		BackgroundColor3 = Theme.Ui.panel,
		TextColor3 = Theme.Ui.text,
		TextSize = 15,
		TextWrapped = true,
		Visible = false,
		Parent = Hud.root(),
	})
	Ui.corner(button, 8)
	Ui.stroke(button, Theme.Ui.accent, 1.5)
	buttonScale = Instance.new("UIScale")
	buttonScale.Parent = button
	button.Activated:Connect(function()
		Sfx.play("click")
		DailyPanel.toggle()
	end)

	window = Panels.makeWindow(Hud.root(), "DailyPanel", "오늘의 일", WIDTH, HEIGHT)
	for index = 1, Daily.KEEP do
		cards[index] = makeCard(index)
	end
	local function right(name: string, y: number, height: number, text: string): TextLabel
		return Ui.label({
			Name = name,
			Position = UDim2.fromOffset(446, y),
			Size = UDim2.fromOffset(328, height),
			TextSize = 15,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			Text = text,
			Parent = window,
		})
	end
	flameLabel = right("Flame", 54, 40, "")
	flameLabel.Font = Ui.FONT_BOLD
	flameList = Ui.apply(Instance.new("ScrollingFrame"), {
		Name = "Flames",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Ui.textDim,
		Active = true,
		Parent = window,
	})
	for color = 1, Daily.COLORS do
		local dot = Ui.button({
			Name = "Flame" .. color,
			Size = UDim2.fromOffset(DOT, DOT),
			AutoButtonColor = false,
			Parent = flameList,
		})
		Ui.apply(Instance.new("UICorner"), { CornerRadius = UDim.new(0.5, 0), Parent = dot })
		rings[color] = Ui.stroke(dot, Color3.new(1, 1, 1), 0)
		dot.Activated:Connect(function()
			local state = ClientState.get()
			if state and Daily.hasColor(state.profile.daily, color) then
				Sfx.play("click")
				Net.Action:FireServer("Flame", if state.profile.daily.flame == color then Daily.OFF else color)
			end
		end)
		dots[color] = dot
	end
	note = right(
		"Note",
		300,
		150,
		"하던 대로 하면 저절로 채워집니다.\n일 하나마다 골드, 셋 다 하면 성 위에 불꽃이 터집니다.\n\n"
			.. "쉬어도 괜찮습니다. 못 한 카드는 사흘치까지 기다리고, 놓친 색도 다시 돌아옵니다."
	)
	note.TextColor3 = Theme.Ui.textDim
	-- 휴대전화에서는 불꽃을 손가락 크기로 키우고 굴려서 고른다.
	Panels.onArrange(function(tall: number?, high: number)
		local top = if tall then tall + 12 else 50
		local dot = tall or DOT
		local apart = if tall then 8 else 3
		local perRow = if tall then math.floor(324 / (dot + apart)) else PER_ROW
		window.Size = UDim2.fromOffset(WIDTH, if tall then math.min(high, top + Daily.KEEP * (CARD + 4) + 8) else HEIGHT)
		window.Position = UDim2.fromScale(0.5, if tall then 0.5 else 0.47)
		for index, card in cards do
			card.frame.Position = UDim2.fromOffset(16, top + (index - 1) * (CARD + (if tall then 4 else 8)))
		end
		flameLabel.Position = UDim2.fromOffset(446, top + 4)
		flameList.Position = UDim2.fromOffset(444, top + 46)
		flameList.Size = if tall then UDim2.new(0, 338, 1, -top - 58) else UDim2.fromOffset(338, 4 * (DOT + 3) + 4)
		flameList.CanvasSize = UDim2.fromOffset(0, math.ceil(Daily.COLORS / perRow) * (dot + apart) + 4)
		for color, item in dots do
			local column, line = (color - 1) % perRow, (color - 1) // perRow
			item.Position = UDim2.fromOffset(2 + column * (dot + apart), 2 + line * (dot + apart))
			item.Size = UDim2.fromOffset(dot, dot)
		end
		note.Visible = tall == nil
	end)
end

local function arrange()
	if InputMode.get() == "touch" then
		Hud.cell(button, 2, 1)
		button.TextSize = Hud.touchText()
	else
		button.AnchorPoint = Vector2.new(1, 1)
		button.Position = UDim2.new(1, -16, 1, -158)
		button.Size = UDim2.fromOffset(150, 40)
		button.TextSize = 15
	end
	refresh()
end

-- 끝낸 일은 모아서 30초에 한 줄만 알린다. 환생한 바로 뒤와 여러 단계를 뛰는 동안에는 미뤄 둔다.
local TELL_GAP = 30
local ended: { string } = {}
local toldAt = -math.huge
local turn = 0 -- 바뀌면 미뤄 둔 글씨를 버린다
local function tell()
	if #ended == 0 or Hud.hushLeft() > 0 or LeapFx.left() > 0 or os.clock() - toldAt < TELL_GAP or not Hud.root().Visible then
		return
	end
	toldAt = os.clock()
	Hud.toast(
		if #ended == 1 then "오늘의 일 끝: " .. ended[1] else string.format("오늘의 일 %d개를 끝냈습니다", #ended),
		Theme.Ui.good
	)
	table.clear(ended)
end

-- 여러 단계를 뛰는 중이면 그 큰 글씨가 진 뒤에 한다. 쉼을 깨지도, 글씨를 밀어내지도 않는다.
local function afterLeap(run: () -> ())
	local wait = LeapFx.left()
	if wait <= 0 then
		run()
		return
	end
	local mine = turn
	task.delay(wait, function()
		if mine == turn then
			run()
		end
	end)
end

-- 상태가 새로 왔을 때. 그사이 끝난 일을 알린다(골드는 맞은 결과에 실려 와 이미 올랐다).
-- 마지막 일이면 큰 글씨만 띄운다. 같은 말을 두 번 하지 않는다.
function DailyPanel.onSync(before: Types.PublicState?, state: Types.PublicState)
	if not before then
		return
	end
	for _, card in state.profile.daily.cards do
		for _, old in before.profile.daily.cards do
			if old.day ~= card.day then
				continue
			end
			local all = Daily.finished(card) and not Daily.finished(old)
			for j, job in card.jobs do
				if not all and job.have >= job.need and old.jobs[j].have < job.need then
					table.insert(ended, Daily.text(job))
					afterLeap(function()
						RareFx.smallFlame()
						Sfx.play("golden", 1.7)
					end)
				end
			end
			if all then
				table.clear(ended)
				local color = Daily.colorName(Daily.colorOf(card.day))
				afterLeap(function()
					Hud.banner("오늘의 불꽃!", color .. " 불꽃을 얻었습니다", Theme.Gold, Banner.GOLDEN)
					Sfx.fanfare()
				end)
			end
		end
	end
end

-- 환생 연출을 시작할 때: 미뤄 둔 글씨를 버린다(골드와 불꽃은 이미 들어왔다).
function DailyPanel.clear()
	turn += 1
end

function DailyPanel.toggle()
	Panels.show(window)
	refresh()
end

-- 첫 환생을 마치고 창을 닫으면 단추가 처음 나타난다.
local function isOpen(): boolean
	local state = ClientState.get()
	return state ~= nil and #state.profile.daily.cards > 0
end

local greet = false -- 이번 접속에서 처음 생긴 것을 아직 안 알렸다
local function show()
	local state = ClientState.get()
	if state and state.profile.rebirths == 0 then
		greet = true
	end
	button.Visible = isOpen() and not Hud.panelOpen()
	tell()
	if greet and button.Visible and Hud.root().Visible and Hud.hushLeft() <= 0 then
		greet = false
		Hud.toast("오늘의 일이 생겼습니다. 하던 대로 하면 채워집니다", Theme.Ui.accent)
		if not ClientState.reduced() then
			buttonScale.Scale = 1.35
			TweenService:Create(buttonScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end
	end
end

function DailyPanel.start()
	build()
	arrange()
	Hud.placed:Connect(arrange)
	ClientState.changed:Connect(refresh)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not processed and input.KeyCode == KEY and Hud.root().Visible and isOpen() then
			DailyPanel.toggle()
		end
	end)
	RunService.Heartbeat:Connect(show)
end

return DailyPanel
