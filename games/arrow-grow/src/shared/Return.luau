--!strict
-- 돌아온 사람의 것: 성 앞에 꽂아 둔 화살이 비운 동안 자라고, 부수다 만 밀린 마차가 남는다.
-- Rules 는 이 파일을 부르지 않는다(이 파일이 Rules 를 부른다).

local Config = require(script.Parent:WaitForChild("Config"))
local Daily = require(script.Parent:WaitForChild("Daily"))
local Formulas = require(script.Parent:WaitForChild("Formulas"))
local Profile = require(script.Parent:WaitForChild("Profile"))
local Rules = require(script.Parent:WaitForChild("Rules"))
local Types = require(script.Parent:WaitForChild("Types"))

local Return = {}

local HOUR = 3600
-- 비운 시간마다의 크기(1~4). 하루치는 20시간이다: 어제 저녁 7시에 끄고 오늘 저녁 6시에 오는 아이도 받는다.
local HOURS = { 8, 20, 72, 168 }
-- 크기마다 한 방에 무너지는 수. 하루치에서 멈춘다: 오래 비운 사람은 더 큰 것을 볼 뿐이다.
local FALLS = { 3, 5, 5, 5 }
local LEAST = 1 -- 이보다 적게 남은 밀린 마차는 끝난 것이다(초). Rules.enterPlace 와 같다

-- 비운 시간(초)이 만드는 크기. 8시간이 안 되면 0.
function Return.sizeOf(seconds: number): number
	local size = 0
	for index, hours in HOURS do
		if seconds >= hours * HOUR then
			size = index
		end
	end
	return size
end

-- 비운 시간만큼 꽂아 둔 화살을 키운다. 선물은 하루에 한 번이고, 안 뽑은 것은 남아서 더 커지기만 한다.
-- Rules.arrive 가 loadAt 을 다시 쓰기 앞에서 부른다.
function Return.grant(profile: Types.Profile, now: number)
	local today = Daily.dayOf(now)
	profile.plantDay = math.min(profile.plantDay, today) -- 앞날이 적혀 있으면 선물이 영영 안 온다
	if profile.loadAt <= 0 or Rules.isFirst(profile) then
		return
	end
	local size = Return.sizeOf(now - profile.loadAt)
	if profile.plant > 0 then
		profile.plant = math.max(profile.plant, size)
	elseif size > 0 and today > profile.plantDay then
		profile.plant = size
		profile.plantDay = today
	end
end

-- 저장해 둔 밀린 마차를 접속 자료로 되돌린다. Rules.arrive 뒤에서 부른다.
-- 이번에 새로 받은 30초가 있으면 남은 것은 버린다.
function Return.restore(profile: Types.Profile, session: Types.Session)
	if session.away <= 0 and profile.away > 0 then
		session.away = profile.away
		session.rushLeft = profile.rushLeft
		if session.rushLeft > 0 then
			-- 이어서 부술 때에는 Rules.enterPlace 가 마차의 체력과 기차의 차례를 셈하지 않는다.
			session.rushHp = Formulas.rushHp(profile, Profile.bestOwned(profile), profile.load.wagon)
			session.wagons = Config.Field.wagon.trainEvery - Config.Field.wagon.rushTrain
		end
	end
	profile.away, profile.rushLeft = 0, 0 -- 이제 접속 자료가 들고 있다. 저장할 때 다시 옮긴다(keep)
end

-- 남은 밀린 마차를 저장할 자료로 옮긴다. 저장 바로 앞에서 부른다.
function Return.keep(profile: Types.Profile, session: Types.Session, now: number)
	local left = session.rushEnd - now
	if left >= LEAST then
		profile.away, profile.rushLeft = 1, left
	else
		profile.away = session.away
		profile.rushLeft = if session.away > 0 then session.rushLeft else 0
	end
end

-- 쏜 순간: 꽂아 둔 화살을 뽑고 폭주를 건다. 뽑힌 크기, 뽑히지 않았으면 0.
-- 가장 높은 성을 부술 수 있는 화살로 맞혔을 때만 뽑힌다. 아래 성에서는 기다린다.
function Return.loose(profile: Types.Profile, session: Types.Session, slot: number, now: number): number
	local size = profile.plant
	if size <= 0 or not Config.Stages[slot] or now < session.quiet then
		return 0
	end
	local stage = Rules.stageAt(session, slot)
	if stage ~= Profile.bestOwned(profile) or not Formulas.canDamageStage(profile.equipped, stage) then
		return 0
	end
	profile.plant = 0
	profile.gift = 1
	session.rampageAt = 0
	profile.rampage = math.min(Profile.MAX_RAMPAGE, profile.rampage + FALLS[math.min(size, #FALLS)])
	-- 새 화살은 늦어도 폭주의 마지막 보스가 준다. 못 얻은 횟수는 보스마다 오르므로 거기서 꼭 찬다.
	local special = Rules.specialDrop(profile, stage)
	if special and special.arrow > 0 then
		local bosses = profile.rampage - (if profile.gates[slot] then 0 else 1)
		local pity = math.max(Rules.pityOf(profile, stage), special.pity - bosses)
		if stage <= Config.TIERS then
			profile.pity[stage] = pity
		else
			profile.tierPity = pity
		end
	end
	return size
end

return Return
