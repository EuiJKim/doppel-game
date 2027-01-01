--!strict
-- 환생 연출의 소리. 연출이 시작될 때 한꺼번에 걸어 두고, 건너뛰면 남은 것을 모두 버린다.

local TweenService = game:GetService("TweenService")

local Sfx = require(script.Parent:WaitForChild("Sfx"))

local RebirthSound = {}

local WIND_FADE = 0.5
local SEMITONE = 2 ^ (1 / 12)

local turn = 0
local wind: Sound? = nil

local function stopWind()
	if wind then
		wind:Destroy()
		wind = nil
	end
end

-- marks: 장면이 바뀌는 때(초). stars: 화살이 하나씩 별이 되는 때.
function RebirthSound.start(
	calm: boolean,
	marks: { rise: number, gather: number, rain: number, wound: number, back: number },
	stars: { number }
)
	RebirthSound.stop()
	local mine = turn
	local function at(seconds: number, run: () -> ())
		task.delay(seconds, function()
			if mine == turn then
				run()
			end
		end)
	end
	local function note(seconds: number, ratio: number, volume: number?)
		at(seconds, function()
			Sfx.note(ratio, volume)
		end)
	end

	Sfx.play("tight") -- 시위가 팽팽해진다
	if calm then
		note(4.4, 1, 0.4)
		note(4.55, 1.5, 0.4)
		return
	end
	at(marks.rise, function()
		local sound = Sfx.copy("wind")
		if sound then
			wind = sound
			sound:Play()
		end
	end)
	at(marks.gather - 0.2, function()
		if wind then
			TweenService:Create(wind, TweenInfo.new(WIND_FADE), { Volume = 0 }):Play()
		end
	end)
	at(marks.gather - 0.2 + WIND_FADE, stopWind)
	for index = 1, math.min(#stars, 10) do
		note(stars[index], SEMITONE ^ (index - 1), 0.4)
	end
	for index, ratio in { 1, 1.26, 1.5 } do
		note(marks.gather + (index - 1) * 0.12, ratio * 1.5, 0.35) -- 별자리가 다 섰다
	end
	for index = 1, 6 do
		note(marks.rain + (index - 1) * 0.2, 2.8 - (index - 1) * 0.16, 0.35)
	end
	for index = 1, 3 do
		note(marks.rain + 1.4 + (index - 1) * 0.65, 1 + (index - 1) * 0.12, 0.3) -- 시위가 감긴다
	end
	at(marks.wound, function()
		Sfx.play("wound")
	end)
	for index, ratio in { 1, 1.5, 2 } do
		note(marks.wound + (index - 1) * 0.1, ratio)
	end
	at(marks.back, function()
		Sfx.play("returned")
	end)
end

function RebirthSound.stop()
	turn += 1
	stopWind()
end

return RebirthSound
