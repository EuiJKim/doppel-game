--!strict
-- 감쇠 스프링의 정확한 한 걸음(프레임 시간과 상관없이 같은 결과). 식은 anim/curves.py 의 spring_step 과 같다.
-- damping = 1 이면 임계 감쇠(넘치지 않고 가장 빨리 멈춤), 1 보다 작으면 넘쳤다가 돌아온다.

local Spring = {}

function Spring.step(x: number, v: number, goal: number, freqHz: number, damping: number, dt: number): (number, number)
	local w = 2 * math.pi * freqHz
	local y = x - goal
	if damping < 1 - 1e-6 then
		local wd = w * math.sqrt(1 - damping * damping)
		local e = math.exp(-damping * w * dt)
		local c, s = math.cos(wd * dt), math.sin(wd * dt)
		return goal + e * (y * c + ((v + damping * w * y) / wd) * s), e * (v * c - ((damping * w * v + w * w * y) / wd) * s)
	elseif damping <= 1 + 1e-6 then
		local e = math.exp(-w * dt)
		local j = v + w * y
		return goal + e * (y + j * dt), e * (v - j * w * dt)
	end
	local r = math.sqrt(damping * damping - 1)
	local r1, r2 = -w * (damping - r), -w * (damping + r)
	local c2 = (v - r1 * y) / (r2 - r1)
	local c1 = y - c2
	local e1, e2 = math.exp(r1 * dt), math.exp(r2 * dt)
	return goal + c1 * e1 + c2 * e2, c1 * r1 * e1 + c2 * r2 * e2
end

return Spring
