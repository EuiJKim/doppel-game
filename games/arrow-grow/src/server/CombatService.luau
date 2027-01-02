--!strict
-- 화살 판정. 클라이언트는 "어디를 겨누고 쐈다"만 보내고, 맞았는지와 피해는 서버가 정한다.
-- 갈래, 폭풍, 큰 한 방, 황금 보스도 모두 여기(Rules)에서 세고 시작한다. 클라이언트는 아무것도 주장하지 않는다.
-- 성문과 보스의 체력은 플레이어마다 따로 있다(다른 사람이 내 보스를 대신 잡아 줄 수 없다).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Foretaste = require(Shared:WaitForChild("Foretaste"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Layout = require(Shared:WaitForChild("Layout"))
local Net = require(Shared:WaitForChild("Net"))
local Return = require(Shared:WaitForChild("Return"))
local Rules = require(Shared:WaitForChild("Rules"))
local Types = require(Shared:WaitForChild("Types"))

local GiantService = require(script.Parent:WaitForChild("GiantService"))
local PlayerService = require(script.Parent:WaitForChild("PlayerService"))

local CombatService = {}

local AIM_LIMIT = 100000 -- 이보다 먼 좌표는 잘못된 값으로 본다
local AIM_UPDATE_SECONDS = 0.2 -- 다른 사람에게 보이는 조준점을 고치는 간격
local PAIR_SECONDS = 0.5 -- 함께 쏘는 사람을 다시 찾는 간격
local FIRING_TIMEOUT = 0.6 -- 이 시간 동안 화살이 없으면 "쏘는 중" 표시를 끈다(느리게 쏘는 사람은 더 길게)
local FIRING_SHOTS = 1.6 -- 화살 간격의 이 배수만큼은 기다려 준다(통신이 고르지 않아도 표시가 깜박이지 않게)
local EYE_HEIGHT = 1.5 -- 화살이 나가는 높이(몸 가운데 기준)

local rng = Random.new()
local turns: { [Player]: number } = {} -- 이번 접속에서 부른 큰 한 방의 수. 그림의 차례를 센다

local function roll(): number
	return rng:NextNumber()
end

local function validAim(aim: any): boolean
	if typeof(aim) ~= "Vector3" then
		return false
	end
	local x, y, z = aim.X, aim.Y, aim.Z
	if x ~= x or y ~= y or z ~= z then
		return false
	end
	return math.abs(x) < AIM_LIMIT and math.abs(y) < AIM_LIMIT and math.abs(z) < AIM_LIMIT
end

-- 두 사람이 같은 곳에서 쏘고 있는가: 같은 섬이거나 같은 자리의 성 앞.
local function beside(one: PlayerService.Entry, other: PlayerService.Entry): boolean
	local a, b = one.session, other.session
	return one ~= other
		and one.firing
		and other.firing
		and a.place == b.place
		and a.place ~= "giant"
		and (a.place ~= "castle" or (a.at > 0 and a.at == b.at))
end

-- 함께 쏘는 사람의 폭풍은 빨리 찬다. 서로 이득이고, 혼자이면 아무것도 바뀌지 않는다.
local function pairUp()
	local all = PlayerService.all()
	for player, entry in all do
		local together = false
		for _, other in all do
			if beside(entry, other) then
				together = true
				break
			end
		end
		if together ~= entry.session.together then
			entry.session.together = together
			player:SetAttribute("Together", together)
		end
	end
end

-- 성을 무너뜨렸다: 옆에서 쏘던 사람에게도 조각이 쏟아지고 폭풍이 조금 찬다.
local function cheer(entry: PlayerService.Entry, stage: number, serverNow: number)
	for player, other in PlayerService.all() do
		if beside(entry, other) and Rules.cheer(other.session, serverNow) then
			PlayerService.show(player, "CheerShow", stage)
		end
	end
end

-- 결과를 쏜 사람에게 보낸다.
-- 조각 골드, 폭풍 게이지, 황금 보스는 결과 표에 실려 간다. 전체 상태(Sync)는 성문이 부서지거나 보스가 쓰러질 때만 보낸다.
local function deliver(player: Player, entry: PlayerService.Entry, result: Types.ShotResult, loot: Types.Loot?)
	local done = Rules.noteDaily(entry.profile, result, loot)
	for _, job in done do
		if job.all then
			PlayerService.show(player, "FlameShow", job.color) -- 오늘의 불꽃은 모두가 본다
		end
	end
	if loot and loot.rare >= 2 then
		PlayerService.show(player, "RareShow", loot.rare * 100 + loot.rareBody) -- 반짝은 나만 본다
	end
	local ups = Rules.noteXp(entry.profile, entry.session, result, loot, Workspace:GetServerTimeNow())
	if loot and loot.leap > 1 then
		PlayerService.show(player, "LeapShow", loot.leap * 200 + loot.arrow) -- 여러 단계를 뛴 것은 모두가 본다
	end
	Net.Hit:FireClient(player, result)
	if result.gold > 0 or result.level then
		entry.dirty = true
	end
	if not result.flag and not result.finale then
		if ups > 0 then
			PlayerService.changed(entry) -- 새 점수를 바로 찍을 수 있게 알린다
		end
		return
	end
	if loot then
		if loot.arrow > 0 then
			cheer(entry, loot.stage, Workspace:GetServerTimeNow())
		end
		Net.Loot:FireClient(player, loot)
	end
	if #done == 0 and ups == 0 then
		if result.field or not result.flag then
			PlayerService.changedOften(entry)
			return
		end
		if loot and loot.arrow == 0 and loot.skin == "" and loot.rare == 0 then
			PlayerService.changedOften(entry)
			return
		end
	end
	PlayerService.changed(entry) -- 성문, 새 화살, 꼬리는 바로 알린다
end

-- 맞은 화살 하나를 셈하고 결과를 보낸다.
local function land(
	player: Player,
	entry: PlayerService.Entry,
	shotId: number,
	slot: number,
	serverNow: number,
	place: Types.Place,
	aimed: boolean?
)
	local best = entry.profile.best
	local planted = if place == "castle" then Return.loose(entry.profile, entry.session, slot, serverNow) else 0
	local result, loot = Rules.resolveShot(entry.profile, entry.session, slot, roll, serverNow, place, aimed)
	result.shotId = shotId
	if planted > 0 then
		result.planted = planted
	end
	if result.incoming then
		-- 무엇이 떨어지는지는 여기서 한 번 정한다. 나와 옆 사람이 같은 것을 본다.
		local turn = (turns[player] or 0) + 1
		turns[player] = turn
		local look = Foretaste.next(entry.profile, turn)
		result.look = look
		result.taste = Foretaste.isTaste(entry.profile, look)
	end
	if (result.incoming or planted > 0) and place == "castle" then
		PlayerService.show(player, "FinaleShow", result.look or entry.profile.equipped)
	end
	local finale = entry.session.finale
	if result.incoming and finale then
		finale.shotId = shotId
	end
	deliver(player, entry, result, loot)
	PlayerService.tellRecord(entry, best, loot)
	if Rules.inStorm(entry.session, serverNow) ~= entry.storming then
		PlayerService.refreshStorm(entry)
	end
end

local function onShoot(player: Player, shotId: any, aim: any)
	local entry = PlayerService.get(player)
	if not entry or not entry.loaded then
		return
	end
	if type(shotId) ~= "number" or shotId ~= shotId or not validAim(aim) then
		return
	end

	local character = player.Character
	if not character then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return
	end

	-- 공격 속도보다 빠르게 보낸 화살은 버린다.
	local profile = entry.profile
	local now = os.clock()
	local rate = Formulas.rate(profile) * Config.Combat.rateTolerance
	entry.tokens = math.min(Config.Combat.bucketSize, entry.tokens + (now - entry.tokenAt) * rate)
	entry.tokenAt = now
	if entry.tokens < 1 then
		return
	end
	entry.tokens -= 1

	-- 맞든 빗나가든 쏜 만큼 활시위가 닳는다. 다 닳은 순간에는 환생 단추가 켜지도록 알린다.
	local could = Rules.canRebirth(profile)
	Rules.wear(profile, 1 / Formulas.rate(profile))
	entry.dirty = true
	if not could and Rules.canRebirth(profile) then
		PlayerService.sync(entry)
	end

	-- 다른 사람 화면에 내 화살이 보이도록 표시해 둔다.
	entry.lastShotAt = now
	if not entry.firing and entry.session.place ~= "giant" then -- 거인에게 가는 화살은 모두 GiantView 가 그린다
		entry.firing = true
		player:SetAttribute("ArrowFiring", true)
	end
	if now - entry.lastAimAt >= AIM_UPDATE_SECONDS then
		entry.lastAimAt = now
		player:SetAttribute("ArrowAim", aim)
	end

	local origin = root.Position
	local serverNow = Workspace:GetServerTimeNow()
	-- 어디에 있는지는 몸이 서 있는 자리로 정한다. 짐이 차는 곳과 쏘는 곳이 어긋나지 않게 여기서도 맞춘다.
	local place: Types.Place = Layout.placeOf(origin.X, origin.Z)
	if place ~= entry.session.place then
		if now < entry.movingUntil then
			return -- 옮기는 중이라 몸이 아직 앞의 자리에 있다
		end
		if not Rules.enterPlace(profile, entry.session, place, serverNow) then
			return
		end
		PlayerService.changed(entry)
	end
	if place == "giant" then
		GiantService.shoot(entry, origin + Vector3.new(0, EYE_HEIGHT, 0), aim, serverNow)
		return
	end
	if place ~= "castle" then
		local target = if place == "wagon" then entry.session.fields.wagon else entry.session.fields.rock
		if
			target
			and Layout.hitsField(
				origin.X,
				origin.Y + EYE_HEIGHT,
				origin.Z,
				aim.X,
				aim.Y,
				aim.Z,
				place,
				target,
				serverNow,
				Config.Combat.range
			)
		then
			land(player, entry, shotId, 0, serverNow, place)
		end
		return
	end
	local stage = Layout.pickStage(
		origin.X,
		origin.Y + EYE_HEIGHT,
		origin.Z,
		aim.X,
		aim.Y,
		aim.Z,
		profile.gates,
		Config.Combat.range,
		Config.Combat.hitPadding
	)
	local here = Layout.zoneOf(origin.X, origin.Z)
	if stage and stage ~= here then
		land(player, entry, shotId, stage, serverNow, "castle")
		return
	end
	-- 서 있는 성의 장치를 맞혔으면 그 성의 성문이나 보스를 맞힌 것과 같다. 노려도 손해가 없게 한다.
	-- 장치의 자리와 지금 서 있는지는 서버가 셈한다. 피해는 같으므로 거짓으로 겨누어도 더 얻는 것이 없다.
	local eye = origin + Vector3.new(0, EYE_HEIGHT, 0)
	if
		here
		and Rules.toyCounts(profile, entry.session, here, serverNow)
		and Layout.atToy(eye, aim, here, profile.gates[here] == true, Config.Combat.range, Config.Combat.hitPadding)
	then
		land(player, entry, shotId, here, serverNow, "castle", true)
	elseif stage then
		land(player, entry, shotId, stage, serverNow, "castle")
	end
end

function CombatService.start()
	Net.Shoot.OnServerEvent:Connect(onShoot)
	Players.PlayerRemoving:Connect(function(player: Player)
		turns[player] = nil
	end)

	-- 화살이 끊기면 "쏘는 중" 표시를, 시간이 다 되면 "폭풍" 표시를 끈다.
	local pairAt = 0
	RunService.Heartbeat:Connect(function()
		if os.clock() >= pairAt then
			pairAt = os.clock() + PAIR_SECONDS
			pairUp()
		end
		local now = os.clock()
		local serverNow = Workspace:GetServerTimeNow()
		for player, entry in PlayerService.all() do
			local timeout = math.max(FIRING_TIMEOUT, FIRING_SHOTS / Formulas.rate(entry.profile))
			if entry.firing and now - entry.lastShotAt > timeout then
				entry.firing = false
				player:SetAttribute("ArrowFiring", false)
			end
			if entry.session.finale then
				local best = entry.profile.best
				local result, loot = Rules.landFinale(entry.profile, entry.session, roll, serverNow)
				if result then
					deliver(player, entry, result, loot)
					if entry.profile.shop.blast and entry.session.place == "castle" then
						PlayerService.show(player, "BlastShow", math.max(0, entry.profile.daily.flame)) -- 산 불꽃 모양은 옆 사람에게도 보인다
					end
					PlayerService.tellRecord(entry, best, loot)
				end
			end
			PlayerService.flush(entry)
			if entry.storming and not Rules.inStorm(entry.session, serverNow) then
				PlayerService.refreshStorm(entry)
			end
		end
	end)
end

return CombatService
