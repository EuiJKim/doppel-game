--!strict
-- 판을 돌리는 서버 쪽 주인. 규칙(Sim/Match)은 여기에서만 나아가고, 화면에는 바뀐 것만 보낸다.
--   - 0.1초마다 한 틱. 프레임이 밀리면 몇 틱을 따라잡는다.
--   - 요청(Cmd)은 모양과 빠르기를 먼저 보고, 골드·칸·길 막힘·주인은 규칙이 본다.
--   - 들어온 사람에게는 판 전체(Snapshot)를 한 번 보내고, 그 뒤로는 사건 묶음(Tick)만 보낸다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Profile = require(Shared:WaitForChild("Profile"))
local Director = require(Shared:WaitForChild("Director"))
local SimFolder = Shared:WaitForChild("Sim")
local Advisor = require(SimFolder:WaitForChild("Advisor"))
local Data = require(SimFolder:WaitForChild("Data"))
local Grid = require(SimFolder:WaitForChild("Grid"))
local Match = require(SimFolder:WaitForChild("Match"))
local Meta = require(SimFolder:WaitForChild("Meta"))
local Mods = require(SimFolder:WaitForChild("Mods"))

local PlayerService = require(script.Parent:WaitForChild("PlayerService"))
local Funnel = require(script.Parent:WaitForChild("Funnel"))
local ShopService = require(script.Parent:WaitForChild("ShopService"))

local MatchService = {}

local TICK = Data.TICK
local KEY_TICKS = math.max(1, math.floor(Config.Net.keyEvery / TICK + 0.5))
local ADVICE_TICKS = 5

local REASONS: { [string]: string } = {
	gold = "골드가 모자랍니다.",
	block = "길을 다 막을 수는 없습니다.",
	taken = "이미 무엇인가 있는 칸입니다.",
	enemy = "적이 서 있는 칸입니다.",
	limit = "더 지을 수 없습니다.",
	owner = "내가 놓은 것만 팔 수 있습니다.",
	start = "처음부터 있던 것은 팔 수 없습니다.",
	max = "이미 끝까지 올렸습니다.",
	cell = "지을 수 없는 칸입니다.",
	shards = "기억 조각이 모자랍니다.",
	card = "카드를 먼저 고르세요.",
}

type Bucket = { tokens: number, at: number }

local match: Match.State = nil :: any
local matchCount = 0
local mergedTree: Meta.Tree = {}
local slotOf: { [Player]: number } = {}
local synced: { [Player]: boolean } = {}
local lastGold: { [Player]: number } = {}
local lastAdvice: { [Player]: string } = {}
local buckets: { [Player]: Bucket } = {}
local cursorBuckets: { [Player]: Bucket } = {}
local extra: { { any } } = {} -- 규칙 밖의 사건(손가락 자리)
local acc = 0
local waited = 0 -- 새 판이 첫 화면을 기다린 시간
local stepping = false

-- 시험이 들여다보는 값.
MatchService.stats = { ticks = 0, sent = 0, events = 0, matches = 0, rejected = 0, limited = 0 }

function MatchService.match(): Match.State
	return match
end

function MatchService.slot(player: Player): number?
	return slotOf[player]
end

local function take(map: { [Player]: Bucket }, player: Player, perSecond: number, burst: number): boolean
	local now = os.clock()
	local bucket = map[player]
	if not bucket then
		bucket = { tokens = burst, at = now }
		map[player] = bucket
	end
	bucket.tokens = math.min(burst, bucket.tokens + (now - bucket.at) * perSecond)
	bucket.at = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

----------------------------------------------------------------------------------------------------
-- 화면에 보내는 모양

local function seatsPublic(): { { any } }
	local list = {}
	for slot = 1, Data.MAX_PLAYERS do
		local seat = match.seats[slot]
		if seat then
			table.insert(list, { slot, seat.id, seat.name, seat.ready, seat.free or false, seat.again } :: { any })
		end
	end
	return list
end

local function planPublic(): any
	local plan = match.plan
	if not plan then
		return false
	end
	local counts: { [string]: number } = {}
	for _, kind in plan.units do
		counts[kind] = (counts[kind] or 0) + 1
	end
	return {
		wave = plan.wave,
		text = plan.text,
		primary = plan.primary,
		second = plan.second or false,
		declared = plan.declared,
		counts = counts,
		total = #plan.units,
		focus = plan.focus or 0,
		mood = plan.mood,
		boss = plan.boss or false,
		top = plan.top or false,
		pattern = plan.pattern,
		answers = Mods.answers(match.rules, plan.boss or plan.primary),
	}
end

-- 적의 자리(한 마리에 열 칸): id, 종류, 체력, 가장 높던 체력, from, to(없으면 0), frac, 갈림길 버릇, 느려짐이 남은 틱, 느려진 배수
local function enemiesFlat(): { any }
	local board = match.board
	local flat: { any } = table.create(#board.enemies * 10)
	for _, enemy in board.enemies do
		table.insert(flat, enemy.id)
		table.insert(flat, enemy.kind)
		table.insert(flat, math.floor(enemy.hp * 10 + 0.5) / 10)
		table.insert(flat, math.floor(enemy.maxHp * 10 + 0.5) / 10)
		table.insert(flat, enemy.from)
		table.insert(flat, enemy.to or 0)
		table.insert(flat, math.floor(enemy.frac * 1000 + 0.5) / 1000)
		table.insert(flat, enemy.variant)
		table.insert(flat, math.max(0, enemy.slowUntil - board.tick))
		table.insert(flat, enemy.slowFactor)
	end
	return flat
end

-- 놓인 것(하나에 다섯 칸): 칸, 종류, 단계, 주인 자리, 벽의 내구도
local function gridFlat(): { any }
	local board = match.board
	local flat: { any } = {}
	for cell = 1, board.g.cells do
		local s = board.grid[cell]
		if s then
			table.insert(flat, cell)
			table.insert(flat, s.kind)
			table.insert(flat, s.level)
			table.insert(flat, if s.start then -1 else s.owner) -- -1: 처음부터 있던 것(아무도 못 판다)
			table.insert(flat, math.floor(s.hp + 0.5))
		end
	end
	return flat
end

local function snapshot(player: Player): any
	local board = match.board
	local slot = slotOf[player]
	local seat = if slot then match.seats[slot] else nil
	local rubble = {}
	for cell in board.rubble do
		table.insert(rubble, cell)
	end
	local declared = {}
	for kind in board.declared do
		table.insert(declared, kind)
	end
	return {
		id = matchCount,
		mode = match.modeId,
		tick = match.tick,
		phase = match.phase,
		timer = match.timer,
		wave = match.wave,
		castle = board.castle,
		tree = mergedTree,
		cards = match.cards,
		grid = gridFlat(),
		rubble = rubble,
		enemies = enemiesFlat(),
		seats = seatsPublic(),
		you = slot or 0,
		gold = if slot then board.gold[slot] or 0 else 0,
		plan = planPublic(),
		declared = declared,
		offers = if seat and seat.offers then seat.offers else false,
		combo = if board.tick <= board.comboUntil then board.combo else 0,
		firstRun = Match.firstRun(match),
		frozen = match.frozen,
		result = if match.result then { match.result.won, match.result.wave } :: { any } else false,
	}
end

local function sendSnapshot(player: Player)
	synced[player] = true
	lastGold[player] = nil
	lastAdvice[player] = nil
	Net.Snapshot:FireClient(player, snapshot(player))
end

----------------------------------------------------------------------------------------------------
-- 판 만들기, 들고 남

local function memoryOf(entry: PlayerService.Entry): Director.Memory
	local profile = entry.profile
	return {
		name = entry.player.DisplayName, -- 마왕이 사람을 부를 때는 표시 이름만 쓴다
		runs = profile.runs,
		wins = profile.wins,
		openers = table.clone(profile.openers),
		mains = table.clone(profile.mains),
	}
end

local function tryJoin(entry: PlayerService.Entry): boolean
	if not entry.loaded or slotOf[entry.player] then
		return false
	end
	local seat = Match.join(match, entry.player.UserId, entry.player.DisplayName, memoryOf(entry))
	if not seat then
		return false
	end
	slotOf[entry.player] = seat.slot
	entry.player:SetAttribute("Seat", seat.slot)
	Funnel.watch(entry.player, entry.profile.runs)
	if entry.ready then
		Funnel.step(entry.player, 1)
	end
	return true
end

local function newMatch()
	matchCount += 1
	MatchService.stats.matches = matchCount
	local entries: { PlayerService.Entry } = {}
	local trees: { Meta.Tree } = {}
	for _, entry in PlayerService.all() do
		if entry.loaded then
			table.insert(entries, entry)
			table.insert(trees, entry.profile.tree)
		end
	end
	table.sort(entries, function(a, b)
		return a.order < b.order
	end)
	mergedTree = Meta.merge(trees)
	local seed = (Config :: any).SEED or (os.time() % 100000) * 31 + matchCount * 7919
	match = Match.new({ seed = seed, mode = Config.MODE, mods = Meta.mods(mergedTree) })
	table.clear(slotOf)
	table.clear(extra)
	acc = 0
	waited = 0
	for _, entry in entries do
		tryJoin(entry)
	end
	for player in synced do
		if PlayerService.get(player) then
			sendSnapshot(player)
		end
	end
end

local function onLoaded(entry: PlayerService.Entry)
	if Match.count(match) == 0 then
		newMatch() -- 아무도 없던 판은 버리고, 이 사람의 영구 강화를 넣어 새로 시작한다
	else
		tryJoin(entry)
	end
	if entry.ready then
		sendSnapshot(entry.player)
	end
end

local function onReady(entry: PlayerService.Entry)
	if slotOf[entry.player] then
		Funnel.step(entry.player, 1) -- "조작 가능"은 화면이 뜬 때다
	end
	sendSnapshot(entry.player)
end

local function onRemoving(player: Player)
	local slot = slotOf[player]
	if slot then
		Match.leave(match, slot)
	end
	slotOf[player] = nil
	synced[player] = nil
	lastGold[player] = nil
	lastAdvice[player] = nil
	buckets[player] = nil
	cursorBuckets[player] = nil
	Funnel.forget(player)
end

----------------------------------------------------------------------------------------------------
-- 한 틱

-- 돌려주는 값: { {자리, 조각}, … }. 빈 칸이 있는 표는 통신으로 그대로 가지 않으므로 배열로 보낸다.
local function award(result: Match.Result): { { number } }
	local bySlot: { { number } } = {}
	for player, slot in slotOf do
		local entry = PlayerService.get(player)
		local record = result.seats[player.UserId]
		if entry and entry.loaded and record then
			-- 자리에 있던 동안의 습격만 센다. 한 번도 누르지 않은 사람은 받지 못한다(판 수에도 넣지 않는다).
			local shards = Meta.award(record.tally, record.inputs, entry.profile.tree)
			if record.inputs > 0 then
				Profile.record(entry.profile, result.won, shards, record.first, record.main)
			end
			table.insert(bySlot, { slot, shards })
			PlayerService.changed(entry)
		end
	end
	return bySlot
end

local function adviceKey(advice: Advisor.Advice?): string
	if not advice then
		return ""
	end
	return advice.action .. ":" .. advice.kind .. ":" .. tostring(advice.cell) .. ":" .. tostring(advice.free)
end

local function funnelAll(index: number)
	for player in slotOf do
		Funnel.step(player, index)
	end
end

local function stepOnce()
	Match.step(match)
	MatchService.stats.ticks += 1
	local board = match.board
	local events = board.events
	if #board.enemies > 0 and match.phase ~= "result" and match.tick % KEY_TICKS == 0 then
		table.insert(events, { "key" })
	end
	local out: { { any } } = {}
	local wantKey = false
	local over = false
	for _, event in events do
		local name = event[1]
		if name == "gold" then
			continue
		elseif name == "key" then
			wantKey = true
		elseif name == "declare" then
			table.insert(out, { "declare", planPublic() })
		elseif name == "cards" then
			local seat = match.seats[event[2]]
			local offers = (seat and seat.offers) or {}
			table.insert(out, { "cards", event[2], offers[1], offers[2], offers[3] })
		elseif name == "seat" or name == "ready" or name == "again" then
			table.insert(out, { "seats", seatsPublic() } :: { any })
		elseif name == "phase" then
			table.insert(out, { "phase", event[2], match.timer, match.wave } :: { any })
			if event[2] == "declare" then
				funnelAll(5)
			end
			if event[2] == "over" then
				over = true
			end
		elseif name == "result" then
			local result = match.result :: Match.Result
			local tally = result.tally
			table.insert(
				out,
				{ "result", result.won, result.wave, award(result), tally.cleared, tally.counters, tally.perfects } :: { any }
			)
		elseif name == "grid" then
			local s = board.grid[event[2]]
			if s then
				table.insert(out, { "grid", event[2], event[3], event[4], s.kind, s.level, if s.start then -1 else s.owner } :: { any })
			else
				table.insert(out, { "grid", event[2], event[3], event[4] })
			end
		elseif name == "picked" then
			table.insert(out, event)
			table.insert(out, { "seats", seatsPublic() } :: { any })
		elseif name == "kill" then
			-- "첫 처치"와 "첫 받아침"은 그 사람이 놓은 탑이 했을 때만 적는다(처음부터 있던 탑의 것은 사람이 한 일이 아니다).
			local tower = board.grid[event[8]]
			if tower and tower.owner > 0 then
				for player, slot in slotOf do
					if slot == tower.owner then
						Funnel.step(player, 3)
						if event[6] == true then
							Funnel.step(player, 6)
						end
					end
				end
			end
			table.insert(out, event)
		else
			table.insert(out, event)
		end
	end
	table.clear(events)
	for _, event in extra do
		table.insert(out, event)
	end
	table.clear(extra)
	if wantKey then
		table.insert(out, { "key", enemiesFlat(), board.castle } :: { any })
	end
	MatchService.stats.events += #out

	local checkAdvice = match.tick % ADVICE_TICKS == 0
	for player in synced do
		local slot = slotOf[player]
		local gold = if slot then board.gold[slot] or 0 else 0
		local advice: any = nil
		if checkAdvice and slot then
			local suggestion = Advisor.suggest(match, slot)
			local key = adviceKey(suggestion)
			if key ~= lastAdvice[player] then
				lastAdvice[player] = key
				advice = if suggestion
					then { suggestion.action, suggestion.kind, suggestion.cell, suggestion.free, suggestion.counter } :: { any }
					else false
			end
		end
		if #out > 0 or gold ~= lastGold[player] or advice ~= nil then
			lastGold[player] = gold
			MatchService.stats.sent += 1
			Net.Tick:FireClient(player, match.tick, out, gold, advice)
		end
	end
	if over then
		newMatch()
	end
end

local function onHeartbeat(dt: number)
	if stepping or Match.count(match) == 0 then
		acc = 0
		return -- 아무도 없으면 판은 멈춰 있다
	end
	-- 새 판은 누군가의 화면이 준비될 때까지 0틱에서 기다린다(로딩 화면 뒤에서 첫 장면이 지나가지 않게).
	if match.tick == 0 then
		local someone = false
		for player in slotOf do
			local entry = PlayerService.get(player)
			someone = someone or (entry ~= nil and entry.ready)
		end
		if not someone then
			waited += dt
			if waited < Config.Net.readyWait then
				acc = 0
				return
			end
		end
	end
	stepping = true
	acc += dt
	local steps = 0
	while acc >= TICK and steps < Config.Net.maxStepsPerFrame do
		acc -= TICK
		steps += 1
		stepOnce()
	end
	if acc > TICK * Config.Net.maxStepsPerFrame then
		acc = 0 -- 너무 밀렸으면 따라잡지 않는다(판이 잠깐 느려질 뿐이다)
	end
	stepping = false
end

----------------------------------------------------------------------------------------------------
-- 요청

local GAME_COMMANDS = { place = true, upgrade = true, sell = true, ready = true, card = true, again = true }

local function validArgs(name: string, a: any, b: any): boolean
	if name == "place" then
		return type(a) == "string" and #a <= 32 and type(b) == "number" and b == b
	elseif name == "upgrade" or name == "sell" or name == "card" or name == "cursor" then
		return type(a) == "number" and a == a and b == nil
	elseif name == "tree" or name == "equip" or name == "buy" then
		return type(a) == "string" and #a <= 32 and b == nil
	end
	return a == nil and b == nil
end

local function onCommand(player: Player, name: any, a: any, b: any, ...: any)
	local entry = PlayerService.get(player)
	if not entry or not entry.loaded or type(name) ~= "string" then
		return
	end
	if name == "cursor" then
		local slot = slotOf[player]
		if slot and validArgs(name, a, b) and take(cursorBuckets, player, Config.Net.cursorPerSecond, Config.Net.cursorPerSecond) then
			if a == 0 or Grid.inside(match.board.g, a) then
				table.insert(extra, { "cursor", slot, a } :: { any })
			end
		end
		return
	end
	if not take(buckets, player, Config.Net.requestsPerSecond, Config.Net.burst) then
		MatchService.stats.limited += 1
		return
	end
	if select("#", ...) > 0 or not validArgs(name, a, b) then
		MatchService.stats.rejected += 1
		return
	end
	if name == "tree" then
		local ok, reason = Profile.buyNode(entry.profile, a)
		if ok then
			Funnel.step(player, 7)
			PlayerService.changed(entry)
		elseif reason and REASONS[reason] then
			PlayerService.notice(player, REASONS[reason])
		end
	elseif name == "equip" then
		ShopService.equip(player, a)
	elseif name == "buy" then
		ShopService.prompt(player, a)
	elseif name == "guide" then
		if not entry.profile.guide then
			entry.profile.guide = true
			PlayerService.changed(entry)
		end
	elseif GAME_COMMANDS[name] then
		local slot = slotOf[player]
		if not slot then
			return
		end
		local ok, reason = Match.command(match, slot, name, a, b)
		if ok and name == "place" then
			Funnel.step(player, 2)
		elseif ok and name == "card" then
			Funnel.step(player, 4)
		end
		if not ok then
			MatchService.stats.rejected += 1
			if name == "sell" and reason == "phase" then
				PlayerService.notice(player, "습격 중에는 팔 수 없습니다.")
			elseif reason and REASONS[reason] then
				PlayerService.notice(player, REASONS[reason])
			end
		end
	else
		MatchService.stats.rejected += 1
	end
end

function MatchService.start()
	match = Match.new({ seed = (Config :: any).SEED or 1, mode = Config.MODE })
	PlayerService.onSeated(onLoaded)
	PlayerService.onReady(onReady)
	Players.PlayerRemoving:Connect(onRemoving)
	Net.Cmd.OnServerEvent:Connect(onCommand)
	RunService.Heartbeat:Connect(onHeartbeat)
end

return MatchService
