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
	splash = { id = "rbxasset://sounds/impact_water.mp3", volume = 0.4, pitch = 1, group = "hit" }, -- 고래가 부딪히는 소리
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
	domino = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.4, pitch = 1 }, -- 줄줄이 무너지기. 새 화살의 collapse 보다 작고 높다
	stormStart = { id = "rbxasset://sounds/action_jump.mp3", volume = 0.6, pitch = 0.7 },
	finale = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.85, pitch = 0.7 },
	giantBurst = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 1, pitch = 0.5 }, -- 거인이 터지는 순간. 가장 크다
	golden = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.7, pitch = 1.9 },
	goldenFled = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.5, pitch = 0.7 },
	click = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.5, pitch = 1 },
	-- 가락을 만드는 음. 무리가 없으므로 다른 소리에 밀려 빠지지 않는다.
	note = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.6, pitch = 1.4 },
	noteLow = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.35, pitch = 0.5 },
	stormBoom = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.3, pitch = 0.8 },
	-- 환생 연출
	tight = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.5, pitch = 0.6 },
	wind = { id = "rbxasset://sounds/action_falling.ogg", volume = 0.35, pitch = 0.7 },
	wound = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.6, pitch = 0.5 },
	returned = { id = "rbxasset://sounds/action_jump.mp3", volume = 0.5, pitch = 1.2 },
	loot = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.45, pitch = 1.4, group = "loot" },
	-- 성의 장치(ToyLook). 조짐, 터짐, 떨어짐이 저마다 다르게 들리도록 높이를 벌려 둔다.
	toyFuse = { id = "rbxasset://sounds/action_falling.ogg", volume = 0.35, pitch = 2.4 }, -- 심지가 탄다
	toyPop = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.5, pitch = 1.3 },
	toyBoom = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.9, pitch = 0.65 },
	toyRocket = { id = "rbxasset://sounds/action_jump.mp3", volume = 0.6, pitch = 0.55 },
	toyCreak = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.6, pitch = 0.5, group = "creak" },
	toyThud = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.6, pitch = 0.85 },
	toyClang = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.8, pitch = 0.55, group = "creak" },
	toyCrash = { id = "rbxasset://sounds/impact_explosion_03.mp3", volume = 0.95, pitch = 0.55 },
	toyRustle = { id = "rbxasset://sounds/impact_water.mp3", volume = 0.45, pitch = 1.7 }, -- 잎이 쏟아진다
	-- 2번, 4번, 6~10번 장치가 높이와 크기를 바꿔 쓴다. 무리가 없어 이어 내도 빠지지 않는다.
	toyRing = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.6, pitch = 1 }, -- 맑게 울리는 것
	toyKnock = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.5, pitch = 1 }, -- 둔하게 부딪히는 것
	toyHiss = { id = "rbxasset://sounds/action_falling.ogg", volume = 0.35, pitch = 1.6 }, -- 새는 바람
	toySplash = { id = "rbxasset://sounds/impact_water.mp3", volume = 0.5, pitch = 1 },
	toyWhoosh = { id = "rbxasset://sounds/action_jump.mp3", volume = 0.5, pitch = 0.9 },
}

-- 자주 나는 소리는 높낮이가 조금씩 다른 셋을 만들어 두고 돌려 쓴다.
local VARIED = { shoot = true, hit = true, crit = true, splash = true }
local VARY = { 1, 0.94, 1.06 }
local HEAVY_FROM, HEAVY_SHOOT = 5, 1.1 / 1.7 -- 5번 화살부터는 쏘는 소리가 무겁다
local WHALE = 7
local RAMP_STEP, RAMP_MOST, RAMP_REST = 1.03, 1.3, 1 -- 이어서 부서지면 소리가 조금씩 높아지고, 쉬면 돌아온다

local variants: { [string]: { Sound }? } = {}
local variantTurn = 0
local ramp = 1
local brokeAt = -math.huge

local templates: { [string]: Sound } = {}
local lastPlayed: { [string]: number } = {} -- [무리] = 마지막으로 낸 때
local breakTurn = 0

local BREAKS_PER_SECOND = 6

-- 막는 동안에도 낼 것. 막을 것을 적으면 새 소리가 샌다.
local OPEN = { click = true }
local duckEnds = -math.huge

local function ducked(name: string): boolean
	return os.clock() < duckEnds and not OPEN[name]
end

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

-- 높낮이가 조금 다른 셋 가운데 다음 것.
local function variant(name: string, base: Sound): Sound
	local list: { Sound } = variants[name] or { base }
	variants[name] = list
	for index = #list + 1, #VARY do
		local copy = base:Clone()
		copy.Parent = SoundService
		list[index] = copy
	end
	variantTurn = variantTurn % #VARY + 1
	return list[variantTurn]
end

-- 따로 다룰 소리를 하나 만들어 준다(부른 쪽이 켜고 지운다).
function Sfx.copy(name: string): Sound?
	local sound = template(name)
	if not sound then
		return nil
	end
	local copy = sound:Clone()
	copy.Parent = SoundService
	return copy
end

-- 가락의 음 하나. ratio 는 으뜸음의 몇 배 높이인가.
-- through 면 막는 동안에도 난다(뛰기의 음만 쓴다). 새 길이나 도감의 가락이 쉼을 깨지 않는다.
function Sfx.note(ratio: number, volume: number?, through: boolean?)
	Sfx.play("note", SOUNDS.note.pitch * ratio, volume, through)
end

-- 쏘는 소리와 맞는 소리는 화살에 따라 다르다.
function Sfx.shoot(tier: number)
	if ducked("shoot") then
		return
	end
	local sound = template("shoot")
	if sound and allow("shoot") then
		local chosen = variant("shoot", sound)
		chosen.PlaybackSpeed = SOUNDS.shoot.pitch * VARY[variantTurn] * (if tier >= HEAVY_FROM then HEAVY_SHOOT else 1)
		SoundService:PlayLocalSound(chosen)
	end
end

function Sfx.hit(tier: number, crit: boolean)
	Sfx.play(if crit then "crit" elseif tier == WHALE then "splash" else "hit")
end

-- pitch를 주면 그 소리만 높낮이를 바꿔서 낸다.
function Sfx.play(name: string, pitch: number?, volume: number?, through: boolean?)
	if ducked(name) and not through then
		return
	end
	local sound = template(name)
	if not sound then
		return
	end
	local group = SOUNDS[name].group
	if group and not allow(group) then
		return
	end
	if VARIED[name] and not pitch then
		local chosen = variant(name, sound)
		chosen.PlaybackSpeed = SOUNDS[name].pitch * VARY[variantTurn]
		SoundService:PlayLocalSound(chosen)
	elseif pitch then
		local copy = sound:Clone()
		copy.PlaybackSpeed = pitch
		copy.Volume = volume or copy.Volume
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
	local now = os.clock()
	ramp = if now - brokeAt > RAMP_REST then 1 else math.min(RAMP_MOST, ramp * RAMP_STEP)
	brokeAt = now
	local name = "break" .. breakTurn
	local sound = template(name)
	if sound then
		sound.PlaybackSpeed = SOUNDS[name].pitch * ramp
	end
	Sfx.play(name)
end

-- seconds 초 동안 가락과 단추 소리만 낸다. 이미 나고 있는 소리의 꼬리는 그대로 사라진다.
function Sfx.duck(seconds: number)
	duckEnds = math.max(duckEnds, os.clock() + seconds)
end

-- 막은 것을 바로 푼다(뛰기가 터질 때, 환생할 때).
function Sfx.free()
	duckEnds = -math.huge
end

-- 짧은 가락. big 이면 새 화살: 마지막 음에 낮은 울림을 겹치고 한 음을 더 올린다.
function Sfx.fanfare(big: boolean?)
	for step, ratio in { 1, 1.26, 1.5, 2 } do
		task.delay((step - 1) * 0.11, function()
			Sfx.note(ratio)
			if big and step == 4 then
				Sfx.play("noteLow")
			end
		end)
	end
	if big then
		task.delay(0.48, function()
			Sfx.note(2.52)
		end)
	end
end

return Sfx
