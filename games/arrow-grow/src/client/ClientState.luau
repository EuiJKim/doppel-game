--!strict
-- 서버가 보내 준 내 상태를 들고 있고, 바뀌면 다른 모듈에 알린다.
-- 성문/보스의 체력은 화살이 맞을 때마다 바뀌므로, 상태 전체(Sync)를 기다리지 않고 한 발의 결과(Hit)로도 고친다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rules = require(Shared:WaitForChild("Rules"))
local Signal = require(Shared:WaitForChild("Signal"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = {}

local current: Types.PublicState? = nil
local gateHp: { number } = {}
local bossHp: { number } = {}

ClientState.changed = Signal.new() :: Signal.Signal<Types.PublicState>

function ClientState.get(): Types.PublicState?
	return current
end

function ClientState.set(state: Types.PublicState)
	current = state
	gateHp = table.clone(state.session.gateHp)
	bossHp = table.clone(state.session.bossHp)
	ClientState.changed:Fire(state)
end

-- 화살 한 발의 결과로 체력을 고친다.
function ClientState.applyHit(stage: number, kind: number, hp: number, flag: boolean)
	local def = Config.Stages[stage]
	if not def then
		return
	end
	if kind == Rules.KIND_GATE then
		gateHp[stage] = hp
		if flag then
			bossHp[stage] = def.bossHp
		end
	elseif kind == Rules.KIND_BOSS then
		bossHp[stage] = if flag then def.bossHp else hp
	end
end

-- n번 성에서 지금 쏴야 하는 목표의 체력: 남은 체력, 최대 체력, 보스인지.
function ClientState.target(stage: number): (number, number, boolean)
	local def = Config.Stages[stage]
	local state = current
	if not def or not state then
		return 0, 1, false
	end
	local gateLeft = gateHp[stage] or 0
	if state.profile.gates[stage] or gateLeft <= 0 then
		return bossHp[stage] or def.bossHp, def.bossHp, true
	end
	return gateLeft, def.gateHp, false
end

return ClientState
