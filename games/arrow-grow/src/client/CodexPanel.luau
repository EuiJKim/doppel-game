--!strict
-- 도감 창과 도감 단추. 거의 찬 줄이 맨 위에 온다. 확률과 남은 수를 그대로 적는다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Codex = require(Shared:WaitForChild("Codex"))
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Net = require(Shared:WaitForChild("Net"))
local Profile = require(Shared:WaitForChild("Profile"))
local Skills = require(Shared:WaitForChild("Skills"))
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

local CodexPanel = {}

local KEY = Enum.KeyCode.V
local WIDTH, HEIGHT = 680, 470
local ROW, GAP = 84, 6
local BUTTON = Vector2.new(92, 54) -- 휴대전화에서도 손가락으로 누를 크기
local LINE_DELAY = 3.2 -- 새 화살의 큰 글씨가 지나간 뒤에 줄이 찬 소식을 띄운다
local LEAP_DELAY = 0.3 -- 여러 단계를 뛴 큰 글씨가 진 뒤
local LIGHT_COLORS = { Color3.fromRGB(255, 190, 90), Color3.fromRGB(150, 132, 255), Color3.fromRGB(255, 224, 130) }

type Row = {
	frame: Frame,
	title: TextLabel,
	count: TextLabel,
	reward: TextLabel,
	info: TextLabel,
	cells: { Frame },
	buttons: { TextButton },
	acts: { { slot: string, value: number }? }, -- 단추마다 누르면 보낼 것
}

local button: TextButton
local buttonScale: UIScale
local window: Frame
local head: TextLabel
local list: ScrollingFrame
local rows: { Row } = {}

local function colorOf(line: Codex.Line): Color3
	if line.board == "finish" then
		local look = Theme.finishes[line.index]
		return if look.id == "galaxy" then look.glow else look.base
	elseif line.board == "rare" then
		return RareFx.COLORS[line.index]
	elseif line.board == "boss" then
		return if line.index == 1 then Color3.fromRGB(170, 172, 180) else Theme.Gold
	elseif line.board == "giant" then
		return Color3.fromRGB(150, 196, 120)
	end
	return LIGHT_COLORS[line.index]
end

-- 줄마다의 안내: 별난 화살은 확률과 남은 수, 나머지는 아직 빈 칸의 이름.
local function infoOf(profile: Types.Profile, line: Codex.Line): string
	if line.have >= #line.cells then
		return "다 모았습니다"
	elseif line.board == "rare" then
		local def = Codex.Rare[line.index]
		return string.format(
			if Profile.bestOwned(profile) > Config.TIERS
				then "보스 1/%s · 많아야 %s마리 · 가장 높은 성만 · 11~20번의 빛은 1~10번 칸"
				else "보스마다 1/%s · 많아야 %s마리 안에 · 가장 높은 성에서만",
			Formulas.formatNumber(math.floor(1 / (def.chance * (1 + Skills.sum(profile, "rare"))) + 0.5)),
			Formulas.formatNumber(profile.codex.left[line.index])
		)
	elseif line.board == "giant" then
		return string.format("거인의 돌 %d개 · 정각과 30분에 오는 거인을 도우면 하나씩", profile.giant.stones)
	end
	local boss = line.board == "boss"
	local names: { string } = {}
	for _, cell in line.cells do
		if not cell.done then
			if #names == (if boss then 1 else 3) then
				table.insert(names, "…")
				break
			end
			table.insert(names, cell.name)
		end
	end
	local left = "남은 칸: " .. table.concat(names, ", ")
	return if boss then left .. " · 11~20번 보스는 1~10번 칸에 셉니다" else left
end

local function setButton(row: Row, index: number, text: string?, on: boolean, act: { slot: string, value: number }?)
	local item = row.buttons[index]
	item.Visible = text ~= nil
	row.acts[index] = act
	if text then
		item.Text = text .. (if on then "\n켜짐" else "\n꺼짐")
		item.BackgroundColor3 = if on then Theme.Ui.good else Theme.Ui.panel
		item.TextColor3 = if on then Color3.fromRGB(20, 34, 18) else Theme.Ui.text
	end
end

-- 이 상이 켜져 있으면 끄고, 꺼져 있으면 켜는 단추.
local function wearButton(row: Row, index: number, profile: Types.Profile, slot: string, value: number, text: string)
	if not Codex.earned(profile, slot, value) then
		setButton(row, index, nil, false, nil)
		return
	end
	local on
	if slot == "glow" then
		local chosen = profile.codex.wear.glow or 0
		on = chosen == value or (chosen == 0 and value == Codex.glowOf(profile, (Formulas.look(profile.equipped))))
	else
		on = Codex.shown(profile, slot) == value
	end
	setButton(row, index, text, on, { slot = slot, value = if on then Codex.OFF elseif slot == "heads" then 0 else value })
end

local function refresh()
	local state = ClientState.get()
	if not state then
		return
	end
	local profile = state.profile
	local lines = Codex.lines(profile)
	local have, all = Codex.count(lines)
	local hint = Hud.keyHint(KEY.Name)
	button.Text = string.format("도감 %d/%d%s", have, all, if hint == "" or InputMode.get() == "touch" then "" else " " .. hint)
	if not window.Visible then
		return
	end
	head.Text = string.format(
		"%d/%d칸 · 찬 줄 %d개 · 힘과 골드 +%d%% · 뛰기 2단계 %d번, 3단계 %d번",
		have,
		all,
		Codex.full(profile),
		(Codex.scale(profile) - 1) * 100 + 0.5,
		profile.leaps[1],
		profile.leaps[2]
	)
	for order, line in Codex.order(lines) do
		local row = rows[line.id]
		local color = colorOf(line)
		local full = line.have >= #line.cells
		row.frame.LayoutOrder = order
		row.title.Text = line.title
		row.title.TextColor3 = color
		row.count.Text = string.format("%d/%d", line.have, #line.cells)
		row.reward.Text = line.reward
		row.reward.TextColor3 = if full then Theme.Ui.good else Theme.Ui.textDim
		row.info.Text = infoOf(profile, line)
		for index, cell in row.cells do
			local item = line.cells[index]
			cell.BackgroundColor3 = if item.done then color else Theme.Ui.panel
		end
		if line.board == "rare" then
			wearButton(row, 1, profile, "glow", line.index, "화살 빛")
			wearButton(row, 2, profile, "sky", line.index, "하늘")
		elseif line.board == "boss" then
			if line.index == 1 and line.have > 0 then
				wearButton(row, 1, profile, "heads", 1, "조각상")
			else
				setButton(row, 1, nil, false, nil)
			end
			setButton(row, 2, nil, false, nil)
		elseif line.board == "giant" then
			wearButton(row, 1, profile, "statue", 1, "거인상")
			setButton(row, 2, nil, false, nil)
		else
			wearButton(row, 1, profile, line.slot, line.index, if line.slot == "bow" then "활" else "발밑")
			setButton(row, 2, nil, false, nil)
		end
	end
end

local function makeRow(line: Codex.Line): Row
	local frame = Ui.frame({
		Name = "Line" .. line.id,
		Size = UDim2.new(1, -14, 0, ROW),
		BackgroundColor3 = Theme.Ui.panelLight,
		LayoutOrder = line.id,
		Parent = list,
	})
	Ui.corner(frame, 8)
	local function text(name: string, x: number, y: number, width: number, size: number, color: Color3): TextLabel
		return Ui.label({
			Name = name,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(width, size + 6),
			TextSize = size,
			TextColor3 = color,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = frame,
		})
	end
	local title = text("Title", 12, 5, 150, 17, Theme.Ui.text)
	title.Font = Ui.FONT_BOLD
	local count = text("Count", 164, 5, 60, 17, Theme.Ui.text)
	count.Font = Ui.FONT_BOLD
	local cells: { Frame } = {}
	for index = 1, #line.cells do
		local cell = Ui.frame({
			Name = "Cell" .. index,
			Position = UDim2.fromOffset(222 + (index - 1) * 21, 8),
			Size = UDim2.fromOffset(17, 17),
			Parent = frame,
		})
		Ui.corner(cell, 4)
		cells[index] = cell
	end
	local row: Row = {
		frame = frame,
		title = title,
		count = count,
		reward = text("Reward", 12, 31, 415, 14, Theme.Ui.textDim),
		info = text("Info", 12, 55, 415, 14, Theme.Ui.text),
		cells = cells,
		buttons = {},
		acts = {},
	}
	for index = 1, 2 do
		local item = Ui.button({
			Name = "Wear" .. index,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10 - (index - 1) * (BUTTON.X + 8), 0.5, 0),
			Size = UDim2.fromOffset(BUTTON.X, BUTTON.Y),
			TextSize = 14,
			Visible = false,
			Parent = frame,
		})
		Ui.corner(item, 8)
		item.Activated:Connect(function()
			local act = row.acts[index]
			if act then
				Sfx.play("click")
				Net.Action:FireServer(act.slot, act.value)
			end
		end)
		row.buttons[index] = item
	end
	return row
end

local function arrange()
	if InputMode.get() == "touch" then
		-- 오른손 엄지가 닿는 오른쪽 위. 환생 단추의 위다.
		Hud.cell(button, 1, 1)
		button.TextSize = Hud.touchText()
		window.AnchorPoint = Vector2.new(1, 0.5)
		-- 굴리고 누르는 것이 모두 오른손 쪽에 온다. 발사 단추의 바로 왼쪽이다.
		window.Position = UDim2.new(0, math.max(window.Size.X.Offset + 4, Panels.limit()), 0.5, 0)
	else
		button.AnchorPoint = Vector2.new(1, 1)
		button.Position = UDim2.new(1, -16, 1, -112)
		button.Size = UDim2.fromOffset(150, 40)
		button.TextSize = 15
		window.AnchorPoint = Vector2.new(0.5, 0.5)
		window.Position = UDim2.fromScale(0.5, 0.47)
	end
	refresh()
end

local function build()
	button = Ui.button({
		Name = "CodexButton",
		BackgroundColor3 = Theme.Ui.panel,
		TextColor3 = Theme.Ui.text,
		TextSize = 15,
		TextWrapped = true,
		Visible = false,
		Parent = Hud.root(),
	})
	Ui.corner(button, 8)
	Ui.stroke(button, RareFx.COLORS[3], 1.5)
	buttonScale = Instance.new("UIScale")
	buttonScale.Parent = button
	button.Activated:Connect(function()
		Sfx.play("click")
		CodexPanel.toggle()
	end)

	window = Panels.makeWindow(Hud.root(), "CodexPanel", "도감", WIDTH, HEIGHT)
	head = Ui.label({
		Name = "Head",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -58, 0, 10),
		Size = UDim2.fromOffset(560, 30),
		Font = Ui.FONT_BOLD,
		TextSize = 16,
		TextColor3 = Theme.Gold,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = window,
	})
	local lines = Codex.lines(Profile.new())
	list = Ui.apply(Instance.new("ScrollingFrame"), {
		Name = "List",
		Position = UDim2.fromOffset(14, 50),
		Size = UDim2.new(1, -28, 1, -62),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.fromOffset(0, #lines * (ROW + GAP)),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Ui.textDim,
		Active = true,
		Parent = window,
	})
	Ui.list(list, Enum.FillDirection.Vertical, GAP)
	for _, line in lines do
		rows[line.id] = makeRow(line)
	end
end

-- 별난 화살이 도감에 꽂혔다: 단추가 그 색으로 한 번 튀어 오른다.
local function stick(kind: number)
	local color = RareFx.COLORS[kind]
	button.BackgroundColor3 = color
	TweenService:Create(button, TweenInfo.new(1.2), { BackgroundColor3 = Theme.Ui.panel }):Play()
	if not ClientState.reduced() then
		buttonScale.Scale = 1.35
		TweenService:Create(buttonScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	Sfx.note(3, 0.6)
end

-- 상태가 새로 왔을 때. 그사이 찬 줄이 있으면 알린다. 처음 받은 상태에서는 조용히 채워 둔다.
-- 첫 환생 전이거나 도감이 아직 안 보이면 줄은 조용히 찬다.
local turn = 0 -- 바뀌면 미뤄 둔 글씨를 버린다

function CodexPanel.onSync(before: Types.PublicState?, state: Types.PublicState)
	if state.profile.rebirths == 0 or not Codex.open(state.profile) then
		return
	elseif not before or Codex.full(before.profile) >= Codex.full(state.profile) then
		return
	end
	local was = Codex.lines(before.profile)
	-- 환생한 바로 뒤와, 여러 단계를 뛴 큰 글씨가 떠 있는 동안에는 미뤄 둔다.
	local wait = math.max(Hud.hushLeft() + LINE_DELAY, LeapFx.left() + LEAP_DELAY)
	local mine = turn
	for index, line in Codex.lines(state.profile) do
		if line.have >= #line.cells and was[index].have < #line.cells then
			task.delay(wait, function()
				if mine ~= turn then
					return
				end
				Hud.banner(line.title .. " 한 줄 완성!", line.reward, colorOf(line):Lerp(Color3.new(1, 1, 1), 0.3), Banner.LIGHT)
				Sfx.fanfare()
				RareFx.smallFlame()
			end)
			wait += LINE_DELAY
		end
	end
end

-- 환생 연출을 시작할 때: 미뤄 둔 글씨를 버린다(줄과 상은 이미 들어왔다).
function CodexPanel.clear()
	turn += 1
end

function CodexPanel.toggle()
	Panels.show(window)
	refresh()
end

-- 첫 별난 화살이 단추 자리로 날아와 꽂힐 때 단추가 처음 나타난다.
local known = false
local function isOpen(): boolean
	local state = ClientState.get()
	if not state or not Codex.open(state.profile) then
		return false
	end
	known = known or not RareFx.busy()
	return known
end

function CodexPanel.start()
	build()
	arrange()
	Hud.placed:Connect(arrange)
	Panels.onArrange(function(tall: number?, high: number)
		local top = if tall then tall + 12 else 50
		window.Size = UDim2.fromOffset(WIDTH, if tall then math.min(HEIGHT, high) else HEIGHT)
		head.Position = UDim2.new(1, if tall then -tall - 20 else -58, 0, if tall then (tall - 18) / 2 else 10)
		list.Position = UDim2.fromOffset(14, top)
		list.Size = UDim2.new(1, -28, 1, -top - 12)
		for _, row in rows do
			for index, item in row.buttons do
				local wide = math.max(BUTTON.X, tall or 0)
				item.Size = UDim2.fromOffset(wide, math.max(BUTTON.Y, tall or 0))
				item.Position = UDim2.new(1, -10 - (index - 1) * (wide + 8), 0.5, 0)
			end
		end
	end)
	ClientState.changed:Connect(refresh)
	RareFx.landed:Connect(stick)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not processed and input.KeyCode == KEY and Hud.root().Visible and isOpen() then
			CodexPanel.toggle()
		end
	end)
	RunService.Heartbeat:Connect(function()
		button.Visible = isOpen() and not Hud.panelOpen()
	end)
end

return CodexPanel
