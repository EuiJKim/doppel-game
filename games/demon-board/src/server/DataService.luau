--!strict
-- 진행 자료를 로블록스 저장소(DataStore)에 읽고 쓴다.
-- 저장소에 닿지 못해도 게임은 계속되게 하고, 그때는 "저장 안 됨"을 알려서 기존 자료를 덮어쓰지 않는다.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local DataService = {}

local ATTEMPTS = 3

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
		warn("[마왕의 판] 저장소를 열 수 없습니다: " .. tostring(result))
	end
	return store
end

local function keyFor(userId: number): string
	return "u_" .. tostring(userId)
end

-- 불러오기. 첫 값은 저장소에 닿았는지(false면 이번 접속은 저장하면 안 된다), 둘째 값은 읽은 자료(없으면 nil).
function DataService.load(userId: number): (boolean, any)
	local ds = getStore()
	if not ds then
		return false, nil
	end
	for attempt = 1, ATTEMPTS do
		local ok, result = pcall(function()
			return (ds:GetAsync(keyFor(userId)))
		end)
		if ok then
			return true, result
		end
		warn(string.format("[마왕의 판] 불러오기 실패 %d/%d: %s", attempt, ATTEMPTS, tostring(result)))
		if attempt < ATTEMPTS then
			task.wait(attempt)
		end
	end
	return false, nil
end

function DataService.save(userId: number, data: any): boolean
	local ds = getStore()
	if not ds then
		return false
	end
	for attempt = 1, ATTEMPTS do
		local ok, result = pcall(function()
			-- 덮어쓰지 않고 고쳐 쓴다. 저장소의 자료가 더 앞서 있으면(다른 서버가 뒤에 저장했으면) 그대로 둔다.
			-- 판 수와 받은 조각의 합은 늘기만 하는 값이라, 이것이 뒤로 가는 저장은 옛 자료다.
			ds:UpdateAsync(keyFor(userId), function(old: any): any
				if type(old) == "table" and type(data) == "table" then
					local oldRuns, oldEarned = tonumber(old.runs) or 0, tonumber(old.earned) or 0
					if oldRuns > (tonumber(data.runs) or 0) or oldEarned > (tonumber(data.earned) or 0) then
						return nil
					end
				end
				return data
			end)
		end)
		if ok then
			return true
		end
		warn(string.format("[마왕의 판] 저장 실패 %d/%d: %s", attempt, ATTEMPTS, tostring(result)))
		if attempt < ATTEMPTS then
			task.wait(attempt)
		end
	end
	return false
end

return DataService
