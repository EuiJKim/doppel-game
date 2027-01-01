-- 시험에서 함께 쓰는 도우미: 서버와 클라이언트를 세우고, 사람처럼 움직이고 겨누고 누른다.

local Sim = require("./Sim")
local R = Sim.R
local Vector3, Enum = R.Vector3, R.Enum

local Bot = {}

local HUD = "ArrowHud.Root."
Bot.HUD = HUD

-- 로블록스 프로그램에 실제로 들어 있는 소리 파일(클라이언트 파일 목록에서 확인한 것).
Bot.BUILT_IN_SOUNDS = {
	["rbxasset://sounds/action_falling.ogg"] = true,
	["rbxasset://sounds/action_footsteps_plastic.mp3"] = true,
	["rbxasset://sounds/action_get_up.mp3"] = true,
	["rbxasset://sounds/action_jump.mp3"] = true,
	["rbxasset://sounds/action_jump_land.mp3"] = true,
	["rbxasset://sounds/action_swim.mp3"] = true,
	["rbxasset://sounds/impact_explosion_03.mp3"] = true,
	["rbxasset://sounds/impact_water.mp3"] = true,
	["rbxasset://sounds/oof.ogg"] = true,
	["rbxasset://sounds/ouch.ogg"] = true,
	["rbxasset://sounds/volume_slider.ogg"] = true,
}

function Bot.serverModule(sim, name)
	return sim.engine:requirePath(sim.server, "ServerScriptService.Server." .. name)
end

function Bot.entryOf(sim, client)
	return Bot.serverModule(sim, "PlayerService").get(sim.engine:wrap(client.serverPlayer))
end

-- 서버와 클라이언트 한 명을 세우고, 클라이언트가 자기 상태를 받을 때까지 돌린다.
function Bot.start(t, options)
	options = options or {}
	local sim = t.sim({ studio = options.studio, deferred = options.deferred, patch = options.patch })
	local store = options.store or Sim.newStore("ok")
	if options.before then
		options.before(sim)
	end
	sim:startServer({ store = store })
	local client = sim:addClient(options.client or {})
	local ready = sim:runUntil(function()
		return client:state() ~= nil
	end, 20)
	t.ok(ready, "클라이언트가 자기 상태를 받는다")
	return sim, client, store
end

function Bot.layoutOf(client)
	return client:require("ReplicatedStorage.Shared.Layout"), client:require("ReplicatedStorage.Shared.Config")
end

-- n번 성 앞에 서서 지금 쏴야 하는 목표(성문 또는 보스)를 겨눈다.
function Bot.faceStage(client, stage, z)
	local Layout = Bot.layoutOf(client)
	client:moveTo(Layout.stageX(stage), z or 0)
	local state = client:state()
	local x, y, tz = Layout.targetCenter(stage, state.profile.gates[stage] == true)
	client:aimAt(Vector3.new(x, y, tz))
end

-- 화면이 아는 자료와 서버 자료를 견준다. 닳은 활시위는 양쪽이 따로 세므로 1초까지 봐준다.
function Bot.sameProfile(t, client, entry, label)
	local a, b = table.clone(client:state().profile), table.clone(entry.profile)
	a.paceNow, b.paceNow = table.clone(a.paceNow), table.clone(b.paceNow)
	t.near(a.wear, b.wear, 1, label .. ": 활시위")
	a.wear, b.wear = 0, 0
	a.paceNow[11], b.paceNow[11] = 0, 0 -- 이번 판에 쏜 시간도 양쪽이 따로 센다
	-- 짐은 볼 때에야 그 시각까지 채운다. 늦게 본 쪽을 같은 시각까지 채워서 견준다.
	a.load, b.load = table.clone(a.load), table.clone(b.load)
	local Rules = client:require("ReplicatedStorage.Shared.Rules")
	local now = math.max(a.loadAt, b.loadAt)
	Rules.fillLoad(a, client:state().session.place, now)
	Rules.fillLoad(b, entry.session.place, now)
	t.near(a.load.wagon, b.load.wagon, 0.2, label .. ": 마차의 짐")
	t.near(a.load.rock, b.load.rock, 0.02, label .. ": 수정의 짐")
	a.load, b.load, a.loadAt, b.loadAt = nil, nil, 0, 0
	a.seconds, b.seconds = 0, 0 -- 논 시간은 저장할 때만 더한다
	a.peak, b.peak = math.floor(a.peak + 0.5), math.floor(b.peak + 0.5)
	t.eq(a, b, label)
end

function Bot.targetsFolder(client)
	return client.world.dm:GetService("Workspace"):FindFirstChild("ArrowTargets")
end

function Bot.countChildren(parent, name)
	local count = 0
	if parent then
		for _, child in parent:GetChildren() do
			if child.Name == name then
				count += 1
			end
		end
	end
	return count
end

-- 살 수 있는 강화를 화면의 버튼으로 모두 누른다.
-- noMagnet 이면 골드 자석은 사지 않는다(받은 골드의 합을 셀 때).
function Bot.buyUpgrades(sim, client, noMagnet)
	local panel = client:find(HUD .. "UpgradePanel")
	if not panel.Visible then
		client:keyPress(Enum.KeyCode.E)
	end
	local bought = 0
	for _ = 1, 60 do
		local clicked = false
		local tier = math.min(client:state().profile.equipped, 11) -- 10번을 넘긴 화살은 한 줄에 나온다
		for _, path in
			{ "Arrow" .. tier .. ".Primary", "Speed.Primary", "Crit.Primary", "Power.Primary", "Magnet.Primary", "Storm.Primary" }
		do
			if not (noMagnet and path == "Magnet.Primary") and client:click(HUD .. "UpgradePanel.List." .. path) then
				clicked = true
				bought += 1
				sim:run(0.25)
			end
		end
		if not clicked or bought >= 60 then
			break
		end
	end
	client:keyPress(Enum.KeyCode.E)
	return bought
end

-- 체력을 줄여서 끝까지 가 보는 시험용 설정.
function Bot.shrink(divisor)
	return function(Config)
		for _, stage in Config.Stages do
			stage.gateHp = math.ceil(stage.gateHp / divisor)
			stage.bossHp = math.ceil(stage.bossHp / divisor)
		end
	end
end

return Bot
