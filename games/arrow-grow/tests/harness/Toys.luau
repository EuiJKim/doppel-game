-- 장치가 있는 성의 자리. 새 장치의 파일(src/client/Toy02.luau ...)을 채우면 장치 시험이 모두 그 자리도 본다.
--   환경 변수 TOY=2 또는 TOY=2,7 이면 그 자리만 본다.

local fs = require("@lune/fs")
local process = require("@lune/process")

local Toys = {}

-- 1, 3, 5번은 파일이 아니라 CastleToy 와 ToyLook 안에 있다.
local BUILT_IN = {
	[1] = { omen = "fuse", finish = "boom", cells = 12 },
	[3] = { omen = "tip", finish = "crash", cells = 8 },
	[5] = { omen = "creak", finish = "land", cells = 10 },
}

function Toys.name(slot)
	return string.format("Toy%02d", slot)
end

function Toys.builtIn(slot)
	return BUILT_IN[slot] ~= nil
end

-- 파일이 있고 비어 있지 않은가.
function Toys.filled(slot)
	local path = "src/client/" .. Toys.name(slot) .. ".luau"
	return BUILT_IN[slot] ~= nil or (fs.isFile(path) and not string.find(fs.readFile(path), "return ToyKit.blank", 1, true))
end

function Toys.slots()
	local out = {}
	local only = process.env.TOY
	for slot = 1, 10 do
		if only then
			if table.find(string.split(only, ","), tostring(slot)) then
				assert(Toys.filled(slot), slot .. "번 장치의 파일이 비어 있다")
				table.insert(out, slot)
			end
		elseif Toys.filled(slot) then
			table.insert(out, slot)
		end
	end
	return out
end

-- 장치가 없는 성까지 모두. TOY 를 주었으면 그 자리만.
function Toys.castles()
	return if process.env.TOY then Toys.slots() else { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }
end

-- 조짐의 이름, 마지막 순간의 이름, 적어도 떨어져야 하는 칸 수.
function Toys.info(client, slot)
	local known = BUILT_IN[slot]
	if known then
		return known
	end
	local def = client:require("ReplicatedStorage.Client." .. Toys.name(slot))
	return { omen = def.omen, finish = def.finish, cells = 8 }
end

-- 그 자리의 장치가 서 있는 동안 감추는 서버 파트인가.
function Toys.hides(client, slot)
	local def = if BUILT_IN[slot] or not Toys.filled(slot) then nil else client:require("ReplicatedStorage.Client." .. Toys.name(slot))
	return function(part)
		return def ~= nil and def.hides ~= nil and def.hides({ Name = part.Name, Position = part.CFrame.Position }) == true
	end
end

return Toys
