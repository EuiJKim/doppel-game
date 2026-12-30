--!strict
-- 게임 규칙. 화면이나 통신과 상관없이 "무슨 일이 일어나는가"만 정한다.
-- 서버가 이 함수들로 진행 자료를 바꾸고, 시험 코드도 같은 함수를 쓴다.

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

local Rules = {}

Rules.KIND_MISS = 0
Rules.KIND_GATE = 1
Rules.KIND_BOSS = 2
Rules.KIND_BLOCKED = 3

-- 접속했을 때의 성문/보스 체력. 이미 부순 성문은 0이다.
function Rules.newSession(profile: Profile): Session
	local gateHp = table.create(Config.TIERS, 0)
	local bossHp = table.create(Config.TIERS, 0)
	for i = 1, Config.TIERS do
		local stage = Config.Stages[i]
		gateHp[i] = if profile.gates[i] then 0 else stage.gateHp
		bossHp[i] = stage.bossHp
	end
	return { gateHp = gateHp, bossHp = bossHp }
end

-- 보스를 잡았을 때 받는 것을 정하고 진행 자료에 더한다.
function Rules.rollLoot(profile: Profile, stageIndex: number, roll: Roll): Loot
	local stage = Config.Stages[stageIndex]

	local span = stage.matMax - stage.matMin + 1
	local mats = stage.matMin + math.min(span - 1, math.floor(roll() * span))

	profile.gold += stage.gold
	profile.mats[stageIndex] += mats
	profile.kills[stageIndex] += 1

	local loot: Loot = {
		stage = stageIndex,
		gold = stage.gold,
		mats = mats,
		matTier = stageIndex,
		arrow = 0,
		skin = "",
		pity = 0,
		pityMax = stage.pity,
		kills = profile.kills[stageIndex],
		guaranteed = false,
	}

	-- 이 보스의 특별 드롭: 다음 화살, 마지막 보스는 스킨.
	local nextArrow = stageIndex + 1
	local wantsArrow = nextArrow <= Config.TIERS and not profile.owned[nextArrow]
	local wantsSkin = nextArrow > Config.TIERS and not Profile.hasEarnedSkin(profile, Config.BOSS_SKIN)

	if wantsArrow or wantsSkin then
		local streak = profile.pity[stageIndex] + 1
		local guaranteed = stage.pity > 0 and streak >= stage.pity
		local won = guaranteed or roll() < stage.dropChance
		if won then
			profile.pity[stageIndex] = 0
			loot.guaranteed = guaranteed
			if wantsArrow then
				profile.owned[nextArrow] = true
				loot.arrow = nextArrow
				-- 새 화살은 강화 0이어도 이전 화살 최고 강화보다 세므로 바로 바꿔 든다.
				if nextArrow > profile.equipped then
					profile.equipped = nextArrow
				end
			else
				table.insert(profile.skins, Config.BOSS_SKIN)
				loot.skin = Config.BOSS_SKIN
			end
		else
			profile.pity[stageIndex] = streak
			loot.pity = streak
		end
	end

	return loot
end

-- 화살 한 발을 n번 성의 목표에 적용한다. 보스가 쓰러지면 loot도 함께 돌려준다.
-- 보스는 쓰러지는 즉시 체력이 가득 찬 채로 다시 나온다.
function Rules.resolveShot(profile: Profile, session: Session, stageIndex: number, roll: Roll): (ShotResult, Loot?)
	local stage = Config.Stages[stageIndex]
	local result: ShotResult = {
		kind = Rules.KIND_MISS,
		stage = stageIndex,
		damage = 0,
		crit = false,
		hp = 0,
		maxHp = 0,
		flag = false,
	}
	if not stage then
		return result, nil
	end

	local gateBroken = profile.gates[stageIndex]
	result.maxHp = if gateBroken then stage.bossHp else stage.gateHp
	result.hp = if gateBroken then session.bossHp[stageIndex] else session.gateHp[stageIndex]

	if not Formulas.canDamageStage(profile.equipped, stageIndex) then
		result.kind = Rules.KIND_BLOCKED
		return result, nil
	end

	local damage = Formulas.arrowDamage(profile.equipped, profile.enh[profile.equipped])
	local crit = roll() < Formulas.critChance(profile.critLv)
	if crit then
		damage *= Config.Crit.multiplier
	end
	result.damage = damage
	result.crit = crit

	if not gateBroken then
		local hp = math.max(0, session.gateHp[stageIndex] - damage)
		session.gateHp[stageIndex] = hp
		result.kind = Rules.KIND_GATE
		result.hp = hp
		if hp <= 0 then
			profile.gates[stageIndex] = true
			session.bossHp[stageIndex] = stage.bossHp
			result.flag = true
		end
		return result, nil
	end

	local hp = math.max(0, session.bossHp[stageIndex] - damage)
	result.kind = Rules.KIND_BOSS
	result.hp = hp
	if hp > 0 then
		session.bossHp[stageIndex] = hp
		return result, nil
	end

	result.flag = true
	session.bossHp[stageIndex] = stage.bossHp
	return result, Rules.rollLoot(profile, stageIndex, roll)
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
