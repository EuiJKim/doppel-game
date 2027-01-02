--!strict
-- 성의 장치의 견본(docs/toy-contract.md). 게임에는 들어가지 않는다. Toy07.luau 에 그대로 넣으면 돌고, 장치 시험을 모두 통과한다.
--   붉은 마개 여섯이 맞은 쪽부터 차례로 빠지고, 빠진 자리의 벽 칸이 밀려 나와 쌓인다.
local Layout = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Layout"))
local Kit = require(script.Parent:WaitForChild("ToyKit"))

local RED = Color3.fromRGB(206, 44, 36)
local WOOD, ROD = Enum.Material.Wood, Enum.PartType.Cylinder
local FIRST, GAP = 0.45, 0.16 -- 첫 마개가 빠지는 때와 사이

local moments: { [string]: Kit.Moment } = {}

function moments.creak(_slot, at)
	Kit.sound("toyKnock", 0.5, 0.6)
	Kit.dust(at.Position, 4, 3)
end

function moments.pop(slot, at, _light, power)
	local p = at.Position
	Kit.sound("toyPop", 1 + power * 0.6, 0.5)
	Kit.puff(slot, p + Vector3.new(0, 0, 3), 9, Color3.fromRGB(220, 214, 200), false)
	Kit.stone(slot, p, Kit.spread(2))
	Kit.throw(slot, {
		shape = ROD,
		size = Kit.grown(Vector3.new(2, 5, 5)),
		color = RED,
		material = WOOD,
		from = p,
		to = Vector3.new(p.X + Kit.spread(2), 1, Layout.WALL_Z + 9 + math.random() * 4),
		rest = Kit.tilt(0.3),
		rise = 20,
	})
end

function moments.last(slot, at, light, power)
	moments.pop(slot, at, light, power)
	Kit.sound("toyBoom")
	Kit.shake(0.9)
	if light then
		Kit.sparkle(at.Position, Color3.fromRGB(255, 226, 120), 16)
	end
end

-- 빠지는 차례: 볼 때마다 다르다.
local function order(toy: Kit.Toy): { number }
	local list = if toy.round % 3 == 0
		then { 1, 2, 3, 4, 5, 6 }
		elseif toy.round % 3 == 1 then { 3, 1, 2, 6, 4, 5 }
		else { 1, 4, 2, 5, 3, 6 }
	return if toy.side < 0 then list else { list[4], list[5], list[6], list[1], list[2], list[3] }
end

local Toy: Kit.Def = {
	omen = "creak",
	finish = "last",
	hides = function(part)
		return part.Name == "Kelp"
	end,
	needs = 6,
	make = function(toy, folder)
		local panel = Kit.panel(toy.slot)
		local bodies: { Kit.Body } = {}
		for index = 0, 5 do
			local side = if index < 3 then -1 else 1
			local x = toy.x + side * (panel.inner + panel.outer) / 2
			local y = panel.low + 4 + (index % 3) * 9
			table.insert(bodies, {
				home = CFrame.new(x, y, Layout.WALL_Z + 1.5),
				pieces = { Kit.piece(folder, "Plug", ROD, Vector3.new(2, 5, 5), RED, WOOD, CFrame.Angles(0, math.pi / 2, 0)) },
			})
		end
		return bodies
	end,
	fill = function(toy, share)
		for _, body in toy.bodies do
			body.pieces[1].part.Color = RED:Lerp(Color3.fromRGB(255, 138, 44), share)
		end
	end,
	hit = function(_toy, point, fill)
		Kit.sound("toyKnock", 1 + fill * 0.5, 0.4)
		Kit.shower(point, 2, 1.2, RED, WOOD, 14)
	end,
	step = function(toy)
		if Kit.due(toy, "omen", 0) then
			Kit.moment(toy, "creak", toy.bodies[1].home)
		end
		local list = order(toy)
		for turn, index in list do
			local body, at = toy.bodies[index], FIRST + (turn - 1) * GAP
			if Kit.due(toy, index, at) then
				Kit.park(toy, index)
				Kit.chip(toy, body.home.Position, 2)
				Kit.moment(toy, if turn == 6 then "last" else "pop", body.home, turn == 1 or turn == 6, turn / 6)
			elseif toy.age < at then
				Kit.place(body, body.home * CFrame.new(0, 0, Kit.share(toy, 0, at) * 2 + math.sin(toy.age * 50 + index) * 0.15))
			end
		end
		return toy.age >= FIRST + 5 * GAP
	end,
	wreck = function(toy)
		for _, body in toy.bodies do
			Kit.chip(toy, body.home.Position, 2)
		end
	end,
	moments = moments,
}

return Toy
