--!strict
-- 조각 하나가 놓일 자리(CFrame)를 계산한다. 화면(PageView)과 미리보기 도구(dump_scenes)가 같이 쓴다.
--   fold: 접힌 각도(도). 0 = 서 있음, 90 = 완전히 누움. Fold 모듈이 준다.
--   서 있는 얇은 종이는 접는 선(자기 X 축)을 축으로 뒤로 눕는다.
--   깊이가 있는 덩어리(언덕, 배 등)와 누워 있는 조각은 접을 수 없으므로 쪽 속으로 가라앉는다.

local PieceInfo = require(script.Parent:WaitForChild("PieceInfo"))
local Rules = require(script.Parent:WaitForChild("Rules"))
local Types = require(script.Parent:WaitForChild("Types"))

local Pose = {}

local DEEP = 6 -- 깊이(Z)가 이 이상이면 덩어리로 본다
local FLAT_SINK = 1.6 -- 누워 있는 조각이 숨을 때 가라앉는 깊이

-- 얇은 종이가 누우면 조금 떠서 눕는다. 서 있을 때(각도 0)는 0 이다.
--   LIE_BACK: 종이 뒷면이 접는 선에서 뒤로 나온 두께(크기 1일 때). 누우면 이만큼이 아래로 간다.
--   LIE_BASE: 누운 종이의 가장 낮은 면과 쪽 종이 사이의 틈. 바닥 색종이(윗면 0.2 이하)보다 높아야 한다.
--   LIE_STEP: 층 하나의 높이. 포개지는 조각끼리는 층이 달라서 같은 높이에서 겹치지 않는다.
Pose.LIE_BACK = 0.7
Pose.LIE_BASE = 0.25
Pose.LIE_STEP = 0.04

function Pose.isDeep(def: Types.PieceDef): boolean
	local info = PieceInfo.get(def.piece)
	return not info.flat and not def.flat and info.size[3] >= DEEP
end

function Pose.base(def: Types.PieceDef): CFrame
	return CFrame.new(def.at[1], def.at[2], def.at[3]) * CFrame.Angles(0, math.rad(def.yaw or 0), 0)
end

function Pose.isThin(def: Types.PieceDef): boolean
	local info = PieceInfo.get(def.piece)
	return not info.flat and not def.flat and info.size[3] < DEEP
end

-- 완전히 누웠을 때(90도) 얇은 조각이 떠 있는 높이.
function Pose.lieLift(def: Types.PieceDef): number
	return Pose.LIE_BACK * (def.scale or 1) + Pose.LIE_BASE + Pose.LIE_STEP * (def.layer or 0)
end

-- 완전히 누운 얇은 조각이 위에서 볼 때 덮는 사각형 {x0, z0, x1, z1}(돌아간 조각은 넉넉하게 잡는다).
function Pose.lieRect(def: Types.PieceDef): { number }
	local info = PieceInfo.get(def.piece)
	local scale = def.scale or 1
	local half = info.size[1] * scale / 2
	local height = info.size[2] * scale
	-- 서 있던 종이는 뒤(-Z)로 눕는다. 가운데가 원점인 조각은 앞뒤로 반씩.
	local back, front = -height, 0
	if info.center then
		back, front = -height / 2, height / 2
	end
	local yaw = math.rad(def.yaw or 0)
	local cos, sin = math.cos(yaw), math.sin(yaw)
	local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
	for _, corner in { { -half, back }, { half, back }, { -half, front }, { half, front } } do
		local x = def.at[1] + corner[1] * cos + corner[2] * sin
		local z = def.at[3] - corner[1] * sin + corner[2] * cos
		x0, z0, x1, z1 = math.min(x0, x), math.min(z0, z), math.max(x1, x), math.max(z1, z)
	end
	return { x0, z0, x1, z1 }
end

-- 포개지는 조각끼리 층이 다르게 층 번호(def.layer)를 매긴다. 쪽 자료를 읽을 때 한 번 부른다.
function Pose.assignLayers(pieces: { Types.PieceDef })
	local placed: { { rect: { number }, def: Types.PieceDef } } = {}
	for _, def in pieces do
		if PieceInfo.has(def.piece) and Pose.isThin(def) then
			local rect = Pose.lieRect(def)
			local near: { Types.PieceDef } = {}
			for _, other in placed do
				local o = other.rect
				if math.min(rect[3], o[3]) > math.max(rect[1], o[1]) and math.min(rect[4], o[4]) > math.max(rect[2], o[2]) then
					table.insert(near, other.def)
				end
			end
			-- 크기가 다르면 뜨는 높이도 달라지므로, 층 번호가 아니라 실제 높이로 견준다.
			local layer = 0
			while true do
				def.layer = layer
				local lift = Pose.lieLift(def)
				local clear = true
				for _, other in near do
					if math.abs(lift - Pose.lieLift(other)) < Pose.LIE_STEP * 0.75 then
						clear = false
						break
					end
				end
				if clear then
					break
				end
				layer += 1
			end
			table.insert(placed, { rect = rect, def = def })
		end
	end
end

local function axisVector(axis: string?): Vector3
	if axis == "x" then
		return Vector3.new(1, 0, 0)
	elseif axis == "y" then
		return Vector3.new(0, 1, 0)
	end
	return Vector3.new(0, 0, 1)
end

function Pose.cframe(def: Types.PieceDef, snap: Types.Snap, fold: number, spin: number?): CFrame
	local info = PieceInfo.get(def.piece)
	local cf = Pose.base(def)
	local angle = fold
	local drive = def.drive
	if drive then
		local k = Rules.driveValue(drive, snap)
		if drive.kind == "slide" then
			local dx, dy, dz = Rules.slide(drive, snap)
			cf = CFrame.new(dx, dy, dz) * cf
		elseif drive.kind == "hinge" then
			local pivot = drive.pivot or def.at
			local a0, a1 = drive.a0 or 0, drive.a1 or 0
			local turn = CFrame.fromAxisAngle(axisVector(drive.axis), math.rad(a0 + (a1 - a0) * k))
			local origin = CFrame.new(pivot[1], pivot[2], pivot[3])
			cf = origin * turn * origin:Inverse() * cf
		elseif drive.kind == "fold" then
			local a0, a1 = drive.a0 or 0, drive.a1 or 0
			angle += a0 + (a1 - a0) * k
		end
	end
	if info.flat or def.flat then
		cf = CFrame.new(0, -FLAT_SINK * math.clamp(angle / 90, -0.2, 1), 0) * cf
	elseif info.size[3] >= DEEP then
		local height = info.size[2] * (def.scale or 1)
		cf = CFrame.new(0, -(height + 0.5) * angle / 90, 0) * cf * CFrame.Angles(-math.rad(angle * 0.1), 0, 0)
	else
		local lift = Pose.lieLift(def) * math.clamp(angle / 90, 0, 1)
		cf = CFrame.new(0, lift, 0) * cf * CFrame.Angles(-math.rad(angle), 0, 0)
	end
	if spin and spin ~= 0 then
		cf = cf * CFrame.Angles(0, 0, math.rad(spin))
	end
	return cf
end

return Pose
