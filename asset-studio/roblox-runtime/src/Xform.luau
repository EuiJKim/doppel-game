--!strict
-- 좌표 변환용 순수 계산. 엔진 자료형을 쓰지 않으므로 어디서든 돌아간다.
-- 변환 하나는 숫자 12개 배열이다: { x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 }
-- 로블록스의 CFrame:GetComponents() / CFrame.new(12개) 와 같은 순서다.

local Xform = {}

export type Components = { number }

Xform.IDENTITY = table.freeze({ 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1 })

-- a 다음에 b 를 적용한 변환 (CFrame 의 a * b 와 같다).
function Xform.mul(a: Components, b: Components): Components
	local ax, ay, az = a[1], a[2], a[3]
	local a00, a01, a02, a10, a11, a12, a20, a21, a22 = a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12]
	local bx, by, bz = b[1], b[2], b[3]
	local b00, b01, b02, b10, b11, b12, b20, b21, b22 = b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12]
	return {
		ax + a00 * bx + a01 * by + a02 * bz,
		ay + a10 * bx + a11 * by + a12 * bz,
		az + a20 * bx + a21 * by + a22 * bz,
		a00 * b00 + a01 * b10 + a02 * b20,
		a00 * b01 + a01 * b11 + a02 * b21,
		a00 * b02 + a01 * b12 + a02 * b22,
		a10 * b00 + a11 * b10 + a12 * b20,
		a10 * b01 + a11 * b11 + a12 * b21,
		a10 * b02 + a11 * b12 + a12 * b22,
		a20 * b00 + a21 * b10 + a22 * b20,
		a20 * b01 + a21 * b11 + a22 * b21,
		a20 * b02 + a21 * b12 + a22 * b22,
	}
end

-- 회전은 전치, 위치는 되돌린 역변환.
function Xform.inverse(a: Components): Components
	local x, y, z = a[1], a[2], a[3]
	local r00, r01, r02, r10, r11, r12, r20, r21, r22 = a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12]
	return {
		-(r00 * x + r10 * y + r20 * z),
		-(r01 * x + r11 * y + r21 * z),
		-(r02 * x + r12 * y + r22 * z),
		r00,
		r10,
		r20,
		r01,
		r11,
		r21,
		r02,
		r12,
		r22,
	}
end

-- Y 축 둘레로 도는 변환 (도 단위). CFrame.Angles(0, rad, 0) 과 같다.
function Xform.yaw(degrees: number): Components
	local quarter = degrees / 90
	local c: number, s: number
	if quarter == math.floor(quarter) then
		-- 90도 단위는 오차 없이 정확한 값으로
		local k = quarter % 4
		c = if k == 0 then 1 elseif k == 2 then -1 else 0
		s = if k == 1 then 1 elseif k == 3 then -1 else 0
	else
		local r = math.rad(degrees)
		c, s = math.cos(r), math.sin(r)
	end
	return { 0, 0, 0, c, 0, s, 0, 1, 0, -s, 0, c }
end

function Xform.translation(x: number, y: number, z: number): Components
	return { x, y, z, 1, 0, 0, 0, 1, 0, 0, 0, 1 }
end

-- 위치만 배율을 곱한다 (회전은 그대로). 모델 전체를 키우거나 줄일 때 쓴다.
function Xform.scalePosition(a: Components, scale: number): Components
	local out = table.clone(a)
	out[1], out[2], out[3] = a[1] * scale, a[2] * scale, a[3] * scale
	return out
end

-- 점 하나를 변환한다.
function Xform.apply(a: Components, x: number, y: number, z: number): (number, number, number)
	return a[1] + a[4] * x + a[5] * y + a[6] * z, a[2] + a[7] * x + a[8] * y + a[9] * z, a[3] + a[10] * x + a[11] * y + a[12] * z
end

return Xform
