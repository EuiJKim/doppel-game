--!strict
-- 마차 길과 채석장의 글자 화면: 가는 단추, 접속했을 때 "밤새 밀린 마차" 카드, 30초가 끝난 뒤의 결과.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Net = require(Shared:WaitForChild("Net"))
local Profile = require(Shared:WaitForChild("Profile"))
local Rules = require(Shared:WaitForChild("Rules"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Banner = require(script.Parent:WaitForChild("Banner"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local FieldInfo = require(script.Parent:WaitForChild("FieldInfo"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local LeapFx = require(script.Parent:WaitForChild("LeapFx"))
local Pulse = require(script.Parent:WaitForChild("Pulse"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local StormFx = require(script.Parent:WaitForChild("StormFx"))
local Trophy = require(script.Parent:WaitForChild("Trophy"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local FieldHud = {}

local PLACES: { Types.Place } = { "wagon", "rock" }
local REFRESH = 0.25
local NIGHT = 6 * 3600 -- 이보다 오래 비웠으면 "밤새"
local OPEN_LATEST = 90 -- 새 길은 큰 글씨가 조용해진 뒤 보스를 잡을 때 알린다. 이만큼 지나면 바로 다음 보스에서(초)
local CARD_REST = 4 -- 꽂아 둔 화살의 폭주가 끝난 뒤 밀린 마차를 알리기까지(초)
local LATE_SECONDS = 6 -- 그 알림이 떠 있는 시간
local RESULT_DELAY = 1.2 -- 큰 한 방까지 세고 나서 결과를 보인다

type Button = { place: Types.Place, key: string, frame: TextButton, title: TextLabel, sub: TextLabel, edge: UIStroke, scale: UIScale }

local buttons: { Button } = {}
local card: Frame
local cardTitle: TextLabel
local cardSub: TextLabel
local cardDone = false -- 이번 접속에서 카드를 이미 보였는가
local cardLate = false -- 꽂아 둔 화살이 있어서 미뤘다. 카드 대신 왼쪽에 알린다
local cardFrom = 0 -- 미뤄 둔 것을 이때부터 알린다
local opened: { [string]: boolean }? = nil -- 조금 전에 열려 있던 곳
local hidden: { [string]: number } = {} -- 열렸지만 아직 알리지 않은 곳과 열린 때. 단추도 그때 함께 나타난다
local passed: { [string]: boolean } = {} -- 그 가운데 이미 지나온 성의 것. 보스를 기다리지 않고 알린다
local fresh: { [string]: boolean } = {} -- 막 열렸거나 밀린 마차가 기다리는 곳. 가 볼 때까지 단추 테두리가 숨 쉰다
local turn = 0 -- 환생하면 오른다. 그 전에 걸어 둔 글씨는 버린다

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

local startButton: TextButton
local laterButton: TextButton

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
	sub.AnchorPoint = Vector2.new(0, 1)
	sub.Position = UDim2.new(0, 6, 1, -5)
	frame.Activated:Connect(function()
		Sfx.play("click")
		go(place)
	end)
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	return { place = place, key = key, frame = frame, title = title, sub = sub, edge = edge, scale = scale }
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
	cardSub = Ui.label({
		Name = "Sub",
		Position = UDim2.fromOffset(16, 56),
		Size = UDim2.new(1, -32, 0, 40),
		TextSize = 16,
		TextWrapped = true,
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
	startButton = start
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
	laterButton = later
	later.Activated:Connect(function()
		Sfx.play("click")
		card.Visible = false
	end)
end

-- 막 열린 순간: 팡파르와 큰 글씨, 발밑의 고리, 튀어나오는 단추.
local function celebrate(place: string)
	local wagon = place == "wagon"
	local color = if wagon then Theme.Gold else FieldInfo.CRYSTAL
	Sfx.fanfare(true)
	Hud.banner(
		(if wagon then Config.Field.wagon.name else Config.Field.rock.name) .. "이 열렸습니다!",
		if wagon
			then "첫 차는 황금 기차입니다. 지금 기다리고 있습니다"
			else "집채만 한 수정이 서 있습니다. 가면 폭풍이 터집니다",
		color,
		Banner.LIGHT
	)
	Pulse.ring(color, 4, 26, 0.6)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		ArrowFx.burst(root.Position + Vector3.new(0, 3, 0), color, 40)
	end
	for _, button in buttons do
		if button.place == place and not ClientState.reduced() then
			button.scale.Scale = 1.35
			TweenService:Create(button.scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end
	end
end

local function arrange()
	local touch = InputMode.get() == "touch"
	local tall = if touch then Hud.finger() else 50
	card.Size = UDim2.fromOffset(460, 126 + tall)
	startButton.Position = UDim2.new(0, 16, 1, -14 - tall)
	startButton.Size = UDim2.new(1, -146, 0, tall)
	laterButton.Position = UDim2.new(1, -16, 1, -14 - tall)
	laterButton.Size = UDim2.fromOffset(104, tall)
	for index, button in buttons do
		local frame = button.frame
		local size = if touch then math.max(16, Hud.touchText() - 4) else 16
		button.title.TextSize = size
		button.title.Size = UDim2.new(1, -12, 0, size + 6)
		button.sub.TextSize = if touch then size - 2 else 13
		button.sub.Size = UDim2.new(1, -12, 0, size + 2)
		if touch then
			Hud.cell(frame, 3, index + 1)
		else
			frame.AnchorPoint = Vector2.new(1, 1)
			frame.Size = UDim2.fromOffset(196, 48)
			frame.Position = UDim2.new(0.5, -288, 1, -66 - (#buttons - index) * 54)
		end
	end
end

-- "밤새 밀린 마차" 카드. 꽂아 둔 화살과 그 폭주가 먼저다: 둘 다 끝난 뒤에 한 번만 보인다.
-- 미뤄 둔 것은 잠깐 쉬고, 창이 닫힌 뒤에 왼쪽 알림으로만 나온다. 마지막 한 방과 새 화살을 가리지 않는다.
local function offerCard(state: Types.PublicState, here: Types.Place)
	local profile, session = state.profile, state.session
	if cardDone or session.away <= 0 then
		return
	end
	if profile.plant > 0 or profile.rampage > 0 then
		cardLate = true
		cardFrom = os.clock() + CARD_REST
		return
	end
	if cardLate and (here ~= "castle" or os.clock() < cardFrom or Hud.panelOpen() or Trophy.busy() or not Hud.root().Visible) then
		return
	end
	cardDone = true
	if session.rushLeft > 0 then
		-- 부수다 나갔다 왔다: 남은 만큼만 이어진다. 그 안에 기차가 올지는 모른다.
		cardTitle.Text = "부수다 만 마차가 남아 있습니다!"
		cardSub.Text = string.format("남은 %d초 동안 폭풍이 꺼지지 않습니다.", math.ceil(session.rushLeft))
	else
		cardTitle.Text = string.format(
			"%s 마차 %s가 밀렸습니다!",
			if session.away >= NIGHT then "밤새" else "비운 동안",
			FieldInfo.count("wagon", profile.load.wagon)
		)
		cardSub.Text = string.format(
			"%d초 동안 폭풍이 꺼지지 않습니다.\n황금 기차도 사이에 끼어 있습니다.",
			Config.Field.wagon.rushSeconds
		)
	end
	if cardLate then
		-- 한창 쏘는 중이다. 보스를 덮지 않고 왼쪽에 알린 뒤, 가는 단추의 테두리가 숨 쉰다.
		Hud.toast(cardTitle.Text, Theme.Gold, LATE_SECONDS)
		fresh.wagon = true
		return
	end
	card.Visible = not Hud.panelOpen()
end

-- 환생 연출을 시작할 때: 걸어 둔 글씨와 카드를 치운다.
function FieldHud.clear()
	turn += 1
	rushEnd = 0
	table.clear(hidden)
	table.clear(passed)
	card.Visible = false
end

-- 성의 보스를 잡았다. 새로 열린 길이 있고 큰 글씨가 조용하면 지금 알린다. 성문 돌파와 새 화살의 글씨에 겹치지 않는다.
function FieldHud.onBoss(gotArrow: boolean)
	if gotArrow then
		return
	end
	for _, place in PLACES do
		local at = hidden[place]
		if at and (Banner.quiet() or os.clock() - at > OPEN_LATEST) then
			hidden[place], passed[place] = nil, nil
			celebrate(place)
			return
		end
	end
end

local function refresh()
	local state = ClientState.get()
	local here: Types.Place = FieldInfo.here()
	for _, place in PLACES do
		if passed[place] and LeapFx.left() <= 0 then -- 뛰기의 큰 글씨가 진 뒤에
			hidden[place], passed[place] = nil, nil
			celebrate(place)
			break -- 둘이 함께 열렸으면 하나씩
		end
	end
	fresh[here] = nil
	for _, button in buttons do
		local show = state ~= nil
			and not Hud.panelOpen()
			and here ~= button.place
			and hidden[button.place] == nil
			and here ~= "giant"
			and Rules.placeOpen(state.profile, button.place)
		button.frame.Visible = show
		if show then
			local title, sub, full = FieldInfo.button(button.place)
			local hint = Hud.keyHint(button.key)
			button.title.Text = if hint == "" then title else title .. " " .. hint
			button.sub.Text = sub
			button.edge.Thickness = if full then 4 else 1.5
			button.edge.Transparency = if fresh[button.place] and not ClientState.reduced()
				then 0.35 + 0.35 * math.sin(os.clock() * math.pi * 2)
				else 0
			button.frame.BackgroundColor3 = if full then Theme.Ui.panelLight else Theme.Ui.panel
		end
	end
	if state and cardLate then
		offerCard(state, here)
	end
	if card.Visible and (here ~= "castle" or Hud.panelOpen()) then
		card.Visible = false
	end
	if rushEnd > 0 and FieldInfo.rushLeft() <= 0 then
		rushEnd = 0
		local mine = turn
		task.delay(Config.Storm.finaleDelay + RESULT_DELAY, function()
			if broken == 0 or mine ~= turn then
				return
			end
			local text = "골드 +" .. Formulas.formatNumber(gold)
			if frag > 0 then
				text ..= string.format(" · 별 조각 +%d", frag)
			end
			Hud.banner(string.format("마차 %d대 격파!", broken), text, Theme.Gold)
			Sfx.fanfare(true)
		end)
	end
end

-- 상태 전체가 왔을 때. before 는 그 전의 상태(처음이면 nil).
function FieldHud.onSync(state: Types.PublicState)
	local profile, session = state.profile, state.session
	local now: { [string]: boolean } = { wagon = Rules.placeOpen(profile, "wagon"), rock = Rules.placeOpen(profile, "rock") }
	local was = opened
	opened = now
	if was then
		for _, place in PLACES do
			if now[place] and not was[place] then
				fresh[place] = true
				local def = if place == "wagon" then Config.Field.wagon else Config.Field.rock
				hidden[place] = os.clock()
				passed[place] = Profile.bestOwned(state.profile) > def.unlockStage
			end
		end
	end

	offerCard(state, FieldInfo.here())
	if session.rushEnd > 0 and session.rushEnd ~= rushEnd and FieldInfo.rushLeft() > 0 then
		rushEnd = session.rushEnd
		broken, gold, frag = 0, 0, 0
		Hud.banner(
			"밀린 마차를 부숴라!",
			string.format("%d초 동안 폭풍이 꺼지지 않습니다", math.ceil(FieldInfo.rushLeft())),
			Theme.Gold
		)
		StormFx.began() -- 여기서는 명중이 아니라 도착이 폭풍을 연다. 소리와 짙은 색은 같다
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
	Hud.placed:Connect(arrange)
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
