--!strict
-- 쿼터니언 계산. 값은 (x, y, z, w) 네 숫자로 주고받는다(표를 만들지 않는다).
-- 식은 asset-studio/rig/mathx.py, anim/bake.py 와 같다.

local Quat = {}

function Quat.normalize(x: number, y: number, z: number, w: number): (number, number, number, number)
	local m = math.sqrt(x * x + y * y + z * z + w * w)
	if m < 1e-12 then
		return 0, 0, 0, 1
	end
	return x / m, y / m, z / m, w / m
end

function Quat.mul(
	ax: number,
	ay: number,
	az: number,
	aw: number,
	bx: number,
	by: number,
	bz: number,
	bw: number
): (number, number, number, number)
	return aw * bx + ax * bw + ay * bz - az * by,
		aw * by - ax * bz + ay * bw + az * bx,
		aw * bz + ax * by - ay * bx + az * bw,
		aw * bw - ax * bx - ay * by - az * bz
end

-- 구면 선형 보간. 짧은 길로 가고, 거의 같으면 선형 보간 뒤 정규화한다. t 는 0~1 밖이어도 된다.
function Quat.slerp(
	ax: number,
	ay: number,
	az: number,
	aw: number,
	bx: number,
	by: number,
	bz: number,
	bw: number,
	t: number
): (number, number, number, number)
	local d = ax * bx + ay * by + az * bz + aw * bw
	if d < 0 then
		bx, by, bz, bw = -bx, -by, -bz, -bw
		d = -d
	end
	local wa, wb
	if d > 0.9995 then
		wa, wb = 1 - t, t
	else
		local th = math.acos(d)
		local s = math.sin(th)
		wa, wb = math.sin((1 - t) * th) / s, math.sin(t * th) / s
	end
	return Quat.normalize(wa * ax + wb * bx, wa * ay + wb * by, wa * az + wb * bz, wa * aw + wb * bw)
end

-- 항등 회전에서 q 쪽으로 k 만큼(0 = 회전 없음, 1 = q). 덧입히기 트랙의 가중치에 쓴다.
function Quat.scale(x: number, y: number, z: number, w: number, k: number): (number, number, number, number)
	return Quat.slerp(0, 0, 0, 1, x, y, z, w, k)
end

-- 회전벡터(축 × 각, 라디안) → 쿼터니언
function Quat.fromRotVec(rx: number, ry: number, rz: number): (number, number, number, number)
	local ang = math.sqrt(rx * rx + ry * ry + rz * rz)
	if ang < 1e-8 then
		return Quat.normalize(rx * 0.5, ry * 0.5, rz * 0.5, 1)
	end
	local s = math.sin(ang * 0.5) / ang
	return rx * s, ry * s, rz * s, math.cos(ang * 0.5)
end

-- 두 회전 사이의 각(라디안)
function Quat.angle(ax: number, ay: number, az: number, aw: number, bx: number, by: number, bz: number, bw: number): number
	local d = math.abs(ax * bx + ay * by + az * bz + aw * bw)
	return 2 * math.acos(math.min(1, d))
end

return Quat
