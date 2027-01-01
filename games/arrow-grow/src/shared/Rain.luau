--!strict
-- 조각 비: 황금 보스도 새 화살도 없이 한동안 지나면, 그다음에 쓰러진 보스에게서 조각과 골드가 쏟아지고 폭풍이 바로 터진다.
-- 새로 주는 것은 없다. 보통 보스가 줄 골드(쓰러질 때의 몫)와 재료의 반을 주머니에 모아 두었다가 한꺼번에 돌려준다.
-- 그래서 받는 합은 그대로이고, 확률도 바뀌지 않는다.

local Config = require(script.Parent:WaitForChild("Config"))
local Types = require(script.Parent:WaitForChild("Types"))

local Rain = {}

function Rain.new(): Types.Rain
	return { at = 0, stage = 0, gold = 0, mats = 0 }
end

-- 재료를 더한다. 10번을 넘으면 지금 번호의 것만 쓸 곳이 있다.
local function addMats(profile: Types.Profile, stage: number, count: number)
	if stage >= 1 and stage <= Config.TIERS then
		profile.mats[stage] += count
	elseif stage > Config.TIERS and stage == profile.tier then
		profile.tierMats += count
	end
end

-- 주머니에 든 것을 모두 돌려주고 비운다. 나가기 바로 앞에도 불러 잃는 것이 없게 한다.
function Rain.pour(profile: Types.Profile, rain: Types.Rain): (number, number)
	local gold, mats = rain.gold, rain.mats
	profile.gold = math.min(1e200, profile.gold + gold)
	addMats(profile, rain.stage, mats)
	rain.gold, rain.mats = 0, 0
	return gold, mats
end

-- 새 일이 있었다(성문이 부서짐, 황금 보스, 새 화살). 다음 비는 그때부터 다시 센다.
function Rain.restart(rain: Types.Rain, now: number)
	rain.at = now + Config.Rain.seconds
end

-- 보스 하나의 보상을 준 바로 뒤에 부른다. 모으거나 쏟고, 쏟았으면 true. loot 에는 지금 실제로 받은 수를 적는다.
function Rain.took(profile: Types.Profile, rain: Types.Rain, loot: Types.Loot, now: number): boolean
	if loot.stage < Config.Rain.fromStage then
		return false
	end
	if rain.stage ~= loot.stage then
		loot.gold += Rain.pour(profile, rain) -- 성을 옮겼다: 모아 둔 것을 바로 돌려준다
		rain.stage = loot.stage
	end
	if rain.at == 0 then
		Rain.restart(rain, now)
	end
	local due = now >= rain.at
	if due or loot.golden or loot.arrow > 0 or loot.skin ~= "" then
		local plain = not (loot.golden or loot.arrow > 0 or loot.skin ~= "")
		-- 새 화살로 지난 번호의 재료가 쓸모없어졌으면 적지도 않는다.
		local gold, mats = Rain.pour(profile, rain)
		loot.gold += gold
		if loot.mats > 0 then
			loot.mats += mats
		end
		Rain.restart(rain, now)
		return plain
	end
	local gold, mats = loot.gold // 2, loot.mats // 2
	profile.gold -= gold
	addMats(profile, loot.stage, -mats)
	loot.gold -= gold
	loot.mats -= mats
	rain.gold += gold
	rain.mats += mats
	return false
end

-- 다음 비까지 얼마나 찼는가(0~1).
function Rain.ratio(rain: Types.Rain, now: number): number
	if rain.at == 0 then
		return 0
	end
	return math.clamp(1 - (rain.at - now) / Config.Rain.seconds, 0, 1)
end

return Rain
