-- Scenario: regressions for the defects found by QA (D1, N1, N3, N4) and the review
-- findings fixed in wave 1 (native hook Hide protection, reset tooltip copy).
-- AUTOMATED (harness-only). Run: luajit tests/scenarios/s80_regressions.lua
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")

local function shownZones(spy)
  local zones = {}
  for _, payload in ipairs(spy.shows) do zones[#zones + 1] = payload.zone end
  return zones
end

---------------------------------------------------------------------------
-- D1: a stored false must load as false
---------------------------------------------------------------------------
T.test("D1: every boolean setting stored as false is still false after a reload, defaults included", function()
  local h = P.world(T)
  local booleans = {}
  for _, key in ipairs(h.ns.settingKeys) do
    if h.ns.schema[key].type == "bool" then booleans[#booleans + 1] = key end
  end
  T.truthy(#booleans >= 12, "the schema still has its booleans")
  for _, key in ipairs(booleans) do T.truthy(h.ns.Set(key, false), "Set " .. key) end
  local fresh = T.track(h:relaunch()); fresh:load(); fresh:boot()
  local turnedOn = {}
  for _, key in ipairs(booleans) do
    if fresh.ns.Get(key) ~= false then turnedOn[#turnedOn + 1] = key end
  end
  T.eq(turnedOn, {}, "booleans that came back on")
end)

T.test("D1: a corrupt stored value still falls back to the default, a stored true stays true", function()
  local h = P.world(T)
  h.ns.Set("subzones", true)
  h.env.ZonerDB.settings.suppressCombat = "yes"
  local fresh = T.track(h:relaunch()); fresh:load(); fresh:boot()
  T.eq(fresh.ns.Get("subzones"), true)
  T.eq(fresh.ns.Get("suppressCombat"), fresh.ns.schema.suppressCombat.default)
end)

---------------------------------------------------------------------------
-- N1: a reload that never produced zone text must not swallow a later zone
---------------------------------------------------------------------------
T.test("N1: after a reload whose retry found no zone text, the next zone announces", function()
  local h, spy = P.world(T, { noBoot = true })
  h:setZone("")
  h:boot(true)
  h:advance(1) -- debounce, the single retry, and the retry giving up
  h:visit("Duskwood")
  T.eq(shownZones(spy), { "Duskwood" })
end)

T.test("N1: a reload that does find its zone stays silent for that zone only", function()
  local h, spy = P.world(T, { reload = true })
  T.eq(shownZones(spy), {}, "the reloaded zone itself is silent")
  h:visit("Duskwood")
  T.eq(shownZones(spy), { "Duskwood" })
end)

T.test("N1: zone text that appears only on the retry is still the silent post-reload evaluation", function()
  local h, spy = P.world(T, { noBoot = true })
  h:setZone("")
  h:boot(true)
  h:setZone("Elwynn Forest")
  h:advance(1)
  T.eq(shownZones(spy), {}, "retry found the zone: silent")
  h:visit("Westfall")
  T.eq(shownZones(spy), { "Westfall" })
end)

---------------------------------------------------------------------------
-- N3: singular and plural reset message
---------------------------------------------------------------------------
T.test("N3: resetting one zone says 'zone', resetting none or several says 'zones'", function()
  local h = P.world(T)
  h.chat = {}
  h.ns.ResetVisits()
  T.truthy(h:chatText():find("Forgot 1 zone this character had visited.", 1, true), h:chatText())
  T.falsy(h:chatText():find("1 zones", 1, true), "no '1 zones'")
  h.chat = {}
  h.ns.ResetVisits()
  T.truthy(h:chatText():find("Forgot 0 zones this character had visited.", 1, true), h:chatText())
  -- MOD-approved timing adjustment: visit state is committed when the announcement starts (onStart), T19
  h:visit("Westfall"); h:advance(0.5); h:visit("Duskwood"); h:advance(0.5)
  h.chat = {}
  h.ns.ResetVisits()
  T.truthy(h:chatText():find("Forgot 2 zones this character had visited.", 1, true), h:chatText())
end)

---------------------------------------------------------------------------
-- N4: STANDARD_TEXT_FONT is used only when it is a non-empty string
---------------------------------------------------------------------------
local FALLBACK_FONT = "Fonts\\FRIZQT__.TTF"

T.test("N4: Design falls back to the literal font path unless STANDARD_TEXT_FONT is a non-empty string", function()
  local h = P.world(T)
  local design = h.ns.Design
  -- zhCN is a non-Latin locale, so the client font is always the answer
  for _, bad in ipairs({ 42, true, {}, "" }) do
    h.env.STANDARD_TEXT_FONT = bad
    T.eq(design.ChooseFont("zhCN", "Elwynn", "name"), FALLBACK_FONT, "bad value " .. tostring(bad))
  end
  h.env.STANDARD_TEXT_FONT = "Fonts\\ARIALN.TTF"
  T.eq(design.ChooseFont("zhCN", "Elwynn", "name"), "Fonts\\ARIALN.TTF")
end)

T.test("N4: the settings window fonts use the fallback unless STANDARD_TEXT_FONT is a non-empty string", function()
  local cases = { { 42, FALLBACK_FONT }, { "", FALLBACK_FONT }, { "Fonts\\ARIALN.TTF", "Fonts\\ARIALN.TTF" } }
  for _, case in ipairs(cases) do
    local h = P.world(T)
    h.env.STANDARD_TEXT_FONT = case[1]
    h.ns.Options.Open(); h:advance(1)
    T.eq(h.env.ZonerFontBody.face, case[2], "body font for " .. tostring(case[1]))
    T.eq(h.env.ZonerFontTitle.face, case[2], "title font for " .. tostring(case[1]))
    h.ns.Options.Close(); h:advance(1)
  end
end)

---------------------------------------------------------------------------
-- Native zone text hook: a failing Hide must not propagate
---------------------------------------------------------------------------
T.test("native hook: an error raised by Hide never propagates out of the OnShow hook", function()
  local h = P.world(T)
  local attempts = 0
  h.env.ZoneTextFrame.Hide = function() attempts = attempts + 1; error("Hide refused") end
  h.env.SubZoneTextFrame.Hide = h.env.ZoneTextFrame.Hide
  h.ns.Set("subzones", true) -- MOD reconciliation (A1): the subzone banner is only Zoner's to hide when it announces subzones
  h.env.ZoneTextFrame:Show(); h.env.SubZoneTextFrame:Show()
  T.eq(attempts, 2, "Hide was attempted for both frames")
  T.eq(h.luaErrors, {})
end)

T.test("native hook: Hide is still not attempted while the option is off or the mode is disabled", function()
  local h = P.world(T)
  local attempts = 0
  h.env.ZoneTextFrame.Hide = function() attempts = attempts + 1; error("Hide refused") end
  h.ns.Set("hideNativeZoneText", false)
  h.env.ZoneTextFrame:Show()
  h.ns.Set("hideNativeZoneText", true); h.ns.SetMode("disabled")
  h.env.ZoneTextFrame:Show()
  T.eq(attempts, 0)
end)

---------------------------------------------------------------------------
-- Reset history tooltip copy
---------------------------------------------------------------------------
T.test("reset history tooltip copy is defined in Locale (the window text is checked against DESIGN 8.2 by the unit tests)", function()
  local h = P.world(T)
  local wanted = "Clears the first-visit record and the cooldown timers for this character and this session. Settings are not changed."
  T.eq(h.ns.L[wanted], wanted, "string is defined in Locale")
end)

T.finish("s80 regressions")
