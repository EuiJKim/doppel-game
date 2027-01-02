--!strict
-- 옆 사람의 큰 한 방(FinaleShow)과 3단계 뛰기(LeapShow)를 내 화면에 떨어뜨린다. 벽은 깨지 않는다.
-- 값은 "차례 * 1000 + 그림 번호"다(PlayerService.show).
--   떨어지는 곳은 내 화면이 정한다: 그 사람의 몸이 선 성. 남의 클라이언트가 보낸 겨눈 곳(ArrowAim)은 읽지 않는다.
--   넘치면 버린다. 쌓아 두면 내 한 방이 묻힌다. 내 것이 곧 떨어질 때와, 처음 온 사람의 첫 고래 전에도 거른다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Layout = require(Shared:WaitForChild("Layout"))
local Rules = require(Shared:WaitForChild("Rules"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local CastleToy = require(script.Parent:WaitForChild("CastleToy"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))
local FieldInfo = require(script.Parent:WaitForChild("FieldInfo"))
local FireControl = require(script.Parent:WaitForChild("FireControl"))
local LeapFx = require(script.Parent:WaitForChild("LeapFx"))
local Rebirth = require(script.Parent:WaitForChild("Rebirth"))
local Rubble = require(script.Parent:WaitForChild("Rubble"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local StageView = require(script.Parent:WaitForChild("StageView"))

local Neighbor = {}

local CHECK = 0.1 -- 남의 표시를 보는 간격(초)
local RANGE = 240 -- 이보다 멀리 있는 사람의 것은 그리지 않는다
local GAP, LEAP_GAP = 15, 30 -- 옆 사람의 한 방은 어느 자리든 모두 합쳐, 3단계 뛰기는 따로 이만큼에 하나(초). 내 것보다 잦지 않게
local FALL = 0.5 -- 떨어지는 시간
local FALL_NEAR = 0.9 -- 옆 성의 것은 내 화면을 가로질러 가므로 조금 더 길다
local FALL_FRONT = 1.2 -- 앞쪽 성에서는 옆 성이 화면 밖이라, 내 화면 안을 더 천천히 지난다
local FRONT = 4
local LEAP_WAIT = 1.85 -- 뛴 사람의 화살이 터지는 때에 맞춘다
local LEAP_PATIENCE = 2.6 -- 그때 내 큰 순간이나 장치가 겹치면 이만큼은 기다려 본다
local OWN_HUSH = 1.3 -- 내 큰 한 방이 시작된 뒤
local OWN_SOON = 2.2 -- 내 폭풍이 이만큼 남았으면 곧 내 것이다. 남의 것이 떠 있는 시간(2.15)보다 길게
local OWN_NEXT = 3 -- 폭풍이 끝나 다음 명중에 내 것이 떨어질 때. 안 쏘고 서 있는 사람에게 영영 막히지 않게 이만큼만
local BARREL_SIDE, BARREL_VIEW = 3, 24 -- 1번 성에서는 화약통 바깥으로. 위에 떨어졌는데 안 터지면 고장으로 보인다. 왼쪽에 선 사람에게는 화면 안까지만
local LOUD = 0.85 / 3 -- 내 큰 한 방 소리(Sfx 의 finale)의 3분의 1

type Leap = { player: Player, arrow: number, at: number }

local finaleSeen: { [Player]: number } = {}
local leapSeen: { [Player]: number } = {}
local dropNext, leapNext = 0, 0
local ownUntil = 0
local newcomer: boolean? = nil -- 처음 온 사람이고 아직 내 첫 큰 한 방이 없다. 첫 고래는 내 것이어야 한다
local nextUntil, wasNext, wasFiring = 0, false, false
local leap: Leap? = nil

-- 표시가 바뀌었으면 값(1000으로 나눈 나머지)을 돌려준다. 처음 본 값은 내가 오기 전의 일이다.
local function changed(seen: { [Player]: number }, player: Player, name: string): number?
	local value = player:GetAttribute(name)
	local now = if type(value) == "number" then value else 0
	local last = seen[player]
	seen[player] = now
	return if last ~= nil and now ~= last then now % 1000 else nil
end

local function spotOf(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- 내 것이 곧 떨어질 때를 적어 둔다. 쉬다가 다시 쏘기 시작해도 바로 내 것이 떨어진다.
local function noteOwn(now: number)
	local state = ClientState.get()
	if changed(finaleSeen, Players.LocalPlayer, "FinaleShow") then
		ownUntil = now + OWN_HUSH
		newcomer = false
	elseif newcomer == nil and state then
		newcomer = Rules.isFirst(state.profile)
	end
	local ready, firing = ClientState.finaleReady(), FireControl.isFiring()
	if ready and (not wasNext or (firing and not wasFiring)) then
		nextUntil = now + OWN_NEXT
	end
	wasNext, wasFiring = ready, firing
end

-- 내 큰 한 방이 곧 떨어지는가.
local function soon(now: number): boolean
	local _, left = ClientState.storm()
	return newcomer == true or (left > 0 and left < OWN_SOON) or (ClientState.finaleReady() and now < nextUntil)
end

-- 내가 선 성의 자리. 지금 남의 것을 보일 때가 아니면 nil.
local function stand(now: number): number?
	local state = ClientState.get()
	local spot = spotOf(Players.LocalPlayer)
	if not state or not spot or FieldInfo.here() ~= "castle" then
		return nil
	end
	local slot = Layout.zoneOf(spot.X, spot.Z)
	if not slot then
		return nil
	end
	if now < ownUntil or ArrowFx.landing() or DebrisPool.busy() or LeapFx.count() > 0 or Rebirth.active() then
		return nil -- 내 큰 순간이다. 큰 덩이가 많이 떨어지는 동안에도 더 얹지 않는다
	end
	if soon(now) or CastleToy.busySide(slot) ~= 0 then
		return nil -- 내 장치가 터지는 중에도 덮지 않는다
	end
	if state.profile.gift == 1 and state.profile.rampage > 0 then
		return nil -- 꽂아 둔 화살이 준 폭주
	end
	local stage = ClientState.stageAt(slot)
	if StageView.fallen(stage) or not (StageView.ready(stage) or Rubble.isRuined(slot)) then
		return nil -- 막 무너졌거나 새 성이 서는 중이다
	end
	return slot
end

-- 내 성의 오른쪽 날개벽 꼭대기. 왼쪽에는 매달린 화살이 있다. 무너진 성이면 돌무더기다.
local function wing(slot: number): Vector3
	local def = Config.Stages[slot]
	local wide = def.castleW / 2 - def.towerW - def.gateW / 2
	local high = if Rubble.isRuined(slot) then def.wallH * 0.12 else def.wallH
	local away = (def.gateW + wide) / 2
	if slot == 1 then
		local spot = spotOf(Players.LocalPlayer)
		local side = if spot then spot.X - Layout.stageX(1) else 0
		away = math.clamp(side + BARREL_VIEW, away, Layout.BARRELS[#Layout.BARRELS] + BARREL_SIDE)
	end
	return Vector3.new(Layout.stageX(slot) + away, high, Layout.WALL_Z + 2)
end

-- 옆 성. 그 성의 보스는 시작 자리의 화면 밖이라, 내 쪽 가장자리의 탑에 떨어뜨린다.
local function edge(slot: number, mine: number): Vector3
	local def = Config.Stages[slot]
	local side = if mine < slot then -1 else 1
	local _, y = Layout.targetCenter(slot, true)
	return Vector3.new(Layout.stageX(slot) + side * (def.castleW - def.towerW) / 2, y, Layout.WALL_Z + 8)
end

local function sound(fall: number, whole: number)
	task.delay(fall, Sfx.play, "finale", 0.85, LOUD)
	if whole > fall then
		task.delay(whole, Sfx.play, "toyThud", 0.85, LOUD * 0.7)
	end
end

local function drop(tier: number, point: Vector3, slot: number, fall: number, near: boolean, name: string?): boolean
	local whole = ArrowFx.otherFinale(tier, point, slot, fall, name)
	if whole <= 0 then
		return false
	end
	sound(fall, whole)
	if near then
		task.delay(fall, CastleToy.brush, slot)
		task.delay((fall + whole) / 2, CastleToy.brush, slot)
	end
	return true
end

local function onFinale(player: Player, tier: number, now: number)
	local mine = stand(now)
	local spot = spotOf(player)
	local camera = Workspace.CurrentCamera
	if now < dropNext or not mine or leap or not spot or not camera or not Formulas.findStage(tier) then
		return
	end
	if (spot - camera.CFrame.Position).Magnitude > RANGE then
		return
	end
	local slot = if Layout.placeOf(spot.X, spot.Z) == "castle" then Layout.zoneOf(spot.X, spot.Z) else nil
	if slot == mine then
		if drop(tier, wing(mine), mine, FALL, true) then
			dropNext = now + GAP
		end
	elseif slot and math.abs(slot - mine) == 1 then -- 두 성 너머는 내 화면에 안 들어온다
		if drop(tier, edge(slot, mine), slot, if mine <= FRONT then FALL_FRONT else FALL_NEAR, false) then
			dropNext = now + GAP
		end
	end
end

-- 기다리던 3단계 뛰기. 누가 어디에 있든 내 성에 떨어진다.
local function stepLeap(now: number)
	local waiting = leap
	if not waiting or now < waiting.at then
		return
	end
	local mine = stand(now)
	if mine and drop(waiting.arrow, wing(mine), mine, FALL, true, waiting.player.DisplayName) then
		leapNext, dropNext = now + LEAP_GAP, now + GAP
		leap = nil
		LeapFx.rest() -- 기둥 속에서 돌던 작은 것을 거둔다. 이제 진짜가 떨어진다
	elseif now > waiting.at + LEAP_PATIENCE then
		leap = nil
	end
end

local function watch(now: number)
	local me = Players.LocalPlayer
	noteOwn(now)
	for _, player in Players:GetPlayers() do
		if player == me then
			continue
		end
		local leapt = changed(leapSeen, player, "LeapShow")
		if leapt and leapt // 200 >= 3 and Formulas.findStage(leapt % 200) and not leap and now >= leapNext then
			leap = { player = player, arrow = leapt % 200, at = now + LEAP_WAIT }
		end
		local tier = changed(finaleSeen, player, "FinaleShow")
		if tier then
			onFinale(player, tier, now)
		end
	end
	stepLeap(now)
end

function Neighbor.start()
	local wait = 0
	RunService.Heartbeat:Connect(function(dt: number)
		wait -= dt
		if wait <= 0 then
			wait = CHECK
			watch(os.clock())
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		finaleSeen[player], leapSeen[player] = nil, nil
	end)
end

return Neighbor
