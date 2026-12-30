-- 시험에서 함께 쓰는 도우미: 서버와 클라이언트를 세우고, 사람처럼 단추를 누른다.

local Sim = require("./Sim")

local Play = {}

Play.BOARD = "DemonBoard.Area.Board."
Play.HUD = "DemonHud.Root."

-- 로블록스 프로그램에 실제로 들어 있는 소리 파일(클라이언트 파일 목록에서 확인한 것. arrow-grow 의 목록과 같다).
Play.BUILT_IN_SOUNDS = {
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

function Play.serverModule(sim, name)
	return sim.engine:requirePath(sim.server, "ServerScriptService.Server." .. name)
end

function Play.shared(sim, name)
	return sim.engine:requirePath(sim.server, "ReplicatedStorage.Shared." .. name)
end

function Play.entryOf(sim, client)
	return Play.serverModule(sim, "PlayerService").get(sim.engine:wrap(client.serverPlayer))
end

-- 서버가 들고 있는 판(Sim/Match 의 상태).
function Play.match(sim)
	return Play.serverModule(sim, "MatchService").match()
end

function Play.slotOf(sim, client)
	return Play.serverModule(sim, "MatchService").slot(sim.engine:wrap(client.serverPlayer))
end

function Play.stats(sim)
	return Play.serverModule(sim, "MatchService").stats
end

-- 서버와 클라이언트 count 명을 세우고, 모두가 저장 자료와 판의 모습을 받을 때까지 돌린다.
-- options: seed(판의 씨앗), patch(Config 고치기), store, count, client(클라이언트 선택지), clients, before
function Play.start(t, options)
	options = options or {}
	local seed = options.seed or 7
	local userPatch = options.patch
	local function patch(Config)
		Config.SEED = seed
		if userPatch then
			userPatch(Config)
		end
	end
	local sim = t.sim({ studio = options.studio, deferred = options.deferred, patch = patch, patchData = options.data })
	local store = options.store or Sim.newStore("ok")
	if options.before then
		options.before(sim, store)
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
			local state = client:state()
			if not state.synced or not state.live then
				return false
			end
		end
		return true
	end, 20)
	t.ok(ready, "클라이언트가 저장 자료와 판의 모습을 받는다")
	if options.count then
		return sim, clients, store
	end
	return sim, clients[1], store
end

function Play.input(client)
	return client:require("ReplicatedStorage.Client.Input")
end

function Play.cmd(client, name, a, b)
	client:require("ReplicatedStorage.Shared.Net").Cmd:FireServer(name, a, b)
end

-- 판이 name 단계가 될 때까지 돌린다.
-- name 이 "card" 이면: 카드가 와 있고 습격이 끝난 때(카드 창이 저절로 펼쳐지는 때)까지 기다린다.
-- 카드는 단계가 아니다. 습격 끝 무렵에 오고 판은 멈추지 않는다.
function Play.untilPhase(sim, name, timeout)
	return sim:runUntil(function()
		local m = Play.match(sim)
		if name == "card" then
			if m.phase == "raid" then
				return false
			end
			for _, seat in m.seats do
				if seat.offers then
					return true
				end
			end
			return false
		end
		return m.phase == name
	end, timeout or 120)
end

-- 서버의 추천을 그대로 따르는 사람(보통 로봇과 같은 솜씨). every 초마다 한 번 움직인다.
-- 결과 화면이 뜨거나 timeout 이 지나면 멈춘다. 결과 화면까지 갔으면 true.
function Play.autoplay(sim, clients, options)
	options = options or {}
	local every = options.every or 0.5
	local Advisor = Play.shared(sim, "Sim.Advisor")
	local done = false
	local elapsed = 0
	while elapsed < (options.timeout or 600) do
		sim:run(every)
		elapsed += every
		local m = Play.match(sim)
		if m.phase == "result" or m.phase == "over" then
			done = true
			break
		end
		for _, client in clients do
			local slot = Play.slotOf(sim, client)
			local seat = slot and m.seats[slot]
			if seat then
				if seat.offers and options.cards ~= false then
					Play.input(client).card(1)
				elseif m.phase == "raid" or m.phase == "prep" then
					local advice = if options.idle then nil else Advisor.suggest(m, slot)
					if advice and advice.action == "place" then
						Play.cmd(client, "place", advice.kind, advice.cell)
					elseif advice and advice.action == "upgrade" then
						Play.cmd(client, "upgrade", advice.cell)
					elseif m.phase == "prep" and not seat.ready and (options.idle or (advice and advice.action == "ready")) then
						Play.cmd(client, "ready")
					end
				end
			end
		end
	end
	return done
end

-- 적을 약하게(이기는 판) 또는 세게(지는 판) 만드는 수치 고치기.
function Play.easy(Data)
	for index in Data.Modes.quick.hp do
		Data.Modes.quick.hp[index] = 0.3
	end
end

function Play.hard(Data)
	for index in Data.Modes.quick.hp do
		Data.Modes.quick.hp[index] = 30
	end
end

-- 서버의 칸 상태와 화면의 칸 상태가 같은가.
function Play.sameGrid(sim, client)
	local server = Play.match(sim).board.grid
	local mine = client:state().grid
	for cell, s in server do
		local c = mine[cell]
		-- 처음부터 있던 것은 화면에 주인 -1 로 간다(아무도 못 판다는 표시).
		local owner = if s.start then -1 else s.owner
		if not c or c.kind ~= s.kind or c.level ~= s.level or c.owner ~= owner then
			return false, "칸 " .. cell
		end
	end
	for cell in mine do
		if not server[cell] then
			return false, "화면에만 있는 칸 " .. cell
		end
	end
	return true
end

-- 살아 있는 Frame 의 수(화면 한 대).
function Play.frames(client)
	local count = 0
	for _, item in client:gui():GetDescendants() do
		if item.ClassName == "Frame" then
			count += 1
		end
	end
	return count
end

function Play.instances(root)
	return #root:GetDescendants()
end

return Play
