-- FIXED in wave 6 (T24): regression test in tests/scenarios/s97_wave6.lua; this script now exits 0.
-- F-08 (nit): before ADDON_LOADED ns.Set answers "not ready", but /zoner toggle, minimal and cinematic print their
-- success lines anyway ("Announcements on (cinematic mode).", "Minimal mode."). Not reachable by a player (the client
-- fires ADDON_LOADED before chat input exists); a caller could hit it only through SlashCmdList in another add-on.
-- Slash.lua:94-115. Run: luajit tests/repro/adversarial/08_slash_before_init_claims_success.lua   (exit 1 = defect present)
local T = dofile("tests/harness/check.lua")
local H = dofile("tests/harness/client.lua")

T.test("/zoner minimal before the saved variables exist does not claim the mode changed", function()
  local h = T.track(H.new())
  h:load()
  h:chat_command("/zoner minimal")
  print("chat: " .. tostring(h.chat[1]) .. " | mode is " .. h.ns.Get("mode"))
  T.falsy(h:chatText():find("Minimal mode.", 1, true), "claimed success although nothing changed")
end)
T.finish("adversarial 08")
