--!strict
-- 함께 잡는 거인의 글자와 소리: 부르는 단추, 층이 벗겨질 때의 큰 글씨, 내가 부순 조각과 받은 것.
-- 거인의 몸은 GiantView 가 그리고, 목표 막대(남은 시간, 내가 부순 조각)에 적을 말은 FieldInfo 가 정한다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Giant = require(Shared:WaitForChild("Giant"))
local Layout = require(Shared:WaitForChild("Layout"))
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Banner = require(script.Parent:WaitForChild("Banner"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local FieldInfo = require(script.Parent:WaitForChild("FieldInfo"))
local FireControl = require(script.Parent:WaitForChild("FireControl"))
local GiantView = require(script.Parent:WaitForChild("GiantView"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Look = require(script.Parent:WaitForChild("Look"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local GiantHud = {}

local KEY = Enum.KeyCode.X
local REFRESH = 0.25
local RAIN = 2.3 -- 쓰러진 뒤 금화 비가 내리기 시작하면 받은 것을 적는다
local DRIPS = 6 -- 받은 골드를 이만큼 나눠 올린다
local NOTICE_DELAY = 6 -- 첫 환생 연출이 끝난 뒤 이만큼 있다가 거인 이야기를 한다. "오늘의 일이 생겼습니다"가 사라진 뒤다

local button: TextButton
local title: TextLabel
local sub: TextLabel
local edge: UIStroke

local booked = 0 -- 가기로 한 거인. 떠날 때가 되면 저절로 간다
local asked = 0 -- 마지막으로 보내 달라고 한 때
local seen = 0 -- 단추를 처음 보인 거인
local goldOf = 0 -- 받은 골드를 세고 있는 거인
local gold = 0
local flying: { { at: number, point: Vector3 } } = {} -- 날아가고 있는 내 화살

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

-- 지금 가도 되는 거인. 없으면 nil.
local function calling(): Types.GiantNews?
	local giant = ClientState.giant()
	local now = serverNow()
	if
		not giant
		or giant.result ~= "fight"
		or now < giant.startsAt - Giant.CALL
		or now > giant.startsAt + Giant.FIGHT - Giant.GO_LEFT
		or FieldInfo.here() == "giant"
	then
		return nil
	end
	return giant
end

local function press()
	local giant = calling()
	if not giant or FieldInfo.rushLeft() > 0 then
		return
	end
	Sfx.play("click")
	-- 아직 멀었으면 가기로만 해 둔다. 그때까지는 하던 일이 이어진다. 다시 누르면 안 간다.
	booked = if booked == giant.id then 0 else giant.id
	asked = 0
	GiantHud.refresh()
end

function GiantHud.refresh()
	local giant = calling()
	local show = giant ~= nil and ClientState.get() ~= nil and FieldInfo.rushLeft() <= 0
	button.Visible = show and not Hud.panelOpen()
	if not giant or not show then
		if not giant then
			booked = 0
		end
		return
	end
	if seen ~= giant.id then
		seen = giant.id
		if FieldInfo.here() == "castle" and Hud.root().Visible then
			Sfx.play("collapse", 0.42) -- 멀리서 울리는 첫 발소리
		end
	end
	local now = serverNow()
	local lead = giant.startsAt - Giant.LEAD - now
	local going = booked == giant.id
	local hint = Hud.keyHint(KEY.Name)
	local tail = if hint == "" then "" else " " .. hint
	if InputMode.get() == "touch" then
		-- 휴대전화의 단추는 좁아서 짧게 적는다.
		title.Text = if going then "갑니다!" elseif now < giant.startsAt then "거인이 온다" else "거인 · 가기"
		sub.Text = if going and lead > 0
			then string.format("%d초 뒤 · 취소", math.ceil(lead))
			elseif going then "떠납니다"
			elseif now < giant.startsAt then string.format("%d초 뒤 · 가기", math.ceil(giant.startsAt - now))
			else string.format("남은 시간 %s", FieldInfo.time(giant.startsAt + Giant.FIGHT - now))
	elseif going then
		title.Text = "거인에게 갑니다!" .. tail
		sub.Text = if lead > 0 then string.format("%d초 뒤 떠납니다 · 누르면 안 가기", math.ceil(lead)) else "떠납니다"
	elseif now < giant.startsAt then
		title.Text = "거인이 온다 · 가기" .. tail
		sub.Text = string.format("%d초 뒤 모두 함께 쏩니다", math.ceil(giant.startsAt - now))
	else
		title.Text = "거인과 싸우는 중 · 가기" .. tail
		sub.Text = string.format("남은 시간 %s · 지금 가도 됩니다", FieldInfo.time(giant.startsAt + Giant.FIGHT - now))
	end
	button.BackgroundColor3 = if going then Theme.Ui.good else Theme.Ui.panelLight
	title.TextColor3 = if going then Color3.fromRGB(20, 34, 18) else Theme.Gold
	sub.TextColor3 = if going then Color3.fromRGB(20, 34, 18) else Theme.Ui.text
	-- 테두리가 천천히 숨 쉰다. 움직임을 줄였으면 그대로 있다.
	edge.Thickness = if ClientState.reduced() then 4 else 3.5 + 1.5 * math.sin(now * 3)
	if going and lead <= 0 and Hud.root().Visible and os.clock() - asked > 1 then
		asked = os.clock()
		Net.Action:FireServer("Place", "giant")
	end
end

-- 받은 것을 적는다. 금화 비가 내리는 동안 골드가 나눠서 올라간다.
local function showPrize(news: Types.GiantNews)
	local parts = { string.format("내 화살이 부순 조각 %d개", news.cells) }
	if gold > 0 then
		table.insert(parts, "골드 +" .. Formulas.formatNumber(gold))
	end
	if news.stone then
		table.insert(parts, "거인의 돌 +1")
	end
	Hud.banner(
		if news.result == "down" then "거인 격파!" else string.format("%d층까지 부쉈습니다!", news.gone // GiantView.CELLS),
		table.concat(parts, " · "),
		Theme.Gold,
		Banner.RARE
	)
	Sfx.fanfare()
	local matName = Formulas.arrowDef(ClientState.held()).matName
	for index = 1, DRIPS do
		local part = news.gold * index // DRIPS - news.gold * (index - 1) // DRIPS
		if part > 0 then
			task.delay((index - 1) * 0.9, function()
				Hud.gain(part, matName, 0)
				Sfx.play("loot", 1.2 + index * 0.12)
			end)
		end
	end
end

function GiantHud.onNews(news: Types.GiantNews)
	ClientState.setGiant(news)
	GiantView.set(news)
	if goldOf ~= news.id then
		goldOf, gold = news.id, 0
	end
	gold += news.gold
	local here = FieldInfo.here() == "giant"
	if here and news.result == "fight" then
		GiantView.pulse(news.hits)
	end
	if news.prize then
		task.delay(if news.result == "down" then math.clamp(news.resultAt + RAIN - serverNow(), 0, RAIN) else 1.2, function()
			while not Hud.root().Visible do
				task.wait(0.5) -- 환생 연출 중이면 글자가 숨어 있다. 끝난 뒤에 알린다
			end
			showPrize(news)
		end)
	elseif news.gold > 0 then
		Hud.gain(news.gold, Formulas.arrowDef(ClientState.held()).matName, 0)
	end
	GiantHud.refresh()
end

-- 내 화살이 닿았다. 숫자는 그 화살의 피해다(거인은 피해가 아니라 쏜 시간만큼 부서진다).
local function land(point: Vector3)
	local state = ClientState.get()
	local area = Layout.Giant
	local box = Layout.giantBox()
	if
		not state
		or not ClientState.giantFight()
		or point.X < box.minX - 4
		or point.X > box.maxX + 4
		or point.Y > box.maxY + 4
		or point.Z > box.maxZ + 8
		or point.Z < area.targetZ - 40
	then
		return
	end
	local profile = state.profile
	local crit = math.random() < Formulas.critChance(profile.critLv)
	local damage = Formulas.shotDamage(profile)
		* Formulas.forks(profile.equipped, false, profile.rebirths)
		* (if crit then Config.Crit.multiplier else 1)
	GiantView.hit(point)
	ArrowFx.showHit(point, damage, crit, false, Look.tail())
	Sfx.hit(profile.equipped, crit)
end

-- 거인의 몸에서 일어난 일에 소리와 글씨를 붙인다.
local function onBroke(kind: string, _point: Vector3, count: number)
	local giant = ClientState.giant()
	local mine = string.format("내 화살이 부순 조각 %d개", if giant then giant.cells else 0)
	if kind == "step" then
		Sfx.play("collapse", 0.5)
	elseif kind == "rise" then
		Sfx.play("collapse", 0.42)
		Hud.banner("거인이 일어섰다!", "모두의 화살을 쏟아부으세요", Theme.Gold)
	elseif kind == "cells" then
		Sfx.breaking()
	elseif kind == "layer" then
		Sfx.play("collapse")
		if count < GiantView.LAYERS then -- 마지막 층에서는 모두의 폭풍이 말한다
			Hud.banner(GiantView.layerName(count) .. "!", mine, Theme.Ui.accent)
		end
	elseif kind == "storm" then
		Sfx.play("stormStart")
		Hud.banner(
			"모두의 폭풍!",
			GiantView.layerName(GiantView.LAYERS) .. "가 나왔습니다 · 두 배로 부서집니다",
			Theme.Ui.crit
		)
	elseif kind == "fall" then
		Sfx.play("loot", 2)
	elseif kind == "rain" then
		Sfx.play("giantBurst")
		Sfx.play("golden")
	elseif kind == "leave" then
		Sfx.play("goldenFled")
	end
end

-- 첫 환생 뒤에 한 번: 가까운 거인의 때를 알려 준다.
function GiantHud.onSync(before: Types.PublicState?, state: Types.PublicState)
	if not before or before.profile.rebirths > 0 or state.profile.rebirths == 0 then
		return
	end
	task.spawn(function()
		task.wait(1)
		while not Hud.root().Visible do
			task.wait(0.5) -- 환생 연출이 끝나기를 기다린다
		end
		task.wait(NOTICE_DELAY)
		while Hud.hushLeft() > 0 do
			task.wait(0.5)
		end
		if calling() or FieldInfo.here() == "giant" then
			return -- 벌써 와 있으면 단추가 말한다
		end
		local now = serverNow()
		local start = Giant.startFor(now)
		if start <= now then
			start += Giant.PERIOD
		end
		Sfx.play("collapse", 0.42)
		Hud.toast(
			string.format("%d분 뒤 거인이 옵니다. 정각과 30분마다 모두 함께 잡습니다", math.ceil((start - now) / 60)),
			Theme.Gold
		)
	end)
end

local function arrange()
	if InputMode.get() == "touch" then
		Hud.cell(button, 3, 1)
	else
		button.AnchorPoint = Vector2.new(1, 1)
		button.Size = UDim2.fromOffset(196, 48)
		button.Position = UDim2.new(1, -16, 1, -204) -- 오늘의 일 단추 위
	end
	local touch = InputMode.get() == "touch"
	local size = if touch then math.max(16, Hud.touchText() - 4) else 16
	title.TextSize = size
	title.Size = UDim2.new(1, -12, 0, size + 6)
	sub.TextSize = if touch then size - 2 else 13
	sub.AnchorPoint = Vector2.new(0, 1)
	sub.Position = UDim2.new(0, 6, 1, -5)
	sub.Size = UDim2.new(1, -12, 0, size + 2)
end

function GiantHud.start()
	button = Ui.button({ Name = "GiantButton", Visible = false, Parent = Hud.root() })
	Ui.corner(button, 8)
	edge = Ui.stroke(button, Theme.Gold, 4)
	title = Ui.label({
		Name = "Title",
		Position = UDim2.fromOffset(6, 4),
		Size = UDim2.new(1, -12, 0, 22),
		Font = Ui.FONT_BOLD,
		TextSize = 16,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = button,
	})
	sub = Ui.label({
		Name = "Sub",
		Position = UDim2.fromOffset(6, 25),
		Size = UDim2.new(1, -12, 0, 18),
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = button,
	})
	button.Activated:Connect(press)
	arrange()
	Hud.placed:Connect(arrange)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not processed and input.KeyCode == KEY and button.Visible and Hud.root().Visible then
			press()
		end
	end)
	GiantView.broke:Connect(onBroke)
	FireControl.giantShot:Connect(function(point: Vector3, at: number)
		table.insert(flying, { at = at, point = point })
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		while flying[1] and flying[1].at <= now do
			land((table.remove(flying, 1) :: any).point)
		end
		elapsed += dt
		if elapsed >= REFRESH then
			elapsed = 0
			GiantHud.refresh()
		end
	end)
end

return GiantHud
