-- 미리보기용: 흉내 엔진에서 실제 결투 코드를 사람 모형이 조작하게 하고, 그 순간 보이는 파트와 화면을 JSON 으로 뽑는다.
--   duel 폴더에서: rojo build default.project.json -o build/ArrowDuelTest.rbxl
--                  lune run docs/preview/src/dump.luau <결과 폴더> [장면 이름]
-- 뽑은 것은 render.py 가 그린다. 빛 조각(파티클)은 나오지 않는다.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Bot = require("../../../tests/harness/DuelBot")
local DuelSim = require("../../../tests/harness/DuelSim")
local rules = require("../../../tests/harness/Rules")
local R = DuelSim.R
local Vector2, CFrame = R.Vector2, R.CFrame

local OUT, ONLY = process.args[1], process.args[2]

local function world(options)
	local sim = DuelSim.new()
	sim:startServer()
	local c = sim:addClient({ viewport = options.viewport or Vector2.new(1280, 720), touch = options.touch, seed = options.seed })
	sim:run(0.1)
	c:require("Client.Main").pickArrow(options.tier or 5)
	c:mouseDown()
	return { sim = sim, c = c, trails = {}, now = 0, fx = c:require("Client.ArrowFx") }
end

-- 한 프레임. 꼬리 띠가 지나간 자리를 적는다.
local function frame(m)
	local state = m.c:peek().state
	if not m.bot or m.bot.match ~= state then
		m.bot = Bot.new(rules, "perfect", 3)
		m.bot.match = state
	end
	m.c:drive(m.bot)
	m.sim:run(1 / 60)
	m.now += 1 / 60
	for _, trail in m.fx.folder():GetDescendants() do
		if trail.ClassName == "Trail" and trail.Enabled then
			local a, b = trail.Attachment0, trail.Attachment1
			local list = m.trails[trail] or {}
			m.trails[trail] = list
			table.insert(
				list,
				1,
				{ at = trail.Parent.CFrame.Position, wide = (a.Position - b.Position).Magnitude, age = m.now, color = trail.Color }
			)
		end
	end
	for trail, list in m.trails do
		while #list > 0 and m.now - list[#list].age > 0.6 do
			table.remove(list)
		end
		if #list == 0 then
			m.trails[trail] = nil
		end
	end
	return state
end

local function ribbons(m, parts, eye)
	for trail, list in m.trails do
		for n = 2, #list do
			local a, b = list[n - 1], list[n]
			local share = (m.now - b.age) / trail.Lifetime
			local way = a.at - b.at
			if share < 1 and way.Magnitude > 0.05 and way.Magnitude < 25 and a.age - b.age < 0.03 then
				local middle = (a.at + b.at) / 2
				local side = way:Cross(eye - middle)
				if side.Magnitude > 1e-4 then
					local color = b.color.Keypoints[1].Value
					table.insert(parts, {
						n = "Trail",
						cf = { CFrame.fromMatrix(middle, side.Unit, way.Unit):GetComponents() },
						s = { b.wide * (1 - 0.8 * share), way.Magnitude * 1.05, 0.02 },
						c = { color.R, color.G, color.B },
						m = "Neon",
						t = 0.4 + 0.6 * share,
						k = "Block",
					})
				end
			end
		end
	end
end

-- 보이는 화면 글자와 네모(그리는 차례대로)
local function screen(m)
	local out = {}
	local function walk(object, hidden)
		if DuelSim.Engine.isA(object.ClassName, "GuiObject") then
			if not object.Visible then
				return
			end
			local r = m.c:rect(object)
			local words = if object.ClassName ~= "Frame" and object.ClassName ~= "ImageButton" then object.Text else nil
			local gradient = object:FindFirstChildOfClass("UIGradient")
			local corner = object:FindFirstChildOfClass("UICorner")
			local stroke = object:FindFirstChildOfClass("UIStroke")
			table.insert(out, {
				r = { r.x0, r.y0, r.x1, r.y1 },
				full = hidden,
				turn = object.Rotation,
				c = { object.BackgroundColor3.R, object.BackgroundColor3.G, object.BackgroundColor3.B },
				t = object.BackgroundTransparency,
				edge = if gradient then object.Name else nil,
				round = if corner then (if corner.CornerRadius.Scale > 0 then 999 else corner.CornerRadius.Offset) else 0,
				line = stroke and { stroke.Color.R, stroke.Color.G, stroke.Color.B, stroke.Thickness } or nil,
				text = words,
				size = words and object.TextSize,
				tc = words and { object.TextColor3.R, object.TextColor3.G, object.TextColor3.B },
				tt = words and object.TextTransparency,
				left = words and object.TextXAlignment.Name == "Left",
			})
		end
		for _, child in object:GetChildren() do
			walk(child, hidden)
		end
	end
	for _, name in { "DuelEdge", "DuelHud" } do
		local gui = m.c:gui():FindFirstChild(name)
		walk(gui, gui.IgnoreGuiInset)
	end
	return out
end

local function dump(m, name)
	local parts = {}
	local camera = m.c.camera
	for _, item in m.c.world.dm:GetService("Workspace"):GetDescendants() do
		if item:IsA("BasePart") and item.Transparency < 1 and not item:IsDescendantOf(m.c.character) then
			local cf = item.CFrame
			if cf.Position.Y > -30 and (cf.Position - camera.CFrame.Position).Magnitude < 400 then
				local light = item:FindFirstChildOfClass("PointLight")
				table.insert(parts, {
					n = item.Name,
					cf = { cf:GetComponents() },
					s = { item.Size.X, item.Size.Y, item.Size.Z },
					c = { item.Color.R, item.Color.G, item.Color.B },
					m = item.Material.Name,
					t = item.Transparency,
					k = if item:FindFirstChildOfClass("SpecialMesh") then "Egg" else item.Shape.Name,
					l = light and light.Enabled and { light.Color.R, light.Color.G, light.Color.B, light.Range } or nil,
				})
			end
		end
	end
	local eye = camera.CFrame.Position
	ribbons(m, parts, eye)
	local look = eye + camera.CFrame.LookVector * 30
	local root = m.c:root().CFrame
	local torso = m.c.character:FindFirstChild("LowerTorso")
	local state = m.c:peek().state
	fs.writeFile(
		OUT .. "/" .. name .. ".json",
		serde.encode("json", {
			parts = parts,
			screen = screen(m),
			view = { m.c.world.viewport.X, m.c.world.viewport.Y },
			inset = DuelSim.Engine.TOPBAR_INSET,
			eye = { eye.X, eye.Y, eye.Z },
			look = { look.X, look.Y, look.Z },
			fov = camera.FieldOfView,
			root = { root:GetComponents() },
			rolling = torso ~= nil and state.roll ~= nil,
		})
	)
	print(name, #parts .. " parts", string.format("%.1f초, 체력 %.0f, %d단계", state.t, state.hp, state.phase))
end

local function untilTrue(m, check, seconds)
	for _ = 1, seconds * 60 do
		if check(frame(m)) then
			return true
		end
	end
	return false
end

local scenes = {}

-- 쏟아부으며 열차 두 대를 피한다.
function scenes.train()
	local m = world({ tier = 5, seed = 7 })
	m.c:peek().state.hp = 84
	assert(untilTrue(m, function(state)
		if state.phase < 2 or state.stagger > 0 then
			return false
		end
		local count = 0
		for _, hazard in state.hazards do
			local after = state.t - hazard.from
			if hazard.kind == "train" and not hazard.gone and after > 0.2 and after < 0.26 then
				count += 1
			end
		end
		return count >= 2
	end, 90))
	dump(m, "train")
end

-- 떨어지던 바위가 공중에서 산산조각 난다.
function scenes.boulder()
	local m = world({ tier = 5, seed = 21 })
	local at = nil
	assert(untilTrue(m, function(state)
		if state.stats.boulders > (m.broken or 0) then
			m.broken = state.stats.boulders
			at = state.t
		end
		local left = 0
		for _, hazard in state.hazards do
			left += if hazard.kind == "boulder" and not hazard.gone and hazard.from - state.t > 0.15 then 1 else 0
		end
		return at ~= nil and state.t - at > 0.08 and state.t - at < 0.16 and left >= 1
	end, 60))
	dump(m, "boulder")
end

-- 팔이 떨어져 나가고 보스가 주저앉는다.
function scenes.stagger()
	local m = world({ tier = 6, seed = 4 })
	m.c:peek().state.hp = 84
	assert(untilTrue(m, function(state)
		return state.stagger > 0 and state.stagger < 2.62 and state.arms < 2 and state.phase >= 2
	end, 90))
	dump(m, "stagger")
end

-- 확인용(저장소에 그림은 넣지 않는다): 휴대전화에서 진 화면
function scenes.lost()
	local m = world({ tier = 5, seed = 9, touch = true, viewport = Vector2.new(844, 390) })
	m.sim:run(8)
	m.c:peek().state.lives = 1
	m.sim:runUntil(function()
		return m.c:peek().screen == "lost"
	end, 60)
	m.sim:run(0.8)
	dump(m, "lost")
end

function scenes.phone()
	local m = world({ tier = 5, seed = 9, touch = true, viewport = Vector2.new(844, 390) })
	untilTrue(m, function(state)
		for _, hazard in state.hazards do
			if hazard.kind == "arm" and state.t > hazard.from + 0.3 then
				return true
			end
		end
		return false
	end, 40)
	dump(m, "phone")
end

for name, play in scenes do
	if not ONLY or ONLY == name then
		play()
	end
end
