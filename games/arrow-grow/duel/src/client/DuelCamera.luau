--!strict
-- 고정 카메라: 앞 위에서 경기장 전체를 늘 한 화면에 보여 준다. 옆으로만 조금 따라온다.
-- 로블록스의 기본 카메라가 값을 되돌려 놓아도 되게, 매 프레임 종류와 시야각과 자리를 다시 적는다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DuelConfig = require(Shared:WaitForChild("DuelConfig"))

local DuelCamera = {}

local CAMERA, ARENA = DuelConfig.Camera, DuelConfig.Arena
local PITCH = math.rad(CAMERA.pitch)

local x = 0
local saved: { kind: Enum.CameraType, fov: number }? = nil

-- 가로세로 비에 맞는 시야각(세로, 도). 내가 어느 끝에 서도 경기장 네 귀가 화면 안에 든다.
-- 넓은 화면에서는 50도 그대로, 4:3 처럼 좁으면 조금 넓힌다.
function DuelCamera.fovFor(aspect: number): number
	local side = (ARENA.width / 2 - ARENA.margin) * CAMERA.follow + ARENA.width / 2
	local back = CAMERA.z - ARENA.depth
	local depth = back * math.cos(PITCH) + CAMERA.height * math.sin(PITCH)
	local need = math.deg(2 * math.atan(side / depth / math.max(0.3, aspect) * 1.03))
	return math.clamp(need, CAMERA.fov, CAMERA.maxFov)
end

-- 카메라가 놓일 자리. at 은 지금 카메라의 x(경기장 좌표).
function DuelCamera.pose(at: number): CFrame
	return CFrame.new(DuelConfig.world(at, CAMERA.height, CAMERA.z)) * CFrame.Angles(-PITCH, 0, 0)
end

-- 매 프레임. 내 x 를 0.15초쯤 뒤따른다.
function DuelCamera.step(dt: number, myX: number, shake: Vector3)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if not saved then
		saved = { kind = camera.CameraType, fov = camera.FieldOfView }
		x = myX * CAMERA.follow
	end
	x += (myX * CAMERA.follow - x) * (1 - math.exp(-dt / CAMERA.lag))
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	local view = camera.ViewportSize
	local fov = DuelCamera.fovFor(if view.Y > 0 then view.X / view.Y else 16 / 9)
	if math.abs(camera.FieldOfView - fov) > 0.01 then
		camera.FieldOfView = fov
	end
	local pose = DuelCamera.pose(x)
	camera.CFrame = pose * CFrame.new(shake)
	camera.Focus = CFrame.new(DuelConfig.world(0, 0, ARENA.depth / 2))
end

-- 결투장을 나갈 때: 들어오기 전 값으로. 본 게임에 옮기면 나가는 모든 길에서 이 함수를 부른다.
function DuelCamera.restore(humanoid: Humanoid?)
	local camera = Workspace.CurrentCamera
	local before = saved
	saved = nil
	if not camera or not before then
		return
	end
	camera.CameraType = if before.kind == Enum.CameraType.Scriptable then Enum.CameraType.Custom else before.kind
	camera.FieldOfView = before.fov
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

return DuelCamera
