-- 시작 자리의 카메라에서 무엇이 보이는가. 로블록스의 시야각은 세로로 정해지므로 화면이 넓을수록 옆이 더 보인다.
--   벽과 탑에 가린 곳은 안 보이는 것으로 친다. 사람과 보스에 가린 것은 따지지 않는다.

local R = require("./Sim").R
local Vector3 = R.Vector3

local View = {}

View.SCREENS = { { "PC 16:9", 16 / 9 }, { "휴대전화 812x375", 812 / 375 }, { "휴대전화 568x320", 568 / 320 } }

local STEPS = { -0.4, -0.2, 0, 0.2, 0.4 }

function View.new(L, Config, slot)
	local _, z = L.startPoint(slot)
	local pitch = L.startPitch(slot)
	local y, far = L.startCamera(z, pitch)
	local def = Config.Stages[slot]
	return {
		eye = Vector3.new(L.stageX(slot), y, far),
		sin = math.sin(pitch),
		cos = math.cos(pitch),
		half = math.tan(math.rad(L.CAMERA_FOV / 2)),
		x = L.stageX(slot),
		wallZ = L.WALL_Z,
		def = def,
		L = L,
		slot = slot,
	}
end

-- 점이 화면 안에 들고 성에 가리지 않는가.
function View.sees(view, point, aspect)
	local d = point - view.eye
	local ahead = -d.Z * view.cos + d.Y * view.sin
	if ahead <= 0.5 then
		return false
	end
	local up = d.Y * view.cos + d.Z * view.sin
	if math.abs(up) > ahead * view.half or math.abs(d.X) > ahead * view.half * aspect then
		return false
	end
	if point.Z < view.wallZ then
		-- 성벽 앞면을 지나는 높이
		local share = (view.wallZ - view.eye.Z) / (point.Z - view.eye.Z)
		local crossY = view.eye.Y + d.Y * share
		local crossX = math.abs(d.X * share)
		local tower = crossX > view.def.castleW / 2 - view.def.towerW
		if crossX < view.def.castleW / 2 and crossY < (if tower then view.def.towerH else view.def.wallH + 1.5) then
			return false
		end
	end
	return true
end

-- PC(1280x720)에서 점이 보스의 이름판 뒤에 드는가. 이름판은 위 가운데의 520x86 이고 위에서 12 아래에 있다(Hud 의 targetFrame).
function View.plated(view, point)
	local d = point - view.eye
	local ahead = -d.Z * view.cos + d.Y * view.sin
	if ahead <= 0.5 then
		return false
	end
	local scale = 360 / (ahead * view.half)
	local x, y = d.X * scale, 360 - (d.Y * view.cos + d.Z * view.sin) * scale
	return math.abs(x) < 260 and y > 12 and y < 98
end

-- 파트들이 얼마나 보이는가(0~1). 큰 것을 더 크게 친다.
function View.share(view, parts, aspect)
	local seen, all = 0, 0
	for _, part in parts do
		if part.Transparency >= 1 or part.CFrame.Position.Y < -50 then
			continue
		end
		local size, round = part.Size, part:FindFirstChildOfClass("SpecialMesh") ~= nil
		local weight = math.max(size.X * size.Y, size.X * size.Z, size.Y * size.Z)
		for _, a in STEPS do
			for _, b in STEPS do
				for _, c in STEPS do
					if round and a * a + b * b + c * c > 0.25 then
						continue
					end
					local point = (part.CFrame * R.CFrame.new(size.X * a, size.Y * b, size.Z * c)).Position
					all += weight
					seen += if View.sees(view, point, aspect) then weight else 0
				end
			end
		end
	end
	return if all > 0 then seen / all else 0, all > 0
end

-- 보스가 그 파트들에 얼마나 가렸는가(0~1). 보스 몸의 안쪽 63점을 본다.
function View.covered(view, parts, other)
	local box = other or view.L.bossBox(view.slot) -- other: 윤곽이 다른 보스의 상자
	local hidden, all = 0, 0
	local near = {}
	for _, part in parts do
		local at = part.CFrame.Position
		if part.Transparency < 0.6 and at.Y > -20 and math.abs(at.X - view.x) < 50 then
			table.insert(near, {
				turn = part.CFrame:Inverse(),
				half = part.Size / 2,
				round = part:FindFirstChildOfClass("SpecialMesh") ~= nil or (part.ClassName == "Part" and part.Shape.Name == "Ball"),
			})
		end
	end
	for i = 1, 7 do
		for j = 1, 9 do
			all += 1
			local point = Vector3.new(box.minX + (box.maxX - box.minX) * (i / 8), box.minY + (box.maxY - box.minY) * (j / 10), box.maxZ)
			for _, one in near do
				local from = (one.turn * R.CFrame.new(view.eye)).Position
				local to = (one.turn * R.CFrame.new(point)).Position
				local d, h = to - from, one.half
				local hit
				if one.round then
					-- 늘인 공
					local fx, fy, fz = from.X / h.X, from.Y / h.Y, from.Z / h.Z
					local dx, dy, dz = d.X / h.X, d.Y / h.Y, d.Z / h.Z
					local a = dx * dx + dy * dy + dz * dz
					local b = fx * dx + fy * dy + fz * dz
					local c = fx * fx + fy * fy + fz * fz - 1
					local disc = b * b - a * c
					hit = disc >= 0 and (-b - math.sqrt(disc)) / a < 1 and (-b + math.sqrt(disc)) / a > 0
				else
					local first, last = 0, 1
					for _, axis in { "X", "Y", "Z" } do
						if math.abs(d[axis]) < 1e-9 then
							if math.abs(from[axis]) > h[axis] then
								last = -1
							end
						else
							local one_, two = (-h[axis] - from[axis]) / d[axis], (h[axis] - from[axis]) / d[axis]
							first = math.max(first, math.min(one_, two))
							last = math.min(last, math.max(one_, two))
						end
					end
					hit = first <= last
				end
				if hit then
					hidden += 1
					break
				end
			end
		end
	end
	return hidden / all
end

return View
