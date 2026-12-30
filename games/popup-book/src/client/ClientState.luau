--!strict
-- 서버가 보내 준 것을 들고 있고, 바뀌면 다른 모듈에 알린다.
--   내 저장 자료(Sync)와 책 상태(Book). 시각은 서버와 맞춘 시계(GetServerTimeNow)를 쓴다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Pages = require(Shared:WaitForChild("Pages"))
local Rules = require(Shared:WaitForChild("Rules"))
local Signal = require(Shared:WaitForChild("Signal"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = {}

local mine: Types.PublicState? = nil
local book: Types.BookState? = nil

ClientState.changed = Signal.new() :: Signal.Signal<Types.PublicState>
ClientState.bookChanged = Signal.new() :: Signal.Signal<Types.BookState>

function ClientState.now(): number
	return Workspace:GetServerTimeNow()
end

function ClientState.get(): Types.PublicState?
	return mine
end

function ClientState.set(state: Types.PublicState)
	mine = state
	ClientState.changed:Fire(state)
end

function ClientState.book(): Types.BookState?
	return book
end

function ClientState.setBook(state: Types.BookState)
	book = state
	ClientState.bookChanged:Fire(state)
end

function ClientState.page(): Types.Page?
	local state = book
	return if state then Pages.get(state.page) else nil
end

-- 지금 시각의 장치 값과 낮밤.
function ClientState.snap(): (Types.Snap?, Types.Page?)
	local state = book
	local page = ClientState.page()
	if not state or not page then
		return nil, nil
	end
	return Rules.snap(page, state, ClientState.now()), page
end

-- 사람들이 종이비행기에 타고 있어야 하는 때인가(책장이 넘어가는 동안과 책이 덮여 있는 동안).
function ClientState.flying(): boolean
	local state = book
	return state ~= nil and (state.phase == "flip" or state.page == 0)
end

return ClientState
