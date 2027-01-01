--!strict
-- 게임 규칙. 화면이나 통신과 상관없이 "무슨 일이 일어나는가"만 정한다.
-- 서버가 이 함수들로 진행 자료를 바꾸고, 시험 코드도 같은 함수를 쓴다.
-- 폭풍과 황금 보스는 시각이 필요하므로 부르는 쪽이 지금 시각(now, 초)을 준다.

local Config = require(script.Parent:WaitForChild("Config"))
local Formulas = require(script.Parent:WaitForChild("Formulas"))
local Korean = require(script.Parent:WaitForChild("Korean"))
local Profile = require(script.Parent:WaitForChild("Profile"))
local Types = require(script.Parent:WaitForChild("Types"))

type Profile = Types.Profile
type Session = Types.Session
type ShotResult = Types.ShotResult
type Loot = Types.Loot

-- 0 이상 1 미만의 고른 난수를 돌려주는 함수.
export type Roll = () -> number

-- 보스가 확률로 주는 특별한 것 하나.
export type Special = {
	arrow: number, -- 화살 번호. 스킨이면 0
	skin: string, -- 스킨 id. 화살이면 ""
	chance: number,
	pity: number,
}

local Rules = {}

Rules.KIND_MISS = 0
Rules.KIND_GATE = 1
Rules.KIND_BOSS = 2
Rules.KIND_BLOCKED = 3

-- 접속했을 때의 성문/보스 체력. 이미 부순 성문은 0이다. 폭풍 게이지는 조금 찬 채로 시작한다.
function Rules.newSession(profile: Profile): Session
	local gateHp = table.create(Config.TIERS, 0)
	local bossHp = table.create(Config.TIERS, 0)
	for i = 1, Config.TIERS do
		local stage = Config.Stages[i]
		gateHp[i] = if profile.gates[i] then 0 else stage.gateHp
		bossHp[i] = stage.bossHp
	end
	return {
		gateHp = gateHp,
		bossHp = bossHp,
		charge = Config.Storm.startCharge,
		stormEnd = 0,
		goldenEnd = table.create(Config.TIERS, 0),
		goldenStreak = 0,
		finale = nil,
	}
end

function Rules.copySession(session: Session): Session
	return {
		gateHp = table.clone(session.gateHp),
		bossHp = table.clone(session.bossHp),
		charge = session.charge,
		stormEnd = session.stormEnd,
		goldenEnd = table.clone(session.goldenEnd),
		goldenStreak = session.goldenStreak,
		finale = if session.finale then table.clone(session.finale) else nil,
	}
end

-- 지금 이 보스가 줄 수 있는 특별한 것: 다음 화살이 먼저이고, 그 화살을 가진 뒤에는 보스 스킨. 다 얻었으면 nil.
function Rules.specialDrop(profile: Profile, stageIndex: number): Special?
	local stage = Config.Stages[stageIndex]
	local nextArrow = stageIndex + 1
	if nextArrow <= Config.TIERS and not profile.owned[nextArrow] then
		return { arrow = nextArrow, skin = "", chance = stage.dropChance, pity = stage.pity }
	end
	for _, def in Config.BossSkins do
		if def.stage == stageIndex and not Profile.hasEarnedSkin(profile, def.id) then
			return { arrow = 0, skin = def.id, chance = def.chance, pity = def.pity }
		end
	end
	return nil
end

-- 보스를 잡았을 때 받는 것을 정하고 진행 자료에 더한다. golden은 황금 보스였는지.
-- 골드의 절반은 갑옷 조각이 이미 주었으므로 여기서는 나머지만 준다.
function Rules.rollLoot(profile: Profile, stageIndex: number, roll: Roll, golden: boolean?): Loot
	local stage = Config.Stages[stageIndex]
	local isGolden = golden == true

	local span = stage.matMax - stage.matMin + 1
	local mats = stage.matMin + math.min(span - 1, math.floor(roll() * span))
	if isGolden then
		mats += Config.Golden.matBonus
	end
	local total = Formulas.bossGold(stageIndex, isGolden)
	local gold = total - math.floor(total / 2)

	profile.gold += gold
	profile.mats[stageIndex] += mats
	profile.kills[stageIndex] += 1

	local loot: Loot = {
		stage = stageIndex,
		gold = gold,
		mats = mats,
		matTier = stageIndex,
		arrow = 0,
		skin = "",
		pity = 0,
		pityMax = stage.pity,
		kills = profile.kills[stageIndex],
		golden = isGolden,
		guaranteed = false,
	}

	local special = Rules.specialDrop(profile, stageIndex)
	if not special then
		return loot
	end
	loot.pityMax = special.pity
	local streak = profile.pity[stageIndex] + 1
	local guaranteed = special.pity > 0 and streak >= special.pity
	local won = guaranteed or roll() < special.chance
	if not won then
		profile.pity[stageIndex] = streak
		loot.pity = streak
		return loot
	end
	profile.pity[stageIndex] = 0
	loot.guaranteed = guaranteed
	if special.arrow > 0 then
		profile.owned[special.arrow] = true
		loot.arrow = special.arrow
		-- 새 화살은 강화 0이어도 이전 화살 최고 강화보다 세므로 바로 바꿔 든다.
		if special.arrow > profile.equipped then
			profile.equipped = special.arrow
		end
	else
		table.insert(profile.skins, special.skin)
		loot.skin = special.skin
	end
	return loot
end

-- 새 보스를 세운다. 가끔 황금 보스가 나온다. allowGolden이 false면(새 화살을 얻어 떠날 때) 보통 보스만.
local function spawnBoss(profile: Profile, session: Session, stageIndex: number, roll: Roll, now: number, allowGolden: boolean)
	local golden = false
	if allowGolden then
		local limit = if profile.goldenSeen then Config.Golden.pity else Config.Golden.first
		-- 이번에 나오는 보스가 몇 마리째인지: 연달아 잡은 보통 보스 + 지금 나오는 것.
		golden = session.goldenStreak + 1 >= limit or roll() < Config.Golden.chance
	end
	if golden then
		profile.goldenSeen = true
		session.goldenStreak = 0
	end
	session.goldenEnd[stageIndex] = if golden then now + Config.Golden.seconds else 0
	session.bossHp[stageIndex] = Formulas.bossHp(stageIndex, golden)
end

-- 체력이 before에서 after로 줄 때 떨어지는 조각 수와 그 조각들이 주는 골드.
-- 골드는 "지금까지 준 합"의 차이로 구하므로 여러 조각을 한꺼번에 넘어도 빠지거나 두 번 나오지 않는다.
local function breakCells(cells: number, before: number, after: number, maxHp: number, gold: number): (number, number)
	local goneBefore = Formulas.cellsGone(cells, before, maxHp)
	local goneAfter = Formulas.cellsGone(cells, after, maxHp)
	return goneAfter - goneBefore, Formulas.goldForCells(gold, cells, goneAfter) - Formulas.goldForCells(gold, cells, goneBefore)
end

-- 지금 폭풍 중인가.
function Rules.inStorm(session: Session, now: number): boolean
	return now < session.stormEnd
end

-- 아직 아무 일도 없는 결과 표. 지금 목표의 체력과 황금 보스인지를 적어 둔다.
local function newResult(profile: Profile, session: Session, stageIndex: number, now: number): ShotResult
	local stage = Config.Stages[stageIndex]
	local result: ShotResult = {
		shotId = 0,
		forks = 0,
		cells = 0,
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
	if session.goldenEnd[stageIndex] > 0 and now >= session.goldenEnd[stageIndex] then
		session.goldenEnd[stageIndex] = 0
		session.bossHp[stageIndex] = stage.bossHp
	end

	local gateBroken = profile.gates[stageIndex]
	local golden = gateBroken and session.goldenEnd[stageIndex] > 0
	local maxHp = if gateBroken then Formulas.bossHp(stageIndex, golden) else stage.gateHp
	result.maxHp = maxHp
	result.hp = if gateBroken then session.bossHp[stageIndex] else session.gateHp[stageIndex]
	result.golden = golden
	result.goldenEnd = if golden then session.goldenEnd[stageIndex] else 0
	return result
end

-- 지금 목표에 피해를 준다: 조각과 골드, 성문이 부서짐, 보스가 쓰러지고 새로 섬.
local function strike(profile: Profile, session: Session, result: ShotResult, damage: number, roll: Roll, now: number): Loot?
	local stageIndex = result.stage
	local stage = Config.Stages[stageIndex]
	local golden = result.golden
	local before = result.hp
	local hp = math.max(0, before - damage)
	result.damage = damage
	result.hp = hp
	result.flag = hp <= 0

	if not profile.gates[stageIndex] then
		result.kind = Rules.KIND_GATE
		result.cells, result.gold = breakCells(stage.gateCells, before, hp, result.maxHp, stage.gold)
		profile.gold += result.gold
		result.totalGold = profile.gold
		session.gateHp[stageIndex] = hp
		if result.flag then
			profile.gates[stageIndex] = true
			session.goldenEnd[stageIndex] = 0
			session.bossHp[stageIndex] = stage.bossHp
		end
		return nil
	end

	result.kind = Rules.KIND_BOSS
	local armorGold = math.floor(Formulas.bossGold(stageIndex, golden) / 2)
	result.cells, result.gold = breakCells(stage.armorCells, before, hp, result.maxHp, armorGold)
	profile.gold += result.gold
	if not result.flag then
		session.bossHp[stageIndex] = hp
		result.totalGold = profile.gold
		return nil
	end

	local loot = Rules.rollLoot(profile, stageIndex, roll, golden)
	result.totalGold = profile.gold
	if not golden then
		session.goldenStreak += 1
	end
	spawnBoss(profile, session, stageIndex, roll, now, loot.arrow == 0)
	result.goldenEnd = session.goldenEnd[stageIndex]
	result.golden = result.goldenEnd > 0
	return loot
end

-- 한 번 쏜 것(갈래 모두)을 n번 성의 목표에 적용한다. 보스가 쓰러지면 loot도 함께 돌려준다.
-- 보스는 쓰러지는 즉시 체력이 가득 찬 채로 다시 나온다.
function Rules.resolveShot(profile: Profile, session: Session, stageIndex: number, roll: Roll, now: number): (ShotResult, Loot?)
	local result = newResult(profile, session, stageIndex, now)
	if not Config.Stages[stageIndex] then
		return result, nil
	end

	local tier = profile.equipped
	local storming = Rules.inStorm(session, now)
	result.forks = Formulas.forks(tier, storming)
	if not Formulas.canDamageStage(tier, stageIndex) then
		result.kind = Rules.KIND_BLOCKED
		return result, nil
	end

	local damage = Formulas.arrowDamage(tier, profile.enh[tier]) * result.forks
	local crit = roll() < Formulas.critChance(profile.critLv)
	if crit then
		damage *= Config.Crit.multiplier
	end

	-- 폭풍: 맞힐 때마다 차고, 가득 차면 시작하고, 끝난 뒤 처음 맞힌 화살을 따라 큰 한 방이 떨어진다.
	-- 큰 한 방의 피해는 떨어지는 시간이 지난 뒤에 따로 들어간다(landFinale). 그동안 보통 화살은 차례대로 맞는다.
	if session.stormEnd > 0 and not storming then
		session.finale = {
			at = now + Config.Storm.finaleDelay,
			stage = stageIndex,
			damage = Formulas.finaleDamage(tier, profile.enh[tier], profile.speedLv),
			shotId = 0,
		}
		session.stormEnd = 0
		result.incoming = true
	elseif not storming then
		session.charge += Formulas.stormCharge(profile.speedLv)
		if session.charge >= 1 - 1e-9 then
			session.charge = 0
			session.stormEnd = now + Formulas.stormSeconds(profile.stormLv)
		end
	end
	result.charge = session.charge
	result.stormEnd = session.stormEnd
	result.crit = crit
	return result, strike(profile, session, result, damage, roll, now)
end

-- 떨어지던 큰 한 방이 닿을 때가 됐으면 피해를 준다. 아직이거나 없으면 nil.
-- 떨어지는 사이에 성문이 부서졌거나 보스가 바뀌었으면 지금 서 있는 것이 맞는다.
function Rules.landFinale(profile: Profile, session: Session, roll: Roll, now: number): (ShotResult?, Loot?)
	local finale = session.finale
	if not finale or now < finale.at then
		return nil, nil
	end
	session.finale = nil
	local result = newResult(profile, session, finale.stage, now)
	result.shotId = finale.shotId
	result.finale = true
	return result, strike(profile, session, result, finale.damage, roll, now)
end

-- 화살 강화. 성공하면 true, 못 하면 false와 까닭.
function Rules.enhance(profile: Profile, tier: number): (boolean, string)
	if type(tier) ~= "number" or tier % 1 ~= 0 or tier < 1 or tier > Config.TIERS then
		return false, "없는 화살입니다"
	end
	if not profile.owned[tier] then
		return false, "아직 얻지 못한 화살입니다"
	end
	local cost = Formulas.enhanceCost(profile.enh[tier])
	if not cost then
		return false, "더 강화할 수 없습니다"
	end
	if profile.mats[tier] < cost then
		return false, Korean.subject(Config.Arrows[tier].matName) .. " 부족합니다"
	end
	profile.mats[tier] -= cost
	profile.enh[tier] += 1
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
	return profile.gates[Config.Storm.unlockStage] == true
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

function Rules.equipArrow(profile: Profile, tier: number): (boolean, string)
	if type(tier) ~= "number" or tier % 1 ~= 0 or tier < 1 or tier > Config.TIERS then
		return false, "없는 화살입니다"
	end
	if not profile.owned[tier] then
		return false, "아직 얻지 못한 화살입니다"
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
