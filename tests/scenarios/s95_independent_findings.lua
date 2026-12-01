-- Scenario: fix wave 5, the defects found by the independent (cross-vendor) probes in
-- an internal review record and an internal review record
-- AUTOMATED (harness-only). Run: luajit tests/scenarios/s95_independent_findings.lua
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")
local H = dofile("tests/harness/client.lua")

local BLIZZARD = "reference/wow-ui-source/Interface/AddOns/"

-- A client whose ZoneTextFrame and SubZoneTextFrame run Blizzard's own exported
-- ZoneText.lua and FadingFrame.lua, so what Blizzard does on a zone event
-- (which frame it shows first, Show() on an already-visible frame) is the real thing.
local function nativeWorld()
  local h = T.track(H.new())
  h.pvp = { "contested", false, nil } -- the model has no SetFormattedText for friendly/hostile labels
  local e = h.env
  for _, name in ipairs({ "ZoneTextString", "PVPInfoTextString", "SubZoneTextString", "PVPArenaTextString" }) do
    local onZoneFrame = name == "ZoneTextString" or name == "PVPInfoTextString"
    e[name] = (onZoneFrame and e.ZoneTextFrame or e.SubZoneTextFrame):CreateFontString(name, "ARTWORK")
  end
  e.EventToastManagerFrame = { IsCurrentlyToasting = function() return false end }
  for _, path in ipairs({
    BLIZZARD .. "Blizzard_FrameXMLUtil/FadingFrame.lua",
    BLIZZARD .. "Blizzard_FrameXML/Mainline/ZoneText.lua",
  }) do
    local chunk = assert(loadfile(path))
    setfenv(chunk, e)
    chunk()
  end
  e.ZoneText_OnLoad(e.ZoneTextFrame)
  e.SubZoneText_OnLoad(e.SubZoneTextFrame)
  e.ZoneTextFrame:SetScript("OnEvent", e.ZoneText_OnEvent)
  e.ZoneTextFrame:SetScript("OnUpdate", e.FadingFrame_OnUpdate)
  e.SubZoneTextFrame:SetScript("OnUpdate", e.FadingFrame_OnUpdate)
  h:load(); h:boot(true)
  return h
end

---------------------------------------------------------------------------
-- 1. A subzone banner that is already visible must not linger on a zone entry
---------------------------------------------------------------------------
T.test("native: a same-zone subzone step keeps Blizzard's banner, a later zone entry clears it (real ZoneText.lua)", function()
  local h = nativeWorld()
  local e = h.env
  h:visit("Elwynn Forest", "Goldshire", "ZONE_CHANGED")
  T.eq(e.SubZoneTextFrame:IsShown(), true, "subzones off: Blizzard's subzone line is the player's only one")

  h:setZone("Westfall", "Sentinel Hill")
  h:emit("ZONE_CHANGED_NEW_AREA")
  T.eq(e.ZoneTextFrame:IsShown(), false, "Blizzard's zone banner is Zoner's to replace")
  T.eq(e.SubZoneTextFrame:IsShown(), false, "the zone hook cleared the visible subzone banner before Blizzard's Show()")
  h:advance(0.3)
  T.eq(h.ns.Announcer.IsShowing(), true, "Zoner's card is up")
  T.eq(e.SubZoneTextFrame:IsShown(), false, "and Blizzard's subzone line is not beside it")

  h:advance(30)
  h:visit("Westfall", "Moonbrook", "ZONE_CHANGED")
  T.eq(e.SubZoneTextFrame:IsShown(), true, "settled in Westfall: the subzone step is Blizzard's again")
end)

T.test("native: Zoner disabled or the option off leaves a visible subzone banner alone on a zone entry", function()
  for _, setup in ipairs({
    function(h) h.ns.Set("hideNativeZoneText", false) end,
    function(h) h.ns.SetMode("disabled") end,
  }) do
    local h = nativeWorld()
    h:visit("Elwynn Forest", "Goldshire", "ZONE_CHANGED")
    setup(h)
    h:setZone("Westfall", "Sentinel Hill")
    h:emit("ZONE_CHANGED_NEW_AREA")
    h:advance(0.3)
    T.eq(h.env.SubZoneTextFrame:IsShown(), true)
    T.eq(h.env.ZoneTextFrame:IsShown(), true)
  end
end)

T.test("native: settling an approved zone entry hides a subzone banner still on screen (safety net)", function()
  local h = P.world(T)
  h.env.SubZoneTextFrame:Show()
  h:setZone("Westfall", "Sentinel Hill")
  h:emit("ZONE_CHANGED_NEW_AREA") -- Blizzard's own handler is not wired here: no OnShow runs
  T.eq(h.env.SubZoneTextFrame:IsShown(), true)
  h:advance(0.25)
  T.eq(h.ns.Announcer.IsShowing(), true)
  T.eq(h.env.SubZoneTextFrame:IsShown(), false)
end)

T.test("native: a zone entry Rules does not approve leaves a visible subzone banner to the hooks only", function()
  local h = P.world(T)
  h.ns.Set("frequency", "character")
  h:visit("Westfall"); h:advance(30)
  h:visit("Duskwood"); h:advance(30)
  h.env.SubZoneTextFrame:Show()
  h:setZone("Westfall", "Sentinel Hill")
  h:emit("ZONE_CHANGED_NEW_AREA")
  h:advance(0.25)
  T.eq(h.ns.Events.GetLastDecision().reason, "frequency-character")
  T.eq(h.env.SubZoneTextFrame:IsShown(), true, "nothing of Zoner's is beside it; the hooks decided at Blizzard's Show")
end)

---------------------------------------------------------------------------
-- 2. A first visit is recorded when the announcement starts, not when it is queued
---------------------------------------------------------------------------
local function queuedBehindDip()
  local h = P.world(T)
  h.ns.Set("cooldown", 0)
  local commits = 0
  local commit = h.ns.Rules.Commit
  h.ns.Rules.Commit = function(...) commits = commits + 1; return commit(...) end
  h:visit("Westfall") -- the login card is still playing: Westfall waits behind the dip
  T.eq(h.ns.Announcer.Inspect().parts.name.obj:GetText(), "Elwynn Forest", "still the first card")
  T.eq(h.ns.state.charVisited["n:Westfall"], nil, "queued, not yet shown, not yet visited")
  return h, function() return commits end
end

local function westfallLeftNoTrace(h)
  T.eq(h.ns.state.charVisited["n:Westfall"], nil, "never shown: not visited")
  T.eq(h.ns.state.session["n:Westfall"], nil)
  T.eq(h.ns.state.lastShown["n:Westfall"], nil, "and no cooldown")
end

local function westfallAnnouncedOnReturn(h)
  h:advance(30)
  h:visit("Duskwood"); h:advance(30)
  h:visit("Westfall")
  T.eq(h.ns.Events.GetLastDecision().reason, "ok")
  T.truthy(P.hasText(h, "Westfall"), "the first visit still gets its announcement")
  T.eq(h.ns.state.charVisited["n:Westfall"], true)
end

T.test("onStart: disabling during the dip commits nothing, and the zone is announced on return", function()
  local h = queuedBehindDip()
  h.ns.SetMode("disabled")
  h:advance(1)
  westfallLeftNoTrace(h)
  h.ns.SetMode("cinematic")
  westfallAnnouncedOnReturn(h)
end)

T.test("onStart: Hide(true) during the dip commits nothing", function()
  local h = queuedBehindDip()
  h.ns.Announcer.Hide(true)
  h:advance(1)
  westfallLeftNoTrace(h)
  westfallAnnouncedOnReturn(h)
end)

T.test("onStart: leaving the world during the dip commits nothing", function()
  local h = queuedBehindDip()
  h:emit("PLAYER_LEAVING_WORLD")
  h:advance(1)
  westfallLeftNoTrace(h)
  westfallAnnouncedOnReturn(h)
end)

T.test("onStart: starting combat during the dip commits nothing", function()
  local h = queuedBehindDip()
  h:emit("PLAYER_REGEN_DISABLED")
  h:advance(1)
  westfallLeftNoTrace(h)
  westfallAnnouncedOnReturn(h)
end)

T.test("onStart: a payload replaced during the dip never commits; only the last one does", function()
  local h, commits = queuedBehindDip()
  local before = commits()
  h:visit("Duskwood")
  T.eq(h.ns.state.charVisited["n:Westfall"], nil)
  h:advance(1)
  T.eq(h.ns.state.charVisited["n:Westfall"], nil, "replaced while queued")
  T.eq(h.ns.state.charVisited["n:Duskwood"], true)
  T.eq(commits() - before, 1)
end)

T.test("onStart: a normal replacement commits exactly once, when it starts", function()
  local h, commits = queuedBehindDip()
  local before = commits()
  local queuedAt = h.now
  h:advance(0.3)
  T.eq(P.hasText(h, "Westfall"), true)
  T.eq(h.ns.state.charVisited["n:Westfall"], true)
  T.truthy(h.ns.state.lastShown["n:Westfall"] > queuedAt, "the cooldown clock starts with the card, not at the decision")
  h:advance(30)
  T.eq(commits() - before, 1)
end)

T.test("onStart: with the Announcer idle the visit is recorded as the card starts", function()
  local h = P.world(T)
  h:advance(30)
  h:visit("Westfall")
  T.eq(h.ns.state.charVisited["n:Westfall"], true)
  T.eq(P.hasText(h, "Westfall"), true)
end)

---------------------------------------------------------------------------
-- 3. A live preview must not outlive Disable
---------------------------------------------------------------------------
local function modeRow(h)
  for _, row in ipairs(h.ns.Options.Inspect().rows) do
    if row.key == "mode" then return row end
  end
end

local function clickMode(h)
  local row = modeRow(h)
  row.control.scripts.OnClick(row.control, "LeftButton")
end

T.test("preview: cycling the mode to Disabled cancels the pending live preview", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  clickMode(h) -- cinematic -> minimal: queues a preview
  clickMode(h) -- minimal -> disabled
  T.eq(h.ns.Get("mode"), "disabled")
  T.eq(h.ns.Announcer.IsShowing(), false)
  h:advance(0.6)
  T.eq(h.ns.Announcer.IsShowing(), false, "the stale preview timer did nothing")
end)

T.test("preview: /zoner toggle with the window open cancels the pending live preview", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  clickMode(h) -- cinematic -> minimal: queues a preview
  h:chat_command("/zoner toggle")
  T.eq(h.ns.Get("mode"), "disabled")
  h:advance(0.6)
  T.eq(h.ns.Announcer.IsShowing(), false)
end)

T.test("preview: a timer that fires after the mode became disabled does nothing", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  clickMode(h)
  h.ns.db.settings.mode = "disabled" -- no SETTING_CHANGED: only the timer's own check can stop it
  h:advance(0.6)
  T.eq(h.ns.Announcer.IsShowing(), false)
end)

T.test("preview: the explicit preview still works while disabled", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.SetMode("disabled")
  h:chat_command("/zoner preview")
  T.eq(h.ns.Announcer.IsShowing(), true)
  h:advance(30)
  h.ns.Options.Open()
  local parts = h.ns.Options.Inspect()
  parts.preview.scripts.OnClick(parts.preview, "LeftButton")
  T.eq(h.ns.Announcer.IsShowing(), true)
end)

T.test("preview: changing a look setting while enabled still previews once", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  clickMode(h)
  T.eq(h.ns.Announcer.IsShowing(), false)
  h:advance(0.6)
  T.eq(h.ns.Announcer.IsShowing(), true)
end)

---------------------------------------------------------------------------
-- 4. The settings window gradient has a white base to tint
---------------------------------------------------------------------------
T.test("gradient: the window wash has a solid colour texture set before SetGradient", function()
  local h = P.world(T)
  h.ns.Options.Open()
  local gradients = 0
  for _, object in ipairs(h.objects) do
    if object.gradient then
      gradients = gradients + 1
      T.eq(object.gradient.onSolidBase, true)
    end
  end
  T.truthy(gradients >= 1, "the window paints at least one gradient")
end)

T.test("gradient: the harness records a gradient set on a texture without a base", function()
  local h = H.new()
  local bare = h.env.CreateFrame("Frame"):CreateTexture()
  bare:SetGradient("VERTICAL", h.env.CreateColor(0, 0, 0, 1), h.env.CreateColor(1, 1, 1, 1))
  T.eq(bare.gradient.onSolidBase, false)
  bare:SetColorTexture(1, 1, 1, 1)
  bare:SetGradient("VERTICAL", h.env.CreateColor(0, 0, 0, 1), h.env.CreateColor(1, 1, 1, 1))
  T.eq(bare.gradient.onSolidBase, true)
end)

---------------------------------------------------------------------------
-- 5. The harness rejects what the client rejects: unknown anchor points
---------------------------------------------------------------------------
T.test("harness: SetPoint accepts the nine anchor points and rejects anything else", function()
  local h = H.new()
  local frame = h.env.CreateFrame("Frame")
  for _, point in ipairs({ "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }) do
    frame:SetPoint(point, h.env.UIParent, point, 1, 2)
    frame:SetPoint(point)
  end
  T.raises(function() frame:SetPoint("NOT_AN_ANCHOR") end)
  T.raises(function() frame:SetPoint("center") end)
  T.raises(function() frame:SetPoint("ALL") end)
  T.raises(function() frame:SetPoint(nil) end)
  T.raises(function() frame:SetPoint("CENTER", h.env.UIParent, "NOT_AN_ANCHOR", 0, 0) end)
  T.raises(function() frame:SetPoint("CENTER", h.env.UIParent, "MIDDLE") end)
end)

T.test("harness: SetAllPoints still works", function()
  local h = H.new()
  local frame = h.env.CreateFrame("Frame")
  frame:SetAllPoints(h.env.UIParent)
  T.eq(frame:GetNumPoints(), 1)
end)

T.finish("s95 independent findings (fix wave 5)")
