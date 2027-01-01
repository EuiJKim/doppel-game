-- 시간표 로봇(점검용): lune run tests/timeline.luau <씨앗> <환생 뒤 초> <결과 파일>
local fs = require("@lune/fs")
local process = require("@lune/process")
local Sim = require("./harness/Sim")
local Bot = require("./harness/Bot")
local R = Sim.R
local Vector3, Enum = R.Vector3, R.Enum
local seed = tonumber(process.args[1]) or 1
local AFTER = tonumber(process.args[2]) or 600
local OUT = process.args[3] or "timeline.csv"
math.randomseed(seed)
local sim = Sim.new({})
-- 씨앗마다 운이 다르게: 서버가 뜨기 전에 난수 씨앗 번호를 밀어 둔다
sim.engine.seedCounter += seed * 104729
sim:startServer({ store = Sim.newStore("ok") })
local client = sim:addClient({})
assert(sim:runUntil(function()
	return client:state() ~= nil
end, 20))
local sched = sim.sched
local out = {}
local zero = sched.now
local function log(kind, a, b)
	table.insert(
		out,
		string.format("%.3f\t%s\t%s\t%s", sched.now - zero, kind, tostring(a or ""), (string.gsub(tostring(b or ""), "[\n\t]", " ")))
	)
end
local function C(n)
	return client:require("ReplicatedStorage.Client." .. n)
end
local function S(n)
	return client:require("ReplicatedStorage.Shared." .. n)
end
local Config, Rules, Formulas, Profile, Layout = S("Config"), S("Rules"), S("Formulas"), S("Profile"), S("Layout")
local Hud, Sfx, Aura, ArrowFx, StageView, LootFx = C("Hud"), C("Sfx"), C("Aura"), C("ArrowFx"), C("StageView"), C("LootFx")
local function wrap(mod, name, before)
	local old = mod[name]
	mod[name] = function(...)
		before(...)
		return old(...)
	end
end
wrap(Hud, "banner", function(t, s)
	log("banner", t, s)
end)
wrap(Hud, "toast", function(t)
	log("toast", t)
end)
wrap(Hud, "gain", function(g, m, n)
	log("gain", g, n)
end)
wrap(Sfx, "play", function(n, p)
	log("sfx", n, p)
end)
wrap(Sfx, "fanfare", function()
	log("fanfare")
end)
wrap(Aura, "levelUp", function(l)
	log("levelUp", l)
end)
wrap(ArrowFx, "number", function(_, t, _, big)
	log("number", t, big)
end)
wrap(ArrowFx, "finale", function()
	log("finale")
end)
wrap(ArrowFx, "shake", function(p)
	log("shake", p)
end)
wrap(ArrowFx, "volley", function()
	log("volley")
end)
wrap(StageView, "collapse", function(s)
	log("collapse", s)
end)
wrap(StageView, "rebirth", function()
	log("rebirth")
end)
wrap(StageView, "setSlotStage", function() end)
wrap(LootFx, "play", function(l)
	log("loot", l.stage, l.gold)
end)
StageView.broke:Connect(function(kind, number, _, n)
	log("broke", kind, n)
end)
-- 실제로 난 소리
sim.engine.onSound = function(n, p)
	log("heard", n, p)
end
wrap(StageView, "onHit", function(r)
	if r.flag then
		log("down", r.kind, r.golden)
	end
	if r.crit then
		log("crit")
	end
end)
local FieldView = C("FieldView")
FieldView.broke:Connect(function(kind, place, _, n)
	log("broke", kind, n)
	if kind ~= "cells" then
		log("down", place, kind == "train")
	end
end)
local entry = Bot.entryOf(sim, client)
local action = S("Net").Action
local wasPower, lastSec, started = nil, -1, false
local stormOn, goldenOn, couldBuy = false, false, nil
local function aim(stage)
	local place = entry.session.place
	if place ~= "castle" then
		client:aimAt(FieldView.aimPoint(place, if math.random() < 0.85 then 1 else 3))
		return
	end
	local state = client:state()
	local slot = Layout.slot(stage)
	local x, y, z = Layout.targetCenter(slot, state.profile.gates[slot] == true)
	if math.random() < 0.85 then
		client:aimAt(Vector3.new(x + math.random(-15, 15) / 10, y + math.random(-15, 15) / 10, z))
	else
		client:aimAt(Vector3.new(x + (if math.random() < 0.5 then -1 else 1) * (12 + math.random() * 8), y + 4, z))
	end
end
local buyAt = nil
local function sec()
	local p = entry.profile
	local hp, maxHp = 0, 1
	local charge, left = C("ClientState").storm()
	local best = Profile.bestOwned(p)
	local slot = Layout.slot(best)
	local isBoss = p.gates[slot] == true
	local special = Rules.specialDrop(p, best)
	local sub = client:find("ArrowHud.Root.Target.Sub")
	log(
		"state",
		string.format(
			"arrow=%d;gold=%d;worn=%.3f;storm=%.2f;left=%.1f;boss=%s;pity=%d/%d;peak=%.3g;lv=%d;reb=%d;ready=%s",
			best,
			p.gold,
			p.wear / Formulas.wearNeed(p.rebirths),
			charge,
			left,
			tostring(isBoss),
			if special then Rules.pityOf(p, best) else 0,
			if special then special.pity else 0,
			p.peak,
			Formulas.lightLevel(p.peak),
			p.rebirths,
			tostring(Rules.canRebirth(p))
		)
	)
end
local best, moveAt = 0, nil
local seen = {}
local function play(untilTime, stopAtRebirth)
	local aimAt, lastBuys = 0, 0
	local trip, backAt = nil, -1000
	while sched.now < untilTime do
		if stopAtRebirth and Rules.canRebirth(entry.profile) then
			return true
		end
		local now = Profile.bestOwned(client:state().profile)
		if now ~= best then
			if best == 0 then
				best = now
				Bot.faceStage(client, Layout.slot(best))
				client:mouseDown()
			elseif not moveAt then
				moveAt = sched.now + 3 -- 무너지는 것을 보며 3초 더 쏜다
			elseif sched.now >= moveAt then
				client:mouseUp()
				client:keyPress(Enum.KeyCode.G)
				log("go", now)
				sim:run(1.5)
				best, moveAt = now, nil
				client:moveTo(Layout.stageX(Layout.slot(best)), 0)
				client:mouseDown()
				aimAt = 0
			end
		end
		-- 마차 길과 채석장: 막 열렸거나 짐이 찼으면 갔다가, 짐이 떨어지거나 시간이 되면 돌아온다.
		local place = entry.session.place
		if trip then
			if sched.now >= trip or place == "castle" or not entry.session.fields[place].loaded then
				client:mouseUp()
				client:keyPress(Enum.KeyCode.G)
				log("go", "castle")
				sim:run(1.5)
				trip, backAt, aimAt = nil, sched.now, 0
				client:mouseDown()
			end
		elseif not moveAt and best > 0 then
			for _, spot in { { "wagon", "Z", 15 }, { "rock", "C", 2 } } do
				local id = spot[1]
				if
					Rules.placeOpen(entry.profile, id)
					and (not seen[id] or (sched.now - backAt > 90 and entry.profile.load[id] >= spot[3]))
				then
					if not seen[id] then
						sim:run(3) -- 열렸다는 글씨를 읽는다
					end
					client:mouseUp()
					client:keyPress(Enum.KeyCode[spot[2]])
					sim:run(1.5)
					client:mouseDown()
					log("go", id)
					if entry.session.place == id then
						trip = sched.now + (if seen[id] then 150 else 60)
					else
						log("stuck", id)
						backAt = sched.now
					end
					seen[id], aimAt = true, 0
					break
				end
			end
		end
		if sched.now >= aimAt then
			aim(best)
			aimAt = sched.now + 0.4
		end
		if Rules.canBuyAny(client:state().profile) then
			buyAt = buyAt or sched.now + 2
			if sched.now >= buyAt then
				local before = Formulas.shotDamage(entry.profile)
					* Formulas.attackSpeed(entry.profile.speedLv)
					* Formulas.forks(entry.profile.equipped, false, entry.profile.rebirths)
				client:keyPress(Enum.KeyCode.F)
				log("press", "F")
				sim:run(0.2)
				local after = Formulas.shotDamage(entry.profile)
					* Formulas.attackSpeed(entry.profile.speedLv)
					* Formulas.forks(entry.profile.equipped, false, entry.profile.rebirths)
				log("bought", before, after)
				buyAt = nil
			end
		else
			buyAt = nil
		end
		sim:run(0.1)
		local s = math.floor(sched.now - zero)
		if s ~= lastSec then
			lastSec = s
			sec()
			if s % 60 == 0 then
				fs.writeFile(OUT, table.concat(out, "\n"))
			end
		end
	end
	return false
end
local function save()
	fs.writeFile(OUT, table.concat(out, "\n"))
end
local first = play(zero + 2700, true)
log("ready", first)
save()
play(sched.now + 6, false)
client:mouseUp()
log("rebirthPress")
action:FireServer("Rebirth")
sim:run(13.5)
log("showEnd")
sim:run(4)
action:FireServer("StarAll")
sim:run(1.5)
client:keyPress(Enum.KeyCode.R)
sim:run(0.5)
best, moveAt = 0, nil
log("run2")
play(sched.now + AFTER, false)
for _, e in sim:errors() do
	log("error", tostring(type(e) == "table" and (e.text or e.message) or e))
end
save()
print("끝", seed, sched.now - zero)
