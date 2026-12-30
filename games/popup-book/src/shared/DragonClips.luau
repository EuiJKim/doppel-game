--!strict
-- 종이 용의 동작 자료(DragonAnims 폴더, "doppel-anim" 형식)를 찾아 준다.
-- 서버는 여기서 판정 시각(내려찍기의 Hit, 바람의 Blow 표시)만 읽고, 화면은 자료 전체를 재생한다.
-- 자료나 재생 모듈(vendor/AnimKit)이 없으면 Config.Dragon 의 값으로 대신한다.
--
-- 약속한 동작 이름: Idle(대기), Slam(내려찍기), Wind(종이 바람), FoldSegment1~3(마디 접힘), FoldAway(완전히 접힘)

local Config = require(script.Parent:WaitForChild("Config"))

local DragonClips = {}

DragonClips.NAMES = { "Idle", "Slam", "Wind", "FoldSegment1", "FoldSegment2", "FoldSegment3", "FoldAway" }

local kit: any = nil
local kitTried = false
local dataCache: { [string]: any } = {}
local clipCache: { [string]: any } = {}

-- 재생 모듈(AnimKit). 없으면 nil.
function DragonClips.kit(): any
	if not kitTried then
		kitTried = true
		local vendor = script.Parent:FindFirstChild("vendor")
		local module = vendor and vendor:FindFirstChild("AnimKit")
		if module and module:IsA("ModuleScript") then
			local ok, result = pcall(require, module)
			if ok then
				kit = result
			else
				warn("[팝업북] 애니메이션 모듈을 읽지 못했습니다: " .. tostring(result))
			end
		end
	end
	return kit
end

-- 동작 자료(구운 표). 없으면 nil.
function DragonClips.data(name: string): any
	local cached = dataCache[name]
	if cached ~= nil then
		return cached or nil
	end
	local folder = script.Parent:FindFirstChild("DragonAnims")
	local module = folder and folder:FindFirstChild(name)
	local result: any = false
	if module and module:IsA("ModuleScript") then
		local ok, data = pcall(require, module)
		if ok and type(data) == "table" and data.format == "doppel-anim" then
			result = data
		end
	end
	dataCache[name] = result
	return result or nil
end

-- 골격 자료. 없으면 nil.
function DragonClips.rig(): any
	local folder = script.Parent:FindFirstChild("Pieces")
	local module = folder and folder:FindFirstChild("DragonRig")
	if module and module:IsA("ModuleScript") then
		local ok, data = pcall(require, module)
		if ok and type(data) == "table" and data.format == "doppel-rig-rt" then
			return data
		end
	end
	return nil
end

-- 길이·구간·표시를 읽기 좋게 풀어 둔 것(엔진을 부르지 않는다). 없으면 nil.
function DragonClips.clip(name: string): any
	local cached = clipCache[name]
	if cached ~= nil then
		return cached or nil
	end
	local result: any = false
	local data = DragonClips.data(name)
	local animKit = DragonClips.kit()
	if data and animKit then
		local ok, clip = pcall(animKit.ClipEval.prepare, data)
		if ok then
			result = clip
		end
	end
	clipCache[name] = result
	return result or nil
end

-- 표시(marker)의 시각과 값. 없으면 nil.
function DragonClips.marker(name: string, marker: string): (number?, string?)
	local clip = DragonClips.clip(name)
	if clip and type(clip.markers) == "table" then
		for _, item in clip.markers do
			if item.name == marker and type(item.t) == "number" then
				return item.t, if type(item.value) == "string" then item.value else nil
			end
		end
	end
	return nil, nil
end

-- 동작이 시작한 뒤 판정까지의 시간(동작 자료의 표시에서 읽는다).
function DragonClips.hitTime(attack: string): number
	if attack == "slam" then
		return DragonClips.marker("Slam", "Hit") or Config.Dragon.slamWarn
	end
	return DragonClips.marker("Wind", "Blow") or Config.Dragon.windWarn
end

-- 바닥 표시만 먼저 보여 주는 시간(동작은 이 뒤에 시작한다).
function DragonClips.lead(attack: string): number
	return if attack == "slam" then 0 else Config.Dragon.windLead
end

-- 예고가 시작한 뒤 판정까지의 시간.
function DragonClips.warnTime(attack: string): number
	return DragonClips.lead(attack) + DragonClips.hitTime(attack)
end

-- 몸에서 내려찍는 자리까지의 거리. Hit 표시의 값 "x,y,z" 에서 읽는다.
function DragonClips.slamReach(): number
	local _, value = DragonClips.marker("Slam", "Hit")
	if value then
		local parts = string.split(value, ",")
		local x, z = tonumber(parts[1]), tonumber(parts[3])
		if x and z and (x * x + z * z) > 1 then
			return math.sqrt(x * x + z * z)
		end
	end
	return Config.Dragon.slamReach
end

function DragonClips.length(name: string): number?
	local clip = DragonClips.clip(name)
	if clip and type(clip.length) == "number" then
		return clip.length
	end
	return nil
end

return DragonClips
