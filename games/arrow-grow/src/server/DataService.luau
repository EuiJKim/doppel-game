--!strict
-- 진행 자료를 로블록스 저장소(DataStore)에 읽고 쓴다.
-- 저장소에 닿지 못해도 게임은 계속되게 하고, 그때는 "저장 안 됨"을 알려서 기존 자료를 덮어쓰지 않는다.
--
-- 잠금: 한 사람의 자료는 한 서버만 쓴다. 읽을 때 키의 메타데이터에 내 이름표(lock)를 붙이고, 나갈 때 푼다(open).
-- 쓸 때마다 이름표가 아직 내 것인지 본다. 그래서 늦게 도착한 옛 서버의 저장은 새 서버의 저장을 덮지 못한다.
-- 풀리지 않은 잠금은 LOCK_WAIT 만큼만 기다리고 넘겨받는다: 사람은 한 번에 한 서버에만 있으므로, 앞 서버에 남은 일은 마지막 저장뿐이다.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Profile = require(Shared:WaitForChild("Profile"))

local DataService = {}

-- 이 접속의 이름표. seen 은 잠그지 못하고 읽기만 했을 때 그 키에 붙어 있던 이름표이고, read 는 그때 읽은 플레이 시간이다.
export type Ticket = { id: string, seen: string?, read: number?, at: number }

local ATTEMPTS = 3
local LOCK_WAIT = 10 -- 다른 서버가 잠가 둔 자료를 기다리는 한도(초)
local LOCK_POLL = 1.5 -- 기다리는 동안 다시 물어보는 간격(초)
local LOCK_DEAD = 300 -- 이만큼 새로 적히지 않은 잠금은 죽은 서버의 것이다(초)
local LOCK_TOUCH = 150 -- 쓸 것이 없어도 이만큼 지나면 잠금을 새로 적는다(초)

local store: DataStore? = nil
local storeFailed = false

local function getStore(): DataStore?
	if store or storeFailed then
		return store
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.STORE_NAME)
	end)
	if ok then
		store = result
	else
		storeFailed = true
		warn("[화살 키우기] 저장소를 열 수 없습니다: " .. tostring(result))
	end
	return store
end

local function keyFor(userId: number): string
	return "u_" .. tostring(userId)
end

local serverId: string? = nil
local tickets = 0

local function newTicket(): Ticket
	local id = serverId or HttpService:GenerateGUID(false)
	serverId = id
	tickets += 1
	return { id = id .. "#" .. tickets, seen = nil, at = os.clock() }
end

local function metadataOf(info: any): { [string]: any }
	local metadata = info and info:GetMetadata()
	return if type(metadata) == "table" then metadata else {}
end

-- 다른 서버가 지금 쓰고 있는 자료인가.
local function heldByOther(metadata: { [string]: any }): boolean
	local lock = metadata.lock
	if type(lock) ~= "string" or metadata.open == true then
		return false
	end
	if serverId and string.sub(lock, 1, #serverId + 1) == serverId .. "#" then
		return false -- 이 서버가 남긴 것이다. 앞선 저장이 끝난 뒤에 부르므로 바로 이어받는다
	end
	return type(metadata.at) == "number" and os.time() - metadata.at < LOCK_DEAD
end

local function sign(metadata: { [string]: any }, ticket: Ticket, open: boolean): { [string]: any }
	metadata.lock = ticket.id
	metadata.at = os.time()
	metadata.open = open
	return metadata
end

-- 읽으면서 내 이름표를 붙인다. 아래의 고치는 함수는 로블록스가 여러 번 부를 수 있고, 그 안에서 기다리면 안 된다.
local function claim(ds: DataStore, userId: number, ticket: Ticket, force: boolean): (string, any)
	local status, raw = "failed", nil :: any
	ds:UpdateAsync(keyFor(userId), function(old: any, info: any): ...any
		raw = old
		if Profile.isNewer(old) then
			status = "ok" -- 더 새로운 판의 자료는 읽기만 한다
			return nil
		end
		local metadata = metadataOf(info)
		if not force and heldByOther(metadata) then
			status = "held"
			return nil
		end
		status = "ok"
		return if old == nil then { v = Config.SAVE_VERSION } else old, { userId }, sign(metadata, ticket, false)
	end)
	return status, raw
end

local function playSeconds(data: any): number
	return if type(data) == "table" and type(data.seconds) == "number" then data.seconds else 0
end

-- 불러오기. 첫 값은 저장소에 닿았는지(false면 이번 접속은 저장하면 안 된다), 둘째 값은 읽은 자료(없으면 nil),
-- 셋째 값은 저장할 때 쓸 이름표. alive 가 false 를 돌려주면(기다리는 사이에 나갔으면) 그만둔다.
function DataService.load(userId: number, alive: () -> boolean): (boolean, any, Ticket?)
	local ds = getStore()
	if not ds then
		return false, nil, nil
	end
	local ticket = newTicket()
	local deadline = os.clock() + LOCK_WAIT
	local failures = 0
	while alive() do
		local force = os.clock() >= deadline
		local ok, status, raw = pcall(function(): (string, any)
			if failures < ATTEMPTS - 1 then
				return claim(ds, userId, ticket, force)
			end
			-- 쓰기만 막힌 때일 수 있다. 마지막에는 읽기만 해 보고, 잠금은 처음 저장할 때 붙인다.
			local value, info = ds:GetAsync(keyFor(userId))
			ticket.seen = metadataOf(info).lock
			ticket.read = playSeconds(value)
			return "ok", value
		end)
		if ok and status == "ok" then
			return true, raw, ticket
		elseif ok then
			task.wait(LOCK_POLL)
		else
			failures += 1
			warn(string.format("[화살 키우기] 불러오기 실패 %d/%d: %s", failures, ATTEMPTS, tostring(status)))
			if failures >= ATTEMPTS then
				break
			end
			task.wait(failures)
		end
	end
	return false, nil, nil
end

-- 쓸 것이 없어도 잠금을 새로 적을 때가 됐는가.
function DataService.stale(ticket: Ticket): boolean
	return os.clock() - ticket.at >= LOCK_TOUCH
end

-- 저장. data 가 nil 이면 내용은 두고 잠금만 새로 적는다. release 면 잠금을 푼다.
-- "ok" 썼다 / "failed" 이번에는 못 썼다(다음에 다시) / "lost" 이 접속은 더 쓰면 안 된다(다른 서버나 더 새로운 판이 이어받았다)
-- / "newer" 읽기만 하고 들어온 뒤에 앞 서버의 마지막 저장이 늦게 닿았다. 덮지 않고, 잠근 뒤 그 자료(둘째 값)를 돌려준다. 그것으로 이어서 한다.
function DataService.save(userId: number, data: any, ticket: Ticket, release: boolean): (string, any)
	local ds = getStore()
	if not ds then
		return "failed", nil
	end
	for attempt = 1, ATTEMPTS do
		local status = "failed"
		local late: any = nil
		local ok, problem = pcall(function()
			ds:UpdateAsync(keyFor(userId), function(old: any, info: any): ...any
				local metadata = metadataOf(info)
				if Profile.isNewer(old) then
					status = "lost"
					return nil
				end
				if metadata.lock ~= ticket.id then
					if metadata.lock ~= nil and metadata.lock ~= ticket.seen then
						status = "lost"
						return nil
					end
					local read = ticket.read
					if read and playSeconds(old) > read then
						status = "newer"
						late = old
						return old, { userId }, sign(metadata, ticket, release)
					end
					-- 이름표가 없다: 잠금을 모르는 옛 판의 서버가 늦게 쓴 것이다. 더 오래 논 쪽을 남긴다.
					if data == nil or playSeconds(old) > playSeconds(data) then
						status = if data == nil then "ok" else "failed"
						return nil
					end
				end
				status = "ok"
				local value = if data ~= nil then data else old
				if value == nil then
					return nil
				end
				return value, { userId }, sign(metadata, ticket, release)
			end)
		end)
		if ok then
			if status == "ok" or status == "newer" then
				ticket.at = os.clock()
				ticket.read = nil
			end
			return status, late
		end
		warn(string.format("[화살 키우기] 저장 실패 %d/%d: %s", attempt, ATTEMPTS, tostring(problem)))
		if attempt < ATTEMPTS then
			task.wait(attempt)
		end
	end
	return "failed", nil
end

return DataService
