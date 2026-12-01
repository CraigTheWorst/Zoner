-- FIXED in wave 6 (T24): Announcer.Show now takes a shallow copy of the payload, so this script exits 0.
-- F-09 (nit, API hygiene): Announcer keeps the payload TABLE by reference. A queued payload is read when it starts
-- (after the dip) and the playing one again by every Relayout, so a caller that mutates a payload after Show changes
-- what is drawn. CONTRACT does not say payloads are immutable or copied; Events and Core never mutate one after Show.
-- Run: luajit tests/repro/adversarial/09_payload_read_lazily.lua   (exit 1 = Announcer reads the payload lazily)
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")

T.test("a payload mutated after Show does not change what is drawn", function()
  local h = P.world(T)
  h:advance(30)
  local announcer = h.ns.Announcer
  announcer.Show(h.ns.MakePayload({ zone = "First", subzone = "" }, "zone", true))
  local queued = h.ns.MakePayload({ zone = "Second", subzone = "" }, "zone", true)
  announcer.Show(queued)
  queued.zone = "Mutated"
  h:advance(0.3)
  local drawn = announcer.Inspect().parts.name.obj:GetText()
  print("drawn: " .. drawn)
  T.eq(drawn, "Second")
end)
T.finish("adversarial 09")
