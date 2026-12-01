-- FIXED in wave 6 (T24): regression test in tests/scenarios/s97_wave6.lua; this script now exits 0.
-- F-01 (minor): a card queued behind the dip is not cancelled when a LATER evaluation is dropped by Rules.
-- Walk: Westfall card plays -> into Duskwood (card queued behind the 0.25 s dip) -> straight back into Westfall,
-- which Rules drops (cooldown). The player is in Westfall, but Duskwood's card plays and marks Duskwood visited.
-- Events.lua present() (`if not show ... return`) never tells the Announcer to drop what it still holds.
-- Run: luajit tests/repro/adversarial/01_stale_pending_card_after_dropped_return.lua   (exit 1 = defect present)
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")

T.test("a queued card for a zone the player has already left is not played", function()
  local h = P.world(T)
  h:advance(30)
  h:visit("Westfall")                          -- idle -> plays at once, cooldown 30 s starts
  h:setZone("Duskwood"); h:emit("ZONE_CHANGED_NEW_AREA"); h:advance(0.2) -- decided: queued behind the dip
  h:setZone("Westfall"); h:emit("ZONE_CHANGED_NEW_AREA"); h:advance(0.25) -- back: dropped by cooldown
  T.eq(h.ns.Events.GetLastDecision().reason, "cooldown", "the return was dropped")
  h:advance(0.5)
  local shown = h.ns.Announcer.Inspect().parts.name.obj:GetText()
  print("player is in " .. h.zone .. ", card on screen: " .. shown .. ", Duskwood visited: "
    .. tostring(h.ns.state.charVisited["n:Duskwood"]))
  T.truthy(shown ~= "Duskwood", "stale card for the zone the player left")
end)
T.finish("adversarial 01")
