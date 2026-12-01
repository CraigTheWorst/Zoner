-- FIXED in wave 6 (T24): regression test in tests/scenarios/s97_wave6.lua; this script now exits 0.
-- F-03 (minor): a live preview that replaces a real card still waiting behind the dip draws the SAME zone name
-- (Preview uses the current real zone) but has no onStart, so the visit is never committed: the player saw
-- "Westfall" yet, with frequency "character", is welcomed to Westfall again on the next visit.
-- Run: luajit tests/repro/adversarial/03_preview_replaces_queued_real_card.lua   (exit 1 = defect present)
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")

T.test("a zone that was drawn on screen counts as visited even when a preview replaced the queued real card", function()
  local h = P.world(T)
  h.ns.Set("frequency", "character")
  h:advance(1)
  h:visit("Westfall")            -- queued behind the login card
  h.ns.Preview(true)             -- the Options live preview fires inside the dip
  h:advance(1)
  print("on screen: " .. h.ns.Announcer.Inspect().parts.name.obj:GetText()
    .. ", Westfall visited: " .. tostring(h.ns.state.charVisited["n:Westfall"]))
  T.eq(h.ns.state.charVisited["n:Westfall"], true)
end)
T.finish("adversarial 03")
