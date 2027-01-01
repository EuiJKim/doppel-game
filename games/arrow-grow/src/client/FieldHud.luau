--!strict
-- 마차 길과 채석장의 글자 화면: 가는 단추, 접속했을 때 "밤새 밀린 마차" 카드, 30초가 끝난 뒤의 결과.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Net = require(Shared:WaitForChild("Net"))
local Rules = require(Shared:WaitForChild("Rules"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local FieldInfo = require(script.Parent:WaitForChild("FieldInfo"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local FieldHud = {}

local PLACES: { Types.Place } = { "wagon", "rock" }
local REFRESH = 0.25
local NIGHT = 6 * 3600 -- 이보다 오래 비웠으면 "밤새"
local OPEN_DELAY = 2.6 -- 성문 돌파 글씨가 지나간 뒤에 "열렸습니다"를 띄운다
local RESULT_DELAY = 1.2 -- 큰 한 방까지 세고 나서 결과를 보인다

type Button = { place: Types.Place, key: string, frame: TextButton, title: TextLabel, sub: TextLabel, edge: UIStroke }

local buttons: { Button } = {}
local card: Frame
local cardTitle: TextLabel
local cardDone = false -- 이번 접속에서 카드를 이미 보였는가
local opened: { [string]: boolean }? = nil -- 조금 전에 열려 있던 곳

-- 밀린 마차를 부수는 동안 센 것
local rushEnd = 0
local broken = 0
local gold = 0
local frag = 0

local function go(place: Types.Place)
	card.Visible = false
	if FieldInfo.here() ~= place then
		Net.Action:FireServer("Place", place)
	end
end

local function makeButton(place: Types.Place, key: string, color: Color3): Button
	local frame = Ui.button({
		Name = if place == "wagon" then "WagonButton" else "RockButton",
		BackgroundColor3 = Theme.Ui.panel,
		Visible = false,
		Parent = Hud.root(),
	})
	Ui.corner(frame, 8)
	local edge = Ui.stroke(frame, color, 1.5)
	local title = Ui.label({
		Name = "Title",
		Position = UDim2.fromOffset(6, 4),
		Size = UDim2.new(1, -12, 0, 22),
		Font = Ui.FONT_BOLD,
		TextSize = 16,
		TextColor3 = color,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = frame,
	})
	local sub = Ui.label({
		Name = "Sub",
		Position = UDim2.fromOffset(6, 25),
		Size = UDim2.new(1, -12, 0, 18),
		TextSize = 13,
		TextColor3 = Theme.Ui.textDim,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = frame,
	})
	frame.Activated:Connect(function()
		Sfx.play("click")
		go(place)
	end)
	return { place = place, key = key, frame = frame, title = title, sub = sub, edge = edge }
end

local function buildCard()
	card = Ui.panel({
		Name = "AwayCard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(460, 176),
		Visible = false,
		Active = true,
		ZIndex = 5,
		Parent = Hud.root(),
	})
	Ui.stroke(card, Theme.Gold, 3)
	cardTitle = Ui.label({
		Name = "Title",
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.new(1, -32, 0, 36),
		Font = Ui.FONT_BLACK,
		TextSize = 27,
		TextColor3 = Theme.Gold,
		ZIndex = 5,
		Parent = card,
	})
	Ui.label({
		Name = "Sub",
		Position = UDim2.fromOffset(16, 56),
		Size = UDim2.new(1, -32, 0, 40),
		TextSize = 16,
		TextWrapped = true,
		Text = string.format(
			"%d초 동안 폭풍이 꺼지지 않습니다.\n황금 기차도 사이에 끼어 있습니다.",
			Config.Field.wagon.rushSeconds
		),
		ZIndex = 5,
		Parent = card,
	})
	local start = Ui.button({
		Name = "Go",
		Position = UDim2.new(0, 16, 1, -64),
		Size = UDim2.new(1, -146, 0, 50),
		Font = Ui.FONT_BLACK,
		TextSize = 21,
		Text = "부수러 가기",
		ZIndex = 5,
		Parent = card,
	})
	Ui.corner(start, 8)
	start.Activated:Connect(function()
		Sfx.play("golden")
		go("wagon")
	end)
	local later = Ui.button({
		Name = "Later",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 1, -64),
		Size = UDim2.fromOffset(104, 50),
		BackgroundColor3 = Theme.Ui.panelLight,
		TextColor3 = Theme.Ui.text,
		Text = "나중에",
		ZIndex = 5,
		Parent = card,
	})
	Ui.corner(later, 8)
	later.Activated:Connect(function()
		Sfx.play("click")
		card.Visible = false
	end)
end

local function arrange()
	for index, button in buttons do
		local frame = button.frame
		if InputMode.get() == "touch" then
			-- 오른쪽 위 단추들의 왼쪽, 목표 체력 막대보다 아래.
			frame.AnchorPoint = Vector2.new(1, 0)
			frame.Size = UDim2.fromOffset(186, 48)
			frame.Position = UDim2.new(1, -174, 0, 150 + (index - 1) * 54)
		else
			frame.AnchorPoint = Vector2.new(1, 1)
			frame.Size = UDim2.fromOffset(196, 48)
			frame.Position = UDim2.new(0.5, -288, 1, -66 - (#buttons - index) * 54)
		end
	end
end

local function refresh()
	local state = ClientState.get()
	local here: Types.Place = FieldInfo.here()
	for _, button in buttons do
		local show = state ~= nil
			and not Hud.panelOpen()
			and here ~= button.place
			and here ~= "giant"
			and Rules.placeOpen(state.profile, button.place)
		button.frame.Visible = show
		if show then
			local title, sub, full = FieldInfo.button(button.place)
			local hint = Hud.keyHint(button.key)
			button.title.Text = if hint == "" then title else title .. " " .. hint
			button.sub.Text = sub
			button.edge.Thickness = if full then 4 else 1.5
			button.frame.BackgroundColor3 = if full then Theme.Ui.panelLight else Theme.Ui.panel
		end
	end
	if card.Visible and (here ~= "castle" or Hud.panelOpen()) then
		card.Visible = false
	end
	if rushEnd > 0 and FieldInfo.rushLeft() <= 0 then
		rushEnd = 0
		task.delay(Config.Storm.finaleDelay + RESULT_DELAY, function()
			if broken == 0 then
				return
			end
			local text = "골드 +" .. Formulas.formatNumber(gold)
			if frag > 0 then
				text ..= string.format(" · 별 조각 +%d", frag)
			end
			Hud.banner(string.format("마차 %d대 격파!", broken), text, Theme.Gold)
			Sfx.fanfare()
		end)
	end
end

-- 상태 전체가 왔을 때. before 는 그 전의 상태(처음이면 nil).
function FieldHud.onSync(state: Types.PublicState)
	local profile, session = state.profile, state.session
	local now = { wagon = Rules.placeOpen(profile, "wagon"), rock = Rules.placeOpen(profile, "rock") }
	local was = opened
	opened = now
	if was then
		for _, place in PLACES do
			if now[place] and not was[place] then
				local def = if place == "wagon" then Config.Field.wagon else Config.Field.rock
				task.delay(OPEN_DELAY, function()
					Sfx.fanfare()
					Hud.banner(
						def.name .. "이 열렸습니다!",
						if place == "wagon"
							then string.format("골드를 실은 마차 %d대가 지나갑니다", def.load)
							else "집채만 한 수정이 서 있습니다",
						if place == "wagon" then Theme.Gold else FieldInfo.CRYSTAL
					)
				end)
			end
		end
	end

	if session.away > 0 and not cardDone then
		cardDone = true
		cardTitle.Text = string.format(
			"%s 마차 %s가 밀렸습니다!",
			if session.away >= NIGHT then "밤새" else "비운 동안",
			FieldInfo.count("wagon", profile.load.wagon)
		)
		card.Visible = not Hud.panelOpen()
	end
	if session.rushEnd > 0 and session.rushEnd ~= rushEnd and FieldInfo.rushLeft() > 0 then
		rushEnd = session.rushEnd
		broken, gold, frag = 0, 0, 0
		Sfx.play("stormStart")
		Hud.banner(
			"밀린 마차를 부숴라!",
			string.format("%d초 동안 폭풍이 꺼지지 않습니다", Config.Field.wagon.rushSeconds),
			Theme.Gold
		)
	end
	refresh()
end

-- 마차 길이나 채석장에서 맞은 결과.
function FieldHud.onHit(result: Types.ShotResult)
	local hit = result.field
	if not hit then
		return
	end
	Hud.gain(result.gold, Formulas.arrowDef(hit.matTier).matName, hit.mats, hit.crystals, hit.frag)
	if hit.place == "wagon" then
		gold += result.gold
		frag += hit.frag
		if result.flag then
			broken += 1
		end
	end
end

function FieldHud.start()
	buttons = { makeButton("wagon", "Z", Theme.Gold), makeButton("rock", "C", FieldInfo.CRYSTAL) }
	buildCard()
	arrange()
	InputMode.changed:Connect(arrange)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or not Hud.root().Visible then
			return
		end
		for _, button in buttons do
			if button.frame.Visible and input.KeyCode.Name == button.key then
				go(button.place)
			end
		end
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= REFRESH then
			elapsed = 0
			refresh()
		end
	end)
end

return FieldHud
