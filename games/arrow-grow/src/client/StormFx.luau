--!strict
-- 폭풍의 앞과 뒤: 거의 찼을 때 낮은 음으로 알리고, 시작하면 글씨와 고리와 함께 색이 짙어지고, 끝나면 돌아온다.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Theme = require(Shared:WaitForChild("Theme"))

local Banner = require(script.Parent:WaitForChild("Banner"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local Pulse = require(script.Parent:WaitForChild("Pulse"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local StormFx = {}

local WARN = { 0.9, 0.95 } -- 게이지가 여기를 지날 때 한 번씩
local DEEPER = 0.18 -- 폭풍 동안 더 짙어지는 색
local IN, OUT = 0.3, 0.4

local color: ColorCorrectionEffect
local storming = false
local lastCharge = 0

local function tint(to: number, seconds: number)
	TweenService:Create(color, TweenInfo.new(seconds), { Saturation = to }):Play()
end

-- 폭풍이 시작됐다.
function StormFx.began()
	storming = true
	Sfx.play("stormStart")
	Sfx.play("stormBoom")
	Hud.banner("화살 폭풍!", "", Theme.Ui.crit, Banner.STORM)
	Pulse.ring(Theme.Ui.accent, 4, 16, 0.4)
	if not ClientState.reduced() then
		tint(DEEPER, IN)
	end
end

function StormFx.step()
	local charge, left = ClientState.storm()
	if storming and left <= 0 then
		storming = false
		tint(0, OUT)
	end
	if left <= 0 and charge > lastCharge and not ClientState.finaleReady() then
		for index, mark in WARN do
			if lastCharge < mark and charge >= mark and charge < 1 then
				Sfx.note(0.7 + 0.1 * (index - 1), 0.35)
				break
			end
		end
	end
	lastCharge = charge
end

function StormFx.start()
	color = Instance.new("ColorCorrectionEffect")
	color.Name = "ArrowStorm"
	color.Parent = Lighting
	RunService.Heartbeat:Connect(StormFx.step)
end

return StormFx
