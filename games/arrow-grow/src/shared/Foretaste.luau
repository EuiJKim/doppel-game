--!strict
-- 큰 한 방의 그림 번호: 아직 내 것이 아닌 화살을 미리 보인다. 그림만 바뀌고 피해는 든 화살의 것이다.
-- 번호는 서버가 한 번 정하고, 나와 옆 사람이 같은 것을 본다. 난수는 쓰지 않는다.

local Profile = require(script.Parent:WaitForChild("Profile"))
local Types = require(script.Parent:WaitForChild("Types"))

local Foretaste = {}

Foretaste.TABLE = { 7, 10, 6, 8, 9 } -- 고래, 달, 기차, 성, 화산
Foretaste.UNTIL = 4 -- 가진 것이 이 번호까지일 때만. 5번부터는 내 것이 이미 크다
Foretaste.EVERY = 3 -- 한 바퀴를 다 보인 뒤에는 이만큼에 한 번만 맛보기다

-- 이번 접속의 turn 번째 큰 한 방의 그림 번호.
function Foretaste.next(profile: Types.Profile, turn: number): number
	if Profile.bestOwned(profile) > Foretaste.UNTIL then
		return profile.equipped
	elseif profile.rebirths > 0 then
		return math.max(profile.best, profile.equipped) -- 환생한 바로 뒤가 작아 보이지 않게, 이제까지 얻은 가장 높은 것
	end
	local looks = Foretaste.TABLE
	local late = turn - #looks
	if late <= 0 then
		return looks[math.max(1, turn)]
	elseif late % Foretaste.EVERY == 0 then
		return looks[(late // Foretaste.EVERY - 1) % #looks + 1]
	end
	return profile.equipped
end

-- 아직 내 것이 아닌 맛보기인가. 환생한 사람이 보는 것은 이미 얻었던 것이라 맛보기가 아니다.
function Foretaste.isTaste(profile: Types.Profile, look: number): boolean
	return profile.rebirths == 0 and look > Profile.bestOwned(profile)
end

return Foretaste
