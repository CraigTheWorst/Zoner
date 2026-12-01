-- Scenario: native zone-text hook, input handling, OnUpdate hygiene, event surface,
-- global leaks, UI scale / error traps.
-- AUTOMATED (harness-only). Run: luajit tests/scenarios/s50_hooks_hygiene.lua
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")

-- Blizzard shows its own banner by calling Show on the frame.
local function blizzardShows(h)
  h.env.ZoneTextFrame:Show(); h.env.SubZoneTextFrame:Show()
end

---------------------------------------------------------------------------
-- Native zone text hook
---------------------------------------------------------------------------
T.test("native hook: installed exactly once per frame, recorded as ok", function()
  local h = P.world(T)
  T.eq(#h.env.ZoneTextFrame.hooks.OnShow, 1)
  T.eq(#h.env.SubZoneTextFrame.hooks.OnShow, 1)
  T.eq(h.ns.nativeHook, "ok")
  h:visit("Westfall"); h:visit("Duskwood"); h:emit("ADDON_LOADED", "Zoner")
  T.eq(#h.env.ZoneTextFrame.hooks.OnShow, 1, "still one after more events")
end)

-- MOD reconciliation (fix wave 4, architecture finding A1): Zoner is the authority for the ZONE NAME banner
-- always, and for the SUBZONE banner only when it announces subzones itself (setting on) or on a zone entry.
-- With subzones off and the player staying in the same zone, Blizzard's subzone banner stays visible, otherwise
-- the player loses information that nothing replaces. The old expectation (both hidden) was that information loss.
T.test("native hook hides Blizzard's zone banner while enabled; the subzone banner only when Zoner replaces it", function()
  local h = P.world(T)
  blizzardShows(h)
  T.falsy(h.env.ZoneTextFrame:IsShown(), "zone name banner is Zoner's to replace")
  T.truthy(h.env.SubZoneTextFrame:IsShown(), "same-zone subzone banner stays while subzones are off")
  h.env.ZoneTextFrame:Hide(); h.env.SubZoneTextFrame:Hide()
  h.ns.Set("subzones", true)
  blizzardShows(h)
  T.falsy(h.env.ZoneTextFrame:IsShown()); T.falsy(h.env.SubZoneTextFrame:IsShown(), "hidden once Zoner announces subzones")
end)

T.test("native hook leaves the banner alone when the mode is disabled, and again after re-enabling", function()
  local h = P.world(T)
  h.ns.SetMode("disabled")
  blizzardShows(h)
  T.truthy(h.env.ZoneTextFrame:IsShown() and h.env.SubZoneTextFrame:IsShown())
  h.env.ZoneTextFrame:Hide(); h.env.SubZoneTextFrame:Hide()
  h.ns.ToggleEnabled()
  blizzardShows(h)
  T.falsy(h.env.ZoneTextFrame:IsShown(), "hidden again with no reload")
end)

T.test("native hook respects the hideNativeZoneText option, reversibly", function()
  local h = P.world(T)
  h.ns.Set("hideNativeZoneText", false)
  blizzardShows(h)
  T.truthy(h.env.ZoneTextFrame:IsShown())
  h.env.ZoneTextFrame:Hide(); h.ns.Set("hideNativeZoneText", true)
  h.env.ZoneTextFrame:Show()
  T.falsy(h.env.ZoneTextFrame:IsShown())
end)

T.test("native hook tolerates missing frames (one or both)", function()
  local none = P.world(T, { noNativeZoneText = true })
  T.eq(none.ns.nativeHook, "unavailable")
  T.truthy(#none.chat >= 0)
  local half = P.world(T, { noBoot = true, noNativeZoneText = true })
  half.env.ZoneTextFrame = half.env.CreateFrame("Frame", "ZoneTextFrame")
  half:boot()
  T.eq(half.ns.nativeHook, "unavailable")
  T.eq(half.env.ZoneTextFrame.hooks.OnShow, nil, "no partial hook")
end)

T.test("native hook never unregisters anything and never replaces Blizzard functions", function()
  local h = P.world(T)
  -- UnregisterEvent/UnregisterAllEvents raise inside the harness; reaching here with a
  -- clean world after a full session is the assertion (checked again by the runner).
  h:visit("Westfall"); blizzardShows(h); h.ns.SetMode("disabled"); h.ns.ToggleEnabled()
  T.eq(h.hookCount, 2)
  T.eq(h.env.ZoneTextFrame.scripts.OnShow, nil, "no SetScript replacement of Blizzard's own OnShow")
  T.eq(h.env.ZoneTextFrame.scripts.OnEvent, nil)
end)

---------------------------------------------------------------------------
-- Input handling and frame hygiene
---------------------------------------------------------------------------
T.test("Announcer never enables mouse or keyboard on any of its frames", function()
  local h = P.world(T)
  h:advance(0.5)
  local frame = P.announcerFrame(h)
  T.truthy(frame, "announcement frame exists")
  T.eq(frame.mouse, false, "EnableMouse(false) was called explicitly")
  local function check(object)
    T.truthy(object.mouse ~= true and object.keyboard ~= true and object.wheel ~= true, tostring(object.kind) .. " takes input")
    T.eq(object.scripts.OnMouseDown, nil); T.eq(object.scripts.OnClick, nil)
    for _, child in ipairs(object.children) do check(child) end
  end
  check(frame)
  T.truthy(frame.strata == "LOW" or frame.strata == "BACKGROUND" or frame.strata == "MEDIUM", "strata " .. tostring(frame.strata))
end)

T.test("no add-on frame other than the settings window takes keyboard focus", function()
  local h = P.world(T)
  h.ns.Options.Open(); h:advance(1)
  for _, object in ipairs(h.objects) do
    if object.owned then T.falsy(object.keyboard, "keyboard on " .. tostring(object.name or object.kind)) end
  end
end)

T.test("OnUpdate lifecycle: installed while animating, removed by the end of the timeline", function()
  local h = P.world(T, { noBoot = true })
  h:idle()
  h:boot()
  T.eq(h:onUpdateCount() <= 1, true, "at most the announcer driver")
  h:advance(0.5)
  T.eq(h:onUpdateCount(), 1, "driver active while the text is on screen")
  h:advance(30)
  h:idle()
  T.falsy(P.announcerFrame(h):IsShown(), "frame hidden after the timeline")
end)

T.test("OnUpdate is removed after Hide(true), Hide(false), replace, preview and disable", function()
  for _, action in ipairs({
    function(h) h.ns.Announcer.Hide(true) end,
    function(h) h.ns.Announcer.Hide(false); h:advance(5) end,
    function(h) h.ns.Set("cooldown", 0); h:visit("Westfall"); h:visit("Duskwood"); h:advance(40) end,
    function(h) h.ns.Preview(); h:advance(40) end,
    function(h) h.ns.SetMode("disabled") end,
  }) do
    local h = P.world(T)
    h:advance(0.5)
    action(h)
    h:advance(40)
    h:idle()
    T.eq(h.ns.Announcer.IsShowing(), false)
  end
end)

T.test("a hidden announcement never leaves the frame shown or an OnUpdate behind after combat start", function()
  local h = P.world(T)
  h:advance(1); h:emit("PLAYER_REGEN_DISABLED"); h:advance(10)
  h:idle()
  T.falsy(P.announcerFrame(h):IsShown())
end)

T.test("long idle with no events schedules nothing (no polling)", function()
  local h = P.world(T)
  h:advance(30)
  T.eq(#h.timers, 0)
  h:advance(3600, 1)
  T.eq(#h.timers, 0); h:idle()
end)

---------------------------------------------------------------------------
-- Event surface and leaks
---------------------------------------------------------------------------
T.test("registered events are exactly the contract set", function()
  local h = P.world(T)
  T.eq(h:registeredEvents(), { "ADDON_LOADED", "DISPLAY_SIZE_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD",
    "PLAYER_LOGIN", "PLAYER_REGEN_DISABLED", "UI_SCALE_CHANGED", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
    "ZONE_CHANGED_NEW_AREA" })
end)

T.test("only one add-on frame has an OnEvent script", function()
  local h = P.world(T)
  local count = 0
  for _, object in ipairs(h.objects) do if object.owned and object.scripts.OnEvent then count = count + 1 end end
  T.eq(count, 1)
end)

T.test("no global leaks after load, boot, a full session and the settings window", function()
  local h = P.world(T)
  h:visit("Westfall"); h:chat_command("/zoner status"); h:chat_command("/zoner help")
  h.ns.Options.Open(); h:advance(1); h:chat_command("/zoner preview"); h:advance(10)
  T.eq(h:leaks(), {}, "leaked globals")
  T.truthy(h.env.Zoner == h.ns, "debug handle is the addon table")
  T.truthy(h.env.SLASH_ZONER1 == "/zoner" and h.env.SLASH_ZONERZN1 == "/zn")
end)

T.test("the files write nothing to _G at load time except the whitelist", function()
  local h = P.world(T, { noBoot = true })
  local written = {}
  for key in pairs(h.globalWrites) do written[#written + 1] = key end
  table.sort(written)
  T.eq(written, { "SLASH_ZONER1", "SLASH_ZONERZN1", "Zoner" })
end)

T.test("global reads of nonexistent globals are limited to the guarded optional ones", function()
  local h = P.world(T)
  h:visit("Westfall"); h.ns.Options.Open(); h:advance(1); h:chat_command("/zoner status")
  local seen = {}
  for key in pairs(h.nilReads) do seen[#seen + 1] = key end
  table.sort(seen)
  local allowed = { ZonerDB = true, ZonerCharDB = true }
  for _, key in ipairs(seen) do T.truthy(allowed[key], "unexpected read of undefined global " .. key) end
end)

---------------------------------------------------------------------------
-- Errors and screen events
---------------------------------------------------------------------------
T.test("UI_SCALE_CHANGED and DISPLAY_SIZE_CHANGED relayout a live announcement without error", function()
  local h = P.world(T)
  h:advance(1)
  local frame = P.announcerFrame(h)
  local before = { frame:GetPoint(1) }
  h:setScreen(2560, 1440, 0.64)
  h:emit("UI_SCALE_CHANGED"); h:emit("DISPLAY_SIZE_CHANGED"); h:advance(0.1)
  local after = { frame:GetPoint(1) }
  T.truthy(after[5] ~= before[5], "vertical offset recomputed for the new screen")
end)

T.test("a failing settings listener reaches the error handler but does not break Set", function()
  local h = P.world(T)
  h.ns.RegisterCallback("SETTING_CHANGED", function() error("listener broke") end)
  T.truthy(h.ns.Set("scale", 1.3))
  T.eq(h.ns.Get("scale"), 1.3)
  T.eq(#h.luaErrors, 1)
  h.luaErrors = {} -- the failure was the point of this test; the runner must not flag it again
end)

T.test("garbage arguments to the public API never raise", function()
  local h = P.world(T)
  for _, value in ipairs({ "x", 0 / 0, math.huge, -math.huge, {}, false, h:secret("number") }) do
    h.ns.Set("scale", value); h.ns.Set("mode", value); h.ns.Set("subzones", value); h.ns.Set(value, 1)
  end
  T.eq(h.ns.Announcer.Show({}), false)
  T.eq(h.ns.Announcer.Show({ kind = "zone", zone = h.ns.L["x"] }), true)
  h.ns.Announcer.Hide(); h.ns.Announcer.Relayout()
  h:advance(40); h:idle()
end)

T.finish("s50 hooks, input, hygiene")
