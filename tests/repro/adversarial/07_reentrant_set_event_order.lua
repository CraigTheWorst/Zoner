-- FIXED in wave 6 (T24): regression test in tests/scenarios/s97_wave6.lua; this script now exits 0.
-- F-07 (nit): ns.Set is not re-entrancy safe for listeners. A listener that calls ns.Set on the same key makes the
-- later listeners see the NEW value's event first and the OLD value's event last, so their last-seen value is stale.
-- No shipped listener does this (Events and Options re-read ns.Get), so there is no user-visible effect today.
-- Core.lua:280-294 (store fires after writing, no queue). Run: luajit tests/repro/adversarial/07_reentrant_set_event_order.lua
local T = dofile("tests/harness/check.lua")
local H = dofile("tests/harness/client.lua")

T.test("the last SETTING_CHANGED a listener sees carries the value that is stored", function()
  local h = T.track(H.new())
  h:load(); h:boot(true)
  local ns, seen = h.ns, {}
  ns.RegisterCallback("SETTING_CHANGED", function(key, value) if key == "scale" and value == 1.5 then ns.Set("scale", 0.7) end end)
  ns.RegisterCallback("SETTING_CHANGED", function(key, value) if key == "scale" then seen[#seen + 1] = value end end)
  ns.Set("scale", 1.5)
  print("second listener saw " .. table.concat(seen, ", ") .. "; stored " .. ns.Get("scale"))
  T.eq(seen[#seen], ns.Get("scale"))
end)
T.finish("adversarial 07")
