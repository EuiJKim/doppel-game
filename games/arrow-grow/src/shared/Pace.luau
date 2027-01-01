--!strict
-- 지난 판보다 얼마나 빠른가. 쏘고 있던 초로 잰다(쉬는 시간은 빼고).
-- 칸 11개: 1번은 첫 성문을 부순 때, 2~10번은 그 화살을 얻은 때, 11번은 이번 판에 쏜 시간. 0이면 아직 없다.

local Config = require(script.Parent:WaitForChild("Config"))
local Types = require(script.Parent:WaitForChild("Types"))

local Pace = {}

Pace.SIZE = Config.TIERS + 1
local CLOCK = Pace.SIZE
local MAX_SECONDS = 9007199254740991

function Pace.new(): { number }
	return table.create(Pace.SIZE, 0)
end

-- 저장에서 읽은 것을 올바른 모양으로. 옛 저장에는 없다.
function Pace.clean(raw: any): { number }
	local out = Pace.new()
	if type(raw) == "table" then
		for index = 1, Pace.SIZE do
			local value = raw[index]
			if type(value) == "number" and value == value then
				out[index] = math.clamp(math.floor(value), 0, MAX_SECONDS)
			end
		end
	end
	return out
end

-- 저장할 모양(온 초).
function Pace.pack(list: { number }): { number }
	return Pace.clean(list)
end

function Pace.tick(profile: Types.Profile, seconds: number)
	profile.paceNow[CLOCK] += seconds
end

-- 이번 판에 쏜 시간(초).
function Pace.seconds(profile: Types.Profile): number
	return profile.paceNow[CLOCK]
end

local function mark(profile: Types.Profile, index: number)
	if index < CLOCK and profile.paceNow[index] == 0 then
		profile.paceNow[index] = math.max(1, math.floor(profile.paceNow[CLOCK]))
	end
end

-- 이번 판의 첫 성문을 부쉈다.
function Pace.gate(profile: Types.Profile)
	mark(profile, 1)
end

-- 새 화살을 얻었다.
function Pace.arrow(profile: Types.Profile, n: number)
	if n >= 2 then
		mark(profile, n)
	end
end

-- 환생: 이번 판을 지난 판으로 옮긴다.
function Pace.turn(profile: Types.Profile)
	profile.pace = Pace.clean(profile.paceNow)
	profile.paceNow = Pace.new()
end

local function clock(seconds: number): string
	local whole = math.floor(seconds)
	if whole < 60 then
		return string.format("%d초", whole)
	end
	return if whole % 60 == 0 then string.format("%d분", whole // 60) else string.format("%d분 %d초", whole // 60, whole % 60)
end

-- 이번 판에 그 일을 한 때. 아직 적히지 않았으면 지금.
local function reached(profile: Types.Profile, index: number): number
	local at = profile.paceNow[index]
	return if at > 0 then at else math.max(1, math.floor(profile.paceNow[CLOCK]))
end

-- 새 화살의 둘째 줄: "지난 판보다 3분 12초 빨라요". 견줄 것이 없거나 더 느리면 nil.
function Pace.arrowText(profile: Types.Profile, n: number): string?
	if n < 2 or n >= CLOCK or profile.pace[n] <= 0 then
		return nil
	end
	local faster = profile.pace[n] - reached(profile, n)
	return if faster > 0 then string.format("지난 판보다 %s 빨라요", clock(faster)) else nil
end

-- 이번 판 첫 성문을 부순 바로 그때의 둘째 줄: "지난번 15초 → 이번 4초". 첫 성문이 아니거나 더 느리면 nil.
function Pace.gateText(profile: Types.Profile): string?
	if profile.pace[1] <= 0 or profile.paceNow[1] > 0 then
		return nil
	end
	local now = reached(profile, 1)
	return if now < profile.pace[1] then string.format("지난번 %s → 이번 %s", clock(profile.pace[1]), clock(now)) else nil
end

return Pace
