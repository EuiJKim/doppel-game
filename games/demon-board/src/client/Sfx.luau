--!strict
-- 효과음. 로블록스 프로그램에 기본으로 들어 있는 소리 파일만 쓴다(따로 올리거나 허락받을 필요가 없다).
-- 다른 소리로 바꾸려면 아래 SOUNDS 의 id 를 "rbxassetid://숫자" 형태로 고치면 된다.
-- 같은 소리는 MIN_GAP 초 안에 다시 내지 않는다(한꺼번에 스무 마리가 죽어도 소리는 한 번).

local SoundService = game:GetService("SoundService")

local Sfx = {}

Sfx.MIN_GAP = 0.06

type SoundDef = { id: string, volume: number, pitch: number }

local SOUNDS: { [string]: SoundDef } = {
	click = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.5, pitch = 1 },
	place = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.5, pitch = 1.4 },
	deny = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.5, pitch = 0.5 },
	kill = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.3, pitch = 1.6 },
	counter = { id = "rbxasset://sounds/action_get_up.mp3", volume = 0.45, pitch = 1.6 },
	boom = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.3, pitch = 1.3 },
	leak = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.55, pitch = 0.7 },
	declare = { id = "rbxasset://sounds/action_falling.ogg", volume = 0.45, pitch = 0.7 },
	card = { id = "rbxasset://sounds/action_get_up.mp3", volume = 0.4, pitch = 1.2 },
	combo = { id = "rbxasset://sounds/action_jump.mp3", volume = 0.35, pitch = 1.5 },
}

local templates: { [string]: Sound } = {}
local lastPlayed: { [string]: number } = {}

function Sfx.ids(): { string }
	local list = {}
	for _, def in SOUNDS do
		table.insert(list, def.id)
	end
	return list
end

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
	sound.Name = "Demon_" .. name
	sound.SoundId = def.id
	sound.Volume = def.volume
	sound.PlaybackSpeed = def.pitch
	sound.Parent = SoundService
	templates[name] = sound
	return sound
end

-- pitch 를 주면 높낮이를 바꿔서 낸다(틀 하나의 값을 바꾼다. 새 소리를 만들지 않는다).
function Sfx.play(name: string, pitch: number?)
	local sound = template(name)
	if not sound then
		return
	end
	local now = os.clock()
	if now - (lastPlayed[name] or -1) < Sfx.MIN_GAP then
		return
	end
	lastPlayed[name] = now
	sound.PlaybackSpeed = pitch or SOUNDS[name].pitch
	SoundService:PlayLocalSound(sound)
end

-- 연속 처치: 단계가 오를수록 높은 소리.
function Sfx.combo(tier: number)
	Sfx.play("combo", 1.2 + 0.2 * math.clamp(tier, 1, 5))
end

return Sfx
