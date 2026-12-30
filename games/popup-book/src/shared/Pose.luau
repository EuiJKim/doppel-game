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

function Pose.isDeep(def: Types.PieceDef): boolean
	local info = PieceInfo.get(def.piece)
	return not info.flat and not def.flat and info.size[3] >= DEEP
end

function Pose.base(def: Types.PieceDef): CFrame
	return CFrame.new(def.at[1], def.at[2], def.at[3]) * CFrame.Angles(0, math.rad(def.yaw or 0), 0)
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
		cf = cf * CFrame.Angles(-math.rad(angle), 0, 0)
	end
	if spin and spin ~= 0 then
		cf = cf * CFrame.Angles(0, 0, math.rad(spin))
	end
	return cf
end

return Pose
