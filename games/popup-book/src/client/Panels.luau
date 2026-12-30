--!strict
-- 창: 스티커 수첩, 꾸미기 가게, 결과 화면.
-- 창이 열리면 화면을 덮는 버튼의 Modal 을 켜서 마우스를 풀어 주고, 장치 조작을 막는다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Pages = require(Shared:WaitForChild("Pages"))
local Profile = require(Shared:WaitForChild("Profile"))
local StickerBook = require(Shared:WaitForChild("StickerBook"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Interact = require(script.Parent:WaitForChild("Interact"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local StickerArt = require(script.Parent:WaitForChild("StickerArt"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local Panels = {}

local gui: ScreenGui
local backdrop: TextButton
local windows: { [string]: Frame } = {}
local current: string? = nil

local stickerCells: { Frame } = {}
local stickerShown: { [number]: boolean } = {}
local stickerNames: { TextLabel } = {}
local stickerCount: TextLabel

type ShopRow = { def: Types.CosmeticDef, button: TextButton, state: TextLabel }
local shopRows: { ShopRow } = {}

local resultTime: TextLabel
local resultStickers: TextLabel
local resultBest: TextLabel
local resultShown = false

function Panels.current(): string?
	return current
end

function Panels.isModal(): boolean
	return backdrop.Visible and backdrop.Modal
end

local function show(name: string?)
	current = name
	for key, window in windows do
		window.Visible = key == name
	end
	backdrop.Visible = name ~= nil
	backdrop.Modal = name ~= nil
	Interact.setBlocked(name ~= nil and name ~= "result")
end

function Panels.close()
	show(nil)
end

local function window(name: string, heading: string, size: UDim2, closable: boolean): Frame
	local frame = Ui.panel({
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = size,
		Visible = false,
		Parent = backdrop.Parent,
	})
	Ui.label({
		Name = "Heading",
		Text = heading,
		Font = Ui.FONT_BOLD,
		TextSize = 22,
		Position = UDim2.fromOffset(18, 10),
		Size = UDim2.new(1, -80, 0, 32),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = frame,
	})
	if closable then
		local close = Ui.button({
			Name = "Close",
			Text = "닫기",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10, 0, 8),
			Size = UDim2.fromOffset(64, 36),
			Parent = frame,
		})
		Ui.corner(close, 8)
		close.Activated:Connect(function()
			Sfx.play("click")
			Panels.close()
		end)
	end
	windows[name] = frame
	return frame
end

----------------------------------------------------------------------------------------------------
-- 스티커 수첩

local function refreshStickers()
	local mine = ClientState.get()
	if not mine or current ~= "book" then
		return
	end
	for index, cell in stickerCells do
		local found = mine.profile.stickers[index] == true
		if stickerShown[index] ~= found then
			stickerShown[index] = found
			local old = cell:FindFirstChild("Art")
			if old then
				old:Destroy()
			end
			StickerArt.draw(cell, index, found)
			stickerNames[index].Text = if found then StickerBook.title(index) else "?"
		end
	end
	stickerCount.Text = Profile.stickerCount(mine.profile) .. " / " .. Profile.STICKERS
end

local function buildBook()
	local frame = window("book", "스티커 수첩", UDim2.fromOffset(560, 500), true)
	stickerCount = Ui.label({
		Name = "Count",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -90, 0, 10),
		Size = UDim2.fromOffset(120, 32),
		Font = Ui.FONT_BOLD,
		TextSize = 18,
		TextColor3 = Theme.Ui.accent,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = frame,
	})
	for pageIndex = 1, Config.PAGES do
		local page = Pages.get(pageIndex)
		local y = 52 + (pageIndex - 1) * 88
		Ui.label({
			Name = "Page" .. pageIndex,
			Text = pageIndex .. "쪽\n" .. (if page then page.name else ""),
			Position = UDim2.fromOffset(18, y),
			Size = UDim2.fromOffset(120, 78),
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = frame,
		})
		for slot = 1, Config.STICKERS_PER_PAGE do
			local index = (pageIndex - 1) * Config.STICKERS_PER_PAGE + slot
			local x = 150 + (slot - 1) * 132
			local cell = Ui.frame({
				Name = "Sticker" .. index,
				Position = UDim2.fromOffset(x, y),
				Size = UDim2.fromOffset(64, 64),
				BackgroundColor3 = Theme.Ui.panelLight,
				Parent = frame,
			})
			Ui.stroke(cell, Theme.Ui.stroke, 1.5)
			stickerCells[index] = cell
			stickerNames[index] = Ui.label({
				Name = "Name" .. index,
				Position = UDim2.fromOffset(x + 68, y),
				Size = UDim2.fromOffset(60, 64),
				TextSize = 13,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = frame,
			})
		end
	end
end

----------------------------------------------------------------------------------------------------
-- 꾸미기 가게

local function refreshShop()
	local mine = ClientState.get()
	if not mine then
		return
	end
	for _, row in shopRows do
		local def = row.def
		local equipped = mine.profile.scarf == def.id or mine.profile.hat == def.id
		local usable = Profile.canUse(mine.passes, def.id)
		if equipped then
			row.state.Text = "쓰는 중"
			row.button.Text = "쓰는 중"
			Ui.setEnabled(row.button, false)
		elseif usable then
			row.state.Text = if def.source == "free" then "기본" else "가지고 있음"
			row.button.Text = "쓰기"
			Ui.setEnabled(row.button, true, Theme.Ui.good)
		elseif def.passId == 0 then
			row.state.Text = "게임 패스 · 준비 중"
			row.button.Text = "준비 중"
			Ui.setEnabled(row.button, false)
		else
			row.state.Text = "게임 패스 · " .. def.price .. " 로벅스"
			row.button.Text = "사기"
			Ui.setEnabled(row.button, true)
		end
	end
end

function Panels.shopTexts(): { [string]: string }
	local texts: { [string]: string } = {}
	for _, row in shopRows do
		texts[row.def.id] = row.button.Text
	end
	return texts
end

function Panels.clickShop(id: string)
	for _, row in shopRows do
		if row.def.id == id and row.button.Active then
			local mine = ClientState.get()
			if mine and Profile.canUse(mine.passes, id) then
				Net.Action:FireServer("Equip", id)
			else
				Net.Action:FireServer("Buy", id)
			end
		end
	end
end

local function buildShop()
	local frame = window("shop", "꾸미기", UDim2.fromOffset(480, 110 + #Config.Cosmetics * 52), true)
	Ui.label({
		Name = "Note",
		Text = "겉모습만 바뀝니다. 놀이에는 차이가 없어요.",
		Position = UDim2.fromOffset(18, 44),
		Size = UDim2.new(1, -36, 0, 22),
		TextSize = 14,
		TextColor3 = Theme.Ui.textDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = frame,
	})
	for number, def in Config.Cosmetics do
		local y = 74 + (number - 1) * 52
		local swatch = Ui.frame({
			Name = "Swatch" .. number,
			Position = UDim2.fromOffset(18, y + 6),
			Size = UDim2.fromOffset(32, 32),
			BackgroundColor3 = Color3.fromRGB(def.color[1], def.color[2], def.color[3]),
			Parent = frame,
		})
		Ui.corner(swatch, 6)
		Ui.stroke(swatch, Theme.Ui.stroke, 1.5)
		Ui.label({
			Name = "Name" .. number,
			Text = def.name,
			Position = UDim2.fromOffset(62, y),
			Size = UDim2.fromOffset(150, 44),
			Font = Ui.FONT_BOLD,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = frame,
		})
		local state = Ui.label({
			Name = "State" .. number,
			Position = UDim2.fromOffset(212, y),
			Size = UDim2.fromOffset(160, 44),
			TextSize = 13,
			TextColor3 = Theme.Ui.textDim,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = frame,
		})
		local button = Ui.button({
			Name = "Button" .. number,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -16, 0, y + 2),
			Size = UDim2.fromOffset(84, 40),
			Parent = frame,
		})
		Ui.corner(button, 8)
		button.Activated:Connect(function()
			Sfx.play("click")
			Panels.clickShop(def.id)
		end)
		table.insert(shopRows, { def = def, button = button, state = state })
	end
end

----------------------------------------------------------------------------------------------------
-- 결과

local function clock(seconds: number): string
	return string.format("%d분 %02d초", seconds // 60, seconds % 60)
end

function Panels.resultTexts(): { [string]: string }
	return { time = resultTime.Text, stickers = resultStickers.Text, best = resultBest.Text }
end

local function buildResult()
	local frame = window("result", "책을 덮었습니다!", UDim2.fromOffset(420, 250), false)
	resultTime = Ui.label({
		Name = "Time",
		Position = UDim2.fromOffset(24, 60),
		Size = UDim2.new(1, -48, 0, 34),
		TextSize = 22,
		Font = Ui.FONT_BOLD,
		Parent = frame,
	})
	resultStickers = Ui.label({
		Name = "Stickers",
		Position = UDim2.fromOffset(24, 100),
		Size = UDim2.new(1, -48, 0, 30),
		TextSize = 18,
		Parent = frame,
	})
	resultBest = Ui.label({
		Name = "Best",
		Position = UDim2.fromOffset(24, 136),
		Size = UDim2.new(1, -48, 0, 26),
		TextSize = 15,
		TextColor3 = Theme.Ui.textDim,
		Parent = frame,
	})
	Ui.label({
		Name = "Next",
		Text = "잠시 뒤 책이 다시 펼쳐집니다.",
		Position = UDim2.fromOffset(24, 190),
		Size = UDim2.new(1, -48, 0, 26),
		TextSize = 15,
		TextColor3 = Theme.Ui.accent,
		Parent = frame,
	})
end

local function refreshResult(book: Types.BookState)
	if book.phase == "result" then
		local found = 0
		for _, value in book.found do
			if value then
				found += 1
			end
		end
		resultTime.Text = "걸린 시간 " .. clock(book.seconds)
		resultStickers.Text = "이번에 찾은 스티커 " .. found .. " / " .. Profile.STICKERS
		local mine = ClientState.get()
		resultBest.Text = if mine and mine.profile.best > 0 then "가장 빠른 기록 " .. clock(mine.profile.best) else ""
		if not resultShown then
			resultShown = true
			show("result")
		end
	elseif resultShown then
		resultShown = false
		if current == "result" then
			show(nil)
		end
	end
end

function Panels.open(name: string)
	if current == "result" then
		return
	end
	if current == name then
		show(nil)
		return
	end
	show(name)
	refreshStickers()
	refreshShop()
end

function Panels.start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = Instance.new("ScreenGui")
	gui.Name = "PopupPanels"
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.Parent = playerGui
	local root = Ui.scaledRoot(gui)

	backdrop = Instance.new("TextButton")
	backdrop.Name = "Backdrop"
	backdrop.Text = ""
	backdrop.AutoButtonColor = false
	backdrop.BorderSizePixel = 0
	backdrop.BackgroundColor3 = Theme.Ui.stroke
	backdrop.BackgroundTransparency = 0.6
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.Visible = false
	backdrop.Modal = false
	backdrop.Parent = root
	backdrop.Activated:Connect(function()
		if current ~= "result" then
			Panels.close()
		end
	end)

	buildBook()
	buildShop()
	buildResult()

	ClientState.changed:Connect(function()
		refreshStickers()
		refreshShop()
		local book = ClientState.book()
		if book then
			refreshResult(book)
		end
	end)
	ClientState.bookChanged:Connect(refreshResult)
end

return Panels
