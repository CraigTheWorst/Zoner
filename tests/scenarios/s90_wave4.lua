-- Scenario: fix wave 4 (architecture review A1, A2, A4, A5, A17) through the strict harness.
-- AUTOMATED (harness-only). Run: luajit tests/scenarios/s90_wave4.lua
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")

-- Blizzard raises its banner for a zone event: both frames are shown, each OnShow
-- hook runs while the world already reports the new zone but Zoner has not
-- settled it yet (the 0.2 s debounce is still pending).
local function blizzardBanner(h, zone, subzone, event)
  h.env.ZoneTextFrame:Hide(); h.env.SubZoneTextFrame:Hide()
  h:setZone(zone, subzone)
  h:emit(event)
  h.env.ZoneTextFrame:Show(); h.env.SubZoneTextFrame:Show()
  local shown = { zone = h.env.ZoneTextFrame:IsShown(), subzone = h.env.SubZoneTextFrame:IsShown() }
  h:advance(0.25)
  return shown
end

---------------------------------------------------------------------------
-- A1: the native subzone banner stays unless Zoner shows something beside it
---------------------------------------------------------------------------
T.test("A1: a same-zone subzone step with subzones off keeps Blizzard's subzone banner", function()
  local h = P.world(T)
  T.eq(h.ns.Get("subzones"), false)
  local shown = blizzardBanner(h, "Elwynn Forest", "Goldshire", "ZONE_CHANGED")
  T.eq(shown, { zone = false, subzone = true })
end)

T.test("A1: a zone entry hides both native banners with subzones off", function()
  local h, spy = P.world(T)
  local shown = blizzardBanner(h, "Westfall", "Sentinel Hill", "ZONE_CHANGED_NEW_AREA")
  T.eq(shown, { zone = false, subzone = false })
  T.eq(spy.shows[#spy.shows].zone, "Westfall", "Zoner's card replaced it")
  shown = blizzardBanner(h, "Westfall", "Moonbrook", "ZONE_CHANGED")
  T.eq(shown, { zone = false, subzone = true }, "settled in Westfall: the subzone step is Blizzard's again")
end)

T.test("A1: with subzones on, both native banners are hidden for a subzone step", function()
  local h = P.world(T)
  h.ns.Set("subzones", true)
  T.eq(blizzardBanner(h, "Elwynn Forest", "Goldshire", "ZONE_CHANGED"), { zone = false, subzone = false })
end)

T.test("A1: option off or Zoner disabled leaves both banners, even for a zone entry", function()
  local h = P.world(T)
  h.ns.Set("hideNativeZoneText", false)
  T.eq(blizzardBanner(h, "Westfall", "", "ZONE_CHANGED_NEW_AREA"), { zone = true, subzone = true })
  h.ns.Set("hideNativeZoneText", true)
  h.ns.SetMode("disabled")
  T.eq(blizzardBanner(h, "Duskwood", "", "ZONE_CHANGED_NEW_AREA"), { zone = true, subzone = true })
end)

---------------------------------------------------------------------------
-- A17: the hook is in place from ADDON_LOADED
---------------------------------------------------------------------------
T.test("A17: both frames are hooked at ADDON_LOADED, once, and PLAYER_LOGIN adds nothing", function()
  local h = P.world(T, { noBoot = true })
  T.eq(h.env.ZoneTextFrame.hooks.OnShow, nil, "nothing before ADDON_LOADED")
  h:emit("ADDON_LOADED", "SomebodyElse")
  T.eq(h.env.ZoneTextFrame.hooks.OnShow, nil, "another add-on's load does not hook")
  h:emit("ADDON_LOADED", "Zoner")
  T.eq({ #h.env.ZoneTextFrame.hooks.OnShow, #h.env.SubZoneTextFrame.hooks.OnShow, h.ns.nativeHook }, { 1, 1, "ok" })
  h:emit("PLAYER_LOGIN")
  T.eq({ #h.env.ZoneTextFrame.hooks.OnShow, #h.env.SubZoneTextFrame.hooks.OnShow }, { 1, 1 })
end)

---------------------------------------------------------------------------
-- A2: a card never freezes across a loading screen
---------------------------------------------------------------------------
T.test("A2: leaving the world hides the card at once and leaves no OnUpdate behind", function()
  local h = P.world(T)
  h:advance(1)
  local frame = P.announcerFrame(h)
  T.truthy(frame and frame:IsShown(), "the login card is on screen")
  h:emit("PLAYER_LEAVING_WORLD")
  T.falsy(frame:IsShown(), "hidden before the loading screen")
  h:idle()
end)

---------------------------------------------------------------------------
-- A4: only an explicit preview explains itself
---------------------------------------------------------------------------
T.test("A4: five live previews while disabled print no chat line, the slash preview prints one", function()
  local h = P.world(T)
  h.ns.SetMode("disabled")
  h.chat = {}
  for _ = 1, 5 do h.ns.Preview(true); h:advance(0.1) end
  T.eq(#h.chat, 0)
  h:chat_command("/zoner preview")
  T.eq(#h.chat, 1)
  T.truthy(h.chat[1]:find("Announcements are off, so this is a preview only.", 1, true), h.chat[1])
end)

---------------------------------------------------------------------------
-- A5: /zoner status keeps the last meaningful reason
---------------------------------------------------------------------------
T.test("A5: walking through subzones with subzones off does not replace the reason in /zoner status", function()
  local h = P.world(T)
  h:visit("Elwynn Forest", "Goldshire", "ZONE_CHANGED")
  h:visit("Elwynn Forest", "Northshire Abbey", "ZONE_CHANGED")
  h.chat = {}
  h:chat_command("/zoner status")
  T.truthy(h.chat[1]:find("last decision: ok", 1, true), h.chat[1])
end)

T.finish("s90 fix wave 4")
