-- FIXED in wave 6 (T24): regression test in tests/scenarios/s97_wave6.lua; this script now exits 0.
-- F-05 (nit): payload.mode is baked in at decision time (Core.MakePayload) while everything else (timings, scale,
-- position) is read when the card starts. A mode change during the 0.25 s dip plays the queued card in the OLD mode.
-- Run: luajit tests/repro/adversarial/05_queued_card_keeps_stale_mode.lua   (exit 1 = defect present)
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")

T.test("a card that starts after /zoner minimal is drawn minimal", function()
  local h = P.world(T)
  h:advance(1)
  h:visit("Westfall")              -- queued behind the login card, payload.mode == "cinematic"
  h.ns.SetMode("minimal")
  h:advance(0.4)
  local welcome = h.ns.Announcer.Inspect().elements.welcome.active
  print("mode " .. h.ns.Get("mode") .. ", cinematic-only 'Welcome to' line drawn: " .. tostring(welcome))
  T.eq(welcome, false)
end)
T.finish("adversarial 05")
