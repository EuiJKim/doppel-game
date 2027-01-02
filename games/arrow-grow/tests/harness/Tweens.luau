-- 흉내 엔진의 트윈은 끝나는 때에 끝값만 넣는다. 도중의 값이 필요하면 이것으로 셈한다.
local Tweens = {}

-- 지금부터 트는 트윈을 지켜본다. 돌려주는 함수(무엇, 속성)는 지금 화면에 보일 값을 준다. 모두 Quad Out 으로 셈한다.
function Tweens.watch(sim): (any, string) -> any
	local engine, tweens = sim.engine, {}
	local create = engine.methods.Create[1]
	local make = create.fn
	create.fn = function(service, target, info, goals)
		local tween = make(service, target, info, goals)
		local play = tween.Play
		tween.Play = function(...)
			local real = engine.realOf[target]
			tweens[real] = tweens[real] or {}
			for key, goal in goals do
				tweens[real][key] = { at = sim.sched.now + info.DelayTime, time = info.Time, from = target[key], goal = goal }
			end
			return play(...)
		end
		return tween
	end
	return function(item, key)
		local real = engine.realOf[item] or item
		local tween = tweens[real] and tweens[real][key]
		if not tween then
			return real[key]
		end
		local left = 1 - math.clamp((sim.sched.now - tween.at) / tween.time, 0, 1)
		return tween.from + (tween.goal - tween.from) * (1 - left * left)
	end
end

return Tweens
