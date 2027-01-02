--!strict
-- 폭풍의 앞과 뒤: 거의 찼을 때 낮은 음으로 알리고, 시작하면 글씨와 고리와 함께 색이 짙어지고, 끝나면 돌아온다.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Theme = require(Shared:WaitForChild("Theme"))

local ArrowFx = require(script.Parent:WaitForChild("ArrowFx"))
local Banner = require(script.Parent:WaitForChild("Banner"))
local ClientState = require(script.Parent:WaitForChild("ClientState"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local Pulse = require(script.Parent:WaitForChild("Pulse"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local SkillFx = require(script.Parent:WaitForChild("SkillFx"))

local StormFx = {}

local WARN = { 0.9, 0.95 } -- 게이지가 여기를 지날 때 한 번씩
local DEEPER = 0.18 -- 폭풍 동안 더 짙어지는 색
local IN, OUT = 0.3, 0.4
local RAGE = 0.34 -- 폭풍이 부른 폭풍은 색이 더 짙다

local color: ColorCorrectionEffect
local storming = false
local lastCharge: number? = nil -- 아직 상태를 못 받았거나 막 새 판이 됐으면 없다. 그때의 게이지는 내가 채운 것이 아니다
local again = false
local hints = 0
local HINTS, HINT_AT = 2, 0.15

local function tint(to: number, seconds: number)
	TweenService:Create(color, TweenInfo.new(seconds), { Saturation = to }):Play()
end

-- 폭풍이 끝나며 또 폭풍을 불렀다. 다음에 맞히면 시작한다.
function StormFx.chain()
	again = true
	Sfx.note(0.6, 0.6)
	Sfx.play("stormBoom")
	SkillFx.rage(true)
end

-- 처음 하는 사람에게 구름의 뜻을 두 번 알린다.
local function teach(before: number, charge: number)
	local state = ClientState.get()
	if hints >= HINTS or before >= HINT_AT or charge < HINT_AT or not state or state.profile.rebirths > 0 then
		return
	end
	hints += 1
	Hud.toast("맞히면 구름이 차요! 다 차면 화살이 쏟아집니다", Theme.Ui.accent)
end

-- 폭풍이 시작됐다.
function StormFx.began()
	if storming and not again then
		return -- 이미 쏟아지는 중이다(폭주는 폭풍을 자꾸 늘린다). 시작 연출을 되풀이하지 않는다
	end
	storming = true
	Sfx.play("stormStart")
	Sfx.play("stormBoom")
	local more = again
	if more then
		Sfx.note(1.5, 0.6)
		ArrowFx.shake(0.8)
	end
	Hud.banner(if again then "폭풍이 또 폭풍을!" else "화살 폭풍!", "", Theme.Ui.crit, Banner.STORM)
	Pulse.ring(Theme.Ui.accent, 4, if again then 34 else 16, if again then 0.6 else 0.4)
	again = false
	if not ClientState.reduced() then
		tint(if more then RAGE else DEEPER, IN)
	end
end

function StormFx.step()
	local charge, left = ClientState.storm()
	if storming and left <= 0 then
		storming = false
		tint(0, OUT)
		if not again then
			SkillFx.rage(false)
		end
	end
	if not ClientState.get() then
		return
	end
	local before = lastCharge or charge
	if left <= 0 and charge > before and not ClientState.finaleReady() then
		teach(before, charge)
		for index, mark in WARN do
			if before < mark and charge >= mark and charge < 1 then
				Sfx.note(0.7 + 0.1 * (index - 1), 0.35)
				break
			end
		end
	end
	lastCharge = charge
end

-- 모두 처음으로 돌린다(환생 연출을 시작할 때). 앞 판에서 부른 폭풍이 새 판의 첫 폭풍에 붙지 않는다.
function StormFx.clear()
	again = false
	storming = false
	lastCharge = nil
	tint(0, OUT)
end

function StormFx.start()
	color = Instance.new("ColorCorrectionEffect")
	color.Name = "ArrowStorm"
	color.Parent = Lighting
	RunService.Heartbeat:Connect(StormFx.step)
end

return StormFx
