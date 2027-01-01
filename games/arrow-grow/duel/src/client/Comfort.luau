--!strict
-- 눈이 편하게: 로블록스의 "움직임 줄이기" 설정을 읽고, 번쩍임을 1초에 2번 안으로 막는다.

local GuiService = game:GetService("GuiService")

local Comfort = {}

Comfort.FLASHES_PER_SECOND = 2

local recent: { number } = {}
local total = 0

-- 움직임 줄이기를 켰는가. 켰으면 화면 흔들림과 번쩍임을 하지 않는다.
function Comfort.calm(): boolean
	local ok, value = pcall(function()
		return GuiService.ReducedMotionEnabled
	end)
	return ok and value == true
end

-- 지금 번쩍여도 되는가. 된다면 썼다고 적는다. 화면이나 큰 빛이 갑자기 밝아지는 연출은 모두 여기에 물어본다.
function Comfort.flash(): boolean
	if Comfort.calm() then
		return false
	end
	local now = os.clock()
	while recent[1] and now - recent[1] > 1.02 do
		table.remove(recent, 1)
	end
	if #recent >= Comfort.FLASHES_PER_SECOND then
		return false
	end
	table.insert(recent, now)
	total += 1
	return true
end

-- 지금까지 번쩍인 횟수(시험용).
function Comfort.total(): number
	return total
end

return Comfort
