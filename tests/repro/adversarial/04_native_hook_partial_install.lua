-- FIXED in wave 6 (T24): regression test in tests/scenarios/s97_wave6.lua; this script now exits 0.
-- F-04 (nit): installNativeHook installs the ZoneTextFrame hook and THEN the SubZoneTextFrame hook inside one pcall.
-- When the second HookScript raises, the first stays live (Blizzard's zone banner is hidden) while
-- ns.nativeHook reports "unavailable", so /zoner status says the hook does not work when half of it does.
-- Events.lua:221-229. Run: luajit tests/repro/adversarial/04_native_hook_partial_install.lua   (exit 1 = defect present)
local T = dofile("tests/harness/check.lua")
local H = dofile("tests/harness/client.lua")

T.test("nativeHook status matches whether the zone banner is really being hidden", function()
  local h = T.track(H.new())
  h.env.SubZoneTextFrame.HookScript = function() error("HookScript refused") end
  h:load(); h:boot(true); h:advance(1)
  h.env.ZoneTextFrame:Show()
  local hidden = h.env.ZoneTextFrame:IsShown() == false
  print("nativeHook=" .. h.ns.nativeHook .. ", zone banner hidden by Zoner: " .. tostring(hidden))
  T.eq(hidden, h.ns.nativeHook == "ok", "status must describe reality")
end)
T.finish("adversarial 04")
