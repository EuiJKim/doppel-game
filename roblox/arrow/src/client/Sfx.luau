--!strict
-- 효과음. 로블록스 프로그램에 기본으로 들어 있는 소리 파일만 쓴다(따로 올리거나 허락받을 필요가 없다).
-- 다른 소리로 바꾸려면 아래 SOUNDS의 id를 "rbxassetid://숫자" 형태로 고치면 된다.

local SoundService = game:GetService("SoundService")

local Sfx = {}

type SoundDef = { id: string, volume: number, pitch: number }

local SOUNDS: { [string]: SoundDef } = {
	shoot = { id = "rbxasset://sounds/action_jump.mp3", volume = 0.25, pitch = 1.7 },
	hit = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.35, pitch = 1.3 },
	crit = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.6, pitch = 0.9 },
	blocked = { id = "rbxasset://sounds/action_footsteps_plastic.mp3", volume = 0.4, pitch = 1.6 },
	gateBreak = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.6, pitch = 0.9 },
	bossDown = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.45, pitch = 1.25 },
	click = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.5, pitch = 1 },
	loot = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.45, pitch = 1.4 },
}

local templates: { [string]: Sound } = {}

local function template(name: string): Sound?
	local existing = templates[name]
	if existing then
		return existing
	end
	local def = SOUNDS[name]
	if not def then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = "Arrow_" .. name
	sound.SoundId = def.id
	sound.Volume = def.volume
	sound.PlaybackSpeed = def.pitch
	sound.Parent = SoundService
	templates[name] = sound
	return sound
end

-- pitch를 주면 그 소리만 높낮이를 바꿔서 낸다.
function Sfx.play(name: string, pitch: number?)
	local sound = template(name)
	if not sound then
		return
	end
	if pitch then
		local copy = sound:Clone()
		copy.PlaybackSpeed = pitch
		copy.Parent = SoundService
		SoundService:PlayLocalSound(copy)
		task.delay(2, function()
			copy:Destroy()
		end)
	else
		SoundService:PlayLocalSound(sound)
	end
end

-- 새 화살을 얻었을 때의 짧은 가락.
function Sfx.fanfare()
	local base = SOUNDS.loot.pitch
	for step, ratio in { 1, 1.26, 1.5, 2 } do
		task.delay((step - 1) * 0.11, function()
			Sfx.play("loot", base * ratio)
		end)
	end
end

return Sfx
