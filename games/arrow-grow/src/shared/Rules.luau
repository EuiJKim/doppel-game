--!strict
-- 게임 규칙. 화면이나 통신과 상관없이 "무슨 일이 일어나는가"만 정한다.
-- 서버가 이 함수들로 진행 자료를 바꾸고, 시험 코드도 같은 함수를 쓴다.
-- 폭풍과 황금 보스는 시각이 필요하므로 부르는 쪽이 지금 시각(now, 초)을 준다.

local Codex = require(script.Parent:WaitForChild("Codex"))
local Config = require(script.Parent:WaitForChild("Config"))
local Daily = require(script.Parent:WaitForChild("Daily"))
local Formulas = require(script.Parent:WaitForChild("Formulas"))
local Korean = require(script.Parent:WaitForChild("Korean"))
local Pace = require(script.Parent:WaitForChild("Pace"))
local Profile = require(script.Parent:WaitForChild("Profile"))
local Rain = require(script.Parent:WaitForChild("Rain"))
local Skills = require(script.Parent:WaitForChild("Skills"))
local Types = require(script.Parent:WaitForChild("Types"))

type Profile = Types.Profile
type Session = Types.Session
type ShotResult = Types.ShotResult
type Loot = Types.Loot

-- 0 이상 1 미만의 고른 난수를 돌려주는 함수.
export type Roll = () -> number

-- 보스가 확률로 주는 특별한 것 하나.
export type Special = {
	arrow: number, -- 화살 번호(2~120). 스킨이면 0
	skin: string, -- 스킨 id. 화살이면 ""
	chance: number,
	pity: number,
}

local Rules = {}

local CHAIN_MOST = 3 -- 폭풍이 폭풍을 잇따라 부르는 한도
local REST_FLOOR = 0.01 -- 뛴 뒤의 쉼에는 성문과 보스가 이 아래로 깎이지 않는다

Rules.KIND_MISS = 0
Rules.KIND_GATE = 1
Rules.KIND_BOSS = 2
Rules.KIND_BLOCKED = 3
Rules.KIND_WAGON = 4
Rules.KIND_ROCK = 5

-- 그 자리(1~10)에 지금 선 성의 번호. 10번 자리에는 10번부터 120번까지 차례로 선다.
function Rules.stageAt(session: Session, slot: number): number
	return if slot == Config.TIERS then session.deep else slot
end

local function addGold(profile: Profile, gold: number)
	profile.gold = math.min(Profile.MAX_NUMBER, profile.gold + gold)
end

-- 10번 자리에 n번 성을 세운다. 이번 판에 이미 부순 문이면 부서진 채로 선다.
local function setDeep(profile: Profile, session: Session, n: number)
	local slot = Config.TIERS
	local broken = profile.tierGate >= n
	session.deep = n
	profile.gates[slot] = broken
	session.gateHp[slot] = if broken then 0 else Formulas.stageDef(n).gateHp
	session.bossHp[slot] = Formulas.bossHp(n, false)
	session.goldenEnd[slot] = 0
	session.held[slot] = 0
end

-- 두고 온 황금 보스는 달아나지 않고 기다린다: 남은 시간을 적어 두고, 달아날 때를 아주 먼 뒤로 미룬다.
Rules.WAITING = 1e7
local function holdGolden(session: Session, slot: number, now: number)
	local left = session.goldenEnd[slot] - now
	if left > 0 and session.held[slot] == 0 then
		session.held[slot] = left
		session.goldenEnd[slot] = now + Rules.WAITING
	end
end

-- 이제부터 이 자리에서 싸운다(0이면 성을 떠났다). 나머지 자리의 황금 보스는 기다린다.
local function standAt(session: Session, slot: number, now: number)
	session.at = slot
	for other = 1, Config.TIERS do
		if other ~= slot then
			holdGolden(session, other, now)
		end
	end
end

-- 기다리던 황금 보스를 다시 맞혔다. 남은 시간이 이어서 흐른다.
local function resumeGolden(session: Session, slot: number, now: number)
	if (session.held[slot] or 0) > 0 then
		session.goldenEnd[slot] = now + session.held[slot]
		session.held[slot] = 0
	end
end

-- 처음 온 사람이 첫 보스를 아직 안 잡았는가. 그동안 1번 성은 세 가지를 거저 준다:
-- 첫 명중의 폭풍, 문에 깔려 나오는 보스, 그 보스가 꼭 주는 2번 화살.
function Rules.isFirst(profile: Profile): boolean
	return profile.rebirths == 0 and profile.kills[1] == 0 and Profile.bestOwned(profile) == 1
end

-- 접속했을 때의 성문/보스 체력. 이미 부순 성문은 0이다. 폭풍 게이지는 조금 찬 채로 시작한다.
function Rules.newSession(profile: Profile): Session
	local gateHp = table.create(Config.TIERS, 0)
	local bossHp = table.create(Config.TIERS, 0)
	for i = 1, Config.TIERS do
		local stage = Config.Stages[i]
		gateHp[i] = if profile.gates[i] then 0 else stage.gateHp
		bossHp[i] = stage.bossHp
	end
	if profile.gates[Config.TIERS] and profile.tier == 0 then
		profile.tierGate = math.max(profile.tierGate, Config.TIERS)
	end
	local session: Session = {
		deep = Config.TIERS,
		gateHp = gateHp,
		bossHp = bossHp,
		charge = Config.Storm.startCharge,
		stormEnd = 0,
		goldenEnd = table.create(Config.TIERS, 0),
		held = table.create(Config.TIERS, 0),
		at = 0,
		goldenStreak = 0,
		finale = nil,
		left = {},
		together = false,
		cheerAt = -math.huge,
		greeted = if Rules.isFirst(profile) then 0 else 1,
		rain = Rain.new(),
		place = "castle",
		fields = { wagon = nil, rock = nil },
		away = 0,
		rushEnd = 0,
		rushLeft = 0,
		rushHp = 0,
		wagons = 0,
		toys = {},
		rampageAt = 0,
		climb = false,
		topple = 0,
		twin = false,
		chain = 0,
		xpAt = 0,
		xpRoom = Config.Level.purse,
		xpPart = 0,
		xpFront = false,
		quiet = 0,
		first = if Rules.isFirst(profile) and not profile.gates[1] then math.huge else 0,
	}
	if profile.tier > 0 then
		setDeep(profile, session, profile.tier)
	end
	return session
end

function Rules.copySession(session: Session): Session
	local wagon, rock = session.fields.wagon, session.fields.rock
	return {
		deep = session.deep,
		gateHp = table.clone(session.gateHp),
		bossHp = table.clone(session.bossHp),
		charge = session.charge,
		stormEnd = session.stormEnd,
		goldenEnd = table.clone(session.goldenEnd),
		held = table.clone(session.held),
		at = session.at,
		goldenStreak = session.goldenStreak,
		finale = if session.finale then table.clone(session.finale) else nil,
		left = {}, -- 화면은 지금 선 성만 안다
		together = session.together,
		cheerAt = session.cheerAt,
		greeted = session.greeted,
		rain = table.clone(session.rain),
		place = session.place,
		fields = {
			wagon = if wagon then table.clone(wagon) else nil,
			rock = if rock then table.clone(rock) else nil,
		},
		away = session.away,
		rushEnd = session.rushEnd,
		rushLeft = session.rushLeft,
		rushHp = session.rushHp,
		wagons = session.wagons,
		toys = {}, -- 화면은 결과에 실려 오는 것만 안다
		rampageAt = session.rampageAt,
		climb = session.climb,
		topple = session.topple,
		twin = session.twin,
		chain = session.chain,
		xpAt = session.xpAt,
		xpRoom = session.xpRoom,
		xpPart = session.xpPart,
		xpFront = session.xpFront,
		quiet = session.quiet,
		first = session.first,
	}
end

-- 그 성의 보스가 다음 화살을 줄 확률(스킬까지). 화면의 글도 이것을 적는다.
function Rules.arrowChance(profile: Profile, stageIndex: number): number
	return math.min(1, Formulas.stageDef(stageIndex).dropChance * (1 + Skills.sum(profile, "arrow")))
end

-- 지금 이 보스가 줄 수 있는 특별한 것: 다음 화살이 먼저이고, 그 화살을 가진 뒤에는 보스 스킨. 다 얻었으면 nil.
-- 화살과 따로 굴리는 꼬리는 Rules.tailDrop 이 답한다.
function Rules.specialDrop(profile: Profile, stageIndex: number): Special?
	local stage = Formulas.stageDef(stageIndex)
	local nextArrow = stageIndex + 1
	if nextArrow <= Config.MAX_STAGE and nextArrow > Profile.bestOwned(profile) then
		if stageIndex == 1 and Rules.isFirst(profile) then
			return { arrow = nextArrow, skin = "", chance = 1, pity = 1 } -- 첫 보스는 꼭 준다
		end
		return { arrow = nextArrow, skin = "", chance = Rules.arrowChance(profile, stageIndex), pity = stage.pity }
	end
	for _, def in Config.BossSkins do
		if def.stage == stageIndex and not def.apart and not Profile.hasEarnedSkin(profile, def.id) then
			return { arrow = 0, skin = def.id, chance = def.chance, pity = def.pity }
		end
	end
	return nil
end

-- 화살과 상관없이 따로 굴리는 꼬리. 없거나 이미 얻었으면 nil.
function Rules.tailDrop(profile: Profile, stageIndex: number): Special?
	for _, def in Config.BossSkins do
		if def.stage == stageIndex and def.apart and not Profile.hasEarnedSkin(profile, def.id) then
			return { arrow = 0, skin = def.id, chance = def.chance, pity = def.pity }
		end
	end
	return nil
end

-- 그 성에서 못 얻은 횟수(다음 화살의 천장).
function Rules.pityOf(profile: Profile, stageIndex: number): number
	return if stageIndex <= Config.TIERS then profile.pity[stageIndex] else profile.tierPity
end

-- 깊은 성에서 새 화살을 보장하기까지 쏘는 시간(초). 화면의 사슬(Prize)도 이것을 읽는다.
-- 뛴 판에서는 더 일찍 보장한다. 힘보다 앞선 성에 서 있어 보스 하나하나가 오래 버틴다.
function Rules.patience(profile: Profile): number
	return if profile.leapt > 0 then Config.Leap.patience else Config.Deep.patience
end

-- 다음에 잡는 보스가 꼭 주는가: 못 얻은 횟수가 찼거나, 깊은 성에서는 그 번호에 온 뒤 정한 시간을 쏘았다.
-- 깊은 성에서 이만큼(초) 새 화살이 없었는가.
local function overdue(profile: Profile, stageIndex: number, patience: number): boolean
	return stageIndex > Config.TIERS and Pace.seconds(profile) - profile.tierAt >= patience
end

-- 뛰지 않은 사람도 똑같이 받는 보장인가.
local function ordinarySure(profile: Profile, stageIndex: number, special: Special): boolean
	return Rules.pityOf(profile, stageIndex) + 1 >= special.pity
		or (special.arrow > 0 and overdue(profile, stageIndex, Config.Deep.patience))
end

-- 깊은 성은 시간으로도 보장한다. 보스 하나가 오래 버티는 번호에서도 새 화살이 끝없이 밀리지 않는다.
function Rules.sureNext(profile: Profile, stageIndex: number): boolean
	local special = Rules.specialDrop(profile, stageIndex)
	if not special or special.pity <= 0 then
		return false
	end
	-- 뛴 판에서는 더 일찍 보장한다. 힘보다 앞선 성에 서 있어 보스 하나하나가 오래 버틴다.
	return ordinarySure(profile, stageIndex, special)
		or (profile.leapt > 0 and special.arrow > 0 and overdue(profile, stageIndex, Config.Leap.patience))
end

local function setPity(profile: Profile, stageIndex: number, value: number)
	if stageIndex <= Config.TIERS then
		profile.pity[stageIndex] = value
	else
		profile.tierPity = value
	end
end

-- 화살을 준다. 새 화살은 강화 0이어도 이전 화살 최고 강화보다 세므로 바로 바꿔 든다.
local function grantArrow(profile: Profile, n: number)
	for i = 1, math.min(n, Config.TIERS) do
		-- 시작 화살로 건너뛴 번호도 가진 것으로 친다.
		if i == n or n > Profile.bestOwned(profile) then
			profile.owned[i] = true
		end
	end
	if n > Config.TIERS and n > profile.tier then
		profile.tier = n
		profile.tierEnh = 0
		profile.tierMats = 0
		profile.tierPity = 0
		profile.tierAt = Pace.seconds(profile)
	end
	profile.equipped = math.max(profile.equipped, n)
	-- 뛰지 않고도 닿았을 번호를 함께 센다.
	local footing = math.max(profile.best - profile.lead, n - profile.leapt)
	profile.best = math.max(profile.best, n)
	profile.lead = profile.best - footing
end

-- 가장 높은 화살이 바뀌었을 때, 가장 높은 성에서 싸우던 사람의 10번 자리를 새 번호로 바꾼다. 새로 선 번호, 아니면 0.
local function followBest(profile: Profile, session: Session, before: number): number
	local best = Profile.bestOwned(profile)
	if best > Config.TIERS and best > before and session.deep == math.max(Config.TIERS, before) then
		-- 10번 자리에서 여러 단계를 뛰었으면 뛰어넘은 성부터 차례로 서서 한 방에 무너진다.
		local to = if before >= Config.TIERS and profile.rampage > 0 then before + 1 else best
		session.climb = to < best
		setDeep(profile, session, to)
		return to
	end
	return 0
end

-- 새 화살이 몇 단계를 뛰는가(1~3). 오래 못 뛰었으면 꼭 뛴다.
function Rules.rollLeap(profile: Profile, roll: Roll): number
	local two, three = Formulas.leapChance(profile)
	local wait = profile.leapWait
	wait[1] += 1
	wait[2] += 1
	local dice = roll()
	local steps = 1
	if wait[2] >= Config.Leap.threeMost or dice < three then
		steps = 3
	elseif wait[1] >= Config.Leap.twoMost or dice < three + two then
		steps = 2
	end
	if steps > 1 then
		wait[steps - 1] = 0
	end
	return steps
end

-- 보스를 잡았을 때 받는 것을 정하고 진행 자료에 더한다. golden은 황금 보스였는지.
-- 골드의 절반은 갑옷 조각이 이미 주었으므로 여기서는 나머지만 준다.
-- rampaged 는 폭주가 한 방에 쓰러뜨린 보스인지. 마지막 한 방이면 남은 수(rampage)는 벌써 0이다.
function Rules.rollLoot(profile: Profile, stageIndex: number, roll: Roll, golden: boolean?, rampaged: boolean?): Loot
	local stage = Formulas.stageDef(stageIndex)
	local isGolden = golden == true
	local special, guaranteed = Rules.specialDrop(profile, stageIndex), Rules.sureNext(profile, stageIndex)

	local span = stage.matMax - stage.matMin + 1
	local mats = stage.matMin + math.min(span - 1, math.floor(roll() * span))
	if isGolden then
		mats += Config.Golden.matBonus
	end
	-- 눈썰미가 만든 소수는 그만큼의 확률로 하나가 된다.
	local many = mats * Formulas.matScale(profile)
	mats = math.floor(many + 1e-9)
	if many - mats > 1e-6 and roll() < many - mats then
		mats += 1
	end
	local total = Formulas.bossGold(stageIndex, isGolden, Formulas.goldScale(profile))
	local gold = total - math.floor(total / 2)

	addGold(profile, gold)
	local kills
	if stageIndex <= Config.TIERS then
		profile.mats[stageIndex] += mats
		profile.kills[stageIndex] += 1
		kills = profile.kills[stageIndex]
	else
		if stageIndex == profile.tier then
			profile.tierMats += mats
		else
			mats = 0 -- 지나온 번호의 재료는 쓸 곳이 없다
		end
		profile.deepKills += 1
		kills = profile.deepKills
	end

	local loot: Loot = {
		stage = stageIndex,
		gold = gold,
		mats = mats,
		matTier = stageIndex,
		arrow = 0,
		skin = "",
		nextStage = 0,
		pity = 0,
		pityMax = stage.pity,
		kills = kills,
		golden = isGolden,
		guaranteed = false,
		rain = false,
		rare = 0,
		rareBody = 0,
		leap = 0,
		chest = 0,
	}

	local tail = Rules.tailDrop(profile, stageIndex)
	if tail then
		profile.tailPity += 1
		if profile.tailPity >= tail.pity or roll() < tail.chance then
			profile.tailPity = 0
			table.insert(profile.skins, tail.skin)
			loot.skin = tail.skin
		end
	end
	if not special then
		return loot
	end
	loot.pityMax = special.pity
	local streak = Rules.pityOf(profile, stageIndex) + 1
	local early = guaranteed and not ordinarySure(profile, stageIndex, special) -- 뛴 판이라 앞당긴 보장인가
	local won = guaranteed or roll() < special.chance
	if not won then
		setPity(profile, stageIndex, streak)
		loot.pity = streak
		return loot
	end
	setPity(profile, stageIndex, 0)
	loot.guaranteed = guaranteed
	if special.arrow > 0 then
		-- 처음 온 사람의 첫 화살은 꼭 주는 것이라 뛰기를 굴리지 않는다.
		local steps = if special.chance >= 1 then 1 else Rules.rollLeap(profile, roll)
		local from = special.arrow - 1
		local n = math.min(Config.MAX_STAGE, from + steps)
		local pushed = rampaged == true or profile.rampage > 0 or early
		if n > from + 1 then
			profile.leapPower *= Formulas.leapPower(from, n, profile.rebirths)
			profile.leaps[n - from - 1] += 1
			profile.leapt += n - from - 1
		end
		if pushed and profile.gift == 1 then
			profile.gift = 0 -- 꽂아 둔 화살이 준 첫 화살은 제 힘으로 닿은 것으로 친다
		elseif pushed then
			profile.leapt += 1 -- 폭주가 거저 준 화살과, 뛴 판이라 일찍 보장한 화살도 제 힘으로 닿은 것이 아니다
		end
		grantArrow(profile, n)
		for index = from + 1, n do
			Pace.arrow(profile, index)
		end
		loot.arrow = n
		loot.leap = n - from
		local chest = Skills.sum(profile, "chest")
		if chest > 0 then
			loot.chest = math.floor(Formulas.bossGold(stageIndex, false, Formulas.goldScale(profile)) * chest)
			addGold(profile, loot.chest)
			if n > Config.TIERS then
				profile.tierMats += chest
			else
				profile.mats[n] += chest
			end
		end
	else
		table.insert(profile.skins, special.skin)
		loot.skin = special.skin
	end
	return loot
end

-- 새 보스를 세운다. 가끔 황금 보스가 나온다. allowGolden이 false면(새 화살을 얻어 떠날 때) 보통 보스만.
local function spawnBoss(profile: Profile, session: Session, slot: number, roll: Roll, now: number, allowGolden: boolean)
	local golden = false
	if allowGolden then
		local limit = if profile.goldenSeen then Config.Golden.pity else Config.Golden.first
		-- 이번에 나오는 보스가 몇 마리째인지: 연달아 잡은 보통 보스 + 지금 나오는 것.
		golden = session.twin or session.goldenStreak + 1 >= limit or roll() < Config.Golden.chance + Skills.sum(profile, "golden")
		session.twin = false
	end
	if golden then
		profile.goldenSeen = true
		session.goldenStreak = 0
	end
	session.goldenEnd[slot] = if golden then now + Config.Golden.seconds else 0
	session.held[slot] = 0
	if session.at ~= slot then
		holdGolden(session, slot, now) -- 떠난 뒤에 닿은 큰 한 방이 부른 것
	end
	session.bossHp[slot] = Formulas.bossHp(Rules.stageAt(session, slot), golden)
end

-- 체력이 before에서 after로 줄 때 떨어지는 조각 수와 그 조각들이 주는 골드.
-- 골드는 "지금까지 준 합"의 차이로 구하므로 여러 조각을 한꺼번에 넘어도 빠지거나 두 번 나오지 않는다.
-- 깊은 성은 오래 버티므로 골드를 조각보다 잘게 나누어 준다(Config.Deep.goldGrains).
local function breakCells(stage: number, cells: number, before: number, after: number, maxHp: number, gold: number): (number, number)
	local grains = cells * (if stage > Config.TIERS then Config.Deep.goldGrains else 1)
	return Formulas.cellsGone(cells, after, maxHp) - Formulas.cellsGone(cells, before, maxHp),
		Formulas.goldForCells(gold, grains, Formulas.cellsGone(grains, after, maxHp)) - Formulas.goldForCells(
			gold,
			grains,
			Formulas.cellsGone(grains, before, maxHp)
		)
end

-- 지금 폭풍 중인가.
function Rules.inStorm(session: Session, now: number): boolean
	return now < session.stormEnd
end

----------------------------------------------------------------------------------------------------
-- 성의 장치(Config.Toy). 서버가 서 있는 때와 터지는 때를 정한다. 피해와 골드에는 아무것도 더하지 않는다.

-- 그 자리에 장치가 있는가(지금 서 있는지는 따지지 않는다).
function Rules.hasToy(slot: number): boolean
	return Config.Toy.on and table.find(Config.Toy.slots, slot) ~= nil
end

-- 그 자리의 장치가 지금 서 있는가.
function Rules.toyStands(session: Session, slot: number, now: number): boolean
	local toy = session.toys[slot]
	return Rules.hasToy(slot) and (not toy or now >= toy.backAt)
end

-- 장치를 겨눈 화살을 그 성에 맞은 것으로 쳐 줄 때인가: 서 있거나, 방금 사라져 화살이 아직 날아오는 중.
-- 처음 온 사람의 1번 성에서는 통이 사라진 뒤에도 늘 쳐 준다. 붉은 통을 계속 누르고 있는 아이의 화살이 모두 빗나가지 않게.
function Rules.toyCounts(profile: Profile, session: Session, slot: number, now: number): boolean
	local toy = session.toys[slot]
	if slot == 1 and Rules.hasToy(1) and Rules.isFirst(profile) then
		return true
	end
	return Rules.toyStands(session, slot, now) or (Rules.hasToy(slot) and toy ~= nil and now - toy.goneAt < Config.Toy.grace)
end

-- 여러 단계를 뛰어 그 성이 혼자 무너졌다. 장치도 함께 무너지므로 차 있던 것을 비운다.
local function fellToy(session: Session, slot: number, now: number)
	local toy = session.toys[slot]
	if toy then
		toy.down, toy.fill, toy.hitAt = true, 0, now
	end
end

-- 이 환생 수에서 장치가 저절로 터질 때까지(초). 환생할수록 짧다.
function Rules.toyIdle(rebirths: number): number
	local quick = Config.Toy.quick
	return Config.Toy.idle + (quick.idle - Config.Toy.idle) * math.clamp(rebirths / quick.rebirths, 0, 1)
end

-- 맞은 화살 하나만큼 장치를 채운다. aimed 는 장치를 직접 맞혔는가. fallen 은 이 화살로 성이 무너졌는가.
-- 저절로 차는 것은 쏜 시간으로 센다: 지난번에 맞힌 뒤로 흐른 시간, 1초까지.
local TOY_BACK = 4 -- 무너진 성을 이만큼 안 쏘았으면 다시 선 것으로 본다. 화면의 성은 3초 떠나 있으면 선다(초)
local function feedToy(profile: Profile, session: Session, slot: number, result: ShotResult, aimed: boolean, fallen: boolean, now: number)
	if not Rules.toyStands(session, slot, now) then
		return
	end
	if now < session.quiet and not fallen then
		return -- 뛴 뒤의 쉼에는 새로 터지는 것이 없다
	end
	local toy = session.toys[slot]
	if not toy then
		toy = { fill = 0, hitAt = now, goneAt = -math.huge, backAt = 0, down = false }
		session.toys[slot] = toy
	end
	local gap = now - toy.hitAt
	local since = math.clamp(gap, 0, 1)
	toy.hitAt = now
	if fallen then
		toy.down, toy.fill = true, 0 -- 폐허에서는 터질 벽이 없다. 차지 않는다
		return
	elseif toy.down and gap < TOY_BACK then
		return
	end
	toy.down = false
	toy.fill += since / Rules.toyIdle(profile.rebirths) + (if aimed then 1 / Config.Toy.shots else 0)
	local gate = result.flag and result.kind == Rules.KIND_GATE
	local full = toy.fill >= 1 - 1e-9 or gate or result.finale
	result.toy = if full then 1 else toy.fill
	if full then
		toy.fill = 0
		toy.goneAt = now
		toy.backAt = now + Config.Toy.rest
	end
end

-- 아직 아무 일도 없는 결과 표. 지금 목표의 체력과 황금 보스인지를 적어 둔다.
local function newResult(profile: Profile, session: Session, slot: number, now: number): ShotResult
	local stageIndex = Rules.stageAt(session, slot)
	local stage = if Config.Stages[slot] then Formulas.findStage(stageIndex) else nil
	local result: ShotResult = {
		shotId = 0,
		forks = 0,
		cells = 0,
		crushed = 0,
		gold = 0,
		totalGold = profile.gold,
		charge = session.charge,
		stormEnd = session.stormEnd,
		incoming = false,
		finale = false,
		golden = false,
		goldenEnd = 0,
		kind = Rules.KIND_MISS,
		stage = stageIndex,
		damage = 0,
		crit = false,
		hp = 0,
		maxHp = 0,
		flag = false,
	}
	if not stage then
		return result
	end

	-- 황금 보스는 시간이 지나면 달아나고, 보통 보스가 가득 찬 체력으로 선다.
	if session.goldenEnd[slot] > 0 and now >= session.goldenEnd[slot] then
		session.goldenEnd[slot] = 0
		session.bossHp[slot] = stage.bossHp
	end

	local gateBroken = profile.gates[slot]
	local golden = gateBroken and session.goldenEnd[slot] > 0
	local maxHp = if gateBroken then Formulas.bossHp(stageIndex, golden) else stage.gateHp
	result.maxHp = maxHp
	result.hp = if gateBroken then session.bossHp[slot] else session.gateHp[slot]
	result.golden = golden
	result.goldenEnd = if golden then session.goldenEnd[slot] else 0
	return result
end

-- 그곳이 열렸는가. 한 번 연 곳은 환생해도 열려 있다(환생한 사람은 모두 그 너머까지 갔던 사람이다).
function Rules.placeOpen(profile: Profile, place: Types.Place): boolean
	if place == "castle" or place == "giant" then
		return true -- 거인은 첫날 온 사람도 똑같이 돕는다
	end
	local stage = if place == "wagon" then Config.Field.wagon.unlockStage else Config.Field.rock.unlockStage
	return profile.gates[stage] == true or profile.best > stage
end

-- 막 열린 곳: 짐이 가득 차 있고, 마차 길의 첫 차는 황금 기차다.
local function openPlace(profile: Profile, session: Session, place: Types.Place)
	if place == "wagon" then
		profile.load.wagon = math.max(profile.load.wagon, Config.Field.wagon.load)
		session.wagons = Config.Field.wagon.trainEvery - 1
	else
		profile.load.rock = math.max(profile.load.rock, Config.Field.rock.load)
	end
end

-- 뛰어넘은 성들의 것을 받고 폭주를 건다. from 은 뛰기 전의 화살, to 는 새 화살.
-- 길가의 성(1~9번)과 10번 자리까지 걸어가며 지나친 성은 그 자리에서 무너진 것으로 치고 골드를 준다.
-- 10번 자리에서 뛰었으면 그 자리에 차례로 서므로 여기서는 주지 않는다.
-- wagon 과 rock 은 뛰기 전에 그곳이 열려 있었는가(새 화살을 얻으면 바로 열린 것이 되므로 부르는 쪽이 먼저 잰다).
local function leapOver(profile: Profile, session: Session, from: number, to: number, now: number, wagon: boolean, rock: boolean): number
	local scale = Formulas.goldScale(profile)
	local gold, falls = 0, 1 + Config.Leap.bosses[to - from]
	for n = from + 1, to - 1 do
		if from >= Config.TIERS then
			falls += 2
		else
			gold += Formulas.gateGold(n, scale) + Formulas.bossGold(n, false, scale)
			if n < Config.TIERS then
				profile.gates[n] = true
				session.gateHp[n] = 0
				fellToy(session, n, now)
			end
		end
	end
	addGold(profile, gold)
	profile.rampage = math.max(profile.rampage, falls)
	session.quiet = now + Config.Leap.hush
	session.rampageAt = session.quiet
	if not wagon and Rules.placeOpen(profile, "wagon") then
		openPlace(profile, session, "wagon")
	end
	if not rock and Rules.placeOpen(profile, "rock") then
		openPlace(profile, session, "rock")
	end
	return gold
end

-- 폭주에서 하나가 무너지고 다음 것이 무너지기까지(초).
function Rules.rampageGap(left: number): number
	return Config.Leap.gap + Config.Leap.gapStep * left
end

-- 지금 이 성이 폭주로 한 방에 무너질 차례인가. 맨 앞의 성과, 뛰어넘으며 차례로 선 성에서만 센다.
local function rampaging(profile: Profile, session: Session, slot: number, stageIndex: number, now: number): boolean
	return profile.rampage > 0
		and now >= session.rampageAt
		and (stageIndex == Profile.bestOwned(profile) or (session.climb and slot == Config.TIERS))
end

-- 환생한 뒤의 첫 성문은 금이 가 있어 그만큼 더 깎인다(1 이면 보통 문).
-- 높은 시작 화살로 떠나면 골드가 없어 힘을 못 올린 채 아주 단단한 문 앞에 서기 때문이다. 주는 골드는 그대로다.
-- 처음 온 사람의 1번 성문도 조금 금이 가 있다.
function Rules.gateCrack(profile: Profile, stageIndex: number): number
	if stageIndex == 1 and Rules.isFirst(profile) then
		return Config.FIRST_GATE
	end
	if profile.rebirths == 0 or stageIndex ~= Profile.bestOwned(profile) or profile.tierGate > 0 then
		return 1
	end
	for _, broken in profile.gates do
		if broken then
			return 1
		end
	end
	return math.max(1, Formulas.stageDef(stageIndex).gateHp / (Formulas.dps(profile) * Config.Rebirth.firstGate))
end

-- 처음 온 사람의 첫 고래를 지키는 중인가(session.first). 첫 보스는 큰 한 방이 닿을 때까지 버틴다.
local function keepsFirst(profile: Profile, session: Session): boolean
	-- 문이 이 규칙 밖에서 열렸으면 기다릴 때가 정해지지 않는다. 보스가 영영 버티지 않게 그만둔다.
	if session.first > 0 and (not Rules.isFirst(profile) or (profile.gates[1] and session.first == math.huge)) then
		session.first = 0
	end
	return session.first > 0
end

-- 폭풍이 끝나, 다음에 맞히는 화살을 따라 큰 한 방이 떨어질 차례인가.
local function finaleDue(session: Session, now: number): boolean
	return session.stormEnd > 0 and now >= session.stormEnd
end

-- 스킬의 확률. 안 찍었으면 주사위도 굴리지 않는다.
local function chance(value: number, roll: Roll): boolean
	return value > 0 and roll() < value
end

-- 튀는 돌: 새로 선 보스가 그만큼 깎인 채 나온다. 떨어진 갑옷의 골드는 지금 준다(합은 그대로). 준 골드를 돌려준다.
local function chipNext(profile: Profile, session: Session, slot: number, stageIndex: number): number
	local share = Skills.sum(profile, "shard")
	if share <= 0 then
		return 0
	end
	local golden = session.goldenEnd[slot] > 0
	local full = session.bossHp[slot]
	local hurt = full * (1 - share)
	local armorGold = math.floor(Formulas.bossGold(stageIndex, golden, Formulas.goldScale(profile)) / 2)
	local _, gold = breakCells(stageIndex, Formulas.stageDef(stageIndex).armorCells, full, hurt, full, armorGold)
	session.bossHp[slot] = hurt
	addGold(profile, gold)
	return gold
end

-- 지금 목표에 피해를 준다: 조각과 골드, 성문이 부서짐, 보스가 쓰러지고 새로 섬.
local function strike(profile: Profile, session: Session, slot: number, result: ShotResult, damage: number, roll: Roll, now: number): Loot?
	local stageIndex = result.stage
	local stage = Formulas.stageDef(stageIndex)
	local scale = Formulas.goldScale(profile)
	local golden = result.golden
	local before = result.hp
	session.xpFront = stageIndex == Profile.bestOwned(profile) or (session.climb and slot == Config.TIERS)
	local crack = if profile.gates[slot] then 1 else Rules.gateCrack(profile, stageIndex)
	damage *= 1 + Skills.sum(profile, if profile.gates[slot] then "boss" else "gate")
	local felled = false
	local resting = now < session.quiet -- 여러 단계를 뛴 뒤의 쉼: 아무것도 무너지지 않는다
	local first = slot == 1 and keepsFirst(profile, session)
	if rampaging(profile, session, slot, stageIndex, now) then
		-- 폭주: 맞기만 하면 무너진다. 그동안은 폭풍도 꺼지지 않는다.
		felled = true
		profile.rampage -= 1
		session.rampageAt = now + Rules.rampageGap(profile.rampage)
		session.stormEnd = math.max(session.stormEnd, session.rampageAt + 1)
		result.stormEnd = session.stormEnd
		result.rampage = profile.rampage
	elseif first and profile.gates[slot] and result.finale then
		felled = true -- 첫 고래가 첫 보스를 마무리한다
		session.first = 0
	elseif
		(session.topple == stageIndex and profile.gates[slot] and not resting)
		-- 폭풍이 끝났는데 첫 성문이 아직 서 있다. 고래를 기다리지 않게 이 한 발이 부순다
		or (first and not profile.gates[slot] and finaleDue(session, now))
	then
		felled = true
	end
	if felled then
		damage = math.max(damage, math.ceil(before / crack))
	end
	local hp = if felled then 0 else math.max(0, before - damage * crack)
	if resting and not felled then
		hp = math.max(hp, math.min(before, result.maxHp * REST_FLOOR))
	elseif first and not felled and profile.gates[slot] then
		hp = math.max(hp, math.min(before, 1))
	end
	result.damage = damage
	result.hp = hp
	result.flag = hp <= 0

	if not profile.gates[slot] then
		result.kind = Rules.KIND_GATE
		result.cells, result.gold = breakCells(stageIndex, stage.gateCells, before, hp, result.maxHp, Formulas.gateGold(stageIndex, scale))
		addGold(profile, result.gold)
		result.totalGold = profile.gold
		session.gateHp[slot] = hp
		if result.flag then
			local wagon, rock = Rules.placeOpen(profile, "wagon"), Rules.placeOpen(profile, "rock")
			profile.gates[slot] = true
			if first then
				session.first = now + 1 -- 첫 보스가 걸어 나온 뒤에 고래가 떨어진다
			end
			if not wagon and Rules.placeOpen(profile, "wagon") then
				openPlace(profile, session, "wagon")
			end
			if not rock and Rules.placeOpen(profile, "rock") then
				openPlace(profile, session, "rock")
			end
			Pace.gate(profile)
			Rain.restart(session.rain, now)
			if slot == Config.TIERS then
				profile.tierGate = math.max(profile.tierGate, stageIndex)
			end
			if profile.rampage == 0 then
				profile.gift = 0 -- 폭주의 마지막 한 방이 성문이었다
			end
			session.goldenEnd[slot] = 0
			session.bossHp[slot] = stage.bossHp
			if stageIndex == Profile.bestOwned(profile) and (stageIndex > 1 or Rules.isFirst(profile)) then
				-- 새 성의 첫 보스는 무너진 문에 깔려 갑옷이 벗겨진 채 나온다. 벗겨진 갑옷의 골드는 지금 준다(합은 그대로).
				local hurt = stage.bossHp * (1 - Formulas.crush(stageIndex))
				local armorGold = math.floor(Formulas.bossGold(stageIndex, false, scale) / 2)
				local cells, gold = breakCells(stageIndex, stage.armorCells, stage.bossHp, hurt, stage.bossHp, armorGold)
				session.bossHp[slot] = hurt
				result.crushed = cells
				result.gold += gold
				addGold(profile, gold)
				result.totalGold = profile.gold
			end
		end
		return nil
	end

	result.kind = Rules.KIND_BOSS
	local armorGold = math.floor(Formulas.bossGold(stageIndex, golden, scale) / 2)
	result.cells, result.gold = breakCells(stageIndex, stage.armorCells, before, hp, result.maxHp, armorGold)
	addGold(profile, result.gold)
	if not result.flag then
		session.bossHp[slot] = hp
		result.totalGold = profile.gold
		return nil
	end

	local had = Profile.bestOwned(profile)
	session.topple = 0
	local wagon, rock = Rules.placeOpen(profile, "wagon"), Rules.placeOpen(profile, "rock")
	local loot = Rules.rollLoot(profile, stageIndex, roll, golden, result.rampage ~= nil)
	if profile.rampage == 0 then
		profile.gift = 0
	end
	loot.rain = Rain.took(profile, session.rain, loot, now)
	if loot.rain then
		session.charge = 1 -- 다음 명중에서 바로 폭풍이 터진다
		result.charge = 1
	end
	result.totalGold = profile.gold
	if loot.leap > 1 then
		loot.gold += leapOver(profile, session, had, loot.arrow, now, wagon, rock)
		result.totalGold = profile.gold
	end
	if not golden then
		session.goldenStreak += 1
	elseif chance(Skills.sum(profile, "twin"), roll) then
		session.twin = true
	end
	loot.nextStage = followBest(profile, session, had)
	if loot.nextStage == 0 and session.climb and slot == Config.TIERS and stageIndex < Profile.bestOwned(profile) then
		-- 뛰어넘은 성이 무너졌다: 그다음 성이 선다.
		loot.nextStage = stageIndex + 1
		session.climb = loot.nextStage < Profile.bestOwned(profile)
		setDeep(profile, session, loot.nextStage)
	end
	if loot.nextStage == 0 then
		spawnBoss(profile, session, slot, roll, now, loot.arrow == 0)
		result.gold += chipNext(profile, session, slot, stageIndex)
		result.nextHp = session.bossHp[slot]
		result.totalGold = profile.gold
		if loot.arrow == 0 and profile.rampage == 0 and chance(Skills.sum(profile, "topple"), roll) then
			session.topple = stageIndex
			result.topple = true
		end
	end
	if loot.nextStage > 0 and slot ~= Config.TIERS then
		-- 길가에서 11번 위로 뛰었다. 새 성은 10번 자리에 서고, 쓰러진 이 자리에도 보통 보스가 다시 선다.
		spawnBoss(profile, session, slot, roll, now, false)
		result.nextHp = session.bossHp[slot]
	end
	-- 도감: 잡은 보스를 적고 별난 화살을 굴린다. 맨 앞의 성에서만 나온다.
	local body = Formulas.look(stageIndex)
	loot.rare, loot.rareBody =
		Codex.kill(profile, body, stageIndex > Config.TIERS, stageIndex == had, roll, 1 + Skills.sum(profile, "rare"))
	if loot.rare > 0 and loot.rareBody == Codex.cellOf(body) then
		loot.rareBody = body -- 칸은 짝의 것이 찼지만, 이름과 모양은 방금 잡은 보스의 화살로 보인다
	end
	result.goldenEnd = session.goldenEnd[slot]
	result.golden = result.goldenEnd > 0
	return loot
end

----------------------------------------------------------------------------------------------------
-- 마차 길과 채석장

local function loadOf(profile: Profile, place: Types.Place): number
	return if place == "wagon" then profile.load.wagon else profile.load.rock
end

-- 짐을 지금 시각까지 채운다. 서 있는 곳의 짐은 차지 않는다. 시계가 거꾸로 갔으면 아무것도 안 주고 지금부터 다시 센다.
-- away 는 접속하지 않은 동안을 셈할 때: 마차 길만 30대를 넘어 더 쌓인다.
function Rules.fillLoad(profile: Profile, place: Types.Place, now: number, away: boolean?)
	local seconds = now - profile.loadAt
	if profile.loadAt > 0 and seconds > 0 then
		local wagon, rock = Config.Field.wagon, Config.Field.rock
		local load = profile.load
		if place ~= "wagon" then
			local before = load.wagon
			load.wagon = math.min(math.max(wagon.load, before), before + seconds / 60 * wagon.perMinute)
			if away and Rules.placeOpen(profile, "wagon") then
				load.wagon = math.max(load.wagon, math.min(wagon.awayLoad, before + seconds / 3600 * wagon.awayPerHour))
			end
		end
		if place ~= "rock" then
			load.rock = math.min(rock.load, load.rock + seconds / 60 * rock.perMinute)
		end
	end
	profile.loadAt = now
end

-- 접속했을 때 한 번: 비운 동안 쌓인 짐을 세고, 오래 비웠으면 밀린 마차가 기다린다.
function Rules.arrive(profile: Profile, session: Session, now: number)
	local seconds = if profile.loadAt > 0 then now - profile.loadAt else 0
	Rules.fillLoad(profile, "castle", now, true)
	if seconds >= Config.Field.wagon.rushAway and Rules.placeOpen(profile, "wagon") then
		session.away = seconds
	end
end

-- 다음에 부술 것. 짐이 하나라도 있으면 찬 것이 온다. 줄 것은 여기서 정해지고 그 뒤로 바뀌지 않는다.
local function newTarget(profile: Profile, session: Session, place: Types.Place, id: number, bornAt: number): Types.FieldTarget
	local wagon, rock = Config.Field.wagon, Config.Field.rock
	local stage = Profile.bestOwned(profile)
	local def = Formulas.stageDef(stage)
	local loaded = loadOf(profile, place) >= 1 - 1e-6
	local share = if loaded then 1 else Config.Field.empty
	local train = place == "wagon" and session.wagons % wagon.trainEvery == wagon.trainEvery - 1
	local target: Types.FieldTarget = {
		id = id,
		stage = stage,
		train = train,
		loaded = loaded,
		jam = place == "wagon" and bornAt < session.rushEnd,
		hp = 0,
		maxHp = 0,
		cells = 0,
		gold = 0,
		mats = 0,
		crystals = 0,
		frag = 0,
		bornAt = bornAt,
	}
	if place == "rock" then
		local scale = share * Formulas.matScale(profile)
		target.maxHp = def.bossHp * rock.hp * (if session.fields.rock then 1 else rock.firstHp)
		target.cells = rock.cells
		target.mats = math.floor(rock.mats * scale + 0.5)
		target.crystals = math.floor(rock.crystals * scale + 0.5)
	else
		target.maxHp = def.bossHp * (if train then wagon.trainHp else wagon.hp)
		target.cells = if train then wagon.trainCells else wagon.cells
		target.gold = math.floor(def.gold * (if train then wagon.trainGold else wagon.gold) * share * Formulas.goldScale(profile) + 1e-6)
		if train and loaded then
			target.frag = math.max(1, math.floor(stage * wagon.fragPerArrow + 0.5))
		end
	end
	if target.jam then
		target.maxHp = session.rushHp * (if train then wagon.rushTrainHp else 1)
	end
	target.hp = target.maxHp
	return target
end

-- 그곳으로 옮긴다(성으로 돌아가는 것도). 부수다 만 것은 부서진 그대로 기다리고 있다.
function Rules.enterPlace(profile: Profile, session: Session, place: Types.Place, now: number): (boolean, string)
	if place ~= "castle" and place ~= "wagon" and place ~= "rock" and place ~= "giant" then
		return false, "없는 곳입니다"
	end
	if not Rules.placeOpen(profile, place) then
		local def = if place == "wagon" then Config.Field.wagon else Config.Field.rock
		return false, string.format("%d번 성문을 부수면 열립니다", def.unlockStage)
	end
	if place == session.place then
		return true, ""
	end
	Rules.fillLoad(profile, session.place, now)
	if session.place == "castle" then
		standAt(session, 0, now)
	elseif session.place == "wagon" and session.rushEnd - now >= 1 then
		-- 밀린 마차를 부수다 떠났다(쓰러진 것도). 남은 시간은 다시 올 때까지 기다린다.
		session.rushLeft = session.rushEnd - now
		session.away = 1
		session.rushEnd = 0
		session.stormEnd = 0
	end
	session.place = place
	if place == "wagon" and session.away > 0 then
		-- 밀린 마차를 부수는 30초: 폭풍이 처음부터 끝까지 이어지고, 마차가 쉴 새 없이 밀려온다.
		session.away = 0
		local again = session.rushLeft > 0
		session.rushEnd = now + (if again then session.rushLeft else Config.Field.wagon.rushSeconds)
		session.rushLeft = 0
		if not again then
			session.rushHp = Formulas.rushHp(profile, Profile.bestOwned(profile), profile.load.wagon)
			session.wagons = Config.Field.wagon.trainEvery - Config.Field.wagon.rushTrain
		end
		session.stormEnd = session.rushEnd
		if session.charge < 1 then
			session.charge = 0 -- 거저 받아 둔 폭풍(조각 비, 새 성)은 남겨 두었다가 이 폭풍이 끝난 뒤에 쓴다
		end
		session.fields.wagon = nil
	end
	if place == "wagon" or place == "rock" then
		local target = if place == "wagon" then session.fields.wagon else session.fields.rock
		if not target and now >= session.rushEnd then
			session.charge = 1 -- 이번 판에 처음 온 곳: 첫 명중에서 바로 폭풍이 터진다(새 성과 같다)
		end
		if target and target.loaded and target.hp < target.maxHp then
			target.bornAt = now
		else
			target = newTarget(profile, session, place, if target then target.id + 1 else 1, now)
		end
		if place == "wagon" then
			session.fields.wagon = target
		else
			session.fields.rock = target
		end
	end
	return true, ""
end

-- 마차나 수정에 피해를 준다. 떨어진 조각만큼 골드, 재료, 수정을 주고 그만큼 짐이 줄어든다.
-- 몇 번에 나눠 부수든, 도중에 떠났다 돌아오든 받는 합과 줄어드는 짐은 같다.
local function strikeField(profile: Profile, session: Session, place: Types.Place, result: ShotResult, damage: number, now: number)
	local target = if place == "wagon" then session.fields.wagon else session.fields.rock
	if not target then
		return
	end
	session.xpFront = target.loaded -- 빈 마차와 빈 바위는 성에서 막힌 것과 같다
	local goneBefore = Formulas.cellsGone(target.cells, target.hp, target.maxHp)
	target.hp = math.max(0, target.hp - damage)
	local gone = Formulas.cellsGone(target.cells, target.hp, target.maxHp)

	local gold = Formulas.goldForCells(target.gold, target.cells, gone) - Formulas.goldForCells(target.gold, target.cells, goneBefore)
	local mats = Formulas.goldForCells(target.mats, target.cells, gone) - Formulas.goldForCells(target.mats, target.cells, goneBefore)
	local crystals = Formulas.crystalsForCells(target.crystals, target.cells, gone)
		- Formulas.crystalsForCells(target.crystals, target.cells, goneBefore)
	local down = target.hp <= 0
	local frag = if down then target.frag else 0
	local tier = profile.equipped
	addGold(profile, gold)
	if tier <= Config.TIERS then
		profile.mats[tier] += mats
	else
		profile.tierMats += mats
	end
	profile.crystals += crystals
	profile.frag += frag
	if target.loaded then
		local load = math.max(0, loadOf(profile, place) - (gone - goneBefore) / target.cells)
		if place == "wagon" then
			profile.load.wagon = load
		else
			profile.load.rock = load
		end
	end

	result.cells = gone - goneBefore
	result.gold = gold
	result.totalGold = profile.gold
	result.damage = damage
	result.hp = target.hp
	result.flag = down
	local hit: Types.FieldHit = {
		place = place,
		id = target.id,
		train = target.train,
		loaded = target.loaded,
		mats = mats,
		matTier = tier,
		crystals = crystals,
		frag = frag,
		totalMats = Formulas.matsOf(profile, tier),
		totalCrystals = profile.crystals,
		load = loadOf(profile, place),
		target = target,
	}
	if down then
		if target.train or place == "rock" then
			Rain.restart(session.rain, now) -- 기차와 수정은 새 일이다. 보통 마차는 아니어서, 오래 있다 돌아오면 비가 곧 반긴다
		end
		if place == "wagon" then
			session.wagons += 1
			local gap = if now < session.rushEnd then Config.Field.wagon.rushGap else Config.Field.wagon.gap
			session.fields.wagon = newTarget(profile, session, place, target.id + 1, now + gap)
		else
			session.fields.rock = newTarget(profile, session, place, target.id + 1, now + Config.Field.rock.gap)
		end
	end
	hit.target = table.clone((if place == "wagon" then session.fields.wagon else session.fields.rock) :: Types.FieldTarget)
	result.field = hit
end

-- 마차 길이나 채석장에서 맞은 결과 표. 그곳에 부술 것이 없으면 nil.
local function newFieldResult(profile: Profile, session: Session, place: Types.Place): ShotResult?
	local target = if place == "wagon" then session.fields.wagon elseif place == "rock" then session.fields.rock else nil
	if not target then
		return nil
	end
	return {
		shotId = 0,
		forks = 0,
		cells = 0,
		crushed = 0,
		gold = 0,
		totalGold = profile.gold,
		charge = session.charge,
		stormEnd = session.stormEnd,
		incoming = false,
		finale = false,
		golden = false,
		goldenEnd = 0,
		kind = if place == "wagon" then Rules.KIND_WAGON else Rules.KIND_ROCK,
		stage = target.stage,
		damage = 0,
		crit = false,
		hp = target.hp,
		maxHp = target.maxHp,
		flag = false,
	}
end

-- 한 번 쏜 것(갈래 모두)을 그 자리(1~10)의 목표에 적용한다. 보스가 쓰러지면 loot도 함께 돌려준다.
-- 보스는 쓰러지는 즉시 체력이 가득 찬 채로 다시 나온다.
-- place 가 마차 길이나 채석장이면 자리 대신 그곳에 서 있는 것이 맞는다.
function Rules.resolveShot(
	profile: Profile,
	session: Session,
	slot: number,
	roll: Roll,
	now: number,
	place: Types.Place?,
	aimed: boolean? -- 성문이나 보스가 아니라 그 성의 장치를 맞혔는가
): (ShotResult, Loot?)
	local at: Types.Place = place or "castle"
	local field = if at ~= "castle" then newFieldResult(profile, session, at) else nil
	if at == "castle" and Config.Stages[slot] then
		standAt(session, slot, now)
		resumeGolden(session, slot, now)
	end
	local result = field or newResult(profile, session, slot, now)
	if not field and (at ~= "castle" or not Config.Stages[slot]) then
		result.kind = Rules.KIND_MISS
		return result, nil
	end

	local tier = profile.equipped
	local storming = Rules.inStorm(session, now)
	result.forks = Formulas.forks(tier, storming, profile.rebirths)
	if not field and not Formulas.canDamageStage(tier, result.stage) then
		result.kind = Rules.KIND_BLOCKED
		return result, nil
	end

	local damage = Formulas.shotDamage(profile) * result.forks
	local crit = roll() < Formulas.critChance(profile.critLv)
	if crit then
		damage *= Formulas.critPower(profile)
	end
	if storming then
		damage *= 1 + Skills.sum(profile, "stormPower")
	end

	-- 여러 단계를 뛴 뒤의 쉼: 게이지도, 새 성의 첫 폭풍도, 큰 한 방도 쉼이 끝난 뒤 첫 명중에서 이어진다.
	local resting = now < session.quiet

	-- 이번 판에 처음 온 가장 높은 성: 첫 명중에서 바로 폭풍이 터진다(문이 아직 서 있을 때만. 한 성에 한 번).
	if not resting and not field and result.stage > session.greeted and result.stage == Profile.bestOwned(profile) then
		session.greeted = result.stage
		if not profile.gates[slot] then
			session.charge = 1
		end
	end

	-- 폭풍: 맞힐 때마다 차고, 가득 차면 시작하고, 끝난 뒤 처음 맞힌 화살을 따라 큰 한 방이 떨어진다.
	-- 큰 한 방의 피해는 떨어지는 시간이 지난 뒤에 따로 들어간다(landFinale). 그동안 보통 화살은 차례대로 맞는다.
	-- 쉼이거나 첫 보스가 아직 걸어 나오는 중이면 폭풍 끝(stormEnd)을 남겨 둔다. 그 뒤의 명중에서 떨어진다.
	-- 미뤄 둔 쌍둥이 둘째가 아직 안 닿았을 때도 그렇다. 새 큰 한 방이 그것을 덮어쓰지 않는다.
	local due = finaleDue(session, now)
	local early = at == "castle" and slot == 1 and keepsFirst(profile, session) and now < session.first
	local falling = session.finale ~= nil and now < session.finale.at
	if due and not resting and not early and not falling then
		session.finale = {
			at = now + Config.Storm.finaleDelay,
			slot = slot,
			damage = Formulas.finaleDamage(profile),
			shotId = 0,
			place = at,
			echo = Skills.sum(profile, "echo"),
		}
		session.stormEnd = 0
		result.incoming = true
		-- 남은 비, 그리고 폭풍이 부르는 폭풍(잇따라 셋까지).
		session.charge = math.max(session.charge, Skills.sum(profile, "left"))
		if session.chain < CHAIN_MOST and chance(Skills.sum(profile, "chain"), roll) then
			session.chain += 1
			session.charge = 1
			result.chain = true
		else
			session.chain = 0
		end
	elseif not storming and not due and not resting then
		session.charge += Formulas.stormCharge(profile) * (if session.together then Config.Together.charge else 1)
		if session.charge >= 1 - 1e-9 then
			session.charge = 0
			session.stormEnd = now + Formulas.stormLength(profile)
		end
	end
	result.charge = session.charge
	result.stormEnd = session.stormEnd
	result.crit = crit
	if field then
		strikeField(profile, session, at, result, damage, now)
		return result, nil
	end
	local loot = strike(profile, session, slot, result, damage, roll, now)
	feedToy(profile, session, slot, result, aimed == true, loot ~= nil and loot.arrow > 0, now)
	return result, loot
end

-- 옆 사람이 성을 무너뜨렸다: 내 폭풍이 조금 바로 찬다. 방금 받았으면 false.
function Rules.cheer(session: Session, now: number): boolean
	if now - session.cheerAt < Config.Together.gap then
		return false
	end
	session.cheerAt = now
	if session.stormEnd == 0 then
		session.charge = math.min(1, session.charge + Config.Together.cheer)
	end
	return true
end

-- 환생하는 편이 나은가: 할 수 있는데, 다음 화살은 이 힘으로 한참 걸린다.
function Rules.rebirthPays(profile: Profile): boolean
	if not Rules.canRebirth(profile) or profile.rampage > 0 then
		return false -- 폭주가 남았으면 다 쓰고 환생하는 편이 낫다
	end
	local stage = Profile.bestOwned(profile)
	local special = Rules.specialDrop(profile, stage)
	if not special then
		return true
	end
	local kills = if Rules.sureNext(profile, stage)
		then 1
		else Formulas.expectedKills(special.chance, math.max(1, special.pity - Rules.pityOf(profile, stage)))
	return kills * Formulas.bossHp(stage, false) / Formulas.dps(profile) > Config.Rebirth.stuckSeconds
end

-- 쌍둥이 한 방의 둘째가 닿을 시각. 지금이 뛴 뒤의 쉼이면 쉼이 끝난 뒤에 떨어지기 시작한다. 둘째가 없으면 nil.
local function echoAt(session: Session, now: number): number?
	local echo = session.finale
	if not echo then
		return nil
	end
	if session.quiet > now then
		echo.at = session.quiet + Config.Leap.echo + Config.Storm.finaleDelay
	end
	return echo.at
end

-- 떨어지던 큰 한 방이 닿을 때가 됐으면 피해를 준다. 아직이거나 없으면 nil.
-- 떨어지는 사이에 성문이 부서졌거나 보스가 바뀌었으면 지금 서 있는 것이 맞는다.
function Rules.landFinale(profile: Profile, session: Session, roll: Roll, now: number): (ShotResult?, Loot?)
	local finale = session.finale
	if not finale or now < finale.at then
		return nil, nil
	end
	session.finale = nil
	local again = (finale.echo or 0) > 0
	if again then
		-- 쌍둥이 한 방: 조금 뒤에 한 번 더 떨어진다. 그것은 또 부르지 않는다.
		session.finale = {
			at = now + Config.Storm.finaleDelay,
			slot = finale.slot,
			damage = math.floor(finale.damage * (finale.echo :: number)),
			shotId = finale.shotId,
			place = finale.place,
		}
	end
	local at: Types.Place = finale.place or "castle"
	if at ~= "castle" then
		local field = newFieldResult(profile, session, at)
		if field then
			field.shotId = finale.shotId
			field.finale = true
			field.again = again
			strikeField(profile, session, at, field, finale.damage, now)
			field.againAt = echoAt(session, now)
		end
		return field, nil
	end
	local result = newResult(profile, session, finale.slot, now)
	result.shotId = finale.shotId
	result.finale = true
	local loot = strike(profile, session, finale.slot, result, finale.damage, roll, now)
	feedToy(profile, session, finale.slot, result, false, loot ~= nil and loot.arrow > 0, now)
	result.again = again
	result.againAt = echoAt(session, now)
	return result, loot
end

-- 화살이나 성의 번호로 쓸 수 있는 값인가.
local function validNumber(n: any): boolean
	return type(n) == "number" and n % 1 == 0 and n >= 1 and n <= Config.MAX_STAGE
end

-- 화살 강화. 성공하면 true, 못 하면 false와 까닭.
function Rules.enhance(profile: Profile, tier: number): (boolean, string)
	if not validNumber(tier) then
		return false, "없는 화살입니다"
	end
	if not Profile.owns(profile, tier) then
		return false, "가지고 있지 않은 화살입니다"
	end
	local cost = Formulas.enhanceCost(Formulas.enhOf(profile, tier))
	if not cost then
		return false, "더 강화할 수 없습니다"
	end
	if Formulas.matsOf(profile, tier) < cost then
		return false, Korean.subject(Formulas.arrowDef(tier).matName) .. " 부족합니다"
	end
	if tier <= Config.TIERS then
		profile.mats[tier] -= cost
		profile.enh[tier] += 1
	else
		profile.tierMats -= cost
		profile.tierEnh += 1
	end
	return true, ""
end

function Rules.upgradeSpeed(profile: Profile): (boolean, string)
	local cost = Formulas.speedCost(profile.speedLv)
	if not cost then
		return false, "공격 속도가 최고입니다"
	end
	if profile.gold < cost then
		return false, "골드가 부족합니다"
	end
	profile.gold -= cost
	profile.speedLv += 1
	return true, ""
end

function Rules.upgradeCrit(profile: Profile): (boolean, string)
	local cost = Formulas.critCost(profile.critLv)
	if not cost then
		return false, "치명타가 최고입니다"
	end
	if profile.gold < cost then
		return false, "골드가 부족합니다"
	end
	profile.gold -= cost
	profile.critLv += 1
	return true, ""
end

-- 폭풍을 강화할 수 있는가(정한 성의 문을 부순 뒤).
function Rules.stormUnlocked(profile: Profile): boolean
	-- 시작 화살로 앞쪽 성을 건너뛴 사람은 이미 그 너머에 있다.
	return profile.gates[Config.Storm.unlockStage] == true or Profile.bestOwned(profile) > Config.Storm.unlockStage
end

function Rules.upgradeStorm(profile: Profile): (boolean, string)
	if not Rules.stormUnlocked(profile) then
		return false, string.format("%d번 성문을 부수면 열립니다", Config.Storm.unlockStage)
	end
	local cost = Formulas.stormCost(profile.stormLv)
	if not cost then
		return false, "폭풍이 최고입니다"
	end
	if profile.gold < cost then
		return false, "골드가 부족합니다"
	end
	profile.gold -= cost
	profile.stormLv += 1
	return true, ""
end

function Rules.upgradePower(profile: Profile): (boolean, string)
	local cost = Formulas.powerCost(profile.powerLv)
	if not cost then
		return false, "화살 힘이 최고입니다"
	end
	if profile.gold < cost then
		return false, "골드가 부족합니다"
	end
	profile.gold -= cost
	profile.powerLv += 1
	return true, ""
end

function Rules.upgradeMagnet(profile: Profile): (boolean, string)
	local cost = Formulas.magnetCost(profile.magnetLv)
	if not cost then
		return false, "골드 자석이 최고입니다"
	end
	if profile.gold < cost then
		return false, "골드가 부족합니다"
	end
	profile.gold -= cost
	profile.magnetLv += 1
	return true, ""
end

function Rules.upgradeBlast(profile: Profile): (boolean, string)
	local cost = Formulas.blastCost(profile.blastLv)
	if not cost then
		return false, "폭발이 최고입니다"
	end
	if profile.crystals < cost then
		return false, "수정이 부족합니다"
	end
	profile.crystals -= cost
	profile.blastLv += 1
	return true, ""
end

function Rules.upgradeEye(profile: Profile): (boolean, string)
	local cost = Formulas.eyeCost(profile.eyeLv)
	if not cost then
		return false, "재료 눈썰미가 최고입니다"
	end
	if profile.crystals < cost then
		return false, "수정이 부족합니다"
	end
	profile.crystals -= cost
	profile.eyeLv += 1
	return true, ""
end

function Rules.upgradeFinale(profile: Profile): (boolean, string)
	local cost = Formulas.finaleCost(profile.finaleLv)
	if not cost then
		return false, "큰 한 방이 최고입니다"
	end
	if profile.crystals < cost then
		return false, "수정이 부족합니다"
	end
	profile.crystals -= cost
	profile.finaleLv += 1
	return true, ""
end

-- 골드로 사는 강화 하나: 지금 단계에서 드는 값(못 사면 nil)과 사는 함수.
type Upgrade = { name: string, cost: (Profile) -> number?, buy: (Profile) -> (boolean, string) }
local GOLD_UPGRADES: { Upgrade } = {
	{
		name = "공격 속도",
		cost = function(profile: Profile)
			return Formulas.speedCost(profile.speedLv)
		end,
		buy = Rules.upgradeSpeed,
	},
	{
		name = "치명타",
		cost = function(profile: Profile)
			return Formulas.critCost(profile.critLv)
		end,
		buy = Rules.upgradeCrit,
	},
	{
		name = "골드 자석",
		cost = function(profile: Profile)
			return Formulas.magnetCost(profile.magnetLv)
		end,
		buy = Rules.upgradeMagnet,
	},
	{
		name = "화살 힘",
		cost = function(profile: Profile)
			return Formulas.powerCost(profile.powerLv)
		end,
		buy = Rules.upgradePower,
	},
	{
		name = "폭풍 길이",
		cost = function(profile: Profile)
			return if Rules.stormUnlocked(profile) then Formulas.stormCost(profile.stormLv) else nil
		end,
		buy = Rules.upgradeStorm,
	},
}

-- 수정으로 사는 강화. 모양은 위와 같다.
local CRYSTAL_UPGRADES: { Upgrade } = {
	{
		name = "폭발",
		cost = function(profile: Profile)
			return Formulas.blastCost(profile.blastLv)
		end,
		buy = Rules.upgradeBlast,
	},
	{
		name = "재료 눈썰미",
		cost = function(profile: Profile)
			return Formulas.eyeCost(profile.eyeLv)
		end,
		buy = Rules.upgradeEye,
	},
	{
		name = "큰 한 방",
		cost = function(profile: Profile)
			return Formulas.finaleCost(profile.finaleLv)
		end,
		buy = Rules.upgradeFinale,
	},
}

-- 다음에 살 가장 싼 것과 그 값. 더 살 것이 없으면 nil.
local function cheapest(profile: Profile, list: { Upgrade }): (Upgrade?, number)
	local best: Upgrade? = nil
	local bestCost = math.huge
	for _, upgrade in list do
		local cost = upgrade.cost(profile)
		if cost and cost < bestCost then
			best = upgrade
			bestCost = cost
		end
	end
	return best, bestCost
end

-- 끝난 일의 수만큼 골드를 주고, 준 골드를 돌려준다.
local function payDaily(profile: Profile, count: number): number
	local _, cost = cheapest(profile, GOLD_UPGRADES)
	if count == 0 or cost == math.huge then
		return 0
	end
	local gold = math.ceil(cost / 2) * count
	addGold(profile, gold)
	return gold
end

-- 쏜 결과를 오늘의 일에 더한다. 일 하나가 끝나면 다음에 살 가장 싼 강화 반 번어치의 골드를 준다.
function Rules.noteDaily(profile: Profile, result: ShotResult, loot: Loot?): { Daily.Done }
	local done = Daily.note(profile, result, loot)
	local gold = payDaily(profile, #done)
	if gold > 0 then
		result.daily = gold
		result.totalGold = profile.gold
	end
	return done
end

-- 거인을 도운 것을 오늘의 일에 더한다.
function Rules.noteGiant(profile: Profile): { Daily.Done }
	local done = Daily.noteGiant(profile)
	payDaily(profile, #done)
	return done
end

-- 맞힌 결과를 경험치로 더한다. 오른 레벨 수를 돌려주고, 결과 표에 지금 레벨을 적는다.
--   어디서든 맞히고 있으면 1초에 steady 씩. 그 위에, 맨 앞의 성과 짐이 있는 섬에서는 부순 조각 하나가 1.
--   둘을 더한 것은 1초에 most 까지만 쌓이는 주머니에서 나간다. 그래서 낮은 성에서 쏟아지는 조각은 이득이 아니고,
--   막힌 성을 오래 두드려도 막대는 오른다. 황금 보스와 새 화살은 주머니 밖에서 준다.
function Rules.noteXp(profile: Profile, session: Session, result: ShotResult, loot: Loot?, now: number): number
	if result.kind == Rules.KIND_MISS or result.kind == Rules.KIND_BLOCKED then
		return 0
	end
	local level = Config.Level
	local gap = math.max(0, now - session.xpAt)
	session.xpAt = now
	session.xpRoom = math.min(level.purse, session.xpRoom + gap * level.most)
	local take = math.min(session.xpRoom, math.min(gap, 1) * level.steady + (if session.xpFront then result.cells + result.crushed else 0))
	session.xpRoom -= take
	session.xpPart += take
	local xp = math.floor(session.xpPart + 1e-9)
	session.xpPart = math.max(0, session.xpPart - xp)
	if loot and loot.golden and session.xpFront then
		xp += level.golden
	end
	if loot and loot.arrow > 0 then
		xp += level.arrow
	end
	if xp <= 0 then
		return 0
	end
	local ups = Skills.gain(profile, xp)
	result.level = profile.level
	result.xp = profile.xp
	return ups
end

-- 날이 바뀌었으면 새 카드를 놓는다. 첫 환생 전에는 배울 것이 많으므로 오늘의 일이 없다.
function Rules.turnDaily(profile: Profile, now: number): boolean
	if profile.rebirths == 0 then
		return false
	end
	return Daily.turn(profile, now, function(place: string): boolean
		return Rules.placeOpen(profile, place :: Types.Place)
	end)
end

-- 지금 살 수 있는 가장 싼 강화. 없으면 nil.
local function affordable(profile: Profile): Upgrade?
	local gold, goldCost = cheapest(profile, GOLD_UPGRADES)
	if gold and goldCost <= profile.gold then
		return gold
	end
	local crystal, crystalCost = cheapest(profile, CRYSTAL_UPGRADES)
	return if crystal and crystalCost <= profile.crystals then crystal else nil
end

-- 다음 강화에 모자란 것. 그곳에 가면 얻는 것만 답한다: 마차 길은 골드, 채석장은 든 화살의 재료(다 됐으면 수정).
-- 강화 이름, 모자란 것의 이름, 모자란 수. 모자라지 않거나 더 살 것이 없으면 nil.
export type Need = { upgrade: string, what: string, short: number }
function Rules.needAt(profile: Profile, place: Types.Place): Need?
	if place == "wagon" then
		local upgrade, cost = cheapest(profile, GOLD_UPGRADES)
		if upgrade and cost > profile.gold then
			return { upgrade = upgrade.name, what = "골드", short = cost - profile.gold }
		end
		return nil
	elseif place ~= "rock" then
		return nil
	end
	local tier = profile.equipped
	local cost = Formulas.enhanceCost(Formulas.enhOf(profile, tier))
	local have = Formulas.matsOf(profile, tier)
	if cost and cost > have then
		return { upgrade = "화살 강화", what = Formulas.arrowDef(tier).matName, short = cost - have }
	end
	local upgrade, price = cheapest(profile, CRYSTAL_UPGRADES)
	if upgrade and price > profile.crystals then
		return { upgrade = upgrade.name, what = "수정", short = price - profile.crystals }
	end
	return nil
end

local function canEnhanceHeld(profile: Profile): boolean
	local cost = Formulas.enhanceCost(Formulas.enhOf(profile, profile.equipped))
	return cost ~= nil and Formulas.matsOf(profile, profile.equipped) >= cost
end

-- 살 수 있는 강화가 하나라도 있는가.
function Rules.canBuyAny(profile: Profile): boolean
	return canEnhanceHeld(profile) or affordable(profile) ~= nil
end

-- 살 수 있는 것을 모두 산다: 든 화살 강화를 먼저, 그다음 싼 것부터. 산 횟수를 돌려준다.
function Rules.buyAll(profile: Profile): number
	local count = 0
	while canEnhanceHeld(profile) do
		Rules.enhance(profile, profile.equipped)
		count += 1
	end
	local upgrade = affordable(profile)
	while upgrade do
		upgrade.buy(profile)
		count += 1
		upgrade = affordable(profile)
	end
	return count
end

-- 싸울 성을 고른다. 이번 판에 가진 화살의 번호까지만 갈 수 있다.
-- 10번 자리의 성은 여기서 바뀐다. 이미 그 성이면 그대로 둔다(체력이 다시 차지 않는다).
-- now 를 주면 떠나는 성의 황금 보스가 기다린다.
function Rules.goStage(profile: Profile, session: Session, n: number, now: number?): (boolean, string)
	if not validNumber(n) then
		return false, "없는 성입니다"
	end
	if n > Profile.bestOwned(profile) then
		return false, "아직 갈 수 없는 성입니다"
	end
	if now then
		standAt(session, math.min(n, Config.TIERS), now)
	end
	if n >= Config.TIERS and n ~= session.deep then
		session.climb = false -- 차례를 기다리지 않고 바로 갔다
		local slot = Config.TIERS
		if now then
			holdGolden(session, slot, now)
		end
		session.left[session.deep] = {
			gate = session.gateHp[slot],
			boss = session.bossHp[slot],
			goldenEnd = session.goldenEnd[slot],
			held = session.held[slot],
		}
		setDeep(profile, session, n)
		local left = session.left[n]
		if left then
			session.left[n] = nil
			if not profile.gates[slot] then
				session.gateHp[slot] = left.gate
			end
			session.bossHp[slot] = left.boss
			session.held[slot] = left.held
			session.goldenEnd[slot] = left.goldenEnd -- 달아날 때가 지났으면 다음에 맞힐 때 보통 보스로 바뀐다
		end
	end
	return true, ""
end

-- 쏘고 있던 시간만큼 활시위가 닳는다. 빗나가도 센다.
function Rules.wear(profile: Profile, seconds: number)
	profile.wear = math.min(Formulas.wearNeed(profile.rebirths), profile.wear + seconds)
	Pace.tick(profile, seconds)
end

-- 이제까지 가장 높았던 힘을 고쳐 적고, 지금 빛의 단계를 돌려준다.
function Rules.touchPeak(profile: Profile): number
	profile.peak = math.min(Profile.MAX_NUMBER, math.max(profile.peak, Formulas.dps(profile)))
	return Formulas.lightLevel(profile.peak)
end

function Rules.canRebirth(profile: Profile): boolean
	return Profile.bestOwned(profile) >= Config.Rebirth.tier and profile.wear >= Formulas.wearNeed(profile.rebirths)
end

-- 환생: 별을 받고 이번 판의 것을 지운다. 받은 별을 돌려준다.
-- 자료와 접속 자료를 한 번에 바꾸므로, 폭풍이나 떨어지던 큰 한 방이 새 판으로 넘어오지 않는다.
function Rules.rebirth(profile: Profile, session: Session, now: number): (boolean, string, number)
	local reached = Profile.bestOwned(profile)
	if reached < Config.Rebirth.tier then
		return false, Korean.object(Formulas.arrowDef(Config.Rebirth.tier).name) .. " 얻으면 환생할 수 있습니다", 0
	end
	if not Rules.canRebirth(profile) then
		return false, "활시위가 더 닳아야 환생할 수 있습니다", 0
	end

	Rules.fillLoad(profile, session.place, now)
	local own = Formulas.ownReach(profile, reached)
	local stars = Formulas.rebirthStars(reached, own, profile.record, profile.frag)
	profile.stars += stars
	profile.rebirths += 1
	profile.record = math.max(profile.record, own)
	profile.frag = 0
	Skills.gain(profile, Config.Level.rebirth)
	profile.wear = 0
	Pace.turn(profile)

	profile.gold = 0
	profile.critLv = 0
	profile.powerLv = 0
	profile.magnetLv = 0
	profile.stormLv = 0
	for i = 1, Config.TIERS do
		profile.owned[i] = i == 1
		profile.mats[i] = 0
		profile.enh[i] = 0
		profile.gates[i] = false
		profile.pity[i] = 0
	end
	profile.tier = 0
	profile.tierEnh = 0
	profile.tierMats = 0
	profile.tierPity = 0
	profile.tierAt = 0
	profile.tierGate = 0
	profile.leapt = 0
	profile.leapPower = 1
	profile.rampage = 0
	profile.gift = 0
	profile.equipped = 1
	grantArrow(profile, Formulas.startArrow(profile))

	local streak = session.goldenStreak
	local fresh = Rules.newSession(profile)
	session.deep = fresh.deep
	session.gateHp = fresh.gateHp
	session.bossHp = fresh.bossHp
	session.charge = fresh.charge
	session.stormEnd = 0
	session.goldenEnd = fresh.goldenEnd
	session.held = fresh.held
	session.at = 0
	session.goldenStreak = streak
	session.left = {}
	session.finale = nil
	session.greeted = fresh.greeted
	session.rain = fresh.rain
	session.toys = {}
	-- 짐은 남지만, 지난 판의 체력으로 서 있던 것은 치운다. 그곳에 서 있었으면 성으로 돌아온다.
	session.place = "castle"
	session.fields = fresh.fields
	session.rushEnd = 0
	session.rushLeft = 0
	session.rampageAt = 0
	session.climb = false
	session.topple = 0
	session.twin = false
	session.chain = 0
	session.quiet = fresh.quiet
	session.first = fresh.first
	return true, "", stars
end

-- 별 강화. 시작 화살은 이번 판에도 바로 준다(더 높은 화살을 이미 가졌으면 다음 판부터).
function Rules.upgradeStar(profile: Profile, session: Session, id: string): (boolean, string)
	if type(id) ~= "string" or not Formulas.starDef(id) then
		return false, "없는 별 강화입니다"
	end
	local cost = Formulas.starCost(profile, id)
	if not cost then
		return false, "기록을 더 올리면 열립니다"
	end
	if profile.stars < cost then
		return false, "별이 부족합니다"
	end
	profile.stars -= cost
	profile.starLv[id] = Formulas.starLevel(profile, id) + 1
	if id == "start" then
		local before = Profile.bestOwned(profile)
		local start = Formulas.startArrow(profile)
		if start > before then
			grantArrow(profile, start)
			followBest(profile, session, before)
		end
	end
	return true, ""
end

-- 별을 싼 것부터 모두 쓴다. 산 횟수를 돌려준다.
function Rules.spendStars(profile: Profile, session: Session): number
	local count = 0
	while true do
		local pick = ""
		local pickCost = math.huge
		for _, def in Config.Stars do
			local cost = Formulas.starCost(profile, def.id)
			if cost and cost < pickCost then
				pick = def.id
				pickCost = cost
			end
		end
		if pick == "" or profile.stars < pickCost then
			return count
		end
		Rules.upgradeStar(profile, session, pick)
		count += 1
	end
end

-- 시험 도구에서 쓴다: 다음 화살을 바로 준다.
function Rules.giveNext(profile: Profile, session: Session): boolean
	local before = Profile.bestOwned(profile)
	if before >= Config.MAX_STAGE then
		return false
	end
	grantArrow(profile, before + 1)
	followBest(profile, session, before)
	return true
end

-- 시험 도구에서 쓴다: 지금 성의 다음 보스가 새 화살을 꼭 준다.
function Rules.nextIsSure(profile: Profile): boolean
	local best = Profile.bestOwned(profile)
	local special = Rules.specialDrop(profile, best)
	if not special or special.arrow == 0 then
		return false
	end
	setPity(profile, best, special.pity)
	return true
end

function Rules.equipArrow(profile: Profile, tier: number): (boolean, string)
	if not validNumber(tier) then
		return false, "없는 화살입니다"
	end
	if not Profile.owns(profile, tier) then
		return false, "가지고 있지 않은 화살입니다"
	end
	profile.equipped = tier
	return true, ""
end

-- 스킨을 쓸 수 있는지: 기본, 보스에게서 얻은 것, 게임패스로 산 것.
function Rules.ownsSkin(profile: Profile, paidSkins: { [string]: boolean }, id: string): boolean
	local def = Profile.skinDef(id)
	if not def then
		return false
	end
	if def.source == "free" then
		return true
	end
	if def.source == "boss" then
		return Profile.hasEarnedSkin(profile, id)
	end
	return paidSkins[id] == true
end

function Rules.equipSkin(profile: Profile, paidSkins: { [string]: boolean }, id: string): (boolean, string)
	if type(id) ~= "string" or not Profile.skinDef(id) then
		return false, "없는 스킨입니다"
	end
	if not Rules.ownsSkin(profile, paidSkins, id) then
		return false, "아직 가지지 않은 스킨입니다"
	end
	profile.skin = id
	return true, ""
end

return Rules
