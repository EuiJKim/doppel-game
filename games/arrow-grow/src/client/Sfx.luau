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
	shoot = { id = "rbxasset://sounds/action_jump.mp3", volume = 0.25, pitch = 1.7, group = "shoot" },
	hit = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.35, pitch = 1.3, group = "hit" },
	crit = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.6, pitch = 0.9, group = "hit" },
	blocked = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.3, pitch = 2.2, group = "hit" },
	gateBreak = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.6, pitch = 0.9 },
	bossDown = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.45, pitch = 1.25, group = "down" },
	-- 조각이 떨어지는 소리. 같은 소리가 되풀이되지 않게 높낮이가 다른 셋을 돌려 쓴다.
	break1 = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.22, pitch = 2.1, group = "break" },
	break2 = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.22, pitch = 2.5, group = "break" },
	break3 = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.22, pitch = 1.8, group = "break" },
	collapse = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.8, pitch = 0.6 },
	stormStart = { id = "rbxasset://sounds/action_jump.mp3", volume = 0.6, pitch = 0.7 },
	finale = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.85, pitch = 0.7 },
	giantBurst = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 1, pitch = 0.5 }, -- 거인이 터지는 순간. 가장 크다
	golden = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.7, pitch = 1.9 },
	goldenFled = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.5, pitch = 0.7 },
	click = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.5, pitch = 1 },
	loot = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.45, pitch = 1.4, group = "loot" },
}

local templates: { [string]: Sound } = {}
local lastPlayed: { [string]: number } = {} -- [무리] = 마지막으로 낸 때
local breakTurn = 0

local BREAKS_PER_SECOND = 6

local function groupLimit(group: string): number
	local draw = if InputMode.get() == "touch" then Config.Draw.touch else Config.Draw.desktop
	if group == "break" then
		return BREAKS_PER_SECOND
	elseif group == "down" or group == "loot" then
		return 1 / Config.BATCH_SECONDS -- 한 발에 한 마리씩 쓰러져도 모아서 낸다
	end
	return draw.hitSounds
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
