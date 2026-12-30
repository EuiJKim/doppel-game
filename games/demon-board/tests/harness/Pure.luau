-- 엔진 없이 도는 규칙 모듈을, 빌드한 장소 파일에서 꺼내 온다(게임에 들어가는 바로 그 코드를 시험한다).

local process = require("@lune/process")

local Sim = require("./Sim")

local Pure = {}

local cached

function Pure.load()
	if cached then
		return cached
	end
	local sim = Sim.new({})
	local world = sim.engine:createWorld("server", sim.placeBytes)
	local function get(path)
		return sim.engine:requirePath(world, "ReplicatedStorage.Shared." .. path)
	end
	cached = {
		Data = get("Sim.Data"),
		Mods = get("Sim.Mods"),
		Rng = get("Sim.Rng"),
		Grid = get("Sim.Grid"),
		Motion = get("Sim.Motion"),
		Board = get("Sim.Board"),
		Cards = get("Sim.Cards"),
		Meta = get("Sim.Meta"),
		Match = get("Sim.Match"),
		Advisor = get("Sim.Advisor"),
		Director = get("Director"),
		Lines = get("Director.Lines"),
		Korean = get("Korean"),
		get = get,
	}
	-- 수치를 맞춰 볼 때: DB_SET="Modes.quick.hp=1.4,Econ.clearStep=15" 처럼 Data 의 값을 덮어쓴다(시험에서는 쓰지 않는다).
	local set = process.env.DB_SET
	if set and set ~= "" then
		for _, item in string.split(set, ",") do
			local path, value = string.match(item, "^(.-)=(.+)$")
			local keys = string.split(path, ".")
			local at = cached.Data
			for index = 1, #keys - 1 do
				at = at[tonumber(keys[index]) or keys[index]]
			end
			at[tonumber(keys[#keys]) or keys[#keys]] = tonumber(value)
		end
	end
	return cached
end

return Pure
