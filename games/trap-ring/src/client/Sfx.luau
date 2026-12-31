--!strict
-- 효과음. 로블록스 프로그램에 기본으로 들어 있는 소리 파일만 쓴다(따로 올리거나 허락받을 필요가 없다).
-- 다른 소리로 바꾸려면 아래 SOUNDS 의 id 를 "rbxassetid://숫자" 형태로 고치면 된다.

local SoundService = game:GetService("SoundService")

local Sfx = {}

type SoundDef = { id: string, volume: number, pitch: number }

local TICK = "rbxasset://sounds/volume_slider.ogg"
local THUMP = "rbxasset://sounds/action_jump_land.mp3"
local JUMP = "rbxasset://sounds/action_jump.mp3"
local BOOM = "rbxasset://sounds/impact_explosion_03.mp3"
local WIND = "rbxasset://sounds/action_falling.ogg"
local RISE = "rbxasset://sounds/action_get_up.mp3"

local SOUNDS: { [string]: SoundDef } = {
	coin = { id = TICK, volume = 0.45, pitch = 1.7 }, -- 칸을 지남
	lay = { id = RISE, volume = 0.6, pitch = 1.1 }, -- 깔았다
	rise = { id = RISE, volume = 0.35, pitch = 0.7 }, -- 남의 함정이 솟음
	hit = { id = THUMP, volume = 0.9, pitch = 1.5 }, -- 걸렸다(내 함정에 남이)
	thud = { id = THUMP, volume = 0.5, pitch = 1.1 }, -- 누군가 날아감
	fly = { id = WIND, volume = 0.6, pitch = 1.3 }, -- 내가 날아감
	boom = { id = BOOM, volume = 0.8, pitch = 0.85 }, -- 자폭
	collect = { id = TICK, volume = 0.7, pitch = 1.2 }, -- 거뒀다(가락의 한 음)
	heart = { id = THUMP, volume = 0.8, pitch = 0.45 }, -- 심장 박동
	whoosh = { id = WIND, volume = 0.3, pitch = 2.0 }, -- 망치가 가장 높이 올라감
	blink = { id = TICK, volume = 0.3, pitch = 2.4 }, -- 다리가 곧 꺼짐
	level = { id = JUMP, volume = 0.6, pitch = 0.7 }, -- 함정이 한 단계 빨라짐
	pass = { id = TICK, volume = 0.4, pitch = 1.0 }, -- 함정을 피함
	click = { id = TICK, volume = 0.5, pitch = 1.0 },
	last = { id = JUMP, volume = 0.6, pitch = 1.6 }, -- 마지막 바퀴
}

local templates: { [string]: Sound } = {}
local counts: { [string]: number } = {}

function Sfx.ids(): { string }
	return { TICK, THUMP, JUMP, BOOM, WIND, RISE }
end

-- 시험용: 이름마다 몇 번 울렸는가
function Sfx.counts(): { [string]: number }
	return counts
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
	sound.Name = "Ring_" .. name
	sound.SoundId = def.id
	sound.Volume = def.volume
	sound.PlaybackSpeed = def.pitch
	sound.Parent = SoundService
	templates[name] = sound
	return sound
end

-- pitch, volume 을 주면 그 소리만 바꿔서 낸다(배수).
function Sfx.play(name: string, pitch: number?, volume: number?)
	local sound = template(name)
	if not sound then
		return
	end
	counts[name] = (counts[name] or 0) + 1
	if pitch or volume then
		local copy = sound:Clone()
		copy.PlaybackSpeed = sound.PlaybackSpeed * (pitch or 1)
		copy.Volume = sound.Volume * (volume or 1)
		copy.Parent = SoundService
		SoundService:PlayLocalSound(copy)
		task.delay(2, function()
			copy:Destroy()
		end)
	else
		SoundService:PlayLocalSound(sound)
	end
end

-- 거뒀다: 항아리가 클수록 긴 오름 가락.
function Sfx.fanfare(pot: number)
	local notes = math.clamp(math.floor(pot / 2) + 2, 3, 9)
	for step = 1, notes do
		task.delay((step - 1) * 0.07, function()
			Sfx.play("collect", 2 ^ ((step - 1) * 2 / 12))
		end)
	end
end

-- 심장 박동 한 번(쿵-쿵).
function Sfx.heartbeat(strength: number)
	Sfx.play("heart", 1, 0.5 + 0.5 * strength)
	task.delay(0.13, function()
		Sfx.play("heart", 0.85, 0.35 + 0.35 * strength)
	end)
end

return Sfx
