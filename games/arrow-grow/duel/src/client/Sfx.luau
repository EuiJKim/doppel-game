--!strict
-- 효과음. 로블록스 프로그램에 기본으로 들어 있는 소리 파일만 쓴다(따로 올리거나 허락받을 필요가 없다).
-- 다른 소리로 바꾸려면 아래 SOUNDS의 id를 "rbxassetid://숫자" 형태로 고치면 된다.

-- 같은 무리의 소리는 1초에 정한 수까지만 낸다(폭풍 때 소리가 뭉개지지 않게). 넘치는 것은 그냥 내지 않는다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local InputMode = require(script.Parent:WaitForChild("InputMode"))

local Sfx = {}

-- group: 함께 세는 무리. 없으면 늘 낸다.
type SoundDef = { id: string, volume: number, pitch: number, group: string? }

local SOUNDS: { [string]: SoundDef } = {
	shoot = { id = "rbxasset://sounds/action_jump.mp3", volume = 0.18, pitch = 1.7, group = "shoot" },
	hit = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.3, pitch = 1.3, group = "hit" },
	-- 조각이 떨어지는 소리. 높낮이가 다른 셋을 돌려 쓴다
	break1 = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.3, pitch = 2.1, group = "break" },
	break2 = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.3, pitch = 2.5, group = "break" },
	break3 = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.3, pitch = 1.8, group = "break" },
	-- 바위가 공중에서 깨짐
	shatter = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.6, pitch = 1.5 },
	-- 열차가 끝벽에 박힘
	crash = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.6, pitch = 0.95 },
	-- 바위가 떨어짐
	land = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.35, pitch = 1.2, group = "land" },
	-- 팔, 굴뚝이 떨어져 나감
	weapon = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.95, pitch = 0.75 },
	weapon2 = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.9, pitch = 0.5 },
	-- 알림: 열차의 경적(기본 소리를 낮춰 쓴 대역)
	train = { id = "rbxasset://sounds/ouch.ogg", volume = 0.5, pitch = 0.42 },
	-- 알림: 바위
	boulder = { id = "rbxasset://sounds/action_falling.ogg", volume = 0.4, pitch = 1.5 },
	-- 알림: 차단기 종소리
	arm = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.9, pitch = 2.3 },
	-- 알림: 증기
	steam = { id = "rbxasset://sounds/impact_water.mp3", volume = 0.45, pitch = 1.7 },
	roll = { id = "rbxasset://sounds/action_jump.mp3", volume = 0.45, pitch = 1.15 },
	-- 아슬
	slip = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.95, pitch = 2.9 },
	hurt = { id = "rbxasset://sounds/ouch.ogg", volume = 0.8, pitch = 0.85 },
	hurt2 = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.9, pitch = 0.7 },
	stormStart = { id = "rbxasset://sounds/action_jump.mp3", volume = 0.6, pitch = 0.7 },
	finale = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.85, pitch = 0.7 },
	phase = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.7, pitch = 0.6 },
	win = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 1, pitch = 0.5 },
	lose = { id = "rbxasset://sounds/action_falling.ogg", volume = 0.6, pitch = 0.6 },
	click = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.5, pitch = 1 },
	loot = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.45, pitch = 1.4 },
}

local templates: { [string]: Sound } = {}
local lastPlayed: { [string]: number } = {} -- [무리] = 마지막으로 낸 때
local breakTurn = 0

local BREAKS_PER_SECOND = 6

local function groupLimit(group: string): number
	local draw = if InputMode.get() == "touch" then Config.Draw.touch else Config.Draw.desktop
	return if group == "break" then BREAKS_PER_SECOND else draw.hitSounds
end

-- 이 무리의 소리를 지금 내도 되는가. 된다면 냈다고 적어 둔다.
local function allow(group: string): boolean
	local now = os.clock()
	local last = lastPlayed[group]
	if last and now - last < 1 / groupLimit(group) - 1e-6 then
		return false
	end
	lastPlayed[group] = now
	return true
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
	local group = SOUNDS[name].group
	if group and not allow(group) then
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

-- 조각이 떨어지는 소리.
function Sfx.breaking()
	breakTurn = breakTurn % 3 + 1
	Sfx.play("break" .. breakTurn)
end

-- 이겼을 때의 짧은 가락.
function Sfx.fanfare()
	local base = SOUNDS.loot.pitch
	for step, ratio in { 1, 1.26, 1.5, 2 } do
		task.delay((step - 1) * 0.11, function()
			Sfx.play("loot", base * ratio)
		end)
	end
end

-- 차단기 종소리: 땡땡땡.
function Sfx.bell()
	for step = 0, 2 do
		task.delay(step * 0.16, function()
			Sfx.play("arm", if step % 2 == 0 then 2.3 else 1.9)
		end)
	end
end

return Sfx
