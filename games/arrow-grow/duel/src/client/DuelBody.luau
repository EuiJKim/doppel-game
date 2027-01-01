--!strict
-- 내 몸: 규칙이 정한 자리로 옮기기(구르기, 밀려남), 점프 막기, 보스 쪽 보기, 구르는 몸짓, 발밑 고리.
-- 자리는 늘 "시작한 곳에서 몇 초 지났는가"로 정해서, 물리가 조금 밀어도 다음 프레임에 바로잡힌다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DuelConfig = require(Shared:WaitForChild("DuelConfig"))
local DuelRules = require(Shared:WaitForChild("DuelRules"))
local Theme = require(Shared:WaitForChild("Theme"))

local Comfort = require(script.Parent:WaitForChild("Comfort"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))

local DuelBody = {}

local P = DuelConfig.Player
local ALONG_Y = CFrame.Angles(0, 0, math.pi / 2)
local READY, WAITING = Color3.fromRGB(96, 226, 255), Color3.fromRGB(70, 92, 110)
local GHOSTS = 4

local folder: Folder? = nil
local ring: Part? = nil
local shield: Part? = nil
local bow: { Part } = {}
local ghosts: { { part: Part, age: number } } = {}
local ghostAt = 0
local goldUntil = 0
local clock = 0
local tunedAt = 0
type Hinge = Motor6D | Attachment
local joint: Hinge? = nil
local jointRest = CFrame.identity
local searched: Instance? = nil -- 관절을 이미 찾아본 몸
local tuned: Humanoid? = nil

local function glow(name: string, shape: Enum.PartType, color: Color3, material: Enum.Material): Part
	local part = DebrisPool.newPart(name)
	part.Shape = shape
	part.Color = color
	part.Material = material
	part.Parent = folder
	return part
end

function DuelBody.start()
	if folder then
		return
	end
	local home = Instance.new("Folder")
	home.Name = "DuelBody"
	home.Parent = Workspace
	folder = home
	ring = glow("FootRing", Enum.PartType.Cylinder, READY, Enum.Material.Neon)
	shield = glow("Shield", Enum.PartType.Ball, Color3.fromRGB(190, 236, 255), Enum.Material.SmoothPlastic)
	-- 활: 두 날개와 손잡이. 캐릭터 모양과 상관없이 몸 앞에 떠 있다.
	for index, size in { Vector3.new(0.3, 2.1, 0.3), Vector3.new(0.3, 2.1, 0.3), Vector3.new(0.45, 1, 0.45) } do
		local piece = glow("Bow", Enum.PartType.Block, if index == 3 then Theme.Duel.brass else Theme.Duel.red, Enum.Material.Metal)
		piece.Size = size
		bow[index] = piece
	end
	for index = 1, GHOSTS do
		local part = glow("Ghost", Enum.PartType.Ball, READY, Enum.Material.Neon)
		part.Size = Vector3.one * 3
		ghosts[index] = { part = part, age = 9 }
	end
end

-- 살아 있는 내 몸. 없으면 nil.
function DuelBody.parts(): (BasePart?, Humanoid?)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and root:IsDescendantOf(Workspace) and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil, nil
end

-- 이 몸에서 점프를 없앤다. 새로 태어날 때마다 다시 부른다(같은 몸이면 아무 일도 없다).
local function tune(humanoid: Humanoid)
	if tuned == humanoid then
		return
	end
	tuned = humanoid
	tunedAt = clock
	joint = nil
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = 0
	humanoid.AutoJumpEnabled = false
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	-- 머리 위 이름과 체력 막대가 알림을 가리지 않게
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
end

-- 관절이 몸통에 붙는 자리. 걷는 동작은 이 값을 건드리지 않으므로 그 위에서 몸을 돌릴 수 있다.
local function restOf(hinge: Hinge): CFrame
	return if hinge:IsA("Motor6D") then hinge.C0 else hinge.CFrame
end

local function setRest(hinge: Hinge, to: CFrame)
	if hinge:IsA("Motor6D") then
		hinge.C0 = to
	else
		hinge.CFrame = to
	end
end

-- 구르는 몸짓에 쓸 관절(R15 는 Root, R6 는 RootJoint). 없는 몸이면 잔상만 보인다.
-- 새로 만든 장소의 캐릭터는 Motor6D 대신 AnimationConstraint 로 이어져 있다. 그때는 몸통 쪽 붙임점을 돌린다.
local function findJoint(root: BasePart): Hinge?
	local known = joint
	if known and known:IsDescendantOf(Workspace) then
		return known
	end
	local character = root.Parent
	if not character or searched == character then
		return nil
	end
	for _, item in character:GetDescendants() do
		if item.Name ~= "Root" and item.Name ~= "RootJoint" then
			continue
		end
		local hinge: Hinge? = nil
		if item:IsA("Motor6D") then
			hinge = item
		elseif item:IsA("AnimationConstraint") then
			local first, second = item.Attachment0, item.Attachment1
			hinge = if second and second.Parent == root then second else first
		end
		if hinge then
			joint = hinge
			jointRest = restOf(hinge)
			return hinge
		end
	end
	if clock - tunedAt > 3 then
		searched = character -- 3초를 기다려도 없으면 없는 몸이다. 매 프레임 뒤지지 않는다
	end
	return nil
end

-- 경기장 좌표로 본 내 자리.
function DuelBody.place(root: BasePart): (number, number)
	local at = root.Position - DuelConfig.Origin
	return at.X, at.Z
end

-- 걷는 방향(경기장 좌표). 카메라가 늘 북쪽을 보므로 그대로 쓴다.
function DuelBody.heading(humanoid: Humanoid): (number, number)
	local move = humanoid.MoveDirection
	return move.X, move.Z
end

-- 시작 자리에 세운다.
function DuelBody.stand(root: BasePart)
	local arena = DuelConfig.Arena
	local at = DuelConfig.world(arena.startX, root.Position.Y - DuelConfig.Origin.Y, arena.startZ)
	if root.Position.Y > DuelConfig.Origin.Y + 12 or root.Position.Y < DuelConfig.Origin.Y then
		at = DuelConfig.world(arena.startX, 3.5, arena.startZ)
	end
	root.CFrame = CFrame.new(at)
	root.AssemblyLinearVelocity = Vector3.zero
end

local function poseBow(root: BasePart, to: Vector3?)
	local from = root.Position + Vector3.new(0, 0.4, 0)
	local toward = if to then to - from else Vector3.new(0, 0, -1)
	local flat = Vector3.new(toward.X, 0, toward.Z)
	local base = CFrame.lookAt(from, from + (if flat.Magnitude > 0.1 then flat else -Vector3.zAxis)) * CFrame.new(0.5, 0, -1.9)
	bow[1].CFrame = base * CFrame.new(0, 1.3, 0.3) * CFrame.Angles(0.45, 0, 0)
	bow[2].CFrame = base * CFrame.new(0, -1.3, 0.3) * CFrame.Angles(-0.45, 0, 0)
	bow[3].CFrame = base
end

-- 아슬: 발밑 고리가 금빛으로.
function DuelBody.slip()
	goldUntil = clock + 0.45
end

-- 매 프레임. walk 는 걸을 수 있는가, to 는 겨눈 곳.
function DuelBody.step(dt: number, state: DuelRules.State, root: BasePart, humanoid: Humanoid, walk: boolean, to: Vector3?)
	clock += dt
	tune(humanoid)
	local speed = if walk then P.walk else 0
	if humanoid.WalkSpeed ~= speed then
		humanoid.WalkSpeed = speed
	end
	if humanoid.AutoRotate then
		humanoid.AutoRotate = false -- 늘 보스를 보고 쏜다
	end

	local height = root.Position.Y
	local x, z = DuelRules.forced(state)
	local at = root.Position
	if x and z and not state.over then
		at = DuelConfig.world(x, height - DuelConfig.Origin.Y, z)
	end
	if height < DuelConfig.Origin.Y - 3 or height > DuelConfig.Origin.Y + 15 then
		-- 바닥이 늦게 생겼거나 무언가에 튕겨 나갔다: 바닥 위로 되돌린다
		at = DuelConfig.world(state.x, 3.5, state.z)
		root.CFrame = CFrame.new(at)
		root.AssemblyLinearVelocity = Vector3.zero
	end
	local toward = if to then Vector3.new(to.X - at.X, 0, to.Z - at.Z) else Vector3.new(0, 0, -1)
	if toward.Magnitude < 0.5 then
		toward = Vector3.new(0, 0, -1)
	end
	-- 걷는 동안에는 방향이 꽤 달라졌을 때만 적는다(물리가 정한 자리를 괜히 덮어쓰지 않게).
	if x or toward.Unit:Dot(root.CFrame.LookVector) < 0.9995 then
		root.CFrame = CFrame.lookAt(at, at + toward)
	end
	if x and not state.over then
		-- 물리가 이 위에 속도를 더하지 않게 한다. 떨어지는 속도만 남긴다.
		root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, root.AssemblyLinearVelocity.Y), 0)
	end

	local now = DuelRules.now(state)
	local dash = state.roll
	local motor = findJoint(root)
	if motor then
		if dash and not Comfort.calm() then
			-- 가는 쪽으로 한 바퀴
			local part = math.clamp((now - dash.at) / dash.seconds, 0, 1)
			local axis = root.CFrame:VectorToObjectSpace(Vector3.new(dash.dz, 0, -dash.dx))
			if axis.Magnitude > 0.1 then
				setRest(motor, CFrame.fromAxisAngle(axis.Unit, part * math.pi * 2) * jointRest)
			end
		elseif restOf(motor) ~= jointRest then
			setRest(motor, jointRest)
		end
	end

	-- 잔상
	if dash then
		ghostAt -= dt
		if ghostAt <= 0 then
			ghostAt = 0.07
			local oldest = ghosts[1]
			for _, ghost in ghosts do
				if ghost.age > oldest.age then
					oldest = ghost
				end
			end
			oldest.age = 0
			oldest.part.Color = if clock < goldUntil then Theme.Duel.gold else READY
			oldest.part.CFrame = CFrame.new(root.Position)
		end
	else
		ghostAt = 0
	end
	for _, ghost in ghosts do
		if ghost.age < 1 then
			ghost.age += dt
			ghost.part.Transparency = math.min(1, 0.55 + ghost.age * 1.8)
			if ghost.part.Transparency >= 1 then
				ghost.age = 9
				ghost.part.CFrame = DebrisPool.PARK
			end
		end
	end

	-- 발밑 고리: 하늘색이면 구를 수 있다. 어두우면 아직.
	local foot = Vector3.new(root.Position.X, DuelConfig.Origin.Y + 0.32, root.Position.Z)
	local circle = ring
	if circle then
		local wait = math.clamp((state.rollReady - now) / P.rollEvery, 0, 1)
		local gold = clock < goldUntil
		local size = if gold then 7 else 4.4 - 1.6 * wait
		circle.Size = Vector3.new(0.1, size, size)
		circle.Color = if gold then Theme.Duel.gold elseif wait > 0 then WAITING else READY
		circle.Transparency = if gold then 0.25 else 0.35
		circle.CFrame = CFrame.new(foot) * ALONG_Y
	end
	local bubble = shield
	if bubble then
		-- 맞은 뒤 안 맞는 동안: 깜빡이지 않는 옅은 방울
		local left = state.safeUntil - now
		if left > 0 and not state.over then
			bubble.Size = Vector3.one * 6.4
			bubble.Transparency = 0.62 + 0.25 * (1 - math.min(1, left))
			bubble.CFrame = CFrame.new(root.Position)
		else
			bubble.CFrame = DebrisPool.PARK
		end
	end
	poseBow(root, to)
end

-- 나갈 때: 걷기와 점프와 몸을 처음 값으로. 본 게임에 옮기면 나가는 길에서 부른다.
function DuelBody.restore()
	local _, humanoid = DuelBody.parts()
	if humanoid then
		humanoid.WalkSpeed = P.walk
		humanoid.AutoRotate = true
		humanoid.JumpHeight = 7.2
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
	end
	local motor = joint
	if motor then
		setRest(motor, jointRest)
	end
	tuned = nil
	joint = nil
	for _, part in { ring, shield, bow[1], bow[2], bow[3] } :: { Part? } do
		if part then
			part.CFrame = DebrisPool.PARK
		end
	end
end

return DuelBody
