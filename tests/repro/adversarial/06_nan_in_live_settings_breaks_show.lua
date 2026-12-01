-- FIXED in wave 6 (T24): regression test in tests/scenarios/s97_wave6.lua; this script now exits 0.
-- F-06 (nit, defence in depth): the Announcer trusts ns.GetSettings(). ns.Set and InitSavedVariables never let NaN in,
-- so this is only reachable if another add-on writes into the settings table (it is "read-only by convention").
-- Then Announcer.Show raises inside start() (Design.Timeline propagates NaN to SetTexCoord) on every announcement.
-- Run: luajit tests/repro/adversarial/06_nan_in_live_settings_breaks_show.lua   (exit 1 = defect present)
local T = dofile("tests/harness/check.lua")
local H = dofile("tests/harness/client.lua")

T.test("Announcer.Show survives a NaN fadeIn written into the live settings table", function()
  local h = T.track(H.new())
  h:load(); h:boot(true); h:advance(2)
  h.ns.db.settings.fadeIn = 0 / 0
  local ok, err = pcall(h.ns.Announcer.Show, h.ns.MakePayload({ zone = "Westfall", subzone = "" }, "zone", false))
  print("Show ok: " .. tostring(ok) .. (ok and "" or (", error: " .. tostring(err):sub(1, 90))))
  T.truthy(ok, "Show must not raise")
end)
T.finish("adversarial 06")
