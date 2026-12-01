-- FIXED in wave 6 (T24): regression test in tests/scenarios/s97_wave6.lua; this script now exits 0.
-- F-02 (minor): switching Zoner off and on again inside the 0.2 s debounce cancels the pending evaluation
-- (Events.lua SETTING_CHANGED mode=disabled bumps `generation`), and nothing re-schedules it when the mode comes back.
-- settledZone stays at the OLD zone, so (a) the zone entry is never announced, and (b) the next unrelated event
-- (a subzone step in the new zone) is classified as a ZONE entry.
-- Run: luajit tests/repro/adversarial/02_toggle_in_debounce_loses_zone_entry.lua   (exit 1 = defect present)
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")

T.test("toggling off and on inside the debounce still announces the zone the player is in", function()
  local h = P.world(T)
  h:advance(30)
  h:setZone("Westfall"); h:emit("ZONE_CHANGED_NEW_AREA")
  h.ns.SetMode("disabled"); h.ns.SetMode("cinematic")
  h:advance(2)
  print("zone " .. h.zone .. ", showing: " .. tostring(h.ns.Announcer.IsShowing()))
  T.truthy(P.hasText(h, "Westfall"), "Westfall was entered while Zoner was on before and after the toggle")
end)
T.finish("adversarial 02")
