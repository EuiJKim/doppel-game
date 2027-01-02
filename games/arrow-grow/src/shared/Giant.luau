--!strict
-- 함께 잡는 거인의 규칙. 화면이나 통신과 상관없이 "언제 오고, 얼마나 부서지고, 누가 얼마를 받는가"만 정한다.
-- 피해가 아니라 쏜 시간을 센다: 맞힌 한 발은 지난번에 맞힌 뒤로 흐른 시간만큼, 1초까지다. 첫날 온 사람과 오래 한 사람이 똑같이 보탠다.
-- 혼자 쉬지 않고 쏘면 99초에 쓰러진다. 함께 쏘는 사람이 늘수록 완만히 빨라져 62초까지 준다.
-- 누가 얼마나 느리게 쏘든 함께해서 늦어지는 일은 없고, 빨리 쓰러져도 저마다의 상은 줄지 않는다.

local Config = require(script.Parent:WaitForChild("Config"))
local Formulas = require(script.Parent:WaitForChild("Formulas"))
local Profile = require(script.Parent:WaitForChild("Profile"))
local Types = require(script.Parent:WaitForChild("Types"))

local Giant = {}

Giant.PERIOD = 1800 -- 정각과 30분(서버 시각)
Giant.WARN = 60 -- 이만큼 앞서 멀리서 보인다
Giant.CALL = 25 -- 가는 단추는 이만큼 앞서 뜬다. 더 일찍 뜨면 빈 섬에서 기다리게 된다
Giant.FIGHT = 180 -- 싸우는 시간
Giant.OPEN_LEFT = 45 -- 서버가 늦게 켜졌을 때, 이보다 적게 남았으면 이번 거인은 거른다
Giant.GO_LEFT = 15 -- 이보다 적게 남았으면 가는 단추를 거둔다
Giant.SHARE = 108 -- 이만큼 쏘면 쓰러진다(초. 끝의 폭풍에서 두 배라 실제로는 99초)
Giant.ALONE = 99 -- 혼자 쉬지 않고 쏘면 쓰러지는 때(초)
Giant.FRIEND = 9.7 -- 쏘는 사람이 두 배가 될 때마다 이만큼 빨리 쓰러진다(초)
Giant.FASTEST = 62 -- 아무리 많아도 이보다 빨리 쓰러지지 않는다(초). 조금 늦게 온 사람도 쏠 시간이 있어야 한다
Giant.LAST = 30 -- 이만큼 남았는데 FULL 초 넘게 싸운 사람이 아직 쏘고 있으면, 아쉽게 놓치지 않게 돕는다
Giant.RUSH = 2 -- 그동안은 이만큼 빨리 부서지고, 드문드문 맞혀도 쉬지 않고 쏜 것으로 친다
Giant.LATE = 0.6 -- 늦게 온 사람에게는 남은 시간의 이만큼
Giant.CELLS = 240 -- 조각 수(층 여섯)
Giant.STORM_AT = 200 -- 여기서부터 마지막 층: 모두의 폭풍
Giant.STORM = 2 -- 폭풍 동안은 이만큼 빨리 부서진다
Giant.IDLE = 6 -- 이만큼 못 맞혔으면 쉬는 사람으로 본다. 그보다 자주 맞히면 아무리 느려도 상의 시간은 이어서 센다
Giant.LEAD = 12 -- 가기로 한 사람은 이만큼 앞서 떠난다. 그때까지는 하던 일을 한다
Giant.FULL = 60 -- 이만큼 쏘았으면 상을 다 받는다
Giant.HELP = 5 -- 이만큼은 쏘아야 도운 것이다
Giant.EARLY = 0.4 -- 골드의 이만큼은 싸우는 동안 나눠 준다. 나머지는 금화 비와 함께
Giant.DOWN_STAY = 13 -- 쓰러진 뒤 성으로 돌려보내기까지(금화 비를 다 본 뒤)
Giant.LEAVE_STAY = 10.5

local BANK = 1 -- 한 발이 쳐 주는 시간의 한도(초). 1초에 한 번만 눌러도 쉬지 않고 쏜 것과 같다
local MEMORY = 3 -- 부서진 조각은 요즘 이만큼(초) 동안 쏜 사람들이 나눠 갖는다

export type Person = {
	share: number, -- 이 사람의 몫(초). 처음 맞힌 때 정한다
	bank: number, -- 쳐 줄 수 있는 초. 진짜 시간만큼만 찬다(요청을 많이 보내도 늘지 않는다)
	bankAt: number,
	hitAt: number,
	here: boolean,
	seconds: number, -- 함께 싸운 시간. 상은 이것으로 센다
	effortAt: number,
	effort: number, -- 요즘 쏜 시간(MEMORY 초에 걸쳐 잊는다). 부서진 조각을 이 비로 나눈다
	cells: number, -- 내가 부순 조각(소수)
	hits: number, -- 지난번에 알린 뒤로 맞힌 수
}

export type Raid = {
	id: number, -- 시작하는 시각. 어느 서버에서나 같다
	startsAt: number,
	endsAt: number,
	progress: number, -- 0~1
	people: { [number]: Person }, -- userId 로 적어서, 나갔다 들어와도 이어진다
	result: "fight" | "down" | "leave",
	resultAt: number,
	hits: number, -- 지난번에 알린 뒤로 모두가 맞힌 수
	bank: number, -- 거인이 부서질 수 있는 초. 진짜 시간만큼만 찬다
	bankAt: number,
}

-- 지금 와 있거나 다음에 올 거인의 시작 시각.
function Giant.startFor(now: number): number
	local start = (now + Giant.WARN) // Giant.PERIOD * Giant.PERIOD
	return if now <= start + Giant.FIGHT - Giant.OPEN_LEFT then start else start + Giant.PERIOD
end

-- 그 시작 시각의 거인을 지금 세워도 되는가(1분 전부터).
function Giant.isOpen(start: number, now: number): boolean
	return now >= start - Giant.WARN
end

function Giant.new(startsAt: number): Raid
	return {
		id = startsAt,
		startsAt = startsAt,
		endsAt = startsAt + Giant.FIGHT,
		progress = 0,
		people = {},
		result = "fight",
		resultAt = 0,
		hits = 0,
		bank = BANK,
		bankAt = startsAt,
	}
end

function Giant.fighting(raid: Raid, now: number): boolean
	return raid.result == "fight" and now >= raid.startsAt and now < raid.endsAt
end

local function active(person: Person, now: number): boolean
	return person.here and now - person.hitAt <= Giant.IDLE
end

-- 지금 함께 쏘는 사람 수.
function Giant.folks(raid: Raid, now: number): number
	local count = 0
	for _, person in raid.people do
		count += if active(person, now) then 1 else 0
	end
	return math.max(1, count)
end

function Giant.gone(raid: Raid): number
	return if raid.result == "down" then Giant.CELLS else math.min(Giant.CELLS - 1, math.floor(raid.progress * Giant.CELLS + 1e-6))
end

function Giant.storming(raid: Raid): boolean
	return Giant.gone(raid) >= Giant.STORM_AT
end

-- 마지막 도움이 켜져 있는가. 오래 함께 싸웠고 지금도 쏘고 있는 사람이 있어야 한다(가만히 있으면 켜지지 않는다).
function Giant.rushing(raid: Raid, now: number): boolean
	if not Giant.fighting(raid, now) or raid.endsAt - now > Giant.LAST then
		return false
	end
	for _, person in raid.people do
		if active(person, now) and person.seconds >= Giant.FULL then
			return true
		end
	end
	return false
end

-- 쉬지 않고 쏘는 사람 folks 명(소수도 된다)이 쓰러뜨리는 데 걸리는 초.
function Giant.pace(folks: number): number
	return math.max(Giant.FASTEST, Giant.ALONE - Giant.FRIEND * math.log(math.max(1, folks), 2))
end

-- 맞힌 한 발. interval 은 그 사람의 공격 간격(초). 셌으면 true.
function Giant.hit(raid: Raid, userId: number, interval: number, now: number): boolean
	if not Giant.fighting(raid, now) then
		return false
	end
	local person = raid.people[userId]
	if not person then
		person = {
			share = math.min(Giant.SHARE, (raid.endsAt - now) * Giant.LATE),
			bank = interval,
			bankAt = now,
			hitAt = now,
			here = true,
			seconds = 0,
			effortAt = now,
			effort = 0,
			cells = 0,
			hits = 0,
		}
		raid.people[userId] = person
	end
	local gap = now - person.hitAt
	person.here = true
	person.hitAt = now
	-- 쳐 줄 시간은 진짜 시간만큼만 찬다. 가진 만큼 다 쓴다.
	local long = person.seconds >= Giant.FULL and gap <= Giant.IDLE and raid.endsAt - now <= Giant.LAST
	local most = if long then Giant.IDLE else math.max(BANK, interval)
	local seconds = math.min(most, person.bank + math.max(0, now - person.bankAt))
	person.bank, person.bankAt = 0, now
	person.seconds += if gap <= Giant.IDLE then math.max(seconds, gap) else seconds
	person.hits += 1
	raid.hits += 1

	-- 거인이 맞은 시간도 진짜 시간보다 빨리 차지 않는다. 혼자 쏘는 사람은 늘 제 시간을 다 쓰므로, 누가 더 와도 그보다 느려지지 않는다.
	-- 아무도 안 맞힌 시간은 IDLE 초까지 남겨 둔다: 느린 사람 여럿이 한꺼번에 맞혀도 버려지지 않는다.
	raid.bank = math.min(Giant.IDLE, raid.bank + math.max(0, now - raid.bankAt))
	raid.bankAt = now
	local used = math.min(seconds, raid.bank)
	raid.bank -= used
	local share = person.share
	local efforts = 0
	for _, other in raid.people do
		if active(other, now) then
			share = math.min(share, other.share)
		end
		other.effort *= math.exp(-math.max(0, now - other.effortAt) / MEMORY)
		other.effortAt = now
		if other == person then
			other.effort += seconds
		end
		efforts += other.effort
	end
	-- 요즘 쉬지 않고 쏜 사람 몇 명어치인가. 방금 한 발은 반만 친다(드문드문 쏘는 사람이 부풀지 않게).
	local folks = (efforts - seconds / 2) / MEMORY
	local speed = math.max(Giant.ALONE / Giant.pace(folks) / Giant.SHARE, 1 / share)
	local push = used * speed
	push *= if Giant.storming(raid) then Giant.STORM else 1
	push *= if Giant.rushing(raid, now) then Giant.RUSH else 1
	push = math.min(push, 1 - raid.progress)
	raid.progress += push
	if efforts > 0 then
		for _, other in raid.people do
			other.cells += push * Giant.CELLS * other.effort / efforts
		end
	end
	if raid.progress >= 1 - 1e-9 then
		raid.progress = 1
		raid.result = "down"
		raid.resultAt = now
	end
	return true
end

-- 시간이 다 됐으면 걸어 나간다. 이때 바뀌었으면 true.
function Giant.expire(raid: Raid, now: number): boolean
	if raid.result ~= "fight" or now < raid.endsAt then
		return false
	end
	raid.result = "leave"
	raid.resultAt = now
	return true
end

-- 상으로 칠 시간. 함께 쏘아 빨리 쓰러뜨렸으면, 혼자였을 때 더 쏘았을 시간까지 쳐 준다.
function Giant.fought(raid: Raid, person: Person): number
	local saved = 0
	if raid.result == "down" and raid.resultAt - person.hitAt <= Giant.IDLE then
		saved = math.max(0, raid.startsAt + Giant.ALONE - raid.resultAt)
	end
	return person.seconds + saved
end

-- 이제까지 받아야 할 골드의 몫(0~1). 다 쓰러뜨리면 싸운 시간만큼, 못 쓰러뜨리면 거기에 부순 만큼.
function Giant.earned(raid: Raid, person: Person): number
	local mine = math.min(1, Giant.fought(raid, person) / Giant.FULL)
	if raid.result == "fight" then
		return mine * Giant.EARLY
	end
	return mine * (if raid.result == "down" then 1 else Giant.gone(raid) / Giant.CELLS)
end

function Giant.helped(raid: Raid, person: Person): boolean
	return Giant.fought(raid, person) >= Giant.HELP
end

-- 상의 골드: 지금 이 사람이 마차 길에서 싸우는 시간만큼 벌었을 골드. 짐이 다 찬 길에서 시작한 것으로 친다.
function Giant.wage(profile: Types.Profile): number
	local wagon = Config.Field.wagon
	local best = Profile.bestOwned(profile)
	local def = Formulas.stageDef(best)
	local able = table.clone(profile)
	able.equipped = best
	local storm = Formulas.stormSeconds(profile.stormLv)
	local fill = Config.Storm.fillSeconds
	local dps = Formulas.dps(able) * 0.85 * (fill + Config.Storm.multiplier * storm) / (fill + storm)
	local every = wagon.trainEvery
	local seconds = wagon.gap
		+ 0.5 / Formulas.attackSpeed(profile.speedLv)
		+ def.bossHp * ((every - 1) * wagon.hp + wagon.trainHp) / every / dps
	local count = Giant.FIGHT / seconds
	local full = math.min(count, wagon.load)
	local each = def.gold * ((every - 1) * wagon.gold + wagon.trainGold) / every * Formulas.goldScale(profile)
	return math.max(1, math.floor(each * (full + (count - full) * Config.Field.empty)))
end

-- 아직 안 준 몫을 준다. 얼마나 줬는지를 그 사람의 자료에 거인의 번호와 함께 적으므로,
-- 나갔다 들어오든 다른 서버로 옮기든 한 거인에게서 한 사람 몫을 넘게 받지 못한다.
-- 준 골드, 이번에 끝의 상까지 받았는가, 거인의 돌을 얻었는가.
function Giant.pay(raid: Raid, person: Person, profile: Types.Profile): (number, boolean, boolean)
	local mine = profile.giant
	if mine.id ~= raid.id then
		mine.id, mine.paid, mine.done = raid.id, 0, false
	end
	if mine.done then
		return 0, false, false
	end
	local over = raid.result ~= "fight"
	local due = Giant.earned(raid, person) - mine.paid
	local gold = 0
	if due >= (if over then 1e-9 else 0.01) then
		-- 온전한 골드만 주고, 준 만큼만 적는다(잘게 나눠 줄 때 끝수가 사라지지 않게).
		local wage = Giant.wage(profile)
		gold = math.floor(wage * due + 1e-6)
		mine.paid = math.min(1, mine.paid + gold / wage)
		profile.gold = math.min(Profile.MAX_NUMBER, profile.gold + gold)
	end
	if not over then
		return gold, false, false
	end
	mine.done = true
	local stone = Giant.helped(raid, person)
	if stone then
		mine.stones += 1
	end
	return gold, true, stone
end

return Giant
