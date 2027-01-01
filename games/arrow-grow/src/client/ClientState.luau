--!strict
-- 서버가 보내 준 내 상태를 들고 있고, 바뀌면 다른 모듈에 알린다.
-- 체력, 조각 골드, 폭풍 게이지, 황금 보스는 화살이 맞을 때마다 바뀌므로, 상태 전체(Sync)를 기다리지 않고
-- 한 번 쏜 결과(Hit)로도 고친다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Rules = require(Shared:WaitForChild("Rules"))
local Signal = require(Shared:WaitForChild("Signal"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = {}

-- 한 번 쏜 결과로 새로 일어난 일.
export type News = {
	stormBegan: boolean,
	goldenCame: boolean,
	goldenFled: boolean,
}

local current: Types.PublicState? = nil
local gateHp: { number } = {}
local bossHp: { number } = {}
local goldenEnd: { number } = {}
local charge = 0
local stormEnd = 0
local calm = false
local calmLoaded = false

local FLEE_GRACE = 0.5 -- 달아날 시각이 지나도, 그 전에 쏜 화살의 결과가 다 올 때까지 황금 보스를 세워 두는 시간

ClientState.changed = Signal.new() :: Signal.Signal<Types.PublicState>
ClientState.calmChanged = Signal.new() :: Signal.Signal<boolean>

function ClientState.get(): Types.PublicState?
	return current
end

function ClientState.set(state: Types.PublicState)
	current = state
	gateHp = table.clone(state.session.gateHp)
	bossHp = table.clone(state.session.bossHp)
	goldenEnd = table.clone(state.session.goldenEnd)
	charge = state.session.charge
	stormEnd = state.session.stormEnd
	if not calmLoaded then
		-- 저장해 둔 설정은 처음 한 번만 읽는다. 그 뒤로는 이 화면의 단추가 정한다.
		calmLoaded = true
		ClientState.setCalm(state.profile.calm)
	end
	ClientState.changed:Fire(state)
end

-- 한 번 쏜 결과로 체력, 골드, 폭풍, 황금 보스를 고친다.
function ClientState.applyHit(result: Types.ShotResult): News
	local news: News = { stormBegan = false, goldenCame = false, goldenFled = false }
	local stage = result.stage
	if not Config.Stages[stage] then
		return news
	end
	if current then
		current.profile.gold = result.totalGold
	end
	news.stormBegan = result.stormEnd > 0 and result.stormEnd ~= stormEnd
	charge = result.charge
	stormEnd = result.stormEnd

	if result.kind == Rules.KIND_GATE then
		gateHp[stage] = result.hp
		if result.flag then
			bossHp[stage] = Formulas.bossHp(stage, false)
			goldenEnd[stage] = 0
		end
	elseif result.kind == Rules.KIND_BOSS then
		local was = (goldenEnd[stage] or 0) > 0
		news.goldenCame = result.golden and (result.flag or not was)
		news.goldenFled = was and not result.golden and not result.flag
		goldenEnd[stage] = result.goldenEnd
		bossHp[stage] = if result.flag then Formulas.bossHp(stage, result.golden) else result.hp
	end
	return news
end

-- n번 성에 지금 황금 보스가 서 있는지와, 달아나기까지 남은 초.
function ClientState.golden(stage: number): (boolean, number)
	local left = (goldenEnd[stage] or 0) - Workspace:GetServerTimeNow()
	return left > 0, math.max(0, left)
end

-- 화면에 황금 보스를 세워 둘 것인가. 달아난 뒤에 늦은 결과가 와서 다시 나타나는 일이 없게 잠깐 더 세워 둔다.
function ClientState.goldenStands(stage: number): boolean
	return (goldenEnd[stage] or 0) > 0 and Workspace:GetServerTimeNow() < goldenEnd[stage] + FLEE_GRACE
end

-- 폭풍: 게이지(0~1)와 남은 초(폭풍이 아니면 0).
function ClientState.storm(): (number, number)
	return charge, math.max(0, stormEnd - Workspace:GetServerTimeNow())
end

-- 폭풍은 끝났고, 다음에 맞히는 화살을 따라 큰 한 방이 떨어진다.
function ClientState.finaleReady(): boolean
	return stormEnd > 0 and Workspace:GetServerTimeNow() >= stormEnd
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
		local golden = ClientState.golden(stage)
		local maxHp = Formulas.bossHp(stage, golden)
		if not golden and (goldenEnd[stage] or 0) > 0 then
			return maxHp, maxHp, true -- 황금 보스가 달아나고 보통 보스가 새로 선다
		end
		return bossHp[stage] or maxHp, maxHp, true
	end
	return gateLeft, def.gateHp, false
end

-- 번쩍임과 화면 흔들림을 껐는가. 서버가 저장해 두었다가 다음에 접속할 때 그대로 돌려준다.
function ClientState.calm(): boolean
	return calm
end

function ClientState.setCalm(value: boolean)
	if value ~= calm then
		calm = value
		ClientState.calmChanged:Fire(value)
	end
end

return ClientState
