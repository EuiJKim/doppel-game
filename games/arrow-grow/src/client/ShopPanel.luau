--!strict
-- 꾸미기 상점 창. 사기 전에 입어 볼 수 있다. 재촉하지 않고, 저절로 열리지 않는다(docs/design-shop.md).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Korean = require(Shared:WaitForChild("Korean"))
local Net = require(Shared:WaitForChild("Net"))
local Shop = require(Shared:WaitForChild("Shop"))
local Theme = require(Shared:WaitForChild("Theme"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Look = require(script.Parent:WaitForChild("Look"))
local Panels = require(script.Parent:WaitForChild("Panels"))
local Prices = require(script.Parent:WaitForChild("Prices"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local ShopPanel = {}

local WIDTH = 720
local ROW = 58
local GAP = 4
local FOOT = 32

type Row = { frame: Frame, name: TextLabel, desc: TextLabel, try: TextButton, buy: TextButton }

local window: Frame
local list: ScrollingFrame
local button: TextButton
local rows: { [string]: Row } = {}
local looksRow: Frame
local lookTitle: TextLabel
local lookButtons: { TextButton } = {}
local saveButton: TextButton
local saving = false -- 저장할 칸을 고르는 중

local function refresh()
	local state = ClientState.get()
	if not state or not window.Visible then
		return
	end
	local profile, owned = state.profile, state.paidSkins
	local trying = Look.trying()
	for _, item in Shop.Items do
		local row = rows[item.id]
		local canTry = Shop.canTry(item.id)
		row.try.Visible = item.slot ~= "slots"
		row.try.Text = if trying == item then "입어 보는 중" else "입어 보기"
		Ui.setEnabled(row.try, canTry and trying ~= item, Theme.Ui.panel)
		if canTry and trying ~= item then
			row.try.TextColor3 = Theme.Ui.text
		end
		if owned[item.id] then
			if item.slot == "slots" then
				row.buy.Text = "가짐"
				Ui.setEnabled(row.buy, false)
			elseif Shop.worn(profile, item.slot) == item.id then
				row.buy.Text = "벗기"
				Ui.setEnabled(row.buy, true, Theme.Ui.panel)
				row.buy.TextColor3 = Theme.Ui.text
			else
				row.buy.Text = "입기"
				Ui.setEnabled(row.buy, true, Theme.Ui.good)
			end
		elseif state.waitSkins[item.id] then
			row.buy.Text = "확인하는 중"
			Ui.setEnabled(row.buy, false)
		elseif Prices.onSale(item.id) then
			row.buy.Text = Prices.text(item.id)
			Ui.setEnabled(row.buy, true)
		elseif state.studio and item.drawn then
			row.buy.Text = "시험으로 켜기"
			Ui.setEnabled(row.buy, true, Theme.Ui.panel)
			row.buy.TextColor3 = Theme.Ui.text
		else
			row.buy.Text = "준비 중"
			Ui.setEnabled(row.buy, false)
		end
	end
	local open = Shop.looksOpen(owned)
	lookTitle.Text = if saving then "어느 칸에 담을까요?" else "내 꾸미기 한 벌"
	saveButton.Text = if saving then "그만" else "담기"
	for index, item in lookButtons do
		local filled = Shop.look(profile, index) ~= nil
		item.Visible = index <= open or (filled and state.waitSkins[Shop.LOOKS] == true)
		item.Text = string.format("%d · %s", index, if saving then "담기" elseif filled then "입기" else "빈 칸")
		Ui.setEnabled(item, saving or filled, Theme.Ui.good)
	end
end

local function press(item: Shop.Item)
	local state = ClientState.get()
	if not state then
		return
	end
	Sfx.play("click")
	if state.paidSkins[item.id] then
		if Shop.worn(state.profile, item.slot) ~= item.id then
			Net.Action:FireServer("Wear", item.id)
		elseif item.slot == "tail" then
			Net.Action:FireServer("Skin", "default")
		else
			Net.Action:FireServer("TakeOff", item.slot)
		end
	elseif Shop.pass(item.id) > 0 then
		Net.Action:FireServer("BuySkin", item.id)
	else
		Net.Action:FireServer("ShopTest", item.id) -- 스튜디오에서만 통한다
	end
end

-- 입어 본다: 창을 닫아 내 모습이 보이게 한다.
local function try(item: Shop.Item)
	if not Look.try(item.id) then
		return
	end
	Sfx.play("click")
	Panels.show(window, false)
	Hud.say(
		Korean.object(item.name)
			.. " 입어 보는 중 · "
			.. (if item.slot == "tail" then "쏘아 보세요. " else "")
			.. "나에게만 보입니다"
	)
end

local function makeRow(item: Shop.Item, order: number)
	local frame = Ui.frame({
		Name = "Item_" .. item.id,
		BackgroundColor3 = Theme.Ui.panelLight,
		LayoutOrder = order,
		Parent = list,
	})
	Ui.corner(frame, 8)
	local function text(name: string, y: number, height: number, size: number, value: string): TextLabel
		return Ui.label({
			Name = name,
			Position = UDim2.fromOffset(14, y),
			Size = UDim2.new(1, -300, 0, height),
			TextSize = size,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = value,
			Parent = frame,
		})
	end
	local name = text("Title", 7, 22, 17, item.name)
	name.Font = Ui.FONT_BOLD
	local desc = text("Info", 31, 20, 14, item.desc)
	desc.TextColor3 = Theme.Ui.textDim
	local buy = Ui.button({ Name = "Button", AnchorPoint = Vector2.new(1, 0.5), Parent = frame })
	Ui.corner(buy, 8)
	local tryIt = Ui.button({ Name = "Try", AnchorPoint = Vector2.new(1, 0.5), Parent = frame })
	Ui.corner(tryIt, 8)
	rows[item.id] = { frame = frame, name = name, desc = desc, try = tryIt, buy = buy }
	buy.Activated:Connect(function()
		if buy.Active then
			press(item)
		end
	end)
	tryIt.Activated:Connect(function()
		if tryIt.Active then
			try(item)
		end
	end)
end

local function build()
	button = Ui.button({
		Name = "ShopButton",
		BackgroundColor3 = Theme.Ui.panel,
		TextColor3 = Theme.Ui.text,
		Text = "꾸미기 상점",
		TextWrapped = true,
		Visible = false,
		Parent = Hud.root(),
	})
	Ui.corner(button, 8)
	button.Activated:Connect(function()
		Sfx.play("click")
		ShopPanel.toggle()
	end)

	window = Panels.makeWindow(Hud.root(), "ShopPanel", "꾸미기 상점", WIDTH, 500)
	list = Ui.apply(Instance.new("ScrollingFrame"), {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Ui.textDim,
		Active = true,
		Parent = window,
	})
	Ui.list(list, Enum.FillDirection.Vertical, GAP)
	for order, item in Shop.Items do
		makeRow(item, order)
	end

	-- 저장 칸은 상점 물건 아래에 있다. 한 칸은 누구나 쓴다.
	looksRow = Ui.frame({
		Name = "Looks",
		BackgroundColor3 = Theme.Ui.panelLight,
		LayoutOrder = #Shop.Items + 1,
		Parent = list,
	})
	Ui.corner(looksRow, 8)
	lookTitle = Ui.label({
		Name = "Title",
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(0, 150, 1, 0),
		Font = Ui.FONT_BOLD,
		TextSize = 16,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = looksRow,
	})
	for index = 1, Shop.MOST_LOOKS do
		local item = Ui.button({ Name = "Look" .. index, AnchorPoint = Vector2.new(0, 0.5), TextSize = 14, Parent = looksRow })
		Ui.corner(item, 8)
		lookButtons[index] = item
		item.Activated:Connect(function()
			if item.Active then
				Sfx.play("click")
				Net.Action:FireServer(if saving then "LookSave" else "LookWear", index)
				saving = false
				refresh()
			end
		end)
	end
	saveButton = Ui.button({
		Name = "Save",
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundColor3 = Theme.Ui.panel,
		TextColor3 = Theme.Ui.text,
		Parent = looksRow,
	})
	Ui.corner(saveButton, 8)
	saveButton.Activated:Connect(function()
		Sfx.play("click")
		saving = not saving
		refresh()
	end)

	Ui.label({
		Name = "Note",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 20, 1, -6),
		Size = UDim2.new(1, -40, 0, 22),
		TextSize = 13,
		TextColor3 = Theme.Ui.textDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "꾸미기와 편의만 팝니다. 세기는 같습니다. 사기 전에 입어 보세요.",
		Parent = window,
	})

	Panels.onArrange(function(tall: number?, high: number)
		local head = if tall then tall + 12 else 50
		local height = if tall then math.max(ROW, tall + 6) else ROW
		local finger = tall or 36
		local wide = if tall then 130 else 120
		for _, row in rows do
			row.frame.Size = UDim2.new(1, -14, 0, height)
			row.buy.Size = UDim2.fromOffset(wide, finger)
			row.buy.Position = UDim2.new(1, -10, 0.5, 0)
			row.try.Size = UDim2.fromOffset(wide, finger)
			row.try.Position = UDim2.new(1, -18 - wide, 0.5, 0)
			row.name.Position = UDim2.fromOffset(14, height / 2 - 23)
			row.desc.Position = UDim2.fromOffset(14, height / 2 + 1)
		end
		looksRow.Size = UDim2.new(1, -14, 0, height)
		local cell = if tall then 80 else 78
		for index, item in lookButtons do
			item.Size = UDim2.fromOffset(cell, finger)
			item.Position = UDim2.new(0, 166 + (index - 1) * (cell + 6), 0.5, 0)
		end
		saveButton.Size = UDim2.fromOffset(68, finger)
		saveButton.Position = UDim2.new(1, -10, 0.5, 0)
		local count = #Shop.Items + 1
		local shown = math.clamp(math.floor((high - head - FOOT) / (height + GAP)), 2, 8)
		list.Position = UDim2.fromOffset(14, head)
		list.Size = UDim2.new(1, -28, 0, shown * (height + GAP))
		list.CanvasSize = UDim2.fromOffset(0, count * (height + GAP))
		window.Size = UDim2.fromOffset(WIDTH, head + shown * (height + GAP) + FOOT)
		window.Position = UDim2.fromScale(0.5, if tall then 0.5 else 0.47)
	end)
end

local function arrange()
	if InputMode.get() == "touch" then
		Hud.cell(button, 2, 3)
		button.TextSize = Hud.touchText()
	else
		button.AnchorPoint = Vector2.new(1, 1)
		button.Position = UDim2.new(1, -16, 1, -66)
		button.Size = UDim2.fromOffset(150, 40)
		button.TextSize = 15
	end
end

function ShopPanel.toggle()
	saving = false
	if not window.Visible then
		Prices.ask()
		Net.Action:FireServer("ShopOpen") -- 다른 곳에서 산 것이 있는지 다시 본다
	end
	Panels.show(window)
	refresh()
end

function ShopPanel.start()
	build()
	arrange()
	Panels.setShop(ShopPanel.toggle)
	Hud.placed:Connect(arrange)
	ClientState.changed:Connect(refresh)
	Prices.changed:Connect(refresh)
	Look.ended:Connect(function(kept: boolean)
		Hud.say(nil)
		if not kept then
			Hud.toast("원래 모습으로 돌아왔습니다", Theme.Ui.textDim)
		end
		refresh()
	end)
	RunService.Heartbeat:Connect(function()
		-- 첫 환생 전에는 화면에 단추를 두지 않는다(스킨·설정 창 안에는 있다).
		local state = ClientState.get()
		button.Visible = state ~= nil and state.profile.rebirths > 0 and not Hud.panelOpen()
	end)
end

return ShopPanel
