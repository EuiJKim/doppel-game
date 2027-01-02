--!strict
-- 환생 창과, 환생 연출 위에 얹는 글자.
-- 지워지는 것보다 남는 것과 받는 별을 먼저 보인다. 별 강화도 여기서 산다(별은 이 창에서만 보인다).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Net = require(Shared:WaitForChild("Net"))
local Profile = require(Shared:WaitForChild("Profile"))
local Rules = require(Shared:WaitForChild("Rules"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Panels = require(script.Parent:WaitForChild("Panels"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local RebirthPanel = {}

local CONFIRM_SECONDS = 4 -- 첫 번째로 누른 뒤 이 안에 다시 눌러야 환생한다
local SKIP_AFTER = 1 -- 연출이 뜨자마자 누르던 키(뛰기 등)로 건너뛰지 않게 기다리는 시간(초)
local REFRESH = 0.5 -- 창이 열려 있는 동안 활시위를 다시 그리는 간격(초)
local WIDTH = 600

local window: Frame
local starLabel: TextLabel
local keepLabel: TextLabel
local gainLabel: TextLabel
local whyLabel: TextLabel
local loseLabel: TextLabel
local goButton: TextButton
local spendButton: TextButton
local rows: { [string]: any } = {}

local titleFrame: Frame
local titleLabel: TextLabel
local titleSub: TextLabel
local skipButton: TextButton
local titleAt = 0 -- 연출의 글자를 띄운 때

local armedAt = -100 -- "정말?"을 띄운 때

local function line(name: string, y: number, height: number, size: number, color: Color3): TextLabel
	return Ui.label({
		Name = name,
		Position = UDim2.fromOffset(20, y),
		Size = UDim2.new(1, -40, 0, height),
		TextSize = size,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Parent = window,
	})
end

local function starInfo(profile: Types.Profile, id: string): string
	local level = Formulas.starLevel(profile, id)
	if id == "power" then
		local step = Config.Stars[1].perLevel
		return string.format("피해 ×%.2f → ×%.2f", step ^ level, step ^ (level + 1))
	elseif id == "gold" then
		local step = Config.Stars[2].perLevel
		return string.format("골드 ×%.2f → ×%.2f", 1 + step * level, 1 + step * (level + 1))
	end
	if id == "crystal" then
		local step = Config.Stars[3].perLevel * 100
		return string.format("재료·수정 +%d%% → +%d%%", level * step + 0.5, (level + 1) * step + 0.5)
	end
	if Formulas.starCost(profile, id) then
		return string.format("%d번 화살로 시작 → %d번", Formulas.startArrow(profile), Formulas.startArrow(profile) + 1)
	end
	return string.format("%d번 화살로 시작 · 기록을 올리면 더 열립니다", Formulas.startArrow(profile))
end

local function refresh()
	local state = ClientState.get()
	if not state then
		return
	end
	local profile = state.profile
	local best = Profile.bestOwned(profile)
	local own = Formulas.ownReach(profile, best)
	local fresh = math.max(0, own - profile.record)
	starLabel.Text = string.format("가진 별 %s개", Formulas.formatNumber(profile.stars))
	keepLabel.Text = string.format(
		"남는 것: 공격 속도 Lv %d, 수정 강화, 별 강화, 쌓인 짐, 빛의 단계 %d, 꼬리",
		profile.speedLv,
		Formulas.lightLevel(profile.peak)
	)
	if Profile.bestOwned(profile) >= Config.Rebirth.tier then
		gainLabel.Text = string.format("받는 별 %d개", Formulas.rebirthStars(best, own, profile.record, profile.frag))
		whyLabel.Text = if fresh > 0
			then string.format("화살 번호 %d + 새 별 기록 %d개 × %d", best, fresh, Config.Rebirth.recordStars)
			else string.format(
				"화살 번호 %d · 별 기록(%d번)을 넘으면 하나에 %d개 더",
				best,
				profile.record,
				Config.Rebirth.recordStars
			)
		if best > profile.record and own < best then
			whyLabel.Text ..= string.format(" · 뛰기와 폭주로 오른 %d번은 별 기록에서 뺍니다", best - own)
		end
		if profile.frag > 0 then
			whyLabel.Text ..= string.format(" + 별 조각 %d", profile.frag)
		end
	else
		gainLabel.Text = "환생하면 별을 받습니다"
		whyLabel.Text = "별로 산 힘은 사라지지 않습니다"
	end
	loseLabel.Text = if profile.rampage > 0
		then string.format("폭주 %d번 남음! 다 쓰고 환생하세요", profile.rampage)
		else "새로 시작: 화살, 골드, 나머지 강화, 성문"

	local ready = Rules.canRebirth(profile)
	local armed = os.clock() - armedAt < CONFIRM_SECONDS
	Ui.setEnabled(goButton, ready, if armed then Theme.Gold else Theme.Ui.good)
	if ready then
		goButton.Text = if armed then "한 번 더 누르면 환생합니다" else "환생하기"
	elseif best < Config.Rebirth.tier then
		goButton.Text =
			string.format("%d번 화살(%s)을 얻으면 열립니다", Config.Rebirth.tier, Formulas.arrowDef(Config.Rebirth.tier).name)
	else
		local left = Formulas.wearNeed(profile.rebirths) - profile.wear
		goButton.Text = string.format("활시위가 더 닳아야 합니다 (쏘기 %d분 남음)", math.ceil(left / 60))
	end

	local any = false
	for _, def in Config.Stars do
		local row = rows[def.id]
		local cost = Formulas.starCost(profile, def.id)
		local can = cost ~= nil and profile.stars >= cost
		any = any or can
		row.name.Text = string.format("%s Lv %d", def.name, Formulas.starLevel(profile, def.id))
		row.info.Text = starInfo(profile, def.id)
		row.cost.Text = if cost then string.format("별 %d개", cost) else ""
		row.cost.TextColor3 = if can then Theme.Ui.good else Theme.Ui.textDim
		row.primary.Visible = cost ~= nil
		Ui.setEnabled(row.primary, can)
	end
	Ui.setEnabled(spendButton, any, Theme.Ui.good)
end

local function build(parent: Instance)
	window = Panels.makeWindow(parent, "RebirthPanel", "환생", WIDTH, 504)
	window.Position = UDim2.fromScale(0.5, 0.5)
	starLabel = Ui.label({
		Name = "Stars",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -58, 0, 10),
		Size = UDim2.fromOffset(260, 30),
		Font = Ui.FONT_BOLD,
		TextSize = 18,
		TextColor3 = Theme.Gold,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = window,
	})
	keepLabel = line("Keep", 48, 22, 16, Theme.Ui.good)
	gainLabel = line("Gain", 72, 32, 26, Theme.Gold)
	gainLabel.Font = Ui.FONT_BLACK
	whyLabel = line("Why", 104, 20, 14, Theme.Ui.textDim)
	loseLabel = line("Lose", 126, 20, 14, Theme.Ui.textDim)

	goButton = Ui.button({
		Name = "Go",
		Position = UDim2.fromOffset(20, 148),
		Size = UDim2.new(1, -40, 0, 46),
		TextSize = 18,
		Parent = window,
	})
	Ui.corner(goButton, 8)
	goButton.Activated:Connect(function()
		if not goButton.Active then
			return
		end
		Sfx.play("click")
		if os.clock() - armedAt < CONFIRM_SECONDS then
			armedAt = -100
			Panels.show(window, false)
			Net.Action:FireServer("Rebirth")
		else
			armedAt = os.clock()
		end
		refresh()
	end)

	local list = Ui.apply(Instance.new("ScrollingFrame"), {
		Name = "Stars_List",
		Position = UDim2.fromOffset(14, 200),
		Size = UDim2.new(1, -14, 0, #Config.Stars * 62),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Ui.textDim,
		Active = true,
		Parent = window,
	})
	Ui.list(list, Enum.FillDirection.Vertical, 4)
	for order, def in Config.Stars do
		local row = Panels.makeRow(list, "Star_" .. def.id, order, Theme.Gold, "올리기", false)
		rows[def.id] = row
		row.primary.Activated:Connect(function()
			if row.primary.Active then
				Sfx.play("click")
				Net.Action:FireServer("Star", def.id)
			end
		end)
	end

	spendButton = Ui.button({
		Name = "Spend",
		Position = UDim2.fromOffset(20, 454),
		Size = UDim2.fromOffset(220, 40),
		Text = "별 골고루 쓰기",
		Parent = window,
	})
	Ui.corner(spendButton, 8)
	spendButton.Activated:Connect(function()
		if spendButton.Active then
			Sfx.play("click")
			Net.Action:FireServer("StarAll")
		end
	end)
	-- 가진 꼬리를 바꿔 볼 수 있는 곳. 사라고 권하지는 않는다.
	local tail = Ui.button({
		Name = "Tail",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 454),
		Size = UDim2.fromOffset(150, 40),
		BackgroundColor3 = Theme.Ui.panelLight,
		TextColor3 = Theme.Ui.text,
		TextSize = 15,
		Text = "꼬리 바꿔 보기",
		Parent = window,
	})
	Ui.corner(tail, 8)
	tail.Activated:Connect(function()
		Sfx.play("click")
		Panels.toggleSkins()
	end)

	-- 휴대전화에서는 단추를 손가락 크기로 키우고, 글은 두 줄로 줄이고, 별 강화는 굴려서 본다.
	Panels.onArrange(function(tall: number?, high: number)
		local top = if tall then tall + 10 else 148
		window.Size = UDim2.fromOffset(if tall then 760 else WIDTH, if tall then high else 504)
		starLabel.Position = UDim2.new(1, if tall then -tall - 20 else -58, 0, if tall then (tall - 18) / 2 else 10)
		keepLabel.Visible, loseLabel.Visible = tall == nil, tall == nil
		gainLabel.Position = if tall then UDim2.fromOffset(100, 8) else UDim2.fromOffset(20, 72)
		gainLabel.Size = if tall then UDim2.fromOffset(300, 32) else UDim2.new(1, -40, 0, 32)
		whyLabel.Position = if tall then UDim2.fromOffset(100, 42) else UDim2.fromOffset(20, 104)
		whyLabel.Size = if tall then UDim2.fromOffset(400, 36) else UDim2.new(1, -40, 0, 20)
		goButton.Position = UDim2.fromOffset(20, top)
		goButton.Size = UDim2.new(1, -40, 0, tall or 46)
		local step = 62
		for _, row in rows do
			step = Panels.fitRow(row, tall) + 4
		end
		local listTop = if tall then top + tall + 6 else 200
		local listTall = if tall then high - listTop - tall - 12 else #Config.Stars * 62
		list.Position = UDim2.fromOffset(14, listTop)
		list.Size = UDim2.new(1, -14, 0, listTall)
		list.CanvasSize = UDim2.fromOffset(0, #Config.Stars * step)
		for _, button in { spendButton, tail } do
			button.Size = UDim2.fromOffset(if button == tail then 150 else 220, tall or 40)
			button.Position = UDim2.new(button.Position.X.Scale, button.Position.X.Offset, 0, if tall then high - tall - 6 else 454)
		end
		skipButton.Size = UDim2.fromOffset(180, tall or 50)
	end)
end

-- 연출 위의 글자와 건너뛰기 단추.
local function buildTitle(gui: ScreenGui, skip: () -> ())
	titleFrame = Ui.frame({
		Name = "RebirthTitle",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	local scale = Ui.scaledInto(gui, titleFrame)
	titleLabel = Ui.label({
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.1),
		Size = UDim2.fromOffset(700, 56),
		Font = Ui.FONT_BLACK,
		TextSize = 44,
		TextStrokeTransparency = 0.3,
		Parent = scale,
	})
	titleSub = Ui.label({
		Name = "Sub",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.1, 58),
		Size = UDim2.fromOffset(700, 34),
		Font = Ui.FONT_BOLD,
		TextSize = 26,
		TextColor3 = Theme.Gold,
		TextStrokeTransparency = 0.3,
		Parent = scale,
	})
	skipButton = Ui.button({
		Name = "Skip",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -28),
		Size = UDim2.fromOffset(180, 50),
		BackgroundColor3 = Theme.Ui.panelLight,
		TextColor3 = Theme.Ui.text,
		Text = "건너뛰기",
		Parent = scale,
	})
	Ui.corner(skipButton, 8)
	skipButton.Activated:Connect(function()
		Sfx.play("click")
		skip()
	end)
end

function RebirthPanel.showTitle(rebirths: number, stars: number)
	titleLabel.Text = string.format("%d번째 환생", rebirths)
	titleSub.Text = string.format("별 %d개", stars)
	local mode = InputMode.get()
	skipButton.Text = if mode == "pad" then "건너뛰기 (B)" elseif mode == "mouse" then "건너뛰기 (스페이스)" else "건너뛰기"
	titleAt = os.clock()
	titleFrame.Visible = true
end

function RebirthPanel.hideTitle()
	titleFrame.Visible = false
end

function RebirthPanel.open()
	refresh()
	Panels.show(window, true)
end

function RebirthPanel.toggle()
	armedAt = -100
	refresh()
	Panels.show(window)
end

function RebirthPanel.start(gui: ScreenGui, skip: () -> ())
	buildTitle(gui, skip)
	build(Hud.root())
	ClientState.changed:Connect(function()
		if window.Visible then -- 닫힌 창은 그리지 않는다. 열 때 그린다
			refresh()
		end
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= REFRESH and window.Visible then
			elapsed = 0
			refresh()
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if titleFrame.Visible then
			-- 게임패드의 B 는 늘, 스페이스는 글을 쓰는 중이 아닐 때 건너뛴다.
			local key = input.KeyCode
			if os.clock() - titleAt >= SKIP_AFTER and (key == Enum.KeyCode.ButtonB or (key == Enum.KeyCode.Space and not processed)) then
				Sfx.play("click")
				skip()
			end
		elseif not processed and input.KeyCode == Enum.KeyCode.R and Hud.root().Visible then
			RebirthPanel.toggle()
		end
	end)
end

return RebirthPanel
