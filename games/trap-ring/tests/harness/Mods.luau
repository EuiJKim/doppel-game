-- 빌드된 장소 파일에서 게임의 공용 모듈을 읽어 온다(엔진 없이 규칙만 시험할 때 쓴다).
local Mods = {}

function Mods.load(t)
	local sim = t.sim({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local function req(name)
		return sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. name)
	end
	return setmetatable({ req = req }, {
		__index = function(self, name)
			local module = req(name)
			rawset(self, name, module)
			return module
		end,
	})
end

return Mods
