-- 시험에서 함께 쓰는 도우미: 서버와 클라이언트를 세우고, 사람처럼 걷고 장치를 다룬다.
-- 걷기는 발판 그래프를 따라 한 칸씩 자리를 옮기는 것으로 흉내 낸다(물리는 흉내 내지 않는다).

local Sim = require("./Sim")
local R = Sim.R
local Enum = R.Enum

local Bot = {}

Bot.HUD = "PopupHud.Root."
Bot.PANELS = "PopupPanels.Root."

-- 로블록스 프로그램에 실제로 들어 있는 소리 파일(클라이언트 파일 목록에서 확인한 것. arrow-grow 의 목록과 같다).
Bot.BUILT_IN_SOUNDS = {
	["rbxasset://sounds/action_falling.ogg"] = true,
	["rbxasset://sounds/action_footsteps_plastic.mp3"] = true,
	["rbxasset://sounds/action_get_up.mp3"] = true,
	["rbxasset://sounds/action_jump.mp3"] = true,
	["rbxasset://sounds/action_jump_land.mp3"] = true,
	["rbxasset://sounds/action_swim.mp3"] = true,
	["rbxasset://sounds/impact_explosion_03.mp3"] = true,
	["rbxasset://sounds/impact_water.mp3"] = true,
	["rbxasset://sounds/oof.ogg"] = true,
	["rbxasset://sounds/ouch.ogg"] = true,
	["rbxasset://sounds/volume_slider.ogg"] = true,
}

function Bot.serverModule(sim, name)
	return sim.engine:requirePath(sim.server, "ServerScriptService.Server." .. name)
end

function Bot.shared(sim, name)
	return sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared." .. name)
end

function Bot.entryOf(sim, client)
	return Bot.serverModule(sim, "PlayerService").get(sim.engine:wrap(client.serverPlayer))
end

function Bot.seatOf(sim, client)
	return Bot.serverModule(sim, "BookService").seat(sim.engine:wrap(client.serverPlayer))
end

function Bot.book(sim)
	return Bot.serverModule(sim, "BookService").state()
end

-- 서버와 클라이언트 count 명을 세우고, 모두가 자기 상태와 책 상태를 받을 때까지 돌린다.
function Bot.start(t, options)
	options = options or {}
	local sim = t.sim({ studio = options.studio, deferred = options.deferred, patch = options.patch })
	local store = options.store or Sim.newStore("ok")
	if options.before then
		options.before(sim)
	end
	sim:startServer({ store = store })
	local clients = {}
	for index = 1, options.count or 1 do
		local clientOptions = table.clone(options.client or {})
		if options.clients and options.clients[index] then
			clientOptions = options.clients[index]
		end
		clients[index] = sim:addClient(clientOptions)
	end
	local ready = sim:runUntil(function()
		for _, client in clients do
			if client:state() == nil or client:book() == nil then
				return false
			end
		end
		return true
	end, 20)
	t.ok(ready, "클라이언트가 자기 상태와 책 상태를 받는다")
	sim:run(0.5)
	if options.count then
		return sim, clients, store
	end
	return sim, clients[1], store
end

local function rules(sim)
	return Bot.shared(sim, "Rules"), Bot.shared(sim, "Pages"), Bot.shared(sim, "Config")
end

-- 서버가 보는 지금의 값들.
function Bot.snap(sim)
	local Rules, Pages = rules(sim)
	local book = Bot.book(sim)
	local page = Pages.get(book.page)
	if not page then
		return nil, nil, book
	end
	local now = 1000 + sim.sched.now
	return Rules.snap(page, book, now), page, book
end

function Bot.value(sim, id)
	local snap = Bot.snap(sim)
	return snap and snap.v[id] or 0
end

local function clampInto(box, x, z, inset)
	local ix = math.min(inset, (box.x1 - box.x0) / 2)
	local iz = math.min(inset, (box.z1 - box.z0) / 2)
	return math.clamp(x, box.x0 + ix, box.x1 - ix), math.clamp(z, box.z0 + iz, box.z1 - iz)
end

-- 지금 서 있는 발판(서버의 규칙으로 읽는다).
function Bot.zoneOf(sim, client)
	local Rules = rules(sim)
	local snap, page = Bot.snap(sim)
	local x, y, z = client:feet()
	return Rules.locate(page, snap, x, y, z)
end

-- 한 사람이 발판 targetId 로(tx, tz 가 있으면 그 가까이로) 걸어간다. 조심스러운 뜀 한도만 쓴다.
function Bot.walk(sim, client, targetId, tx, tz)
	local Rules, _, Config = rules(sim)
	for _ = 1, 40 do
		local snap, page = Bot.snap(sim)
		local zone = Bot.zoneOf(sim, client)
		if not zone then
			return false, "발판 위에 있지 않다"
		end
		if zone == targetId then
			break
		end
		local path = Rules.path(page, snap, zone, targetId, Config.Jump.careful)
		if not path then
			return false, zone .. " 에서 " .. targetId .. " 로 가는 길이 없다"
		end
		local box = Rules.platformBox(Rules.findPlatform(page, path[1]), snap)
		local x, _, z = client:feet()
		local lx, lz = clampInto(box, x, z, 1.5)
		local distance = math.sqrt((lx - x) ^ 2 + (lz - z) ^ 2)
		sim:run(distance / Config.Body.walkSpeed * 0.5)
		-- 움직이는 발판일 수 있으니 닿는 순간의 자리로 다시 읽는다.
		snap, page = Bot.snap(sim)
		box = Rules.platformBox(Rules.findPlatform(page, path[1]), snap)
		if not box then
			return false, path[1] .. " 이 사라졌다"
		end
		x, _, z = client:feet()
		lx, lz = clampInto(box, x, z, 1.5)
		-- 함께 다니는 사람들(같은 발판에 있던 사람)도 같은 걸음을 뗀다.
		for _, follower in Bot.party or {} do
			if follower ~= client and Bot.zoneOf(sim, follower) == zone then
				follower:standAt(lx, box.y, lz)
			end
		end
		client:standAt(lx, box.y, lz)
		sim:run(distance / Config.Body.walkSpeed * 0.5 + 0.35)
	end
	if tx then
		local snap, page = Bot.snap(sim)
		local zone = Bot.zoneOf(sim, client)
		if zone ~= targetId then
			return false, "발판 " .. targetId .. " 에 닿지 못했다(" .. tostring(zone) .. ")"
		end
		local box = Rules.platformBox(Rules.findPlatform(page, zone), snap)
		local x, _, z = client:feet()
		local lx, lz = clampInto(box, tx, tz, 1)
		local distance = math.sqrt((lx - x) ^ 2 + (lz - z) ^ 2)
		sim:run(distance / Config.Body.walkSpeed)
		-- 움직이는 발판일 수 있으니 닿는 순간의 자리로 다시 읽는다.
		snap, page = Bot.snap(sim)
		box = Rules.platformBox(Rules.findPlatform(page, zone), snap)
		if box then
			if Rules.findPlatform(page, zone).drive then
				lx, lz = clampInto(box, tx, tz, 1)
			end
			client:standAt(lx, box.y, lz)
		end
		sim:run(0.25)
	end
	return true
end

local function mechZone(sim, def)
	local Rules = rules(sim)
	local snap, page = Bot.snap(sim)
	return def.on or Rules.locate(page, snap, def.at[1], def.at[2], def.at[3])
end

function Bot.gotoMech(sim, client, id)
	local Rules = rules(sim)
	local snap, page = Bot.snap(sim)
	local def = Rules.findMech(page, id)
	local mx, _, mz = Rules.mechPos(page, def, snap)
	return Bot.walk(sim, client, mechZone(sim, def), mx, mz)
end

-- 장치를 goal 까지 당긴다(E 키를 누르고 있는다). keep 이면 계속 잡고 있는다.
function Bot.hold(sim, client, id, goal, keep)
	local ok, why = Bot.gotoMech(sim, client, id)
	if not ok then
		return false, why
	end
	client:keyDown(Enum.KeyCode.E)
	local reached = sim:runUntil(function()
		return Bot.value(sim, id) >= (goal or 1) - 1e-3
	end, 12)
	if not keep then
		client:keyUp(Enum.KeyCode.E)
		sim:run(0.15)
	end
	if not reached then
		return false, string.format("%s 가 %.2f 에서 멈췄다", id, Bot.value(sim, id))
	end
	return true
end

function Bot.press(sim, client, id)
	local Rules, _, Config = rules(sim)
	local _, page = Bot.snap(sim)
	local def = Rules.findMech(page, id)
	if def.kind == "pickup" then
		local ok, why = Bot.walk(sim, client, mechZone(sim, def), def.at[1], def.at[3])
		sim:run(0.7)
		return ok, why
	end
	local ok, why = Bot.gotoMech(sim, client, id)
	if not ok then
		return false, why
	end
	client:keyPress(Enum.KeyCode.E)
	sim:run(math.max(Config.Interact.latchTime, Config.Interact.nightTime) + 0.3)
	return true
end

function Bot.sticker(sim, client, slot)
	local Rules = rules(sim)
	local snap, page, book = Bot.snap(sim)
	local sticker = page.stickers[slot]
	local zone = sticker.from or Rules.locate(page, snap, sticker.at[1], 0, sticker.at[3])
	local ok, why = Bot.walk(sim, client, zone, sticker.at[1], sticker.at[3])
	if not ok then
		return false, why
	end
	sim:run(0.3)
	if not book.found[Rules.stickerIndex(page.index, slot)] then
		return false, "스티커 " .. slot .. " 를 줍지 못했다"
	end
	return true
end

-- 지금 쪽의 풀이를 한 사람이 따라간다. party 가 있으면 그 사람들이 한 걸음씩 뒤따라온다.
function Bot.solve(sim, client, steps, party)
	local _, page = Bot.snap(sim)
	for index, step in steps or page.solution do
		Bot.party = party
		local ok, why = true, nil
		if step.go then
			ok, why = Bot.walk(sim, client, step.go)
		elseif step.wait then
			sim:run(step.wait)
		elseif step.sticker then
			ok, why = Bot.sticker(sim, client, step.sticker)
		elseif step.hold then
			ok, why = Bot.hold(sim, client, step.hold, step.untilValue)
		elseif step.press then
			ok, why = Bot.press(sim, client, step.press)
		end
		if not ok then
			Bot.party = nil
			return false, index .. "번째 걸음: " .. tostring(why)
		end
	end
	Bot.party = nil
	return true
end

-- 넘김 탭 위로 간다.
function Bot.gotoTab(sim, client)
	local Rules = rules(sim)
	local snap, page = Bot.snap(sim)
	local tab = page.tab
	return Bot.walk(sim, client, Rules.tabPlatform(page, snap), (tab[1] + tab[3]) / 2, (tab[2] + tab[4]) / 2)
end

-- 쪽이 pageIndex 가 되고 놀 수 있을 때까지 기다린다.
function Bot.waitPage(sim, pageIndex, timeout)
	local ok = sim:runUntil(function()
		local book = Bot.book(sim)
		return book.page == pageIndex and book.phase == "play"
	end, timeout or 30)
	sim:run(0.3) -- 소식이 화면에 닿을 때까지
	return ok
end

-- 한 쪽을 통째로 넘긴다: 앞사람이 풀이를 따라가고, 길이 열리면 나머지가 뒤따라 넘김 탭에 선다.
function Bot.clearPage(sim, clients)
	local lead = clients[1]
	local book = Bot.book(sim)
	local pageIndex = book.page
	local ok, why = Bot.solve(sim, lead)
	if not ok then
		return false, why
	end
	ok, why = Bot.gotoTab(sim, lead)
	if not ok then
		return false, "넘김 탭: " .. tostring(why)
	end
	if not Bot.waitPage(sim, pageIndex + 1, 40) then
		return false, "쪽이 넘어가지 않았다"
	end
	return true
end

-- 종이 용과 싸운다: 예고가 보이면 피하고, 쉬는 동안 내려온 탭을 당긴다.
-- 돌려주는 것: 성공 여부, 기록 { dodges, hits, pulls, tooFar(피하기에 시간이 모자랐던 횟수) }.
function Bot.fightDragon(sim, clients, options)
	options = options or {}
	local Dragon = Bot.shared(sim, "Dragon")
	local Config = Bot.shared(sim, "Config")
	local lead = clients[1]
	local record = { dodges = 0, pulls = 0, tooFar = 0, attacks = {}, phases = {} }
	local seenWarn = -1
	local holding = false
	local deadline = sim.sched.now + (options.timeout or 150)
	local lastPhase = ""
	while sim.sched.now < deadline do
		local book = Bot.book(sim)
		if book.page ~= Config.PAGES or book.phase ~= "play" then
			break
		end
		local dragon = book.dragon
		local now = 1000 + sim.sched.now
		if options.untilTabs and dragon.tabs >= options.untilTabs then
			break
		end
		if dragon.phase ~= lastPhase then
			lastPhase = dragon.phase
			table.insert(record.phases, dragon.phase)
		end
		if dragon.phase == "warn" and dragon.at ~= seenWarn then
			seenWarn = dragon.at
			table.insert(record.attacks, dragon.attack)
			if holding then
				lead:keyUp(Enum.KeyCode.E)
				holding = false
			end
			if not options.noDodge then
				for _, client in clients do
					local x, _, z = client:feet()
					if Dragon.hits(dragon, x, z) then
						local sx, sz
						if dragon.attack == "slam" then
							local dx, dz = x - dragon.tx, z - dragon.tz
							local length = math.sqrt(dx * dx + dz * dz)
							if length < 0.01 then
								dx, dz, length = 1, 0, 1
							end
							local away = Config.Dragon.slamRadius + 3
							sx, sz = dragon.tx + dx / length * away, dragon.tz + dz / length * away
							if math.abs(sx) > 76 or math.abs(sz) > 51 then
								sx, sz = dragon.tx - dx / length * away, dragon.tz - dz / length * away
							end
						else
							-- 가까운 쪽으로 띠를 벗어난다(반대쪽 또는 바깥쪽).
							local span = Config.Dragon.windSpan
							local side = if dragon.attack == "windL" then -1 else 1
							sx, sz = (if math.abs(x) > span / 2 then side * (span + 3) else -side * 3), z
						end
						local distance = math.sqrt((sx - x) ^ 2 + (sz - z) ^ 2)
						if distance > Config.Body.walkSpeed * (dragon.untilAt - now) then
							record.tooFar += 1
						end
						client:standAt(sx, 0, sz)
						record.dodges += 1
					end
				end
			end
		elseif dragon.phase == "rest" and not holding and not options.noPull then
			local id = "dtab" .. (dragon.tabs + 1)
			local ok = Bot.gotoMech(sim, lead, id)
			if ok then
				lead:keyDown(Enum.KeyCode.E)
				holding = true
			end
		elseif dragon.phase ~= "rest" and holding then
			lead:keyUp(Enum.KeyCode.E)
			holding = false
		end
		record.pulls = dragon.tabs
		sim:run(0.1)
	end
	if holding then
		lead:keyUp(Enum.KeyCode.E)
	end
	local book = Bot.book(sim)
	local won = book.page == 0 or book.phase == "result"
	if won then
		record.pulls = Config.Dragon.tabs
	end
	return won, record
end

function Bot.countDescendants(root)
	return #root:GetDescendants()
end

return Bot
