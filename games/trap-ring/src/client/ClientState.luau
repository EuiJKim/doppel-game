--!strict
-- 화면이 아는 판의 상태. 서버가 보낸 것(State, Event)을 받아 적고, 듣는 쪽에 알린다.

local Workspace = game:GetService("Workspace")

local ClientState = {}

export type Seat = {
	id: number,
	name: string,
	bot: boolean,
	userId: number,
	gate: number,
	mine: number,
	score: number,
	noRide: boolean,
	offer: { string },
}
export type Trap = { id: number, owner: number, cell: number, pot: number, rides: number, motion: any }

local state = {
	phase = "idle",
	t0 = 0,
	endT = 0,
	againAt = 0,
	you = nil :: number?,
	first = false,
	seats = {} :: { Seat },
	traps = {} :: { [number]: Trap }, -- [칸]
	bots = {} :: { [number]: any }, -- [자리] = 로봇의 가장 최근 계획
	result = nil :: any,
	matchSerial = 0, -- 새 판이 올 때마다 1 늘어난다
	-- 시험용 숫자(이 화면의 사람 것)
	stats = { falls = 0, collects = 0, booms = 0, rides = 0, faceSum = 0, faceCount = 0, rejects = 0, hitsOnMine = 0 },
}

local listeners: { (any) -> () } = {}

function ClientState.get()
	return state
end

function ClientState.now(): number
	return Workspace:GetServerTimeNow()
end

function ClientState.me(): Seat?
	return if state.you then state.seats[state.you] else nil
end

function ClientState.myTrap(): Trap?
	local me = ClientState.me()
	if me then
		local trap = state.traps[me.mine]
		if trap and trap.owner == me.id then
			return trap
		end
	end
	return nil
end

function ClientState.timeLeft(): number
	return state.endT - ClientState.now()
end

-- 사건을 듣는다. 새 판 전체가 오면 { e = "state", fresh = 새 판인가 } 가 온다.
function ClientState.listen(fn: (any) -> ())
	table.insert(listeners, fn)
end

local function notify(event: any)
	for _, fn in listeners do
		fn(event)
	end
end

function ClientState.applyState(message: any)
	local match = message.match
	local fresh = match ~= nil and (match.t0 ~= state.t0 or message.you ~= state.you)
	state.phase = message.phase
	state.againAt = message.againAt or 0
	state.you = message.you
	state.first = message.first == true
	state.seats = {}
	state.traps = {}
	state.bots = {}
	state.result = nil
	if match then
		state.t0, state.endT = match.t0, match.endT
		for _, seat in match.seats do
			state.seats[seat.id] = seat
		end
		for _, trap in match.traps do
			state.traps[trap.cell] = trap
		end
		state.result = match.result
	end
	for _, record in message.bots or {} do
		state.bots[record.seat] = record
	end
	if fresh then
		state.matchSerial += 1
		local s = state.stats
		s.falls, s.collects, s.booms, s.rides, s.faceSum, s.faceCount, s.hitsOnMine = 0, 0, 0, 0, 0, 0, 0
	end
	notify({ e = "state", fresh = fresh })
end

function ClientState.applyEvents(batch: { any })
	for _, event in batch do
		local e = event.e
		local stats = state.stats
		local mine = false
		if e == "lay" then
			state.traps[event.trap.cell] = event.trap
			local seat = state.seats[event.seat]
			if seat then
				seat.offer = event.offer
			end
		elseif e == "level" then
			local trap = state.traps[event.cell]
			if trap and trap.id == event.id then
				trap.rides, trap.motion, trap.pot = event.rides, event.motion, event.pot
			end
			mine = event.seat == state.you
			if mine then
				stats.rides += 1
				stats.faceSum += event.pot
				stats.faceCount += 1
			end
		elseif e == "hit" then
			local trap = state.traps[event.cell]
			if trap and trap.id == event.id then
				trap.pot = event.pot
			end
			if event.victim == state.you then
				stats.falls += 1
			end
			if event.owner == state.you then
				stats.hitsOnMine += 1
			end
		elseif e == "collect" or e == "boom" then
			local seat = state.seats[event.seat]
			if seat then
				seat.score = event.score
				seat.noRide = false
			end
			if event.seat == state.you then
				stats.faceSum += event.pot
				stats.faceCount += 1
				if e == "collect" then
					stats.collects += 1
				else
					stats.booms += 1
					stats.falls += 1
				end
			end
		elseif e == "gone" then
			local trap = state.traps[event.cell]
			if trap and trap.id == event.id then
				state.traps[event.cell] = nil
			end
		elseif e == "leak" then
			local trap = state.traps[event.cell]
			if trap and trap.id == event.id then
				trap.pot = event.pot
			end
		elseif e == "step" then
			local seat = state.seats[event.seat]
			if seat then
				seat.score = event.score
			end
		elseif e == "fall" then
			if event.seat == state.you then
				stats.falls += 1
			end
		elseif e == "seat" then
			state.seats[event.seat.id] = event.seat
			if not event.seat.bot then
				state.bots[event.seat.id] = nil
			end
		elseif e == "bot" then
			state.bots[event.r.seat] = event.r
		elseif e == "end" then
			state.phase = "result"
			state.result = event.result
			state.traps = {}
			for _, row in event.result.ranks do
				local seat = state.seats[row.seat]
				if seat then
					seat.score = row.score
				end
			end
		elseif e == "again" then
			state.phase = "again"
			state.againAt = event.at
		elseif e == "reject" then
			stats.rejects += 1
		end
		notify(event)
	end
end

return ClientState
