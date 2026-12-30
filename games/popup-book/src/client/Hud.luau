--!strict
-- 놀이 중 화면 표시: 쪽 이름과 진행도, 장치 안내, 넘김 탭 투표, 한 줄 힌트, 알림.
-- PC 에서는 왼쪽 위(로블록스 채팅 자리)를 비워 둔다. 터치에서는 장치 버튼을 점프 버튼 왼쪽에 둔다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Pages = require(Shared:WaitForChild("Pages"))
local Rules = require(Shared:WaitForChild("Rules"))
local Signal = require(Shared:WaitForChild("Signal"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local InputMode = require(script.Parent:WaitForChild("InputMode"))
local Interact = require(script.Parent:WaitForChild("Interact"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local Hud = {}

Hud.openBook = Signal.new() :: Signal.Signal<nil>
Hud.openShop = Signal.new() :: Signal.Signal<nil>

local gui: ScreenGui
local title: TextLabel
local progress: TextLabel
local vote: TextLabel
local hint: TextLabel
local notice: TextLabel
local saveWarning: TextLabel
local touchButton: TextButton
local anchor: Part
local billboard: BillboardGui
local promptLabel: TextLabel

local hintPage = -1
local hintUntil = 0
local noticeUntil = 0

local KIND_VERB: { [string]: string } = {
	pull = "당기기",
	string = "줄 당기기",
	flap = "들추기",
	lamp = "불 켜기",
	wheel = "돌리기",
}

-- 안내 글: 조작 장치마다 다르게 적는다.
function Hud.promptText(def: Types.MechDef, mode: InputMode.Mode): string
	local verb = KIND_VERB[def.kind] or "쓰기"
	if def.label then
		verb = def.label .. " " .. verb
	end
	local hold = Rules.isHoldKind(def.kind)
	if mode == "touch" then
		return if hold then "버튼을 꾹 눌러 " .. verb else "버튼을 눌러 " .. verb
	elseif mode == "pad" then
		return if hold then "Ⓧ 꾹 눌러 " .. verb else "Ⓧ " .. verb
	end
	return if hold then "E 꾹 눌러 " .. verb else "E " .. verb
end

function Hud.notice(text: string, seconds: number?)
	notice.Text = text
	notice.Visible = true
	noticeUntil = os.clock() + (seconds or 3)
end

function Hud.texts(): { [string]: string }
	return {
		title = title.Text,
		progress = progress.Text,
		vote = if vote.Visible then vote.Text else "",
		hint = if hint.Visible then hint.Text else "",
		notice = if notice.Visible then notice.Text else "",
		prompt = if billboard.Enabled then promptLabel.Text else "",
		touch = if touchButton.Visible then touchButton.Text else "",
	}
end

function Hud.touchButton(): TextButton
	return touchButton
end

local function refreshPrompt()
	local target = Interact.target()
	local mode: InputMode.Mode = InputMode.get()
	if target then
		anchor.CFrame = CFrame.new(target.x, target.y + 5, target.z)
		promptLabel.Text = Hud.promptText(target.def, mode)
		billboard.Enabled = true
		touchButton.Visible = mode == "touch"
		touchButton.Text = KIND_VERB[target.def.kind] or "쓰기"
	else
		billboard.Enabled = false
		touchButton.Visible = false
	end
end

function Hud.update()
	local book = ClientState.book()
	if not book then
		return
	end
	local now = ClientState.now()
	local page = Pages.get(book.page)
	if page and book.phase ~= "result" then
		title.Text = page.index .. "쪽 · " .. page.name
		local found = 0
		for slot = 1, Config.STICKERS_PER_PAGE do
			if book.found[Rules.stickerIndex(page.index, slot)] then
				found += 1
			end
		end
		progress.Text = "스티커 " .. found .. "/" .. Config.STICKERS_PER_PAGE
	else
		title.Text = "팝업북 원정대"
		progress.Text = ""
	end

	-- 넘김 탭 투표
	if page and book.phase == "play" and page.tab and book.voteCount > 0 then
		vote.Visible = true
		if book.voteEnds > 0 then
			vote.Text = "넘김 탭 "
				.. book.voteCount
				.. "/"
				.. book.voteNeed
				.. " · "
				.. math.max(0, math.ceil(book.voteEnds - now))
				.. "초 뒤 넘어가요"
		else
			vote.Text = "넘김 탭 " .. book.voteCount .. "/" .. book.voteNeed .. " · 친구를 기다려요"
		end
	elseif page and book.phase == "play" and not page.tab then
		vote.Visible = true
		vote.Text = "용의 마디 " .. math.min(book.dragon.tabs, Config.Dragon.tabs) .. "/" .. Config.Dragon.tabs
	else
		vote.Visible = false
	end

	-- 한 줄 힌트: 쪽이 시작될 때 잠깐. 처음 하는 사람에게는 더 오래.
	if page and book.phase == "play" then
		if hintPage ~= page.index * 1000 + book.run then
			hintPage = page.index * 1000 + book.run
			local mine = ClientState.get()
			local first = mine == nil or mine.profile.clears == 0
			hintUntil = os.clock() + (if first then 25 else 8)
			hint.Text = page.hint
		end
		hint.Visible = os.clock() < hintUntil
	else
		hint.Visible = false
	end

	if notice.Visible and os.clock() > noticeUntil then
		notice.Visible = false
	end
	local mine = ClientState.get()
	saveWarning.Visible = mine ~= nil and not mine.saveOk
	refreshPrompt()
end

function Hud.start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = Instance.new("ScreenGui")
	gui.Name = "PopupHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 5
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	local root = Ui.scaledRoot(gui)

	-- 위 가운데: 쪽 이름과 스티커
	local top = Ui.panel({
		Name = "Top",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(330, 44),
		Parent = root,
	})
	title = Ui.label({
		Name = "Title",
		Size = UDim2.new(0.62, 0, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		Font = Ui.FONT_BOLD,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = top,
	})
	progress = Ui.label({
		Name = "Progress",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 0),
		Size = UDim2.new(0.36, 0, 1, 0),
		TextSize = 16,
		TextColor3 = Theme.Ui.accent,
		Font = Ui.FONT_BOLD,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = top,
	})
	vote = Ui.label({
		Name = "Vote",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 58),
		Size = UDim2.fromOffset(360, 30),
		BackgroundTransparency = 0.1,
		BackgroundColor3 = Theme.Ui.gold,
		TextSize = 16,
		Font = Ui.FONT_BOLD,
		Visible = false,
		Parent = root,
	})
	Ui.corner(vote, 8)
	hint = Ui.label({
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -96),
		Size = UDim2.fromOffset(600, 58), -- 두 줄이 들어가는 높이. 세로로 넘친 줄은 아예 그려지지 않기 때문이다
		BackgroundTransparency = 0.15,
		BackgroundColor3 = Theme.Ui.panelLight,
		TextSize = 16,
		TextWrapped = true,
		Visible = false,
		Parent = root,
	})
	Ui.corner(hint, 8)
	notice = Ui.label({
		Name = "Notice",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 96),
		Size = UDim2.fromOffset(560, 52),
		BackgroundTransparency = 0.05,
		BackgroundColor3 = Theme.Ui.stroke,
		TextColor3 = Theme.Ui.onAccent,
		TextSize = 16,
		TextWrapped = true,
		Visible = false,
		Parent = root,
	})
	Ui.corner(notice, 8)
	saveWarning = Ui.label({
		Name = "SaveWarning",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -12),
		Size = UDim2.fromOffset(330, 26),
		Text = "저장 자료를 불러오지 못했어요. 이번 판은 저장되지 않습니다.",
		TextSize = 13,
		TextColor3 = Theme.Ui.bad,
		TextXAlignment = Enum.TextXAlignment.Right,
		Visible = false,
		Parent = root,
	})

	-- 왼쪽 가운데: 수첩, 꾸미기.
	-- 오른쪽 위에는 로블록스의 접속자 목록(순위표)이, 왼쪽 위에는 채팅이, 왼쪽 아래에는 터치 조이스틱이 온다.
	-- 로블록스의 화면(CoreGui)이 위에 그려지고 입력도 먼저 받으므로 그 자리들을 피한다.
	local buttons = Ui.frame({
		Name = "Buttons",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(96, 100),
		BackgroundTransparency = 1,
		Parent = root,
	})
	Ui.list(buttons, Enum.FillDirection.Vertical, 8)
	local bookButton = Ui.button({
		Name = "Book",
		Text = "수첩 (B)",
		Size = UDim2.fromOffset(96, 44),
		BackgroundColor3 = Theme.Ui.good,
		Parent = buttons,
	})
	Ui.corner(bookButton, 10)
	local shopButton = Ui.button({ Name = "Shop", Text = "꾸미기 (N)", Size = UDim2.fromOffset(96, 44), Parent = buttons })
	Ui.corner(shopButton, 10)
	bookButton.Activated:Connect(function()
		Hud.openBook:Fire(nil)
	end)
	shopButton.Activated:Connect(function()
		Hud.openShop:Fire(nil)
	end)
	-- 키보드와 게임패드로도 연다(화면 버튼에 닿기 어려운 기기를 위해).
	local function labels()
		local keys = InputMode.get() == "mouse"
		bookButton.Text = if keys then "수첩 (B)" else "수첩"
		shopButton.Text = if keys then "꾸미기 (N)" else "꾸미기"
	end
	labels()
	InputMode.changed:Connect(labels)
	game:GetService("UserInputService").InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.B or input.KeyCode == Enum.KeyCode.ButtonY then
			Hud.openBook:Fire(nil)
		elseif input.KeyCode == Enum.KeyCode.N then
			Hud.openShop:Fire(nil)
		end
	end)

	-- 터치용 장치 버튼: 점프 버튼(오른쪽 아래)의 왼쪽 위.
	touchButton = Ui.button({
		Name = "Use",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -150, 1, -70),
		Size = UDim2.fromOffset(110, 110),
		TextSize = 20,
		Visible = false,
		Parent = root,
	})
	Ui.corner(touchButton, 55)
	Ui.stroke(touchButton, Theme.Ui.stroke, 3)
	-- 터치는 손가락이 "닿은 순간"만 시작으로 친다. 미끄러져 들어온 손가락(상태가 Change)도 InputBegan 을 부르기 때문이다.
	touchButton.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if
			(kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1)
			and input.UserInputState == Enum.UserInputState.Begin
		then
			Interact.begin()
		end
	end)
	touchButton.InputEnded:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
			Interact.finish()
		end
	end)

	-- 장치 위에 뜨는 안내
	anchor = Instance.new("Part")
	anchor.Name = "PromptAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.Parent = Workspace
	billboard = Instance.new("BillboardGui")
	billboard.Name = "PopupPrompt"
	billboard.Adornee = anchor
	billboard.AlwaysOnTop = true
	billboard.Size = UDim2.fromOffset(300, 36)
	billboard.Enabled = false
	billboard.ResetOnSpawn = false
	billboard.Parent = playerGui
	promptLabel = Ui.label({
		Name = "Text",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0.05,
		BackgroundColor3 = Theme.Ui.panelLight,
		Font = Ui.FONT_BOLD,
		TextSize = 18,
		Parent = billboard,
	})
	Ui.corner(promptLabel, 8)
	Ui.stroke(promptLabel, Theme.Ui.stroke, 2)

	InputMode.changed:Connect(refreshPrompt)
end

return Hud
