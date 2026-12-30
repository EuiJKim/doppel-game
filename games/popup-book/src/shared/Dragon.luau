--!strict
-- 종이 용의 상태 기계(순수 계산). 서버가 시간을 넣어 돌리고, 화면은 상태를 받아 그린다.
--   idle 숨 고르기 → warn 예고(그림자 / 숨 들이쉬기) → strike 판정 → rest 쉼(탭이 내려온다) → idle …
--   쉬는 동안 탭이 당겨지면 hurt(몸 한 마디가 접힌다) → idle. 세 번째면 folded.
-- 공격 차례는 정해져 있다: 내려찍기, 내려찍기, 바람(왼쪽·오른쪽 번갈아).

local Config = require(script.Parent:WaitForChild("Config"))
local DragonClips = require(script.Parent:WaitForChild("DragonClips"))
local Types = require(script.Parent:WaitForChild("Types"))

type DragonState = Types.DragonState

export type Target = { id: number, x: number, z: number }

local Dragon = {}

local D = Config.Dragon

function Dragon.new(now: number, active: boolean): DragonState
	return {
		phase = if active then "idle" else "none",
		at = now,
		untilAt = now + D.idle,
		attack = "slam",
		tx = 0,
		tz = 0,
		tabs = 0,
		count = 0,
	}
end

function Dragon.copy(state: DragonState): DragonState
	return table.clone(state)
end

-- n 번째 공격의 종류.
function Dragon.attackKind(count: number): string
	local slot = count % 3
	if slot < 2 then
		return "slam"
	end
	return if (count // 3) % 2 == 0 then "windL" else "windR"
end

-- 몸이 (x, z) 쪽으로 도는 각도(도). 앞(+Z)이 0, 좌우 한도 안으로 자른다.
function Dragon.yawTo(x: number, z: number): number
	local dx, dz = x - D.at[1], z - D.at[3]
	if dx * dx + dz * dz < 1e-6 then
		return 0
	end
	return math.clamp(math.deg(math.atan2(dx, dz)), -D.slamYaw, D.slamYaw)
end

-- 내려찍을 자리: 몸에서 겨냥한 사람 쪽으로 정해진 거리만큼 떨어진 곳.
function Dragon.aim(x: number, z: number): (number, number)
	local yaw = math.rad(Dragon.yawTo(x, z))
	local reach = DragonClips.slamReach()
	return D.at[1] + math.sin(yaw) * reach, D.at[3] + math.cos(yaw) * reach
end

-- 이 자리에 있으면 맞는가.
function Dragon.hits(state: DragonState, x: number, z: number): boolean
	if state.attack == "slam" then
		local dx, dz = x - state.tx, z - state.tz
		local radius = D.slamRadius - D.mercy
		return dx * dx + dz * dz <= radius * radius
	elseif state.attack == "windL" then
		return x < -D.mercy and x >= -D.windSpan + D.mercy
	end
	return x >= D.mercy and x <= D.windSpan - D.mercy
end

local function enter(state: DragonState, phase: string, now: number, seconds: number)
	state.phase = phase
	state.at = now
	state.untilAt = now + seconds
end

-- 시간을 now 까지 진행한다. 판정이 일어났으면 맞은 사람의 id 목록을, 상태가 바뀌었는지와 함께 돌려준다.
function Dragon.step(state: DragonState, now: number, targets: { Target }, rest: number): ({ number }, boolean)
	local hit: { number } = {}
	local changed = false
	-- 한 번에 여러 구간을 건너뛸 수도 있으므로 되풀이한다(서버가 잠깐 멈췄을 때).
	for _ = 1, 8 do
		if state.phase == "none" or state.phase == "folded" or now < state.untilAt then
			break
		end
		local at = state.untilAt
		changed = true
		if state.phase == "idle" then
			if #targets == 0 then
				enter(state, "idle", now, D.idle)
				break
			end
			state.attack = Dragon.attackKind(state.count)
			local target = targets[state.count % #targets + 1]
			state.tx, state.tz = Dragon.aim(target.x, target.z)
			enter(state, "warn", at, DragonClips.warnTime(state.attack))
		elseif state.phase == "warn" then
			for _, target in targets do
				if Dragon.hits(state, target.x, target.z) then
					table.insert(hit, target.id)
				end
			end
			state.count += 1
			enter(state, "strike", at, D.strike)
		elseif state.phase == "strike" then
			enter(state, "rest", at, rest)
		elseif state.phase == "rest" then
			enter(state, "idle", at, D.idle)
		elseif state.phase == "hurt" then
			if state.tabs >= D.tabs then
				enter(state, "folded", at, 0)
			else
				enter(state, "idle", at, D.idle)
			end
		end
	end
	return hit, changed
end

-- 쉬는 동안 탭 하나가 끝까지 당겨졌다.
function Dragon.pullTab(state: DragonState, now: number): boolean
	if state.phase ~= "rest" then
		return false
	end
	state.tabs += 1
	enter(state, "hurt", now, D.hurt)
	return true
end

return Dragon
