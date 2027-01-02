--!strict
-- 서버가 보내 준 내 상태를 들고 있고, 바뀌면 다른 모듈에 알린다.
-- 체력, 조각 골드, 폭풍 게이지, 황금 보스는 화살이 맞을 때마다 바뀌므로, 상태 전체(Sync)를 기다리지 않고
-- 한 번 쏜 결과(Hit)로도 고친다.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Layout = require(Shared:WaitForChild("Layout"))
local Rules = require(Shared:WaitForChild("Rules"))
local Signal = require(Shared:WaitForChild("Signal"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = {}

local giant: Types.GiantNews? = nil

-- 한 번 쏜 결과로 새로 일어난 일.
export type News = {
	stormBegan: boolean,
	goldenCame: boolean,
	goldenFled: boolean,
	goldenAgain: boolean, -- 황금 보스를 잡았는데 또 황금 보스가 나왔다
}

local current: Types.PublicState? = nil
local gateHp: { number } = {}
local bossHp: { number } = {}
local goldenEnd: { number } = {}
local charge = 0
local stormEnd = 0
local calm = false
local calmLoaded = false
local wasReduced = false

local FLEE_GRACE = 0.5 -- 달아날 시각이 지나도, 그 전에 쏜 화살의 결과가 다 올 때까지 황금 보스를 세워 두는 시간

ClientState.changed = Signal.new() :: Signal.Signal<Types.PublicState>
ClientState.calmChanged = Signal.new() :: Signal.Signal<boolean>
ClientState.reducedChanged = Signal.new() :: Signal.Signal<boolean>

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

-- 10번 자리에 지금 선 성의 번호까지 쳐서, 그 자리(1~10)의 성 번호를 돌려준다.
function ClientState.stageAt(slot: number): number
	return if current then Rules.stageAt(current.session, Layout.slot(slot)) else slot
end

-- 쏜 만큼 활시위가 닳는다. 서버도 따로 세고, 상태가 올 때마다 서버 값으로 맞춘다.
function ClientState.addWear(seconds: number)
	if current then
		Rules.wear(current.profile, seconds)
	end
end

-- 한 번 쏜 결과로 체력, 골드, 폭풍, 황금 보스를 고친다.
function ClientState.applyHit(result: Types.ShotResult): News
	local news: News = { stormBegan = false, goldenCame = false, goldenFled = false, goldenAgain = false }
	local stage = result.stage
	if not Formulas.findStage(stage) then
		return news
	end
	local slot = Layout.slot(stage)
	if current then
		current.profile.gold = result.totalGold
		current.profile.level = result.level or current.profile.level
		current.profile.xp = result.xp or current.profile.xp
		current.profile.rampage = result.rampage or current.profile.rampage
	end
	-- 폭주는 하나가 무너질 때마다 폭풍을 조금씩 늘린다. 이어지던 폭풍이 늘어난 것은 새로 시작한 것이 아니다.
	news.stormBegan = result.stormEnd > 0 and result.stormEnd ~= stormEnd and Workspace:GetServerTimeNow() >= stormEnd
	charge = result.charge
	stormEnd = result.stormEnd

	local hit = result.field
	if hit then
		if current then
			local profile, session = current.profile, current.session
			if hit.matTier <= Config.TIERS then
				profile.mats[hit.matTier] = hit.totalMats
			elseif hit.matTier == profile.tier then
				profile.tierMats = hit.totalMats
			end
			profile.crystals = hit.totalCrystals
			profile.frag += hit.frag
			if hit.place == "wagon" then
				profile.load.wagon = hit.load
				session.fields.wagon = hit.target
			else
				profile.load.rock = hit.load
				session.fields.rock = hit.target
			end
		end
		return news
	end
	if ClientState.stageAt(slot) ~= stage then
		return news -- 그사이 그 자리에 다른 번호의 성이 섰다
	end
	if result.kind == Rules.KIND_GATE then
		gateHp[slot] = result.hp
		if result.flag then
			bossHp[slot] = Formulas.bossHp(stage, false) * (if result.crushed > 0 then 1 - Formulas.crush(stage) else 1)
			goldenEnd[slot] = 0
		end
	elseif result.kind == Rules.KIND_BOSS then
		local was = (goldenEnd[slot] or 0) > 0
		news.goldenCame = result.golden and (result.flag or not was)
		news.goldenAgain = result.golden and result.flag and was
		news.goldenFled = was and not result.golden and not result.flag
		goldenEnd[slot] = result.goldenEnd
		bossHp[slot] = if result.flag then result.nextHp or Formulas.bossHp(stage, result.golden) else result.hp
	end
	return news
end

-- 거인의 소식. 금화 비가 내리기 전에는 가진 골드를 고치지 않는다(상태 전체가 그때 온다).
function ClientState.setGiant(news: Types.GiantNews)
	giant = news
	if current and news.totalGold > 0 then
		current.profile.gold = news.totalGold
	end
end

function ClientState.giant(): Types.GiantNews?
	return giant
end

-- 거인과 지금 싸우고 있는가(일어선 뒤부터 시간이 다 될 때까지).
function ClientState.giantFight(): boolean
	return giant ~= nil and giant.result == "fight" and Workspace:GetServerTimeNow() >= giant.startsAt
end

-- 마차 길이나 채석장에서 지금 부수고 있는 것.
function ClientState.field(place: Types.Place): Types.FieldTarget?
	if not current or (place ~= "wagon" and place ~= "rock") then
		return nil
	end
	return if place == "wagon" then current.session.fields.wagon else current.session.fields.rock
end

-- 그곳에 지금 쌓인 짐. 서버와 같은 식으로 이 자리에서도 채운다.
function ClientState.load(place: Types.Place): number
	if not current then
		return 0
	end
	local profile = current.profile
	Rules.fillLoad(profile, current.session.place, Workspace:GetServerTimeNow())
	return if place == "wagon" then profile.load.wagon else profile.load.rock
end

-- 들고 있는 화살 번호.
function ClientState.held(): number
	return if current then current.profile.equipped else 1
end

-- n번 성에 지금 황금 보스가 서 있는지와, 달아나기까지 남은 초.
function ClientState.golden(stage: number): (boolean, number)
	local left = (goldenEnd[Layout.slot(stage)] or 0) - Workspace:GetServerTimeNow()
	return left > 0, math.max(0, left)
end

-- 화면에 황금 보스를 세워 둘 것인가. 달아난 뒤에 늦은 결과가 와서 다시 나타나는 일이 없게 잠깐 더 세워 둔다.
function ClientState.goldenStands(stage: number): boolean
	local ends = goldenEnd[Layout.slot(stage)] or 0
	return ends > 0 and Workspace:GetServerTimeNow() < ends + FLEE_GRACE
end

-- 폭풍: 게이지(0~1)와 남은 초(폭풍이 아니면 0).
function ClientState.storm(): (number, number)
	return charge, math.max(0, stormEnd - Workspace:GetServerTimeNow())
end

-- 폭주: 앞으로 한 방에 무너질 것의 수. 맨 앞의 성이 아니면 0.
function ClientState.rampage(): number
	return if current then current.profile.rampage else 0
end

-- 폭풍은 끝났고, 다음에 맞히는 화살을 따라 큰 한 방이 떨어진다.
function ClientState.finaleReady(): boolean
	return stormEnd > 0 and Workspace:GetServerTimeNow() >= stormEnd
end

-- 그 성(자리로 물어도, 번호로 물어도 된다)에서 지금 쏴야 하는 목표의 체력: 남은 체력, 최대 체력, 보스인지.
function ClientState.target(stage: number): (number, number, boolean)
	local state = current
	if not state then
		return 0, 1, false
	end
	local slot = Layout.slot(stage)
	local number = ClientState.stageAt(slot)
	local gateLeft = gateHp[slot] or 0
	if state.profile.gates[slot] or gateLeft <= 0 then
		local golden = ClientState.golden(slot)
		local maxHp = Formulas.bossHp(number, golden)
		if not golden and (goldenEnd[slot] or 0) > 0 then
			return maxHp, maxHp, true -- 황금 보스가 달아나고 보통 보스가 새로 선다
		end
		return bossHp[slot] or maxHp, maxHp, true
	end
	return gateLeft, Formulas.stageDef(number).gateHp, false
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
	ClientState.checkReduced()
end

-- 움직임을 줄여 그려야 하는가: 게임의 "번쩍임 끔"이거나, 기기에서 움직임 줄이기를 켠 사람.
function ClientState.reduced(): boolean
	if calm then
		return true
	end
	local ok, value = pcall(function()
		return GuiService.ReducedMotionEnabled
	end)
	return ok and value == true
end

-- 바뀌었으면 알린다.
function ClientState.checkReduced()
	local now = ClientState.reduced()
	if now ~= wasReduced then
		wasReduced = now
		ClientState.reducedChanged:Fire(now)
	end
end

function ClientState.start()
	ClientState.checkReduced()
	pcall(function()
		GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(ClientState.checkReduced)
	end)
end

return ClientState
