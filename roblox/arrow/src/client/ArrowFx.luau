--!strict
-- 눈에 보이는 화살, 맞았을 때 튀는 빛, 피해 숫자. 모두 보이기만 하는 것이고 판정은 서버가 한다.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Formulas = require(Shared:WaitForChild("Formulas"))
local Theme = require(Shared:WaitForChild("Theme"))

local ArrowFx = {}

local STICK_SECONDS = 0.35 -- 꽂힌 화살이 남아 있는 시간
local MAX_FLIGHTS = 60 -- 한꺼번에 날아다니는 화살 수 한도

type Flight = {
	model: Model,
	from: Vector3,
	to: Vector3,
	elapsed: number,
	duration: number,
	burst: Color3,
}

local BURST_POOL = 10 -- 미리 만들어 두는 "빛 조각 내뿜는 자리" 수

local flights: { Flight } = {}
local fxFolder: Folder? = nil
local burstAnchors: { Part } = {}
local burstEmitters: { ParticleEmitter } = {}
local burstIndex = 0
local otherTimers: { [Player]: number } = {}

function ArrowFx.folder(): Folder
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	local folder = Instance.new("Folder")
	folder.Name = "ArrowFx"
	folder.Parent = Workspace
	fxFolder = folder
	return folder
end

local function fxPart(name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

-- 화살 모형. 앞(-Z)이 화살촉이다.
local function buildArrow(tier: number, skinId: string): Model
	local def = Config.Arrows[tier] or Config.Arrows[1]
	local look = Theme.Arrows[tier] or Theme.Arrows[1]
	local skin = Theme.skin(skinId)
	local length, thick = def.length, def.thickness

	local model = Instance.new("Model")
	model.Name = "Arrow"

	local shaft = fxPart("Shaft", Vector3.new(thick, thick, length), look.shaft, look.material)
	shaft.CFrame = CFrame.new(0, 0, 0)
	shaft.Parent = model
	model.PrimaryPart = shaft

	local head = fxPart(
		"Head",
		Vector3.new(thick * 2.2, thick * 2.2, thick * 3),
		look.head,
		if look.glow then Enum.Material.Neon else Enum.Material.Metal
	)
	head.CFrame = CFrame.new(0, 0, -length / 2 - thick * 1.2)
	head.Parent = model

	local feather = fxPart("Feather", Vector3.new(thick * 2.8, thick * 0.4, length * 0.16), look.feather, Enum.Material.Fabric)
	feather.CFrame = CFrame.new(0, 0, length / 2 - length * 0.1)
	feather.Parent = model
	local feather2 = fxPart("Feather", Vector3.new(thick * 0.4, thick * 2.8, length * 0.16), look.feather, Enum.Material.Fabric)
	feather2.CFrame = CFrame.new(0, 0, length / 2 - length * 0.1)
	feather2.Parent = model

	-- 꼬리 빛(스킨)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, thick * 0.5 + skin.width * 0.5, length / 2)
	a0.Parent = shaft
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -thick * 0.5 - skin.width * 0.5, length / 2)
	a1.Parent = shaft
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = skin.trail
	trail.Lifetime = 0.22
	trail.LightEmission = 0.7
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.FaceCamera = true -- 꼬리 빛은 납작한 띠라서, 쏜 사람 뒤에서도 보이도록 늘 카메라를 보게 한다
	trail.Parent = shaft

	return model
end

-- 빛 조각을 내뿜는 자리 몇 개를 미리 만들어 두고 돌려 쓴다.
-- (방금 만든 것은 그 프레임에 내뿜어도 보이지 않는 일이 있고, 매번 만들고 지우는 것보다 가볍다.)
local function buildBursts()
	table.clear(burstAnchors)
	table.clear(burstEmitters)
	for index = 1, BURST_POOL do
		local anchor = fxPart("Burst", Vector3.new(0.2, 0.2, 0.2), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
		anchor.Transparency = 1
		anchor.Position = Vector3.new(0, 10, 0)
		anchor.Parent = ArrowFx.folder()

		local emitter = Instance.new("ParticleEmitter")
		emitter.Enabled = false
		emitter.Rate = 0
		emitter.Size = NumberSequence.new(0.7, 0)
		emitter.Lifetime = NumberRange.new(0.25, 0.5)
		emitter.Speed = NumberRange.new(10, 24)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Drag = 3
		emitter.Acceleration = Vector3.new(0, -30, 0)
		emitter.LightEmission = 0.8
		emitter.Parent = anchor

		burstAnchors[index] = anchor
		burstEmitters[index] = emitter
	end
end

-- 맞은 자리에서 빛 조각이 튄다.
function ArrowFx.burst(position: Vector3, color: Color3, amount: number)
	burstIndex = burstIndex % BURST_POOL + 1
	local anchor = burstAnchors[burstIndex]
	if not anchor or not anchor:IsDescendantOf(Workspace) then
		buildBursts() -- 처음이거나, 누가 지웠다면 다시 만든다
		anchor = burstAnchors[burstIndex]
	end
	local emitter = burstEmitters[burstIndex]
	anchor.Position = position
	emitter.Color = ColorSequence.new(color)
	emitter:Emit(amount)
end

-- 피해 숫자가 떠오른다.
function ArrowFx.number(position: Vector3, text: string, color: Color3, big: boolean)
	local anchor = fxPart("Number", Vector3.new(0.2, 0.2, 0.2), color, Enum.Material.SmoothPlastic)
	anchor.Transparency = 1
	anchor.Position = position
	anchor.Parent = ArrowFx.folder()

	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(220, 60)
	board.AlwaysOnTop = true
	board.LightInfluence = 0
	board.StudsOffset = Vector3.new(math.random(-20, 20) / 10, 0, 0)
	board.Parent = anchor

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.Text = text
	label.TextSize = if big then 34 else 24
	label.TextColor3 = color
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0.3
	label.Parent = board

	local info = TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(board, info, { StudsOffset = board.StudsOffset + Vector3.new(0, 5, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(anchor, 0.85)
end

-- 서버가 알려 준 한 발의 결과를 숫자와 빛으로 보여 준다.
function ArrowFx.showHit(position: Vector3, damage: number, crit: boolean, blocked: boolean, skinId: string)
	if blocked then
		ArrowFx.number(position, "튕김", Theme.Ui.textDim, false)
		return
	end
	local color = if crit then Theme.Ui.crit else Color3.new(1, 1, 1)
	local text = Formulas.formatNumber(damage)
	ArrowFx.number(position, if crit then text .. "!" else text, color, crit)
	ArrowFx.burst(position, Theme.skin(skinId).burst, if crit then 14 else 7)
end

-- 화살 한 발을 날린다.
function ArrowFx.shoot(from: Vector3, to: Vector3, tier: number, skinId: string)
	if #flights >= MAX_FLIGHTS then
		return
	end
	local distance = (to - from).Magnitude
	if distance < 0.5 then
		return
	end
	-- 화살 가운데가 아니라 촉이 맞은 자리에 닿도록 조금 덜 간다.
	local def = Config.Arrows[tier] or Config.Arrows[1]
	local back = math.min(def.length * 0.4, distance * 0.5)
	to -= (to - from).Unit * back
	distance -= back
	local model = buildArrow(tier, skinId)
	model:PivotTo(CFrame.lookAt(from, to))
	model.Parent = ArrowFx.folder()
	table.insert(flights, {
		model = model,
		from = from,
		to = to,
		elapsed = 0,
		duration = math.clamp(distance / Config.Combat.arrowSpeed, 0.05, 0.7),
		burst = Theme.skin(skinId).burst,
	})
end

local function stepFlights(dt: number)
	for index = #flights, 1, -1 do
		local flight = flights[index]
		flight.elapsed += dt
		local alpha = math.min(1, flight.elapsed / flight.duration)
		local position = flight.from:Lerp(flight.to, alpha)
		flight.model:PivotTo(CFrame.lookAt(position, position + (flight.to - flight.from)))
		if alpha >= 1 then
			table.remove(flights, index)
			Debris:AddItem(flight.model, STICK_SECONDS)
		end
	end
end

-- 다른 사람의 화살: 서버가 붙여 둔 표시(쏘는 중인지, 겨눈 곳, 빠르기)를 보고 여기서 흉내 내어 그린다.
local function stepOthers(dt: number)
	local localPlayer = Players.LocalPlayer
	for _, player in Players:GetPlayers() do
		if player == localPlayer then
			continue
		end
		local firing = player:GetAttribute("ArrowFiring") == true
		local aim = player:GetAttribute("ArrowAim")
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not firing or typeof(aim) ~= "Vector3" or not root or not root:IsA("BasePart") then
			otherTimers[player] = nil
			continue
		end
		local rate = player:GetAttribute("ArrowRate")
		local tier = player:GetAttribute("ArrowTier")
		local skin = player:GetAttribute("ArrowSkin")
		local timer = (otherTimers[player] or 0) + dt * (if type(rate) == "number" then rate else Config.Speed.base)
		if timer >= 1 then
			timer -= 1
			ArrowFx.shoot(
				root.Position + Vector3.new(0, 1.5, 0),
				aim,
				if type(tier) == "number" then tier else 1,
				if type(skin) == "string" then skin else "default"
			)
		end
		otherTimers[player] = timer
	end
end

function ArrowFx.start()
	buildBursts()
	RunService.RenderStepped:Connect(function(dt: number)
		stepFlights(dt)
		stepOthers(dt)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		otherTimers[player] = nil
	end)
end

return ArrowFx
