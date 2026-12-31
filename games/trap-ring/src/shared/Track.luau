--!strict
-- 길의 모양(숫자만). 곧은 길 둘을 나란히 놓고 양 끝을 이은 좁고 긴 고리.
-- 칸 0~4 는 +X 쪽으로 달리는 길(z = +16), 칸 5~9 는 -X 쪽으로 달리는 길(z = -16).
-- 칸 좌표: x = 칸 시작에서 달리는 방향으로, z = 달리는 사람의 오른쪽(고리의 바깥쪽)으로.

local Config = require(script.Parent:WaitForChild("Config"))

local Track = {}

local L = Config.CELL_LEN
local N = Config.SIDE_CELLS
local HALF = L * N / 2 -- 곧은 길의 절반 길이(120)

Track.HALF = HALF
Track.TURN_LEN = 2 * math.sqrt(Config.TURN_DEPTH ^ 2 + Config.LANE_Z ^ 2) -- 끝을 도는 길(꺾은선)
Track.LAP_LEN = Config.CELLS * L + 2 * Track.TURN_LEN
Track.LAP_TIME = Track.LAP_LEN / Config.WALK

-- 칸 c 의 달리는 방향(월드 X 의 부호)
function Track.dir(cell: number): number
	return if cell < N then 1 else -1
end

-- 칸 좌표 -> 월드 (x, z)
function Track.toWorld(cell: number, x: number, z: number): (number, number)
	if cell < N then
		return -HALF + cell * L + x, Config.LANE_Z + z
	end
	return HALF - (cell - N) * L - x, -Config.LANE_Z - z
end

-- 칸 4, 9 를 지난 뒤 끝을 도는 길 위의 점. d = 칸 끝에서부터 달린 거리(0..TURN_LEN)
function Track.turnPoint(cell: number, d: number): (number, number)
	local sign = Track.dir(cell)
	local half = Track.TURN_LEN / 2
	local u = math.clamp(d / half, 0, 2)
	local wx, wz
	if u <= 1 then
		wx = HALF + Config.TURN_DEPTH * u
		wz = Config.LANE_Z * (1 - u)
	else
		wx = HALF + Config.TURN_DEPTH * (2 - u)
		wz = -Config.LANE_Z * (u - 1)
	end
	return sign * wx, sign * wz
end

-- 달린 거리 x(칸 시작에서, 48 을 넘으면 끝을 도는 길)와 옆 자리 z -> 월드 (x, z, 달리는 방향의 각도)
function Track.along(cell: number, x: number, z: number): (number, number, number)
	local sign = Track.dir(cell)
	if x <= L or (cell % N) ~= N - 1 then
		local wx, wz = Track.toWorld(cell, x, z)
		return wx, wz, if sign > 0 then 0 else math.pi
	end
	local d = x - L
	local wx, wz = Track.turnPoint(cell, d)
	local ax, az = Track.turnPoint(cell, d - 0.5)
	local bx, bz = Track.turnPoint(cell, d + 0.5)
	return wx, wz, math.atan2(bz - az, bx - ax)
end

-- 월드 (x, z) -> 칸, 칸 좌표. 곧은 길 밖(끝 발판)이면 칸은 nil.
function Track.locate(wx: number, wz: number): (number?, number, number)
	if math.abs(wx) > HALF then
		return nil, 0, 0
	end
	if wz >= 0 then
		local along = wx + HALF
		local cell = math.min(N - 1, math.floor(along / L))
		return cell, along - cell * L, wz - Config.LANE_Z
	end
	local along = HALF - wx
	local cell = math.min(N - 1, math.floor(along / L))
	return cell + N, along - cell * L, -wz - Config.LANE_Z
end

function Track.nextCell(cell: number): number
	return (cell + 1) % Config.CELLS
end

-- 칸 하나를 지나는 데 걸리는 걷는 시간(끝 칸은 도는 길까지)
function Track.cellTime(cell: number): number
	local len = L
	if cell % N == N - 1 then
		len += Track.TURN_LEN
	end
	return len / Config.WALK
end

-- 서버가 받아 주는 가장 짧은 시간. 사람은 끝을 곧게 가로지를 수 있다(32스터드).
function Track.minCellTime(cell: number): number
	local len = L
	if cell % N == N - 1 then
		len += 2 * Config.LANE_Z - 2 * Config.LANE_HALF
	end
	return len / Config.WALK * Config.SPEED_SLACK
end

-- 문에서 들어오는 길의 시작점(칸 좌표 x 는 음수)
function Track.spawnPoint(gate: number, index: number): (number, number, number)
	local wx, wz = Track.toWorld(gate, -Config.RUNWAY + 6, (index - 2.5) * 2)
	return wx, wz, if Track.dir(gate) > 0 then 0 else math.pi
end

return Track
