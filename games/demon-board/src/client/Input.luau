--!strict
-- 조작 세 가지를 한 곳에서 받는다.
--   마우스·키보드: 숫자 1~5 로 탑을 고르고 칸을 누르면 놓인다. 놓인 탑을 누르면 탑 창이 뜬다.
--                  스페이스 = 덤벼!, E = 강화, X = 팔기, Esc = 고르기 취소. 카드는 1~3.
--   터치: 탑을 고르고 칸을 누르면 그 칸이 "고른 칸"이 된다. 같은 칸을 한 번 더 누르거나 "여기에 놓기"를 누르면 놓인다
--         (손가락에 가려 잘못 놓는 일을 막는다).
--   게임패드: 십자 단추로 칸을 옮기고 A 로 놓는다(놓인 탑 위에서는 탑 창). 어깨 단추(L1/R1)로 탑을 바꾼다.
--             X = 덤벼!, Y = 강화, B = 취소. 카드는 좌우로 고르고 A.
-- 서버가 모든 요청을 다시 검사한다. 여기서는 안 될 것이 뻔한 요청을 미리 거르고 알려 줄 뿐이다.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local SimFolder = Shared:WaitForChild("Sim")
local Data = require(SimFolder:WaitForChild("Data"))
local Grid = require(SimFolder:WaitForChild("Grid"))
local Mods = require(SimFolder:WaitForChild("Mods"))

local Client = script.Parent
local BoardView = require(Client:WaitForChild("BoardView"))
local ClientState = require(Client:WaitForChild("ClientState"))
local Hud = require(Client:WaitForChild("Hud"))
local InputMode = require(Client:WaitForChild("InputMode"))
local Sfx = require(Client:WaitForChild("Sfx"))

local Input = {}

Input.sent = 0 -- 서버로 보낸 요청의 수(시험이 본다)

local cursorCell = 0
local pendingCell: number? = nil
local lastCursorSent = 0
local lastCursorAt = 0

local function send(name: string, a: any?, b: any?)
	Input.sent += 1
	Net.Cmd:FireServer(name, a, b)
end

local function canAct(): boolean
	local state = ClientState.get()
	return state.live and state.you > 0 and (state.phase == "raid" or state.phase == "prep" or state.phase == "declare")
end

-- 이 칸에 kind 를 놓을 수 있어 보이는가(서버가 다시 검사한다).
local function looksFree(kind: string, cell: number): (boolean, string?)
	local state = ClientState.get()
	if state.grid[cell] then
		return false, "이미 무엇인가 있는 칸입니다."
	end
	if Grid.reserved(state.g, cell) then
		return false, "지을 수 없는 칸입니다."
	end
	local seat = ClientState.mySeat()
	local def = state.rules.towers[kind]
	if not def then
		return false, nil
	end
	if not (seat and seat.free == kind) and state.gold < def.cost then
		return false, "골드가 모자랍니다."
	end
	return true, nil
end

local function refreshMarks()
	local state = ClientState.get()
	if not state.live then
		return
	end
	local kind = Hud.selected()
	local inside = cursorCell >= 1 and cursorCell <= state.g.cells
	if not canAct() or not inside then
		BoardView.setCursor(nil)
	elseif kind and not state.grid[cursorCell] then
		local ok = looksFree(kind, cursorCell)
		BoardView.setCursor(cursorCell, if ok then "good" else "bad")
	else
		BoardView.setCursor(cursorCell)
	end
	BoardView.setPending(pendingCell)
	Hud.setConfirm(pendingCell ~= nil)
	-- 사거리: 열린 탑 창의 탑, 아니면 놓으려는 칸.
	local panel = Hud.panelCell()
	local s = if panel then state.grid[panel] else nil
	if s and s.kind ~= "wall" then
		BoardView.setRange(panel, Mods.range(state.rules, s.kind, s.level))
	elseif kind and kind ~= "wall" and inside and canAct() and not state.grid[pendingCell or cursorCell] then
		BoardView.setRange(pendingCell or cursorCell, Mods.range(state.rules, kind, 1))
	else
		BoardView.setRange(nil)
	end
	-- 추천 칸.
	local advice = state.advice
	if canAct() and advice and advice.cell > 0 and (advice.action == "place" or advice.action == "upgrade") then
		BoardView.setHint(advice.cell)
	else
		BoardView.setHint(nil)
	end
end

local function place(kind: string, cell: number)
	local ok, why = looksFree(kind, cell)
	if not ok then
		if why then
			Hud.notice(why, 1.5)
		end
		Sfx.play("deny")
		return
	end
	send("place", kind, cell)
	Sfx.play("place")
	pendingCell = nil
end

function Input.select(kind: string?)
	if kind and not Data.Towers[kind] then
		return
	end
	if not canAct() then
		kind = nil
	end
	pendingCell = nil
	if kind then
		Hud.showPanel(nil)
	end
	Hud.setSelected(if Hud.selected() == kind then nil else kind)
	Sfx.play("click")
	refreshMarks()
end

local function cycle(delta: number)
	local order = Data.TOWER_ORDER
	local at = table.find(order, Hud.selected() or "") or (if delta > 0 then 0 else 1)
	local kind = order[(at - 1 + delta) % #order + 1]
	if Hud.selected() ~= kind then
		Input.select(kind)
	end
end

-- 칸을 눌렀다(마우스 누름, 손가락 누름, 게임패드 A).
function Input.cell(cell: number)
	local state = ClientState.get()
	if not canAct() or cell < 1 or cell > state.g.cells then
		return
	end
	cursorCell = cell
	local kind = Hud.selected()
	if state.grid[cell] then
		pendingCell = nil
		Hud.setSelected(nil)
		Hud.showPanel(cell)
		Sfx.play("click")
	elseif kind then
		if InputMode.get() == "touch" and pendingCell ~= cell then
			local ok, why = looksFree(kind, cell)
			if ok then
				pendingCell = cell
			else
				if why then
					Hud.notice(why, 1.5)
				end
				Sfx.play("deny")
			end
		else
			place(kind, cell)
		end
	else
		Hud.showPanel(nil)
		-- 아무것도 안 골랐으면, 추천 칸을 누를 때 추천 탑을 바로 고른 것으로 친다.
		local advice = state.advice
		if advice and advice.action == "place" and advice.cell == cell then
			Hud.setSelected(advice.kind)
			if InputMode.get() == "touch" then
				pendingCell = cell
			else
				place(advice.kind, cell)
			end
		end
	end
	refreshMarks()
end

function Input.confirm()
	local kind = Hud.selected()
	if kind and pendingCell then
		place(kind, pendingCell)
	end
	refreshMarks()
end

function Input.cancel()
	pendingCell = nil
	Hud.setSelected(nil)
	Hud.showPanel(nil)
	refreshMarks()
end

function Input.ready()
	local state = ClientState.get()
	local seat = ClientState.mySeat()
	if state.phase == "prep" and seat and not seat.ready then
		if state.offers then
			Hud.showCards(true) -- 카드를 먼저 고른다
			return
		end
		send("ready")
		Sfx.play("click")
	end
end

function Input.upgrade()
	local cell = Hud.panelCell()
	local state = ClientState.get()
	local s = if cell then state.grid[cell] else nil
	if not s or s.kind == "wall" or not canAct() then
		return
	end
	if s.level >= state.rules.maxLevel then
		return
	end
	if state.gold < Mods.upgradeCost(state.rules, s.kind, s.level) then
		Hud.notice("골드가 모자랍니다.", 1.5)
		Sfx.play("deny")
		return
	end
	send("upgrade", cell)
	Sfx.play("place")
end

function Input.sell()
	local cell = Hud.panelCell()
	local state = ClientState.get()
	local s = if cell then state.grid[cell] else nil
	if not s or not canAct() or state.phase == "raid" then
		return
	end
	if s.owner ~= state.you and s.owner ~= 0 then
		return
	end
	send("sell", cell)
	Hud.showPanel(nil)
	Sfx.play("click")
	refreshMarks()
end

function Input.card(index: number)
	local state = ClientState.get()
	if state.offers and state.offers[index] then
		send("card", index)
		Sfx.play("card")
	end
end

function Input.again()
	local state = ClientState.get()
	local seat = ClientState.mySeat()
	if state.phase == "result" and seat and not seat.again then
		send("again")
		Sfx.play("click")
	end
end

local function moveCursor(dc: number, dr: number)
	local state = ClientState.get()
	if not canAct() then
		return
	end
	local g = state.g
	local col, row = 1, 1
	if cursorCell >= 1 and cursorCell <= g.cells then
		col, row = Grid.colRow(g, cursorCell)
		col = math.clamp(col + dc, 1, g.cols)
		row = math.clamp(row + dr, 1, g.rows)
	elseif state.advice and state.advice.cell > 0 then
		col, row = Grid.colRow(g, state.advice.cell)
	else
		col, row = g.cols // 2, g.rows // 2
	end
	cursorCell = Grid.index(g, col, row)
	pendingCell = nil
	BoardView.reveal(cursorCell)
	refreshMarks()
end

local NUMBER_KEYS: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
}

local DPAD: { [Enum.KeyCode]: { number } } = {
	[Enum.KeyCode.DPadLeft] = { -1, 0 },
	[Enum.KeyCode.DPadRight] = { 1, 0 },
	[Enum.KeyCode.DPadUp] = { 0, -1 },
	[Enum.KeyCode.DPadDown] = { 0, 1 },
}

local NAV_KEYS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.DPadLeft] = true,
	[Enum.KeyCode.DPadRight] = true,
	[Enum.KeyCode.DPadUp] = true,
	[Enum.KeyCode.DPadDown] = true,
	[Enum.KeyCode.ButtonA] = true,
}

local PAD_KEYS: { [Enum.KeyCode]: boolean } = {
	[Enum.KeyCode.DPadLeft] = true,
	[Enum.KeyCode.DPadRight] = true,
	[Enum.KeyCode.DPadUp] = true,
	[Enum.KeyCode.DPadDown] = true,
	[Enum.KeyCode.ButtonA] = true,
	[Enum.KeyCode.ButtonB] = true,
	[Enum.KeyCode.ButtonX] = true,
	[Enum.KeyCode.ButtonY] = true,
	[Enum.KeyCode.ButtonL1] = true,
	[Enum.KeyCode.ButtonR1] = true,
}

-- 키보드·게임패드의 단추 하나.
function Input.key(code: Enum.KeyCode)
	local state = ClientState.get()
	if not state.live then
		return
	end
	-- 게임패드로 창의 단추를 고르고 있는 동안(결과·탑 창)에는 십자키와 A 가 그 단추의 것이다. 판 조작은 쉰다.
	-- (Y·X·어깨 단추 같은 지름길은 그대로 듣는다.)
	if GuiService.SelectedObject ~= nil then
		if code == Enum.KeyCode.ButtonB and state.phase ~= "result" then
			Input.cancel()
			return
		elseif NAV_KEYS[code] then
			return
		end
	end
	-- 카드: 판은 멈추지 않는다. C(게임패드는 Select)로 카드 창을 여닫고, 열려 있을 때만 1~3 과 십자키가 카드를 고른다.
	if state.offers and (code == Enum.KeyCode.C or code == Enum.KeyCode.ButtonSelect) then
		Hud.showCards(not Hud.cardsOpen())
		return
	end
	if Hud.cardsOpen() then
		local number = NUMBER_KEYS[code]
		if number and number <= 3 then
			Input.card(number)
		elseif code == Enum.KeyCode.DPadLeft then
			Hud.focusCard(-1)
		elseif code == Enum.KeyCode.DPadRight then
			Hud.focusCard(1)
		elseif code == Enum.KeyCode.ButtonA then
			Input.card(Hud.focusCard(0))
		elseif code == Enum.KeyCode.Escape or code == Enum.KeyCode.ButtonB or code == Enum.KeyCode.Q then
			Hud.showCards(false) -- 나중에 고른다
		end
		return
	end
	if state.phase == "result" then
		if code == Enum.KeyCode.ButtonA or code == Enum.KeyCode.Space or code == Enum.KeyCode.Return then
			Input.again()
		end
		return
	end
	local number = NUMBER_KEYS[code]
	local dir = DPAD[code]
	if number then
		local kind = Data.TOWER_ORDER[number]
		if kind and Hud.selected() ~= kind then
			Input.select(kind)
		end
	elseif dir then
		moveCursor(dir[1], dir[2])
	elseif code == Enum.KeyCode.ButtonA then
		if cursorCell > 0 then
			-- 게임패드는 손가락에 가리지 않으니 바로 놓는다.
			Input.cell(cursorCell)
		end
	elseif code == Enum.KeyCode.ButtonR1 then
		cycle(1)
	elseif code == Enum.KeyCode.ButtonL1 then
		cycle(-1)
	elseif code == Enum.KeyCode.Space or code == Enum.KeyCode.Return or code == Enum.KeyCode.ButtonX then
		Input.ready()
	elseif code == Enum.KeyCode.E or code == Enum.KeyCode.ButtonY then
		Input.upgrade()
	elseif code == Enum.KeyCode.X then
		Input.sell()
	elseif code == Enum.KeyCode.Escape or code == Enum.KeyCode.ButtonB or code == Enum.KeyCode.Q then
		Input.cancel()
	end
end

-- 프레임마다: 내 손가락 자리를 다른 사람에게 알린다(1초에 몇 번까지만).
function Input.update()
	local now = os.clock()
	local show = if canAct() then cursorCell else 0
	if show ~= lastCursorSent and now - lastCursorAt >= 1 / 4 and ClientState.get().you > 0 then
		local alone = true
		for slot in ClientState.get().seats do
			if slot ~= ClientState.get().you then
				alone = false
			end
		end
		lastCursorSent = show
		lastCursorAt = now
		if not alone then
			Net.Cmd:FireServer("cursor", show)
		end
	end
end

function Input.cursor(): number
	return cursorCell
end

function Input.start()
	BoardView.cellClicked:Connect(Input.cell)
	BoardView.cellHovered:Connect(function(cell: number)
		if InputMode.get() == "mouse" then
			cursorCell = cell
			refreshMarks()
		end
	end)
	Hud.action:Connect(function(name: string, value: any)
		if name == "tower" then
			Input.select(value)
		elseif name == "ready" then
			Input.ready()
		elseif name == "card" then
			Input.card(value)
		elseif name == "upgrade" then
			Input.upgrade()
		elseif name == "sell" then
			Input.sell()
		elseif name == "close" or name == "cancel" then
			Input.cancel()
		elseif name == "confirm" then
			Input.confirm()
		elseif name == "again" then
			Input.again()
		elseif name == "tree" or name == "equip" or name == "buy" then
			send(name, value)
			Sfx.play("click")
		elseif name == "guide" then
			send("guide")
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed and input.UserInputType == Enum.UserInputType.Keyboard then
			return -- 채팅에 글을 쓰는 중
		end
		if processed and PAD_KEYS[input.KeyCode] then
			return -- 엔진이 화면 단추에 쓴 게임패드 입력
		end
		if input.KeyCode.Name ~= "Unknown" then
			Input.key(input.KeyCode)
		end
	end)
	ClientState.changed:Connect(function()
		local state = ClientState.get()
		if not canAct() then
			pendingCell = nil
		end
		if pendingCell and state.grid[pendingCell] then
			pendingCell = nil
		end
		refreshMarks()
	end)
	ClientState.reset:Connect(function()
		cursorCell = 0
		pendingCell = nil
		refreshMarks()
	end)
	InputMode.changed:Connect(function(mode: string)
		BoardView.setTouch(mode == "touch")
		pendingCell = nil
		refreshMarks()
	end)
	BoardView.setTouch(InputMode.get() == "touch")
end

return Input
