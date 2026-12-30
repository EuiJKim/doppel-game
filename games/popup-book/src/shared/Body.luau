--!strict
-- 캐릭터의 자리 읽기. 서버(판정)와 화면(실려 가기, 안내)이 같은 식을 쓴다.

local Config = require(script.Parent:WaitForChild("Config"))

local Body = {}

-- 몸 가운데(HumanoidRootPart)에서 발바닥까지의 거리.
function Body.feetOffset(character: Model): number
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and root:IsA("BasePart") and humanoid.RigType == Enum.HumanoidRigType.R15 and humanoid.HipHeight > 0 then
		return humanoid.HipHeight + root.Size.Y / 2
	end
	return Config.Body.feet
end

-- 캐릭터의 자리: x, 발바닥 높이, z. 캐릭터가 온전하지 않으면 nil.
function Body.feet(character: Model?): (number?, number, number)
	if not character then
		return nil, 0, 0
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil, 0, 0
	end
	local position = root.Position
	return position.X, position.Y - Body.feetOffset(character), position.Z
end

-- 살아 있는 캐릭터인가. 죽은 캐릭터는 관절이 풀려 몸이 바닥 아래로 떨어지므로 자리 판정에 쓰지 않는다.
function Body.alive(character: Model?): boolean
	if not character then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

-- 발바닥이 (x, y, z) 에 오도록 캐릭터를 옮길 CFrame. 방향은 +X(쪽의 오른쪽, 넘김 탭 쪽)를 본다.
function Body.standAt(character: Model, x: number, y: number, z: number): CFrame
	return CFrame.new(x, y + Body.feetOffset(character) + 0.1, z) * CFrame.Angles(0, -math.pi / 2, 0)
end

return Body
