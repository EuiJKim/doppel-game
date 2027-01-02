--!strict
-- 함께 잡는 거인. 서버 하나에 거인 하나이고, 셈은 모두 shared/Giant 가 한다.
-- 정각과 30분(서버 시각)에 온다. 맞힌 화살은 바로 세고, 소식은 0.25초마다 모아 보낸다.
-- 지난 거인은 다음 거인이 올 때까지 기억해 둔다: 나갔다 들어온 사람도 제 몫을 받는다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Giant = require(Shared:WaitForChild("Giant"))
local Layout = require(Shared:WaitForChild("Layout"))
local Net = require(Shared:WaitForChild("Net"))
local Profile = require(Shared:WaitForChild("Profile"))
local Rules = require(Shared:WaitForChild("Rules"))
local Skills = require(Shared:WaitForChild("Skills"))
local Types = require(Shared:WaitForChild("Types"))

local PlayerService = require(script.Parent:WaitForChild("PlayerService"))

local GiantService = {}

local BATCH = 0.25 -- 소식을 모아 보내는 간격(초)
local GOLD_DELAY = 2 -- 쓰러진 뒤 금화 비가 내리기 시작할 때 가진 골드를 고쳐 보낸다
local SUMMON_LEAD = 10 -- 시험으로 부르면 이만큼 뒤에 싸움이 시작된다
local AFTER = 18 -- 쓰러진 거인의 그림이 다 끝나는 때. 그 전에는 다음 거인을 세우지 않는다

local raid: Giant.Raid? = nil
local told = "" -- 마지막으로 모두에게 알린 것
local askedAt: { [Player]: number } = {}

function GiantService.raid(): Giant.Raid?
	return raid
end

local function news(now: Giant.Raid, serverNow: number): Types.GiantNews
	return {
		id = now.id,
		startsAt = now.startsAt,
		folks = math.min(20, Giant.folks(now, serverNow)),
		gone = Giant.gone(now),
		storm = Giant.storming(now),
		rush = Giant.rushing(now, serverNow),
		result = now.result,
		resultAt = now.resultAt,
		hits = 0,
		cells = 0,
		gold = 0,
		totalGold = 0,
		prize = false,
		stone = false,
	}
end

-- 끝의 상까지 받았다: 오늘의 일에 더하고, 금화 비에 맞춰 가진 것을 고쳐 보낸다.
local function finish(entry: PlayerService.Entry, now: Giant.Raid, helped: boolean, serverNow: number)
	entry.dirty = true
	if helped then
		Skills.gain(entry.profile, Config.Level.giant)
		for _, job in Rules.noteGiant(entry.profile) do
			if job.all then
				PlayerService.show(entry.player, "FlameShow", job.color)
			end
		end
	end
	task.delay(if now.result == "down" then math.max(0, now.resultAt + GOLD_DELAY - serverNow) else 0, function()
		if PlayerService.get(entry.player) == entry then
			PlayerService.changed(entry)
		end
	end)
end

-- 거인의 섬에 있는 사람을 성으로 돌려보낸다.
local function sendHome(entry: PlayerService.Entry, serverNow: number)
	if PlayerService.canMove(entry) then -- 쓰러져 있으면 다시 태어날 때 성 앞에 선다
		Rules.enterPlace(entry.profile, entry.session, "castle", serverNow)
		PlayerService.bring(entry, Profile.bestOwned(entry.profile), true)
		PlayerService.changed(entry)
	end
end

local function isOver(now: Giant.Raid, serverNow: number, down: number, leave: number): boolean
	return now.result ~= "fight" and serverNow >= now.resultAt + (if now.result == "down" then down else leave)
end

local function step()
	local serverNow = Workspace:GetServerTimeNow()
	local start = Giant.startFor(serverNow)
	local last = raid
	if Giant.isOpen(start, serverNow) and (not last or (start > last.id and isOver(last, serverNow, AFTER, AFTER))) then
		raid = Giant.new(start)
	end
	local now = raid
	if not now then
		return
	end
	Giant.expire(now, serverNow)
	local state = now.id .. now.result
	local all = state ~= told
	told = state

	for _, person in now.people do
		person.here = false
	end
	for _, entry in PlayerService.all() do
		local person = now.people[entry.player.UserId]
		if person and entry.loaded and entry.session.place == "giant" then
			person.here = true
		end
	end
	local shared = news(now, serverNow)
	for player, entry in PlayerService.all() do
		if not entry.loaded then
			continue
		end
		local person = now.people[player.UserId]
		local here = entry.session.place == "giant"
		local gold, prize, stone = 0, false, false
		if person then
			gold, prize, stone = Giant.pay(now, person, entry.profile)
			if gold > 0 then
				entry.dirty = true
			end
			if prize then
				finish(entry, now, stone, serverNow)
			end
		end
		if (all or here or gold > 0 or prize) and entry.ready then
			local mine = table.clone(shared)
			mine.hits = now.hits - (if person then person.hits else 0)
			mine.cells = if person then math.floor(person.cells + 1e-6) else 0
			mine.gold = gold
			mine.totalGold = if now.result == "fight" then entry.profile.gold else 0
			mine.prize = prize
			mine.stone = stone
			Net.Giant:FireClient(player, mine)
		end
		if here and isOver(now, serverNow, Giant.DOWN_STAY, Giant.LEAVE_STAY) then
			sendHome(entry, serverNow)
		end
	end
	now.hits = 0
	for _, person in now.people do
		person.hits = 0
	end
end

-- 거인의 섬으로 보낸다. 시작 1분 전부터 끝나기 조금 전까지.
function GiantService.join(entry: PlayerService.Entry): (boolean, string)
	local now = raid
	local serverNow = Workspace:GetServerTimeNow()
	if not now or now.result ~= "fight" or serverNow > now.endsAt - Giant.GO_LEFT then
		return false, "지금은 거인이 없습니다. 정각과 30분에 옵니다"
	elseif entry.session.place == "giant" then
		return false, ""
	elseif serverNow < entry.session.rushEnd then
		return false, "밀린 마차를 마저 부수고 가세요"
	end
	local taken: { [number]: boolean } = {}
	for _, other in PlayerService.all() do
		if other.session.place == "giant" then
			taken[other.seat] = true
		end
	end
	entry.seat = 1
	while taken[entry.seat] do
		entry.seat += 1
	end
	Rules.enterPlace(entry.profile, entry.session, "giant", serverNow)
	entry.firing = false
	entry.player:SetAttribute("ArrowFiring", false)
	return true, ""
end

-- 거인의 섬에서 쏜 화살 하나. 빠르기는 CombatService 가 이미 걸렀고, 쏜 시간은 Giant 가 진짜 시간으로 한 번 더 막는다.
function GiantService.shoot(entry: PlayerService.Entry, from: Vector3, aim: Vector3, serverNow: number)
	local now = raid
	local offset = aim - from
	if not now or offset.Magnitude < 0.05 then
		return
	end
	local way = offset.Unit
	local pad = Config.Combat.hitPadding
	local distance = Layout.rayBox(from.X, from.Y, from.Z, way.X, way.Y, way.Z, Layout.giantBox(), pad)
	if distance and distance <= Config.Combat.range then
		Giant.hit(now, entry.player.UserId, 1 / Formulas.rate(entry.profile), serverNow)
	end
end

-- 시험할 때 바로 부른다(스튜디오에서만. ActionService 가 막는다).
function GiantService.summon()
	local serverNow = Workspace:GetServerTimeNow()
	local now = raid
	if now and not isOver(now, serverNow, AFTER, AFTER) then
		if serverNow < now.startsAt then
			now.startsAt = serverNow + math.min(SUMMON_LEAD, now.startsAt - serverNow) -- 기다리던 것을 당긴다
			now.endsAt = now.startsAt + Giant.FIGHT
			told = ""
		end
		return
	end
	raid = Giant.new(serverNow + SUMMON_LEAD)
end

function GiantService.start()
	-- 들어온 사람에게는 지금 온 거인을 바로 알린다.
	Net.Ready.OnServerEvent:Connect(function(player: Player)
		local now = raid
		local clock = os.clock()
		if now and clock - (askedAt[player] or -100) >= 2 then
			askedAt[player] = clock
			Net.Giant:FireClient(player, news(now, Workspace:GetServerTimeNow()))
		end
	end)
	game:GetService("Players").PlayerRemoving:Connect(function(player: Player)
		askedAt[player] = nil
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= BATCH then
			elapsed %= BATCH
			step()
		end
	end)
end

return GiantService
