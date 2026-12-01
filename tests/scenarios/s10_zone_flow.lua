-- Scenario: zone flow. Drives the REAL add-on files through the REAL toc order.
-- AUTOMATED (harness-only). Run: luajit tests/scenarios/s10_zone_flow.lua
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")

local function shownZones(spy)
  local zones = {}
  for _, payload in ipairs(spy.shows) do zones[#zones + 1] = payload.zone end
  return zones
end

T.test("initial login announces the settled zone exactly once", function()
  local h, spy = P.world(T)
  T.eq(shownZones(spy), { "Elwynn Forest" })
  T.eq(spy.shows[1].kind, "zone")
  T.eq(spy.shows[1].preview, false)
  T.truthy(P.hasText(h, "Elwynn Forest"), "zone name is drawn")
end)

T.test("PEW after /reload does not announce, the next real zone does", function()
  local h, spy = P.world(T, { reload = true })
  T.eq(#spy.shows, 0, "no announcement after reload")
  T.eq(spy:lastReason(), nil, "no decision either")
  h:visit("Westfall")
  T.eq(shownZones(spy), { "Westfall" })
end)

-- MOD reconciliation (2026-11-30, fix wave 1, finding N1): when the /reload never produced zone text
-- (the single retry gave up) there is no recorded "current zone" to stay quiet about, so the player's
-- next different zone is a genuine entry and IS announced. The earlier expectation (silent) encoded
-- the stale-flag accident described in QA-REPORT N1.
T.test("reload with no zone text ever: nothing is announced for the reload itself, the next real zone announces", function()
  local h, spy = P.world(T, { noBoot = true })
  h:setZone("")
  h:boot(true)
  h:advance(1)
  T.eq(shownZones(spy), {}, "nothing is shown while the client reports no zone text")
  h:visit("Duskwood")
  T.eq(shownZones(spy), { "Duskwood" }, "the stale reload flag no longer swallows the next real zone")
  h:visit("Westfall")
  T.eq(shownZones(spy), { "Duskwood", "Westfall" })
end)

T.test("zone transitions announce each new zone in order", function()
  local h, spy = P.world(T)
  spy:clear()
  h:visit("Westfall"); h:visit("Duskwood"); h:visit("Redridge Mountains")
  T.eq(shownZones(spy), { "Westfall", "Duskwood", "Redridge Mountains" })
end)

T.test("repeated visits: cooldown blocks a quick return, a later return shows", function()
  local h, spy = P.world(T)
  spy:clear()
  h:visit("Westfall"); h:visit("Elwynn Forest")
  T.eq(spy.decides[2].reason, "cooldown", "Elwynn shown at login < 30 s ago")
  h:advance(40)
  h:visit("Westfall")
  h:advance(40)
  h:visit("Elwynn Forest")
  T.eq(spy:lastReason(), "ok")
  T.eq(shownZones(spy)[#spy.shows], "Elwynn Forest")
end)

T.test("cooldown boundary is strict: 29.99 s blocks, 30.01 s shows (full path)", function()
  for _, case in ipairs({ { 29.99, "cooldown" }, { 30.01, "ok" } }) do
    local h, spy = P.world(T)
    h:visit("Westfall")
    local shownAt
    for _, decision in ipairs(spy.decides) do
      if decision.zone == "Elwynn Forest" and decision.show then shownAt = decision.now end
    end
    spy:clear()
    -- leave and return so the evaluation lands `case[1]` seconds after the first show
    local evaluateAt = shownAt + case[1]
    h.zone = "Elwynn Forest"
    h:advance(evaluateAt - 0.2 - h.now)
    h:emit("ZONE_CHANGED_NEW_AREA")
    h:advance(0.25)
    T.near(spy.decides[1].now - shownAt, case[1], 0.001, "evaluated at the intended gap")
    T.eq(spy.decides[1].reason, case[2], "gap " .. case[1])
  end
end)

T.test("cooldown boundary on the pure rule: exactly 30 s shows, 29.999 blocks, negative never blocks", function()
  local h = P.world(T, { noBoot = true })
  local ns = h.ns
  local settings = { mode = "cinematic", cooldown = 30, frequency = "always" }
  local info = { key = "n:A", zone = "A", subzone = "" }
  local state = { now = 100, session = {}, lastShown = { ["n:A"] = 70 }, charVisited = {} }
  T.eq({ ns.Rules.Decide(settings, info, "zone", state, {}) }, { true, "ok" })
  state.lastShown["n:A"] = 70.001
  T.eq({ ns.Rules.Decide(settings, info, "zone", state, {}) }, { false, "cooldown" })
  state.lastShown["n:A"] = 500 -- clock went backwards: must not freeze the zone
  T.eq({ ns.Rules.Decide(settings, info, "zone", state, {}) }, { true, "ok" })
  settings.cooldown = 0
  state.lastShown["n:A"] = 99.9
  T.eq({ ns.Rules.Decide(settings, info, "zone", state, {}) }, { true, "ok" })
end)

T.test("cooldown 0 disables the anti-spam rule end to end", function()
  local h, spy = P.world(T)
  h.ns.Set("cooldown", 0)
  spy:clear()
  h:visit("Westfall"); h:visit("Elwynn Forest")
  T.eq(shownZones(spy), { "Westfall", "Elwynn Forest" })
end)

T.test("frequency session: second visit blocked, new session announces again", function()
  local h, spy = P.world(T)
  h.ns.Set("frequency", "session"); h.ns.Set("cooldown", 0)
  spy:clear()
  -- MOD-approved timing adjustment: visit state is committed when the announcement starts (onStart), wave 6
  h:visit("Westfall"); h:advance(0.5); h:visit("Elwynn Forest"); h:visit("Westfall")
  T.eq(shownZones(spy), { "Westfall" }, "Elwynn shown at login already this session")
  T.eq(spy:lastReason(), "frequency-session")
  local fresh = T.track(h:relaunch())
  fresh:load()
  local spy2 = P.spy(fresh)
  fresh:boot()
  T.eq(shownZones(spy2), { "Westfall" }, "empty session memory in a new Lua state")
end)

T.test("frequency character: persisted through a saved-variables round trip", function()
  local h, spy = P.world(T)
  h.ns.Set("frequency", "character"); h.ns.Set("cooldown", 0)
  h:visit("Westfall")
  -- MOD-approved timing adjustment: visit state is committed when the announcement starts (onStart), T19
  h:advance(0.5)
  T.eq(shownZones(spy), { "Elwynn Forest", "Westfall" })
  local fresh = T.track(h:relaunch())
  fresh:load()
  local spy2 = P.spy(fresh)
  fresh:boot()
  T.eq(spy2:lastReason(), "frequency-character", "Westfall was visited in the previous session")
  fresh:visit("Duskwood")
  T.eq(shownZones(spy2), { "Duskwood" }, "a never-visited zone still announces")
  T.truthy(fresh.env.ZonerCharDB.visited["n:Westfall"])
end)

T.test("frequency character is per character: a second character sees everything again", function()
  local h, spy = P.world(T)
  h.ns.Set("frequency", "character")
  h:visit("Westfall")
  local accountText = h:logout()
  local fresh = T.track(h:relaunch({ character = false }, accountText, "return nil"))
  fresh.zone = "Westfall"
  fresh:load()
  local spy2 = P.spy(fresh)
  fresh:boot()
  T.eq(shownZones(spy2), { "Westfall" }, "other character has an empty history")
  T.eq(fresh.ns.Get("frequency"), "character", "account-wide settings carried over")
end)

T.test("switching frequency later sees an honest history", function()
  local h, spy = P.world(T)
  h.ns.Set("cooldown", 0)
  h:visit("Westfall")
  h.ns.Set("frequency", "character")
  spy:clear()
  h:visit("Westfall")
  h:visit("Elwynn Forest")
  T.eq(#spy.shows, 0)
  T.eq(spy:lastReason(), "frequency-character")
end)

T.test("rapid transitions inside one debounce window: exactly one evaluation of the final zone", function()
  local h, spy = P.world(T)
  spy:clear()
  for index = 1, 12 do
    h:setZone("Zone " .. index)
    h:emit(index % 2 == 0 and "ZONE_CHANGED" or "ZONE_CHANGED_NEW_AREA")
    h:advance(0.01)
  end
  h:advance(0.5)
  T.eq(#spy.decides, 1, "one evaluation")
  T.eq(spy.decides[1].zone, "Zone 12")
  T.eq(shownZones(spy), { "Zone 12" }, "no stacking")
end)

T.test("a burst keeps rescheduling: nothing is evaluated until it settles", function()
  local h, spy = P.world(T)
  spy:clear()
  for index = 1, 6 do
    h:setZone("Burst " .. index); h:emit("ZONE_CHANGED_NEW_AREA"); h:advance(0.15)
  end
  T.eq(#spy.decides, 0, "each event restarted the 0.2 s wait")
  h:advance(0.1)
  T.eq(shownZones(spy), { "Burst 6" })
end)

T.test("flapping A,B,A inside the debounce window is no change at all", function()
  local h, spy = P.world(T)
  spy:clear()
  h:setZone("Westfall"); h:emit("ZONE_CHANGED_NEW_AREA"); h:advance(0.05)
  h:setZone("Elwynn Forest"); h:emit("ZONE_CHANGED_NEW_AREA"); h:advance(0.5)
  T.eq(#spy.decides, 0, "settled zone equals the zone already shown")
  T.eq(#spy.shows, 0)
end)

T.test("flapping A,B,A slower than the debounce: the return is held by the cooldown", function()
  local h, spy = P.world(T)
  spy:clear()
  h:visit("Westfall"); h:visit("Elwynn Forest")
  T.eq(shownZones(spy), { "Westfall" })
  T.eq(spy:lastReason(), "cooldown")
end)

T.test("PLAYER_LEAVING_WORLD cancels the pending evaluation", function()
  local h, spy = P.world(T)
  spy:clear()
  h:setZone("Westfall"); h:emit("ZONE_CHANGED_NEW_AREA"); h:emit("PLAYER_LEAVING_WORLD")
  h:advance(1)
  T.eq(#spy.decides, 0)
end)

T.test("empty zone text retries once, then gives up silently (no polling)", function()
  local h, spy = P.world(T)
  spy:clear()
  h:setZone("")
  h:emit("ZONE_CHANGED_NEW_AREA")
  h:advance(0.45)
  T.eq(#spy.decides, 0)
  T.eq(#h.timers, 0, "no timer left behind")
  h:advance(5)
  T.eq(#h.timers, 0)
end)

T.test("zone text that appears during the single retry is announced", function()
  local h, spy = P.world(T)
  spy:clear()
  h:setZone("")
  h:emit("ZONE_CHANGED_NEW_AREA")
  h:advance(0.21)
  h:setZone("Stranglethorn Vale")
  h:advance(0.21)
  T.eq(shownZones(spy), { "Stranglethorn Vale" })
end)

T.test("event names do not decide: ZONE_CHANGED_INDOORS in the same zone is silent", function()
  local h, spy = P.world(T)
  spy:clear()
  h:emit("ZONE_CHANGED_INDOORS"); h:advance(0.3)
  h:emit("ZONE_CHANGED"); h:advance(0.3)
  T.eq(#spy.decides, 0)
end)

T.test("events before ADDON_LOADED are ignored without error", function()
  local h = P.world(T, { noBoot = true })
  h:emit("PLAYER_ENTERING_WORLD", true, false)
  h:emit("ZONE_CHANGED_NEW_AREA")
  h:advance(1)
  T.eq(h.chat, {})
  h:emit("ADDON_LOADED", "SomeOtherAddon")
  T.eq(rawget(h.env, "ZonerDB"), nil, "another add-on's ADDON_LOADED initialises nothing")
end)

T.finish("s10 zone flow")
