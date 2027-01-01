--!strict
-- 발밑에서 퍼지는 고리 하나. 강화를 샀을 때와 폭풍이 시작될 때 쓴다. 파트 하나를 돌려 쓴다.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))

local Pulse = {}

local FOOT = 2.85 -- 몸 가운데에서 발바닥까지
local disc: Part? = nil

-- 지름이 from 에서 to 로 seconds 동안 퍼지며 사라진다. 움직임을 줄인 사람에게는 그리지 않는다.
function Pulse.ring(color: Color3, from: number, to: number, seconds: number)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if ClientState.reduced() or not root or not root:IsA("BasePart") then
		return
	end
	local part = disc
	if not part or not part.Parent then
		local made = DebrisPool.newPart("Pulse")
		made.Shape = Enum.PartType.Cylinder
		made.Material = Enum.Material.Neon
		made.Parent = ArrowFx.folder():FindFirstChild("Pool") or ArrowFx.folder()
		disc = made
		part = made
	end
	local ring = part :: Part
	ring.Color = color
	ring.Transparency = 0.45
	ring.Size = Vector3.new(0.12, from, from)
	ring.CFrame = CFrame.new(root.Position - Vector3.new(0, FOOT - 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	TweenService:Create(ring, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.12, to, to),
		Transparency = 1,
	}):Play()
end

return Pulse
