--!strict
-- 성문 문짝과 보스를 내 화면에만 그린다. 진행이 사람마다 다르기 때문에 서버가 아니라 여기서 만든다.
--   성문이 남아 있으면: 문짝(널빤지)이 보이고, 맞을수록 널빤지가 떨어져 나간다.
--   성문이 부서지면: 통로 안쪽에서 보스가 걸어 나와 선다.
--   보스가 쓰러지면: 부서져 흩어지고, 곧바로 새 보스가 다시 걸어 나온다.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Layout = require(Shared:WaitForChild("Layout"))
local Rules = require(Shared:WaitForChild("Rules"))
local Theme = require(Shared:WaitForChild("Theme"))
local Types = require(Shared:WaitForChild("Types"))

local BossBuilder = require(script.Parent:WaitForChild("BossBuilder"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))

local StageView = {}

local EMERGE_SECONDS = 0.7 -- 보스가 걸어 나오는 시간
local IDLE_RANGE = 170 -- 이보다 먼 성의 보스는 가만히 둔다(보이지도 않는 것을 매 프레임 옮기지 않는다)
local FLASH_FADE = 7 -- 맞았을 때 번쩍임이 사라지는 빠르기

type View = {
	index: number,
	door: Model?,
	planks: { Part },
	bands: { Part },
	plankCount: number,
	doorGlow: Highlight?,
	boss: Model?,
	bossGlow: Highlight?,
	emerge: number, -- 0이면 통로 안, 1이면 다 나와 섬
	doorFlash: number,
	bossFlash: number,
}

local views: { View } = {}
local targets: Folder? = nil
local clock = 0

local function targetFolder(): Folder
	if targets and targets.Parent then
		return targets
	end
	local folder = Instance.new("Folder")
	folder.Name = "ArrowTargets"
	folder.Parent = Workspace
	targets = folder
	return folder
end

local function makeGlow(parent: Instance): Highlight
	local glow = Instance.new("Highlight")
	glow.FillColor = Color3.new(1, 1, 1)
	glow.FillTransparency = 1
	glow.OutlineTransparency = 1
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = parent
	return glow
end

-- 조각을 날려 보내며 사라지게 한다.
local function scatter(part: Part, push: Vector3, seconds: number)
	part.CanCollide = false
	part.CanQuery = false
	part.Parent = targetFolder()
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(part, info, {
		Position = part.Position + push,
		Orientation = Vector3.new(math.random(-180, 180), math.random(-180, 180), math.random(-180, 180)),
		Transparency = 1,
	}):Play()
	Debris:AddItem(part, seconds + 0.1)
end

local function buildDoor(view: View)
	local index = view.index
	local def = Config.Stages[index]
	local look = Theme.Stages[index]

	local model = Instance.new("Model")
	model.Name = "Door" .. index

	local count = math.clamp(math.floor(def.gateW / 2 + 0.5), 6, 14)
	local plankW = def.gateW / count
	local left = Layout.stageX(index) - def.gateW / 2
	local z = Layout.WALL_Z - 0.4

	local planks: { Part } = {}
	for n = 1, count do
		local plank = Instance.new("Part")
		plank.Name = "Plank"
		plank.Anchored = true
		plank.CanTouch = false
		plank.Size = Vector3.new(plankW - 0.1, def.gateH, 1.2)
		plank.Position = Vector3.new(left + (n - 0.5) * plankW, def.gateH / 2, z)
		plank.Color = look.door
		plank.Material = look.doorMaterial
		plank.TopSurface = Enum.SurfaceType.Smooth
		plank.BottomSurface = Enum.SurfaceType.Smooth
		plank.Parent = model
		planks[n] = plank
	end

	-- 떨어져 나가는 순서를 섞는다(성마다 늘 같은 순서).
	local rng = Random.new(index * 101)
	for n = count, 2, -1 do
		local other = rng:NextInteger(1, n)
		planks[n], planks[other] = planks[other], planks[n]
	end

	local bands: { Part } = {}
	for n, ratio in { 0.26, 0.74 } do
		local band = Instance.new("Part")
		band.Name = "Band"
		band.Anchored = true
		band.CanTouch = false
		band.Size = Vector3.new(def.gateW, 0.9, 0.3)
		band.Position = Vector3.new(Layout.stageX(index), def.gateH * ratio, Layout.WALL_Z + 0.35)
		band.Color = look.band
		band.Material = Enum.Material.Metal
		band.Parent = model
		bands[n] = band
	end

	view.door = model
	view.planks = planks
	view.bands = bands
	view.plankCount = count
	view.doorGlow = makeGlow(model)
	model.Parent = targetFolder()
end

-- 남은 체력 비율에 맞게 널빤지를 떼어 낸다.
local function setDoorFraction(view: View, fraction: number, animate: boolean)
	if not view.door then
		return
	end
	local keep = math.clamp(math.ceil(view.plankCount * fraction), 1, view.plankCount)
	while #view.planks > keep do
		local plank = table.remove(view.planks) :: Part
		if animate then
			scatter(plank, Vector3.new(math.random(-6, 6), math.random(2, 8), math.random(8, 16)), 0.55)
		else
			plank:Destroy()
		end
	end
	if fraction < 0.5 and #view.bands >= 2 then
		local band = table.remove(view.bands) :: Part
		if animate then
			scatter(band, Vector3.new(0, 4, 12), 0.55)
		else
			band:Destroy()
		end
	end
end

local function removeDoor(view: View, animate: boolean)
	local door = view.door
	if not door then
		return
	end
	if animate then
		for _, plank in view.planks do
			scatter(plank, Vector3.new(math.random(-10, 10), math.random(3, 12), math.random(10, 22)), 0.7)
		end
		for _, band in view.bands do
			scatter(band, Vector3.new(math.random(-4, 4), 6, 16), 0.7)
		end
	end
	view.door = nil
	view.planks = {}
	view.bands = {}
	view.doorGlow = nil
	door:Destroy()
end

local function placeBoss(view: View)
	local boss = view.boss
	if not boss then
		return
	end
	local x, y, standZ = Layout.bossFeet(view.index)
	local hideZ = Layout.bossHideZ(view.index)
	local t = math.clamp(view.emerge, 0, 1)
	local eased = 1 - (1 - t) * (1 - t)
	local bob = 0
	if t >= 1 then
		bob = math.sin(clock * 2 + view.index) * 0.012 * Config.Stages[view.index].bossH
	end
	boss:PivotTo(CFrame.new(x, y + bob, hideZ + (standZ - hideZ) * eased))
end

-- 보스를 새로 세운다. walkOut이 true면 통로 안에서 걸어 나온다.
local function spawnBoss(view: View, walkOut: boolean)
	if view.boss then
		view.boss:Destroy()
	end
	local model = BossBuilder.build(view.index)
	view.boss = model
	view.bossGlow = makeGlow(model)
	view.emerge = if walkOut then 0 else 1
	placeBoss(view)
	model.Parent = targetFolder()
end

local function killBoss(view: View)
	local boss = view.boss
	if not boss then
		return
	end
	view.boss = nil
	view.bossGlow = nil
	local height = Config.Stages[view.index].bossH
	for _, child in boss:GetChildren() do
		if child:IsA("Part") and child.Transparency < 1 then
			local spread = height * 0.5
			scatter(
				child,
				Vector3.new(math.random(-100, 100) / 100 * spread, math.random(20, 100) / 100 * spread, math.random(0, 100) / 100 * spread),
				0.6
			)
		end
	end
	boss:Destroy()
end

-- 서버가 보내 준 상태와 화면을 맞춘다(접속 직후, 초기화, 순서가 어긋났을 때).
local function reconcile(state: Types.PublicState)
	for index, view in views do
		local broken = state.profile.gates[index] == true
		if broken then
			if view.door then
				removeDoor(view, false)
			end
			if not view.boss then
				spawnBoss(view, false)
			end
		else
			if view.boss then
				view.boss:Destroy()
				view.boss = nil
				view.bossGlow = nil
			end
			if not view.door then
				buildDoor(view)
			end
			setDoorFraction(view, state.session.gateHp[index] / Config.Stages[index].gateHp, false)
		end
	end
end

-- 화살 한 발의 결과를 화면에 반영한다.
function StageView.onHit(stage: number, kind: number, hp: number, maxHp: number, flag: boolean)
	local view = views[stage]
	if not view then
		return
	end
	if kind == Rules.KIND_GATE then
		view.doorFlash = 1
		if flag then
			removeDoor(view, true)
			spawnBoss(view, true)
		else
			setDoorFraction(view, hp / math.max(1, maxHp), true)
		end
	elseif kind == Rules.KIND_BOSS then
		view.bossFlash = 1
		if flag then
			killBoss(view)
			spawnBoss(view, true) -- 보스는 잡히는 즉시 다시 나온다
		end
	end
end

-- 자동 조준이 겨눌 점. spread는 0~1로, 화살이 한 점에만 꽂히지 않게 흩는 정도.
function StageView.aimPoint(stage: number, spread: number): Vector3
	local state = ClientState.get()
	local broken = state ~= nil and state.profile.gates[stage] == true
	local box = Layout.targetBox(stage, broken)
	local x, y, z = Layout.targetCenter(stage, broken)
	local dx = (box.maxX - box.minX) * 0.3 * spread * (math.random() * 2 - 1)
	local dy = (box.maxY - box.minY) * 0.25 * spread * (math.random() * 2 - 1)
	return Vector3.new(x + dx, y + dy, if broken then box.maxZ else z)
end

function StageView.folder(): Folder
	return targetFolder()
end

function StageView.start()
	for index = 1, Config.TIERS do
		views[index] = {
			index = index,
			door = nil,
			planks = {},
			bands = {},
			plankCount = 0,
			doorGlow = nil,
			boss = nil,
			bossGlow = nil,
			emerge = 1,
			doorFlash = 0,
			bossFlash = 0,
		}
	end

	ClientState.changed:Connect(reconcile)
	local state = ClientState.get()
	if state then
		reconcile(state)
	end

	RunService.RenderStepped:Connect(function(dt: number)
		clock += dt
		local camera = Workspace.CurrentCamera
		local cameraX = if camera then camera.CFrame.Position.X else 0
		for _, view in views do
			if view.boss then
				-- 걸어 나오는 중이면 늘 옮기고, 다 나온 뒤의 숨 쉬는 움직임은 가까이 있는 보스만 한다.
				local emerging = view.emerge < 1
				if emerging then
					view.emerge = math.min(1, view.emerge + dt / EMERGE_SECONDS)
				end
				if emerging or math.abs(cameraX - Layout.stageX(view.index)) < IDLE_RANGE then
					placeBoss(view)
				end
			end
			if view.bossFlash > 0 then
				view.bossFlash = math.max(0, view.bossFlash - dt * FLASH_FADE)
				if view.bossGlow then
					view.bossGlow.FillTransparency = 1 - 0.6 * view.bossFlash
				end
			end
			if view.doorFlash > 0 then
				view.doorFlash = math.max(0, view.doorFlash - dt * FLASH_FADE)
				if view.doorGlow then
					view.doorGlow.FillTransparency = 1 - 0.5 * view.doorFlash
				end
			end
		end
	end)
end

return StageView
