--!strict
-- 판을 돌린다. 규칙은 Rules, 로봇은 Bots 가 한다. 여기는 시각을 넣어 주고 소식을 실어 나른다.
-- 사람의 캐릭터는 그 사람의 기기가 움직인다. 서버는 화면이 알려 온 것(칸에 들어옴, 함정 결과)을
-- 칸 순서·최소 시간·한 번만 인지로 걸러 받는다.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Bots = require(Shared:WaitForChild("Bots"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Rules = require(Shared:WaitForChild("Rules"))

local MatchService = {}

type Pending = { what: string, cell: number, arg: any, at: number }

type Info = {
	key: string,
	ready: boolean,
	played: number, -- 끝까지 간 판의 수(0 이면 처음 온 사람)
	joinedAt: number,
	reports: number,
	reportWindow: number,
	rejects: number,
	queue: { Pending }, -- 아직 처리하지 않은 소식(온 순서대로)
}

local infos: { [Player]: Info } = {}
local match: Rules.Match? = nil
local ctl: Bots.Control? = nil
local records: { [number]: Bots.Record } = {} -- 로봇마다 가장 최근의 계획
local phase = "idle" -- idle(사람이 없다) | wait(화면을 기다린다) | run | result | again(곧 새 판)
local againAt = 0
local matchCount = 0

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function seatIdOf(player: Player): number?
	local info = infos[player]
	local m = match
	if info and m then
		local seat = Rules.seatOf(m, info.key)
		return if seat then seat.id else nil
	end
	return nil
end

local function botList(): { Bots.Record }
	local list = {}
	for _, record in records do
		table.insert(list, record)
	end
	return list
end

local function sendState(player: Player)
	local m = match
	Net.State:FireClient(player, {
		now = now(),
		phase = phase,
		againAt = againAt,
		match = if m then Rules.snapshot(m) else nil,
		you = seatIdOf(player),
		bots = botList(),
		first = infos[player] ~= nil and infos[player].played == 0,
	})
end

local function sendStateToAll()
	for player, info in infos do
		if info.ready then
			sendState(player)
		end
	end
end

-- 쌓인 사건과 새 로봇 계획을 모두에게 보낸다.
local function flush()
	local m, c = match, ctl
	if not m or not c then
		return
	end
	if #m.events == 0 and #c.out == 0 then
		return
	end
	local batch = m.events
	m.events = {}
	for _, record in c.out do
		records[record.seat] = record
		table.insert(batch, { e = "bot", r = record })
	end
	table.clear(c.out)
	for _, event in batch do
		if event.e == "seat" and not event.seat.bot then
			records[event.seat.id] = nil
		end
	end
	for player, info in infos do
		if info.ready then
			Net.Event:FireClient(player, batch)
		end
	end
end

local function startMatch()
	-- 화면이 준비된 사람만 앉힌다(아직 읽어 오는 사람은 준비되면 로봇 자리를 받는다). 아무도 준비되지 않았으면 모두.
	local anyReady = false
	for _, info in infos do
		anyReady = anyReady or info.ready
	end
	local humans: { Rules.Human } = {}
	for player, info in infos do
		table.clear(info.queue)
		if info.ready or not anyReady then
			table.insert(humans, { key = info.key, userId = player.UserId, name = player.DisplayName, first = info.played == 0 })
		end
	end
	if #humans == 0 then
		match, ctl, phase = nil, nil, "idle"
		return
	end
	matchCount += 1
	local t = now() + 1
	local m = Rules.newMatch(os.time() % 100000 + matchCount * 7919, t, humans)
	local c = Bots.new(m, m.seed + 13)
	Bots.start(c, t)
	match, ctl, phase = m, c, "run"
	records = {}
	sendStateToAll()
end

local function endMatch()
	phase = "result"
	for _, info in infos do
		local m = match
		if m and Rules.seatOf(m, info.key) then
			info.played += 1
		end
	end
	flush()
end

local function tellAll(event: any)
	for other, info in infos do
		if info.ready then
			Net.Event:FireClient(other, { event })
		end
	end
end

-- 소식을 온 순서대로 규칙에 넣는다. "조금 이르다"는 것은 버리지 않고 잠깐 들고 기다린다:
-- 통신이 밀렸다가 한꺼번에 오면 서버가 잰 간격이 실제보다 짧다. 여기서 버리면 그 뒤의 칸이 모두 어긋난다.
local function drain(player: Player, info: Info)
	local m = match
	if not m or phase ~= "run" then
		table.clear(info.queue)
		return
	end
	local seat = Rules.seatOf(m, info.key)
	if not seat then
		table.clear(info.queue)
		return
	end
	local t = now()
	while info.queue[1] do
		local item = info.queue[1]
		local ok, reason = false, nil :: string?
		if item.what == "cell" then
			ok, reason = Rules.enterCell(m, seat, item.cell, t, if type(item.arg) == "number" then item.arg else nil)
		elseif item.what == "trap" and type(item.arg) == "string" then
			ok, reason = Rules.trapResult(m, seat, item.cell, item.arg, t)
		end
		if not ok and reason == Rules.EARLY and t - item.at < Config.REPORT_HOLD then
			break
		end
		table.remove(info.queue, 1)
		if not ok then
			info.rejects += 1
			-- pos: 서버가 아는 자리. 화면이 어긋났으면 그 칸의 끝 발판으로 돌아간다.
			Net.Event:FireClient(
				player,
				{ { e = "reject", what = item.what, cell = item.cell, reason = reason or "모르는 요청", pos = seat.pos } }
			)
		end
	end
end

local function step()
	local t = now()
	if phase == "wait" then
		-- 누군가의 화면이 준비되면 시작한다. 너무 오래 걸리면 기다리지 않는다.
		local oldest = math.huge
		for _, info in infos do
			if info.ready then
				startMatch()
				return
			end
			oldest = math.min(oldest, info.joinedAt)
		end
		if t - oldest > Config.READY_WAIT then
			startMatch()
		end
	elseif phase == "run" then
		local m, c = match, ctl
		if m and c then
			for player, info in infos do
				if info.queue[1] then
					drain(player, info)
				end
			end
			Bots.step(c, t)
			local ended = Rules.tick(m, t)
			if ended then
				endMatch()
			else
				flush()
			end
		end
	elseif phase == "again" then
		if t >= againAt then
			startMatch()
		end
	end
end

local function onReport(player: Player, what: any, cell: any, arg: any)
	local info = infos[player]
	local m = match
	if not info or not m or phase ~= "run" then
		return
	end
	local t = now()
	if t - info.reportWindow > 1 then
		info.reportWindow, info.reports = t, 0
	end
	info.reports += 1
	if info.reports > 20 then
		return
	end
	if type(what) ~= "string" or type(cell) ~= "number" then
		return
	end
	if #info.queue >= 12 then
		return
	end
	table.insert(info.queue, { what = what, cell = cell, arg = arg, at = t })
	drain(player, info)
	flush()
end

-- 로봇 자리를 받아 바로 달린다. 얼마 안 남았으면 구경한다(자리 없음).
local function takeSeat(player: Player, info: Info)
	local m, c = match, ctl
	if phase ~= "run" or not m or not c or Rules.seatOf(m, info.key) then
		return
	end
	local seat = Rules.join(m, { key = info.key, userId = player.UserId, name = player.DisplayName, first = info.played == 0 }, now())
	if seat then
		Bots.drop(c, seat.id)
		flush()
	end
end

local function onReady(player: Player)
	local info = infos[player]
	if not info then
		return
	end
	if info.ready then
		return -- 두 번 알려도 판을 다시 보내지 않는다(내 자리가 처음으로 돌아가 버린다)
	end
	info.ready = true
	if phase == "wait" then
		startMatch()
	else
		takeSeat(player, info)
		sendState(player)
	end
end

local function onAgain(player: Player)
	if phase ~= "result" or not infos[player] then
		return
	end
	phase = "again"
	againAt = now() + Config.AGAIN_DELAY
	tellAll({ e = "again", at = againAt, by = player.DisplayName })
end

local function onAdded(player: Player)
	infos[player] = {
		key = tostring(player.UserId),
		ready = false,
		played = 0,
		joinedAt = now(),
		reports = 0,
		reportWindow = 0,
		rejects = 0,
		queue = {},
	}
	if phase == "idle" then
		phase = "wait"
	end
end

local function onRemoving(player: Player)
	local info = infos[player]
	infos[player] = nil
	local m, c = match, ctl
	if info and m and c and phase == "run" then
		local seat = Rules.leave(m, info.key)
		if seat then
			Bots.adopt(c, seat.id, now())
		end
		flush()
	end
	if next(infos) == nil then
		-- 사람이 없으면 판을 돌리지 않는다.
		match, ctl, phase = nil, nil, "idle"
		records = {}
	end
end

function MatchService.start()
	Net.Ready.OnServerEvent:Connect(onReady)
	Net.Report.OnServerEvent:Connect(onReport)
	Net.Again.OnServerEvent:Connect(onAgain)
	Players.PlayerAdded:Connect(onAdded)
	Players.PlayerRemoving:Connect(onRemoving)
	for _, player in Players:GetPlayers() do
		onAdded(player)
	end
	RunService.Heartbeat:Connect(step)
end

-- 시험용: 지금의 판과 상태.
function MatchService.debug(): (Rules.Match?, string, Bots.Control?)
	return match, phase, ctl
end

return MatchService
