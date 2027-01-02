--!strict
-- 강화, 장착, 스킨 같은 요청을 받는다. 가능한지는 모두 서버에서 다시 확인한다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Codex = require(Shared:WaitForChild("Codex"))
local Config = require(Shared:WaitForChild("Config"))
local Daily = require(Shared:WaitForChild("Daily"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Korean = require(Shared:WaitForChild("Korean"))
local Net = require(Shared:WaitForChild("Net"))
local Profile = require(Shared:WaitForChild("Profile"))
local Rules = require(Shared:WaitForChild("Rules"))
local Shop = require(Shared:WaitForChild("Shop"))
local Skills = require(Shared:WaitForChild("Skills"))

local GiantService = require(script.Parent:WaitForChild("GiantService"))
local PlayerService = require(script.Parent:WaitForChild("PlayerService"))
local ShopService = require(script.Parent:WaitForChild("ShopService"))

local ActionService = {}

local GO_COOLDOWN = 0.5 -- 성을 옮기는 요청 사이의 시간(초)

-- 스튜디오에서 시험할 때만 쓰는 요청. 실제 서버에서는 무시한다.
local function debugAction(entry: PlayerService.Entry, name: string, arg: any): boolean
	local profile = entry.profile
	if name == "DebugGold" then
		profile.gold = math.min(Profile.MAX_NUMBER, math.max(100000, profile.gold * 10))
		for i = 1, Config.TIERS do
			profile.mats[i] += 100
		end
		profile.tierMats += 100
		profile.crystals += 100
		profile.load.wagon = Config.Field.wagon.load
		profile.load.rock = Config.Field.rock.load
		profile.wear = Formulas.wearNeed(profile.rebirths)
		return true
	elseif name == "DebugArrow" then
		return Rules.giveNext(profile, entry.session)
	elseif name == "DebugStorm" then
		-- 다음에 맞히면 폭풍이 시작하고, 다음에 나오는 보스는 황금 보스다.
		entry.session.charge = 1
		entry.session.goldenStreak = Config.Golden.pity
		return true
	elseif name == "ShopTest" then
		return ShopService.test(entry, arg) -- 게임 패스를 만들기 전에 꾸미기를 켜 본다
	elseif name == "DebugGiant" then
		GiantService.summon() -- 정각을 기다리지 않고 부른다
		return false
	elseif name == "DebugLeap" then
		-- 다음에 쓰러뜨리는 보스가 새 화살을 주고, 그 화살이 3단계를 뛴다.
		profile.leapWait[2] = Config.Leap.threeMost
		return Rules.nextIsSure(profile)
	elseif name == "DebugLevel" then
		Skills.gain(profile, Skills.need(profile.level) - profile.xp)
		return true
	elseif name == "DebugReset" then
		local calm = entry.profile.calm
		entry.profile = Profile.new()
		entry.profile.calm = calm -- 눈을 위한 설정은 진행이 아니다
		entry.session = Rules.newSession(entry.profile)
		PlayerService.bring(entry, 1, true)
		return true
	end
	return false
end

local function onAction(player: Player, name: any, arg: any)
	local entry = PlayerService.get(player)
	if not entry or not entry.loaded then
		return
	end
	if type(name) ~= "string" then
		return
	end

	-- 너무 잦은 요청은 버린다.
	local now = os.clock()
	local limit = Config.Combat.actionsPerSecond
	entry.actionTokens = math.min(limit, entry.actionTokens + (now - entry.actionAt) * limit)
	entry.actionAt = now
	if entry.actionTokens < 1 then
		return
	end
	entry.actionTokens -= 1

	local profile = entry.profile
	local ok, message = false, ""
	if name == "Enhance" then
		ok, message = Rules.enhance(profile, arg)
	elseif name == "Speed" then
		ok, message = Rules.upgradeSpeed(profile)
	elseif name == "Crit" then
		ok, message = Rules.upgradeCrit(profile)
	elseif name == "Storm" then
		ok, message = Rules.upgradeStorm(profile)
	elseif name == "Power" then
		ok, message = Rules.upgradePower(profile)
	elseif name == "Magnet" then
		ok, message = Rules.upgradeMagnet(profile)
	elseif name == "Blast" then
		ok, message = Rules.upgradeBlast(profile)
	elseif name == "Eye" then
		ok, message = Rules.upgradeEye(profile)
	elseif name == "Finale" then
		ok, message = Rules.upgradeFinale(profile)
	elseif name == "BuyAll" then
		local count = Rules.buyAll(profile)
		ok = count > 0
		message = if ok then "" else "지금 살 수 있는 것이 없습니다"
	elseif name == "Go" then
		-- 다음 성으로, 또는 낮은 성으로. 걷지 않고 바로 옮긴다.
		if now - entry.goAt < GO_COOLDOWN then
			return
		end
		ok, message = Rules.goStage(profile, entry.session, arg, Workspace:GetServerTimeNow())
		if ok then
			entry.goAt = now
			Rules.enterPlace(profile, entry.session, "castle", Workspace:GetServerTimeNow())
			PlayerService.bring(entry, arg, false)
		end
	elseif name == "Place" then
		-- 마차 길, 채석장, 거인의 섬으로. 성으로 돌아오는 것은 Go 다.
		if now - entry.goAt < GO_COOLDOWN then
			return
		end
		if (arg ~= "wagon" and arg ~= "rock" and arg ~= "giant") or not PlayerService.canMove(entry) then
			return
		end
		if arg == "giant" then
			ok, message = GiantService.join(entry)
		else
			ok, message = Rules.enterPlace(profile, entry.session, arg, Workspace:GetServerTimeNow())
		end
		if ok then
			entry.goAt = now
			PlayerService.bringField(entry, arg)
		end
	elseif name == "Rebirth" then
		-- 지우기와 별 주기는 Rules 안에서 한 번에 끝난다(중간에 기다리는 곳이 없다).
		-- 두 번 눌러도 두 번째는 활시위가 새것이라 거절된다.
		local stars
		ok, message, stars = Rules.rebirth(profile, entry.session, Workspace:GetServerTimeNow())
		if ok then
			PlayerService.bringThenSync(entry, Profile.bestOwned(profile))
			PlayerService.notice(player, string.format("별 %d개를 받았습니다", stars))
			task.spawn(PlayerService.save, entry) -- 1분을 기다리지 않는다. 서버가 곧 죽어도 환생은 남는다
			return
		end
	elseif name == "Star" or name == "StarAll" then
		local before = Profile.bestOwned(profile)
		if name == "Star" then
			ok, message = Rules.upgradeStar(profile, entry.session, arg)
		else
			ok = Rules.spendStars(profile, entry.session) > 0
			message = if ok then "" else "별이 부족합니다"
		end
		local after = Profile.bestOwned(profile)
		if after > before then
			PlayerService.bring(entry, after, false)
			PlayerService.notice(player, Korean.by(Formulas.arrowDef(after).name) .. " 시작합니다")
		end
	elseif name == "Skill" then
		-- arg = { 갈래, 그 갈래의 몇 번째 점수 }. 몇 번째인지가 다르면(두 번 누름) 조용히 버린다.
		if type(arg) == "table" then
			ok = Skills.take(profile, arg[1], arg[2])
		end
	elseif name == "SkillReset" then
		ok = Skills.reset(profile)
	elseif name == "Auto" then
		if type(arg) == "boolean" and profile.autoFire ~= arg then
			profile.autoFire = arg
			entry.dirty = true
		end
		return
	elseif name == "Equip" then
		ok, message = Rules.equipArrow(profile, arg)
	elseif name == "Skin" then
		ok, message = Rules.equipSkin(profile, entry.paidSkins, arg)
	elseif name == "Wear" then
		ok, message = Shop.wear(profile, entry.paidSkins, arg)
	elseif name == "TakeOff" then
		ok = Shop.takeOff(profile, arg)
	elseif name == "LookSave" then
		ok, message = Shop.saveLook(profile, entry.paidSkins, arg)
		if ok then
			PlayerService.notice(player, string.format("%d번 칸에 담았습니다", arg))
		end
	elseif name == "LookWear" then
		-- 로블록스가 답하지 않는 동안에는 모르는 것도 가진 것으로 친다. 안 가졌다는 답이 오면 그때 벗겨진다.
		local maybe = table.clone(entry.paidSkins)
		for id in entry.unknownSkins do
			maybe[id] = true
		end
		ok, message = Shop.wearLook(profile, maybe, arg, function(id: string): boolean
			return Rules.ownsSkin(profile, maybe, id)
		end)
	elseif name == "ShopOpen" then
		ShopService.recheck(entry)
		return
	elseif Codex.SLOTS[name] then
		ok = Codex.wear(profile, name, arg) -- 도감의 상을 켜고 끈다
	elseif name == "Flame" then
		ok = Daily.pickFlame(profile, arg)
	elseif name == "Calm" then
		-- 번쩍임 끄기. 화면은 이미 바뀌어 있으므로 저장할 것만 적어 둔다.
		if type(arg) == "boolean" and profile.calm ~= arg then
			profile.calm = arg
			entry.dirty = true
		end
		return
	elseif name == "BuySkin" then
		ShopService.prompt(player, arg)
		return
	elseif RunService:IsStudio() then
		ok = debugAction(entry, name, arg)
	end

	if ok then
		PlayerService.changed(entry)
	elseif message ~= "" then
		PlayerService.notice(player, message)
	end
end

function ActionService.start()
	Net.Action.OnServerEvent:Connect(onAction)
end

return ActionService
