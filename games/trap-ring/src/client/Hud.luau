--!strict
-- 화면 글자와 연출. 글은 짧게(12자 안팎) 쓴다.
-- 배치: 위 가운데는 비운다(내 함정 앞에 서면 세계 속 항아리가 바로 거기 뜬다).
-- 오른쪽 위 = 남은 시간, 내 점수, 소식. 아래 가운데 = 한 줄 안내. 왼쪽 가운데 아래 = 내 항아리와 걸린 얼굴,
-- 가운데 = 큰 글자(거뒀다! 자폭! 걸렸다!). 왼쪽 위(로블록스 단추·채팅)와 아래 양 끝(터치 조작)은 비운다.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Rules = require(Shared:WaitForChild("Rules"))

local Build = require(script.Parent:WaitForChild("Build"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Faces = require(script.Parent:WaitForChild("Faces"))
local Juice = require(script.Parent:WaitForChild("Juice"))
local Runner = require(script.Parent:WaitForChild("Runner"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local Hud = {}

-- 화면 글(모두 여기에 모았다)
Hud.TEXT = {
	start = "문 셋 중 하나로!",
	laid = "맞은편에 내 함정!",
	firstHit = "걸릴수록 항아리가 찬다",
	faceFirst = "건너면 내 것!",
	faceFork = "건널까, 더 채울까",
	faceMust = "이제 건너야 한다",
	lastLap = "마지막 바퀴!",
	lastSub = "남은 항아리는 절반",
	lost = "길을 따라 달린다",
	collect = "거뒀다!",
	boom = "자폭!",
	gotcha = "걸렸다!",
	ouch = "으악!",
	ride = "한 바퀴 더!",
	rideSub = "함정이 빨라진다",
	laidBanner = "깔았다!",
	noTrap = "내 문을 지나면 깔린다",
	waiting = "다음 판을 기다린다",
	result = "판 끝!",
	again = "다시",
	bestPot = "가장 큰 항아리",
	bestBoom = "오늘의 자폭",
	debug = "숫자",
	leak = "멈추면 항아리가 샌다",
	keptHalf = "남은 항아리 절반",
}

local T = Hud.TEXT
local player = Players.LocalPlayer

local gui: ScreenGui
local scale: UIScale
local timerLabel: TextLabel
local hintLabel: TextLabel
local scoreLabel: TextLabel
local feed: Frame
local jarBox: Frame
local jarCircle: Frame
local jarNumber: TextLabel
local jarInfo: TextLabel
local badges: Frame
local banner: TextLabel
local bannerSub: TextLabel
local bannerScale: UIScale
local flash: Frame
local edges: { Frame } = {}
local root: Frame
local resultScale: UIScale
local coinLayer: Frame
local resultPanel: Frame
local resultRows: Frame
local resultAwards: TextLabel
local againButton: TextButton
local debugButton: TextButton
local debugPanel: TextLabel

local bannerUntil, bannerAt = 0, 0
local hintUntil = 0
local flashUntil, flashSpan = 0, 1
local jarPunchAt = 0
local shownPot = -1
local lastLapShown = false
local facedSerial = -1 -- 이번 내 함정 앞 안내를 이미 띄웠는가(함정 번호)
local hintedHit = false
local coins: { { frame: Frame, from: Vector2, to: Vector2, t0: number, span: number } } = {}
local debugOn = false
local fliers: { { frame: Frame, seat: ClientState.Seat, from: Vector2, t0: number } } = {}
local BADGE_MAX = 8
local FLY = 0.45 -- 얼굴 딱지가 날아오는 시간

local function label(parent: Instance, name: string, text: string, size: number, color: Color3?): TextLabel
	local item = Instance.new("TextLabel")
	item.Name = name
	item.BackgroundTransparency = 1
	item.Text = text
	item.TextSize = size
	item.Font = Enum.Font.GothamBlack
	item.TextColor3 = color or Color3.new(1, 1, 1)
	item.TextStrokeTransparency = 0.2
	item.TextStrokeColor3 = Color3.fromRGB(20, 20, 26)
	item.Parent = parent
	return item
end

local function frame(parent: Instance, name: string, color: Color3?, transparency: number?): Frame
	local item = Instance.new("Frame")
	item.Name = name
	item.BorderSizePixel = 0
	item.BackgroundColor3 = color or Color3.new(0, 0, 0)
	item.BackgroundTransparency = transparency or 1
	item.Parent = parent
	return item
end

local function round(item: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(radius, 0)
	corner.Parent = item
end

local function num(value: number): string
	return if value % 1 == 0 then tostring(value) else string.format("%.1f", value)
end

function Hud.showBanner(text: string, sub: string?, color: Color3?, seconds: number?)
	local now = ClientState.now()
	banner.Text = text
	banner.TextColor3 = color or Color3.new(1, 1, 1)
	bannerSub.Text = sub or ""
	banner.Visible = true
	bannerSub.Visible = sub ~= nil
	bannerAt = now
	bannerUntil = now + (seconds or 1.4)
end

function Hud.hint(text: string, seconds: number?)
	hintLabel.Text = text
	hintLabel.Visible = true
	hintUntil = ClientState.now() + (seconds or 4)
end

function Hud.flash(color: Color3, seconds: number)
	flash.BackgroundColor3 = color
	flashUntil = ClientState.now() + seconds
	flashSpan = seconds
end

-- 점수가 쏟아져 들어온다: 화면 가운데에서 내 점수 칸으로 동전이 날아간다.
function Hud.pour(count: number, color: Color3, down: boolean?)
	local now = ClientState.now()
	local size = gui.AbsoluteSize
	local center = Vector2.new(size.X / 2, size.Y * 0.42)
	local target = if down then Vector2.new(size.X / 2, size.Y + 40) else Vector2.new(size.X - 70 * scale.Scale, 57 * scale.Scale)
	for index = 1, math.clamp(math.floor(count), 1, 28) do
		local coin = frame(coinLayer, "Coin", color, 0)
		coin.Size = UDim2.fromOffset(14, 14)
		coin.AnchorPoint = Vector2.new(0.5, 0.5)
		round(coin, 0.5)
		local spread = Vector2.new(math.sin(index * 2.4) * 120, math.cos(index * 1.7) * 70)
		table.insert(coins, { frame = coin, from = center + spread, to = target, t0 = now + index * 0.025, span = 0.45 })
	end
end

local badgeSerial = 0

-- 얼굴 딱지를 항아리 옆에 붙인다(가장 오래된 것부터 뺀다).
local function addBadge(seat: ClientState.Seat)
	local oldest: Frame? = nil
	local count = 0
	for _, child in badges:GetChildren() do
		if child:IsA("Frame") then -- 배치 도구(UIGridLayout)는 세지도 지우지도 않는다
			count += 1
			if not oldest or child.LayoutOrder < oldest.LayoutOrder then
				oldest = child
			end
		end
	end
	if count >= BADGE_MAX and oldest then
		oldest:Destroy()
	end
	badgeSerial += 1
	local badge = Faces.badge(badges, seat)
	badge.Size = UDim2.fromOffset(34, 34)
	badge.LayoutOrder = badgeSerial
end

local function clearBadges()
	for _, child in badges:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	for _, flier in fliers do
		flier.frame:Destroy()
	end
	table.clear(fliers)
end

-- 딱지를 화면 위쪽 가운데에서 날려 보낸다. 닿으면 항아리 옆에 붙는다(update 가 움직인다).
local function flyBadge(seat: ClientState.Seat)
	local size = gui.AbsoluteSize
	local flier = Faces.badge(coinLayer, seat)
	flier.Name = "Flier"
	flier.AnchorPoint = Vector2.new(0.5, 0.5)
	flier.Size = UDim2.fromOffset(72, 72)
	local from = Vector2.new(size.X * 0.5, size.Y * 0.42)
	flier.Position = UDim2.fromOffset(from.X, from.Y)
	table.insert(fliers, { frame = flier, seat = seat, from = from, t0 = ClientState.now() + 0.25 })
end

local function pushFeed(text: string, color: Color3)
	local children = feed:GetChildren()
	local lines = 0
	for _, child in children do
		if child:IsA("TextLabel") then
			lines += 1
		end
	end
	if lines >= 3 then
		for _, child in children do
			if child:IsA("TextLabel") then
				child:Destroy()
				break
			end
		end
	end
	local line = label(feed, "Line", text, 16, color)
	line.Size = UDim2.new(1, 0, 0, 20)
	line.TextXAlignment = Enum.TextXAlignment.Right
	line.LayoutOrder = math.floor(ClientState.now() * 10) % 100000
	task.delay(5, function()
		line:Destroy()
	end)
end

local function showResult(result: any)
	resultPanel.Visible = true
	resultRows:ClearAllChildren()
	local you = ClientState.get().you
	for rank, row in result.ranks do
		local line = frame(resultRows, "Row" .. rank, Build.seatColor(row.seat), if row.seat == you then 0.2 else 0.75)
		line.Size = UDim2.new(1, 0, 0, 30)
		line.Position = UDim2.fromOffset(0, (rank - 1) * 33)
		round(line, 0.2)
		local name = label(line, "Name", string.format("%d위  %s%s", rank, if row.bot then "[로봇] " else "", row.name), 18)
		name.Size = UDim2.new(0.7, -10, 1, 0)
		name.Position = UDim2.fromOffset(10, 0)
		name.TextXAlignment = Enum.TextXAlignment.Left
		local score = label(line, "Score", num(math.floor(row.score * 10 + 0.5) / 10) .. "점", 18)
		score.Size = UDim2.new(0.3, -10, 1, 0)
		score.Position = UDim2.fromScale(0.7, 0)
		score.TextXAlignment = Enum.TextXAlignment.Right
	end
	local seats = ClientState.get().seats
	local lines = {}
	if result.bestPot > 0 and seats[result.bestSeat] then
		table.insert(lines, string.format("%s: %s %s점", T.bestPot, seats[result.bestSeat].name, num(result.bestPot)))
	end
	if result.boomPot > 0 and seats[result.boomSeat] then
		table.insert(lines, string.format("%s: %s %s점 쏟음", T.bestBoom, seats[result.boomSeat].name, num(result.boomPot)))
	end
	for _, left in result.leftovers do
		if left.seat == you and left.kept > 0 then
			table.insert(lines, string.format("%s: +%s점", T.keptHalf, num(left.kept)))
		end
	end
	resultAwards.Text = table.concat(lines, "\n")
	againButton.Text = T.again
	againButton.Active = true
	if UserInputService.GamepadEnabled then
		GuiService.SelectedObject = againButton
	end
end

local function pressAgain()
	if resultPanel.Visible and ClientState.get().phase == "result" then
		Sfx.play("click")
		Net.Again:FireServer()
	end
end

function Hud.build()
	local playerGui = player:WaitForChild("PlayerGui")
	gui = Instance.new("ScreenGui")
	gui.Name = "RingHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 5

	-- 화면 가장자리(내 함정이 가까우면 붉게 뛴다)와 번쩍임은 화면 전체에 깐다.
	local function edge(index: number, size: UDim2, position: UDim2, rotation: number)
		local item = frame(gui, "Edge" .. index, Build.color(Config.COLOR_DANGER), 1)
		item.Size = size
		item.Position = position
		item.Active = false
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = rotation
		gradient.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
		gradient.Parent = item
		edges[index] = item
	end
	edge(1, UDim2.new(1, 0, 0.2, 0), UDim2.fromScale(0, 0), 90)
	edge(2, UDim2.new(1, 0, 0.2, 0), UDim2.fromScale(0, 0.8), -90)
	edge(3, UDim2.new(0.14, 0, 1, 0), UDim2.fromScale(0, 0), 0)
	edge(4, UDim2.new(0.14, 0, 1, 0), UDim2.fromScale(0.86, 0), 180)
	flash = frame(gui, "Flash", Color3.new(1, 1, 1), 1)
	flash.Size = UDim2.fromScale(1, 1)
	flash.Active = false
	coinLayer = frame(gui, "Coins")
	coinLayer.Size = UDim2.fromScale(1, 1)

	root = frame(gui, "Root")
	root.Size = UDim2.fromScale(1, 1) -- update 가 배율에 맞춰 1/배율 로 바꾼다
	scale = Instance.new("UIScale")
	scale.Parent = root

	timerLabel = label(root, "Timer", "", 30)
	timerLabel.AnchorPoint = Vector2.new(1, 0)
	timerLabel.Position = UDim2.new(1, -12, 0, 4)
	timerLabel.Size = UDim2.fromOffset(90, 36)
	timerLabel.TextXAlignment = Enum.TextXAlignment.Right
	hintLabel = label(root, "Hint", "", 22, Color3.fromRGB(255, 240, 170))
	hintLabel.AnchorPoint = Vector2.new(0.5, 1)
	hintLabel.Position = UDim2.new(0.5, 0, 1, -40)
	hintLabel.Size = UDim2.fromOffset(380, 30)
	hintLabel.Visible = false

	scoreLabel = label(root, "Score", "", 22)
	scoreLabel.AnchorPoint = Vector2.new(1, 0)
	scoreLabel.Position = UDim2.new(1, -12, 0, 42)
	scoreLabel.Size = UDim2.fromOffset(220, 30)
	scoreLabel.TextXAlignment = Enum.TextXAlignment.Right
	feed = frame(root, "Feed")
	feed.AnchorPoint = Vector2.new(1, 0)
	feed.Position = UDim2.new(1, -12, 0, 76)
	feed.Size = UDim2.fromOffset(240, 66)
	local feedLayout = Instance.new("UIListLayout")
	feedLayout.SortOrder = Enum.SortOrder.LayoutOrder
	feedLayout.Parent = feed

	jarBox = frame(root, "Jar")
	jarBox.AnchorPoint = Vector2.new(0, 0.5)
	jarBox.Position = UDim2.new(0, 26, 0.58, 0)
	jarBox.Size = UDim2.fromOffset(262, 120)
	jarCircle = frame(jarBox, "Circle", Color3.new(1, 1, 1), 0)
	jarCircle.Size = UDim2.fromOffset(84, 84)
	jarCircle.Position = UDim2.fromOffset(42, 42)
	jarCircle.AnchorPoint = Vector2.new(0.5, 0.5)
	round(jarCircle, 0.5)
	local jarStroke = Instance.new("UIStroke")
	jarStroke.Thickness = 3
	jarStroke.Color = Color3.fromRGB(20, 20, 26)
	jarStroke.Parent = jarCircle
	jarNumber = label(jarCircle, "Number", "", 44)
	jarNumber.Size = UDim2.fromScale(1, 1)
	jarInfo = label(jarBox, "Info", "", 16)
	jarInfo.Position = UDim2.fromOffset(0, 96)
	jarInfo.Size = UDim2.fromOffset(240, 22)
	jarInfo.TextXAlignment = Enum.TextXAlignment.Left
	badges = frame(jarBox, "Badges")
	badges.Position = UDim2.fromOffset(112, 4)
	badges.Size = UDim2.fromOffset(148, 76)
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(34, 34)
	grid.CellPadding = UDim2.fromOffset(3, 3)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = badges

	banner = label(root, "Banner", "", 64)
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.28)
	banner.Size = UDim2.fromOffset(640, 80)
	banner.Visible = false
	bannerScale = Instance.new("UIScale")
	bannerScale.Parent = banner
	bannerSub = label(root, "BannerSub", "", 26, Color3.fromRGB(255, 240, 170))
	bannerSub.AnchorPoint = Vector2.new(0.5, 0.5)
	bannerSub.Position = UDim2.new(0.5, 0, 0.28, 56)
	bannerSub.Size = UDim2.fromOffset(640, 34)
	bannerSub.Visible = false

	resultPanel = frame(root, "Result", Color3.fromRGB(24, 26, 34), 0.08)
	resultPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	resultPanel.Position = UDim2.fromScale(0.5, 0.5)
	resultScale = Instance.new("UIScale")
	resultScale.Parent = resultPanel
	resultPanel.Size = UDim2.fromOffset(460, 480)
	resultPanel.Visible = false
	round(resultPanel, 0.04)
	local title = label(resultPanel, "Title", T.result, 30)
	title.Size = UDim2.new(1, 0, 0, 44)
	resultRows = frame(resultPanel, "Rows")
	resultRows.Position = UDim2.fromOffset(20, 48)
	resultRows.Size = UDim2.new(1, -40, 0, 266)
	resultAwards = label(resultPanel, "Awards", "", 18, Color3.fromRGB(255, 240, 170))
	resultAwards.Position = UDim2.fromOffset(20, 318)
	resultAwards.Size = UDim2.new(1, -40, 0, 66)
	againButton = Instance.new("TextButton")
	againButton.Name = "Again"
	againButton.AnchorPoint = Vector2.new(0.5, 1)
	againButton.Position = UDim2.new(0.5, 0, 1, -16)
	againButton.Size = UDim2.fromOffset(220, 64)
	againButton.BackgroundColor3 = Build.color(Config.COLOR_SAFE)
	againButton.Text = T.again
	againButton.TextSize = 32
	againButton.Font = Enum.Font.GothamBlack
	againButton.TextColor3 = Color3.fromRGB(20, 20, 26)
	againButton.Parent = resultPanel
	round(againButton, 0.25)
	againButton.Activated:Connect(pressAgain)

	debugButton = Instance.new("TextButton")
	debugButton.Name = "Debug"
	debugButton.AnchorPoint = Vector2.new(1, 0)
	debugButton.Position = UDim2.new(1, -112, 0, 8)
	debugButton.Size = UDim2.fromOffset(56, 28)
	debugButton.BackgroundColor3 = Color3.fromRGB(40, 42, 50)
	debugButton.BackgroundTransparency = 0.4
	debugButton.Text = T.debug
	debugButton.TextSize = 14
	debugButton.Font = Enum.Font.GothamBold
	debugButton.TextColor3 = Color3.new(1, 1, 1)
	debugButton.Selectable = false
	debugButton.Parent = root
	round(debugButton, 0.3)
	debugPanel = label(root, "DebugPanel", "", 15)
	debugPanel.AnchorPoint = Vector2.new(1, 0)
	debugPanel.Position = UDim2.new(1, -12, 0, 148)
	debugPanel.Size = UDim2.fromOffset(250, 130)
	debugPanel.TextXAlignment = Enum.TextXAlignment.Left
	debugPanel.TextYAlignment = Enum.TextYAlignment.Top
	debugPanel.BackgroundColor3 = Color3.fromRGB(24, 26, 34)
	debugPanel.BackgroundTransparency = 0.3
	debugPanel.Visible = false
	debugButton.Activated:Connect(function()
		debugOn = not debugOn
		debugPanel.Visible = debugOn
	end)

	gui.Parent = playerGui

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.ButtonX then
			pressAgain()
		end
	end)

	-- 로블록스의 사람 목록은 오른쪽 위를 가린다. 끈다(준비 전에는 실패할 수 있어 몇 번 다시 해 본다).
	task.spawn(function()
		for _ = 1, 8 do
			local ok = pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
			end)
			if ok then
				break
			end
			task.wait(1)
		end
	end)
end

local function rankOf(seatId: number): number
	local seats = ClientState.get().seats
	local mine = seats[seatId]
	local rank = 1
	for _, seat in seats do
		if seat.score > mine.score then
			rank += 1
		end
	end
	return rank
end

function Hud.update(now: number)
	local state = ClientState.get()
	local camera = Workspace.CurrentCamera
	if camera then
		-- 휴대전화 가로(높이 375쯤)에서도 글자가 11픽셀 아래로 작아지지 않게 0.7 에서 멈춘다.
		local want = math.clamp(camera.ViewportSize.Y / 720, 0.7, 1.3)
		if math.abs(scale.Scale - want) > 0.01 then
			scale.Scale = want
			-- UIScale 은 이 상자 자신도 줄인다. 1/배율 로 키워야 화면 전체를 덮는다.
			root.Size = UDim2.fromScale(1 / want, 1 / want)
		end
		local room = gui.AbsoluteSize.Y / scale.Scale - 12
		local fit = math.min(1, room / 480)
		if math.abs(resultScale.Scale - fit) > 0.01 then
			resultScale.Scale = fit
		end
	end

	-- 남은 시간
	local left = math.max(0, state.endT - now)
	if state.phase == "run" then
		local shown = math.min(Config.ROUND, math.ceil(left))
		timerLabel.Text = string.format("%d:%02d", shown // 60, shown % 60)
		timerLabel.TextColor3 = if left < Rules.RIDE_MIN then Build.color(Config.COLOR_WARN) else Color3.new(1, 1, 1)
		if left < Rules.RIDE_MIN and not lastLapShown and state.you then
			lastLapShown = true
			Hud.showBanner(T.lastLap, T.lastSub, Build.color(Config.COLOR_WARN), 2)
			Sfx.play("last")
		end
	elseif state.phase == "again" then
		timerLabel.Text = tostring(math.max(1, math.ceil(state.againAt - now)))
	else
		timerLabel.Text = ""
	end

	-- 내 점수와 순위
	local me = ClientState.me()
	if me then
		local text = string.format("%d위 · %s점", rankOf(me.id), num(math.floor(me.score * 10 + 0.5) / 10))
		if scoreLabel.Text ~= text then
			scoreLabel.Text = text
		end
	elseif state.phase == "run" then
		if scoreLabel.Text ~= T.waiting then
			scoreLabel.Text = T.waiting
		end
	end

	-- 내 항아리
	local trap = ClientState.myTrap()
	jarBox.Visible = me ~= nil and state.phase == "run"
	if me and trap then
		if trap.pot ~= shownPot then
			if trap.pot > shownPot then
				jarPunchAt = now
			end
			shownPot = trap.pot
			jarNumber.Text = num(trap.pot)
		end
		jarCircle.BackgroundColor3 = Build.seatColor(me.id)
		local open = Rules.rideOpen(trap.rides, me.noRide, left)
		local info = string.format("%s %s", Config.KIND_NAMES[trap.motion.kind], string.rep("★", trap.motion.level + 1))
		if open then
			info ..= string.format(" · 옆길 %d번", Config.MAX_RIDES - trap.rides)
		end
		if jarInfo.Text ~= info then
			jarInfo.Text = info
		end
		local punch = math.max(0, 1 - (now - jarPunchAt) / 0.35)
		local wobble = math.sin(now * (3 + trap.pot * 0.4)) * math.min(10, trap.pot * 0.7)
		local size = math.min(84 + trap.pot * 2, 120) * (1 + 0.3 * punch)
		jarCircle.Size = UDim2.fromOffset(size, size)
		jarCircle.Rotation = wobble
	elseif me then
		if shownPot ~= -1 then
			shownPot = -1
			jarNumber.Text = "–"
			jarInfo.Text = T.noTrap
			jarCircle.Size = UDim2.fromOffset(64, 64)
			jarCircle.Rotation = 0
			jarCircle.BackgroundColor3 = Build.seatColor(me.id):Lerp(Color3.new(0, 0, 0), 0.5)
		end
	end

	-- 큰 글자: 튀어나왔다가 가라앉는다
	if banner.Visible then
		if now >= bannerUntil then
			banner.Visible = false
			bannerSub.Visible = false
		else
			local age = now - bannerAt
			bannerScale.Scale = 1 + 0.9 * math.max(0, 1 - age / 0.18)
		end
	end
	if hintLabel.Visible and now >= hintUntil then
		hintLabel.Visible = false
	end

	-- 번쩍임
	if now < flashUntil then
		flash.BackgroundTransparency = 1 - 0.55 * (flashUntil - now) / flashSpan
	elseif flash.BackgroundTransparency < 1 then
		flash.BackgroundTransparency = 1
	end

	-- 화면 가장자리: 내 함정이 가까울수록 붉게, 박동에 맞춰 뛴다
	local tension = Juice.tension()
	local pulse = 0.5 + 0.5 * math.sin(now * (6 + 8 * tension))
	local edgeAlpha = 1 - tension * (0.35 + 0.3 * pulse)
	for _, edge in edges do
		if math.abs(edge.BackgroundTransparency - edgeAlpha) > 0.01 then
			edge.BackgroundTransparency = edgeAlpha
		end
	end

	-- 날아오는 얼굴 딱지
	for index = #fliers, 1, -1 do
		local flier = fliers[index]
		local u = math.clamp((now - flier.t0) / FLY, 0, 1)
		local to = Vector2.new((26 + 130) * scale.Scale, gui.AbsoluteSize.Y * 0.58 - 40 * scale.Scale)
		local p = flier.from:Lerp(to, u * u)
		local size = (72 - 38 * u) * scale.Scale
		flier.frame.Position = UDim2.fromOffset(p.X, p.Y)
		flier.frame.Size = UDim2.fromOffset(size, size)
		if u >= 1 then
			flier.frame:Destroy()
			table.remove(fliers, index)
			addBadge(flier.seat)
		end
	end

	-- 날아가는 동전
	for index = #coins, 1, -1 do
		local coin = coins[index]
		local u = (now - coin.t0) / coin.span
		if u >= 1 then
			coin.frame:Destroy()
			table.remove(coins, index)
		elseif u >= 0 then
			local p = coin.from:Lerp(coin.to, u * u)
			coin.frame.Position = UDim2.fromOffset(p.X, p.Y)
			coin.frame.Visible = true
		else
			coin.frame.Position = UDim2.fromOffset(coin.from.X, coin.from.Y)
		end
	end

	-- 내 함정 앞: 첫 판은 "건너면 내 것", 갈림길이 열리면 "건널까, 더 채울까"
	if me and trap and state.phase == "run" and facedSerial ~= trap.id * 10 + trap.rides then
		local distance = Runner.distanceToMine()
		if distance and distance < 70 and distance > 0 then
			facedSerial = trap.id * 10 + trap.rides
			if me.noRide then
				Hud.hint(T.faceFirst, 4)
			elseif Rules.rideOpen(trap.rides, me.noRide, left) then
				Hud.hint(T.faceFork, 4)
			else
				Hud.hint(T.faceMust, 4)
			end
		end
	end

	if debugOn then
		local s = state.stats
		debugPanel.Text = string.format(
			" 떨어짐 %d\n 거둠 %d · 자폭 %d · 참음 %d\n 내 함정 앞 항아리 평균 %s\n 내 함정에 걸린 횟수 %d\n 서버가 거절 %d",
			s.falls,
			s.collects,
			s.booms,
			s.rides,
			if s.faceCount > 0 then string.format("%.1f", s.faceSum / s.faceCount) else "–",
			s.hitsOnMine,
			s.rejects
		)
	end
end

function Hud.onEvent(event: any)
	local state = ClientState.get()
	local you = state.you
	local e = event.e
	if e == "state" then
		resultPanel.Visible = state.phase == "result" and state.result ~= nil
		if resultPanel.Visible then
			showResult(state.result)
		elseif GuiService.SelectedObject == againButton then
			GuiService.SelectedObject = nil -- 숨은 단추가 골라진 채면 게임패드의 뛰기(A)가 먹힌다
		end
		if event.fresh then
			clearBadges()
			lastLapShown = false
			hintedHit = false
			shownPot = -2
			if you and state.phase == "run" then
				Hud.hint(T.start, 6)
			end
		end
		if not you and state.phase == "run" then
			Hud.hint(T.waiting, 8)
		end
	elseif e == "lay" then
		if event.seat == you then
			Hud.showBanner(T.laidBanner, Config.KIND_NAMES[event.trap.motion.kind], Build.seatColor(event.seat), 1.2)
			Hud.hint(T.laid, 4)
			Sfx.play("lay")
			shownPot = -2
			clearBadges()
		else
			Sfx.play("rise", 1, 0.5)
		end
	elseif e == "hit" then
		local victim = state.seats[event.victim]
		if event.owner == you and victim then
			flyBadge(victim)
			Hud.showBanner(T.gotcha, string.format("%s +%d", victim.name, event.add), Build.seatColor(event.victim), 1.3)
			Sfx.play("hit")
			Juice.shake(0.25, 0.2)
			if not hintedHit and state.first then
				hintedHit = true
				Hud.hint(T.firstHit, 4)
			end
		else
			Sfx.play("thud", 1, 0.5)
		end
	elseif e == "collect" then
		local seat = state.seats[event.seat]
		if seat and event.seat ~= you then
			pushFeed(string.format("%s 거뒀다 +%s", seat.name, num(event.pot)), Build.seatColor(event.seat))
		end
	elseif e == "boom" then
		local seat = state.seats[event.seat]
		if seat and event.seat ~= you then
			pushFeed(string.format("%s 자폭! %s", seat.name, num(event.pot)), Build.seatColor(event.seat))
			Sfx.play("boom", 1.2, 0.35)
		end
	elseif e == "leak" then
		local trap = ClientState.myTrap()
		if trap and trap.id == event.id then
			Hud.hint(T.leak, 1.5)
		end
	elseif e == "step" then
		if event.seat == you then
			Sfx.play("coin")
		end
	elseif e == "end" then
		showResult(event.result)
		Hud.showBanner(T.result, nil, nil, 1.5)
	elseif e == "again" then
		againButton.Text = "곧 시작!"
		againButton.Active = false
	end
end

-- 내 캐릭터에게 일어난 일(Runner 가 알려 준다). 간판 순간은 서버의 답을 기다리지 않고 바로 터뜨린다.
function Hud.onRunner(what: string, info: any)
	if what == "clear" then
		if info.own then
			Juice.hitstop(0.09)
			Juice.shake(0.6, 0.35)
			Hud.flash(Color3.fromRGB(255, 220, 90), 0.35)
			Hud.showBanner(T.collect, "+" .. num(info.pot), Color3.fromRGB(255, 220, 90), 1.8)
			Hud.pour(info.pot * 2, Color3.fromRGB(255, 220, 90))
			Sfx.fanfare(info.pot)
		else
			Sfx.play("pass")
		end
	elseif what == "fling" then
		if info.own then
			local kept = info.pot * Config.BOOM_KEEP
			Juice.hitstop(0.14)
			Juice.shake(1.1, 0.6)
			Hud.flash(Build.color(Config.COLOR_DANGER), 0.5)
			Hud.showBanner(T.boom, string.format("%s → %s", num(info.pot), num(kept)), Build.color(Config.COLOR_DANGER), 2)
			Hud.pour(info.pot * 2, Color3.fromRGB(255, 220, 90), true)
			Sfx.play("boom")
		else
			Juice.shake(0.5, 0.3)
			Hud.showBanner(T.ouch, nil, nil, 0.8)
		end
		Sfx.play("fly")
	elseif what == "ride" then
		Hud.showBanner(T.ride, T.rideSub, Build.color(Config.COLOR_SIDE), 1.5)
		Sfx.play("level")
	elseif what == "spawn" then
		Juice.clear()
	elseif what == "lost" then
		Hud.hint(T.lost, 2.5)
	end
end

return Hud
