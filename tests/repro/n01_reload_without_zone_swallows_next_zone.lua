-- Observation repro N1 (nit): after a /reload that produced no zone text, the first
-- later settled evaluation is swallowed even when it is a different zone.
-- addon/Zoner/Events.lua:126-129 (reloadPending stays true when the evaluation
-- found no zone text). Contract-consistent ("first settled evaluation after a reload
-- is silent") but the comment at Events.lua:234 suggests the stale flag is harmless.
-- Run: luajit tests/repro/n01_reload_without_zone_swallows_next_zone.lua
-- Prints the zones announced; exit 1 when the walk into Duskwood stayed silent.
local H = dofile("tests/harness/client.lua")
local world = H.new({})
world.opts = {}
world:load()
local shown = {}
local show = world.ns.Announcer.Show
world.ns.Announcer.Show = function(payload) shown[#shown + 1] = payload.zone; return show(payload) end
world:setZone("")
world:boot(true)
world:advance(1)
world:visit("Duskwood")
print("announced after reload without zone text, then a walk into Duskwood:", table.concat(shown, ", "))

-- Observation N3 (nit): the reset confirmation does not pluralise.
local one = H.start({})
one.chat = {}
one.ns.ResetVisits()
print(one.chat[1])
os.exit(#shown > 0 and 0 or 1)
