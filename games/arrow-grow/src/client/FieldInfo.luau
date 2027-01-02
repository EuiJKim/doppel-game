--!strict
-- 마차 길과 채석장, 거인에 대해 화면에 적을 것을 정한다. 그리지는 않는다(Hud 와 FieldHud 가 쓴다).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Giant = require(Shared:WaitForChild("Giant"))
local Layout = require(Shared:WaitForChild("Layout"))
local Rules = require(Shared:WaitForChild("Rules"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local GiantView = require(script.Parent:WaitForChild("GiantView"))

local FieldInfo = {}

FieldInfo.CRYSTAL = Color3.fromRGB(122, 214, 255)
FieldInfo.EMPTY = Color3.fromRGB(150, 150, 156)

-- 목표 체력 막대에 적을 것.
export type View = { title: string, hp: number, maxHp: number, sub: string, color: Color3 }

-- 몸이 서 있는 곳.
function FieldInfo.here(): Types.Place
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return "castle"
	end
	return Layout.placeOf(root.Position.X, root.Position.Z)
end

-- 밀린 마차를 부수는 30초에서 남은 초. 아니면 0.
function FieldInfo.rushLeft(): number
	local state = ClientState.get()
	return if state then math.max(0, state.session.rushEnd - Workspace:GetServerTimeNow()) else 0
end

-- 짐을 세는 말: "24대", "2개".
function FieldInfo.count(place: Types.Place, load: number): string
	return string.format(if place == "wagon" then "%d대" else "%d개", math.floor(load + 1e-6))
end

-- 다음에 가면 황금 기차가 서 있는가(부수다 만 것이 있으면 그것이 기다린다).
function FieldInfo.trainNext(session: Types.Session): boolean
	local target = session.fields.wagon
	if target and target.loaded then
		return target.train
	end
	local every = Config.Field.wagon.trainEvery
	return session.wagons % every == every - 1
end

-- 단추에 적을 두 줄과, 짐이 다 찼는지. 첫 줄은 가서 부술 것, 둘째 줄은 다음 강화에 모자란 것.
function FieldInfo.button(place: Types.Place): (string, string, boolean)
	local state = ClientState.get()
	if not state then
		return "", "", false
	end
	local load = ClientState.load(place)
	local def = if place == "wagon" then Config.Field.wagon else Config.Field.rock
	if place == "wagon" and state.session.away > 0 then
		return string.format("밀린 마차 %s!", FieldInfo.count(place, load)),
			string.format(
				"%d초 동안 폭풍이 안 꺼집니다",
				math.ceil(if state.session.rushLeft > 0 then state.session.rushLeft else Config.Field.wagon.rushSeconds)
			),
			true
	end
	local title = string.format("%s · %s %s", def.name, if place == "wagon" then "짐" else "수정", FieldInfo.count(place, load))
	local need = Rules.needAt(state.profile, place)
	local sub
	if place == "wagon" and load >= 1 and FieldInfo.trainNext(state.session) then
		sub = "다음은 황금 기차!"
	elseif need then
		sub = string.format("%s까지 %s %s", need.upgrade, need.what, Formulas.formatNumber(need.short))
	else
		sub = if place == "wagon" then "골드가 터집니다" else "수정이 무너집니다"
	end
	return title, sub, load >= def.load - 1e-6
end

-- 초를 "1:05" 로.
function FieldInfo.time(seconds: number): string
	local left = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", left // 60, left % 60)
end

-- 거인 앞에 서 있을 때: 지금 층의 남은 조각, 남은 시간, 내가 부순 조각.
local function giantView(): View?
	local giant = ClientState.giant()
	if not giant then
		return nil
	end
	local now = Workspace:GetServerTimeNow()
	local mine = string.format("내 화살이 부순 조각 %d개", giant.cells)
	local each = GiantView.CELLS
	if giant.result ~= "fight" then
		local down = giant.result == "down"
		return {
			title = if down then "금화 비!" else "거인이 손을 흔듭니다",
			hp = if down then 0 else Giant.CELLS - giant.gone,
			maxHp = Giant.CELLS,
			sub = mine,
			color = Theme.Gold,
		}
	elseif now < giant.startsAt then
		return {
			title = "거인이 일어납니다",
			hp = Giant.CELLS,
			maxHp = Giant.CELLS,
			sub = string.format("%d초 뒤 모두 함께 쏩니다", math.ceil(giant.startsAt - now)),
			color = Theme.Gold,
		}
	end
	local layer = math.min(GiantView.LAYERS, giant.gone // each + 1)
	local sub = string.format("남은 시간 %s · %s", FieldInfo.time(giant.startsAt + Giant.FIGHT - now), mine)
	if giant.rush then
		sub ..= " · 마지막 힘! 두 배"
	elseif giant.folks > 1 then
		sub ..= string.format(" · 함께 %d명, 더 빨리", giant.folks)
	end
	return {
		title = string.format("%s %d/%d", GiantView.layerName(layer), layer, GiantView.LAYERS),
		hp = each * layer - giant.gone,
		maxHp = each,
		sub = sub,
		color = if giant.storm then Theme.Ui.crit else Theme.Gold,
	}
end

-- 지금 부수는 것. 성에 있거나 아직 아무것도 없으면 nil.
function FieldInfo.view(): View?
	local place: Types.Place = FieldInfo.here()
	if place == "giant" then
		return giantView()
	end
	local target = ClientState.field(place)
	if place == "castle" or not target then
		return nil
	end
	local load = ClientState.load(place)
	local left = FieldInfo.count(place, load)
	local title, sub, color
	if not target.loaded then
		title = if place == "wagon" then (if target.train then "빈 기차" else "빈 마차") else "잔 수정"
		sub = "짐이 떨어졌습니다. 성에 다녀오면 다시 쌓입니다"
		color = FieldInfo.EMPTY
	elseif place == "rock" then
		title = "수정 덩어리"
		sub = string.format(
			"수정 +%s · %s +%s · 남은 덩어리 %s",
			Formulas.formatNumber(target.crystals),
			Formulas.arrowDef(ClientState.held()).matName,
			Formulas.formatNumber(target.mats),
			left
		)
		color = FieldInfo.CRYSTAL
	elseif target.train then
		title = "황금 기차!"
		sub = string.format("골드 +%s · 별 조각 +%d", Formulas.formatNumber(target.gold), target.frag)
		color = Theme.Gold
	else
		title = if target.jam then "밀린 황금 마차" else "황금 마차"
		sub = string.format("골드 +%s · 남은 짐 %s", Formulas.formatNumber(target.gold), left)
		color = Theme.Gold
	end
	return { title = title, hp = target.hp, maxHp = target.maxHp, sub = sub, color = color }
end

-- 화면 아래의 안내 한 줄.
function FieldInfo.hint(place: Types.Place): string
	if place == "giant" then
		local giant = ClientState.giant()
		return if giant and giant.result ~= "fight"
			then "잠시 뒤 성으로 돌아갑니다"
			else "강한 화살도 첫 화살도 똑같이 부숩니다. 쏘고 있기만 하면 됩니다"
	end
	local target = ClientState.field(place)
	local state = ClientState.get()
	if target and not target.loaded then
		return "짐을 다 부쉈습니다. 성으로 돌아가 다음 화살을 노리세요"
	elseif state and state.profile.rebirths > 0 then
		return "" -- 이미 아는 사람이다
	elseif place == "wagon" then
		return "맞을 때마다 골드가 터집니다. 열두 번째에는 황금 기차가 옵니다"
	end
	return "다 부수면 한꺼번에 무너집니다. 수정 강화는 환생해도 남습니다"
end

return FieldInfo
