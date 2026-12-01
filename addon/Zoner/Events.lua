local ADDON, ns = ...
local L = ns.L

-- Orchestration: zone events -> Zone -> Rules -> Announcer. The only file with an
-- event frame. No OnUpdate and no polling: a short C_Timer.After debounce is the
-- only timing mechanism (RESEARCH-API 2 gives no event-order guarantees).
local Events = {}
ns.Events = Events

-- Trailing-edge wait before reading the zone. A product tunable, not an engine
-- settling time: zone events often arrive in bursts and the text can lag them.
local DEBOUNCE_SECONDS = 0.2
local RETRY_SECONDS = 0.2

-- Settings whose change must re-apply layout to an announcement already on screen.
local LAYOUT_KEYS = { scale = true, textSize = true, posX = true, posY = true, opacity = true }

local generation = 0        -- bumped to cancel every pending evaluation
local ready = false         -- true once ADDON_LOADED ran and saved data is usable
local welcomePending = false
local reloadPending = false -- the first settled zone after /reload is recorded silently
local settledZone           -- zone text and subzone text last evaluated
local settledSubzone
local lastDecision

ns.nativeHook = "unavailable"

-- Calls an optional client function; nil when missing or when it errors.
local function try(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  local ok, a, b = pcall(fn, ...)
  if ok then
    return a, b
  end
  return nil
end

local function flag(value)
  return value == true and not ns.IsSecret(value)
end

-- Read at display time, never cached: combat and instance state can change in
-- the 0.2 s between the event and the decision.
local function gatherEnv()
  local pvp = _G.C_PvP
  local _, instanceType = try(_G.IsInInstance)
  if type(instanceType) ~= "string" or ns.IsSecret(instanceType) then
    instanceType = nil
  end
  local isBattleground = flag(try(pvp and pvp.IsBattleground)) or instanceType == "pvp"
  local isArena = flag(try(pvp and pvp.IsArena)) or instanceType == "arena"
  return {
    inCombat = flag(try(_G.InCombatLockdown)) or flag(try(_G.UnitAffectingCombat, "player")),
    instanceType = instanceType,
    isBattleground = isBattleground,
    isArena = isArena,
  }
end

local function record(kind, reason, show, zone)
  -- "subzones-off" fires on every subzone step while the option is off; keeping it
  -- would bury the reason /zoner status exists to report.
  if reason == "subzones-off" then
    return
  end
  lastDecision = { kind = kind, reason = reason, show = show, zone = zone }
end

-- ns.Events.GetLastDecision() -> { kind, reason, show, zone } | nil  (a copy)
function Events.GetLastDecision()
  if not lastDecision then
    return nil
  end
  return {
    kind = lastDecision.kind,
    reason = lastDecision.reason,
    show = lastDecision.show,
    zone = lastDecision.zone,
  }
end

-- RESEARCH-API 1: unregistering the native frame's events or relying on
-- SetAlpha(0) are both unsafe, so Blizzard's own zone text is hidden from
-- HookScript(OnShow) hooks that check plain flags (installNativeHook, below).
-- Nothing is unregistered, so turning the option off (or disabling Zoner)
-- restores it without a reload.
local function nativeHidingOn()
  return ns.nativeHook == "ok" and ns.Get("hideNativeZoneText") and ns.Get("mode") ~= "disabled"
end

-- Hides the native subzone banner if it is on screen. Blizzard's Show() on an
-- already-visible frame fires no OnShow, so the subzone hook alone cannot catch
-- a banner that an earlier same-zone step left visible. Protected like the hooks.
local function hideNativeSubzoneBanner()
  pcall(function()
    local subzoneFrame = _G.SubZoneTextFrame
    if subzoneFrame and subzoneFrame:IsShown() then
      subzoneFrame:Hide()
    end
  end)
end

local function present(info, kind)
  local announcer = ns.Announcer
  local settings = ns.GetSettings()
  local state = ns.state
  state.now = GetTime()
  -- Whatever is still waiting behind the dip belongs to an older settled zone
  -- than this evaluation, whether or not this one is shown.
  if announcer and announcer.DropQueued then
    announcer.DropQueued(info.zone)
  end
  local show, reason = ns.Rules.Decide(settings, info, kind, state, gatherEnv())
  record(kind, reason, show, info.zone)
  if not show or not (announcer and announcer.Show) then
    return
  end
  if kind == "zone" and nativeHidingOn() then
    hideNativeSubzoneBanner()
  end
  local payload = ns.MakePayload(info, kind, false)
  -- The visit is recorded when the announcement starts, not when it is handed
  -- over: a payload queued behind a dip and dropped before it starts (disable,
  -- loading screen, combat) must not burn the first visit. With the Announcer
  -- idle this runs inside Show, as it did before.
  payload.onStart = function()
    state.now = GetTime()
    ns.Rules.Commit(settings, info, kind, state)
    ns.TrimVisited(ns.Rules.Key(info, kind))
  end
  announcer.Show(payload)
end

-- One settled evaluation. Identity is the zone TEXT (like Blizzard's own banner):
-- a different zone text is a zone entry, the same zone with a different non-empty
-- subzone is a subzone entry, anything else is nothing. The event name never decides.
local function evaluate(gen, isRetry)
  if gen ~= generation then
    return
  end
  local info = ns.Zone.Get()
  if not info then
    if isRetry then
      -- The single retry found no zone text either: the reload's silent first
      -- evaluation will never happen, so do not let the stale flag swallow
      -- whatever zone is settled next.
      reloadPending = false
      return
    end
    C_Timer.After(RETRY_SECONDS, function() evaluate(gen, true) end)
    return
  end

  local kind
  if info.zone ~= settledZone then
    kind = "zone"
  elseif info.subzone ~= "" and info.subzone ~= settledSubzone then
    kind = "subzone"
  end
  settledZone, settledSubzone = info.zone, info.subzone

  if reloadPending then
    reloadPending = false
    return
  end
  if kind then
    present(info, kind)
  end
end

local function schedule()
  generation = generation + 1
  local gen = generation
  C_Timer.After(DEBOUNCE_SECONDS, function() evaluate(gen, false) end)
end

---------------------------------------------------------------------------
-- Blizzard's own zone text
---------------------------------------------------------------------------

-- Policy: the zone name banner always goes (Zoner replaces it). The subzone
-- banner goes only when Zoner shows something beside it; otherwise it is the
-- only place the player reads the subzone and stays.

-- True when the subzone banner now being shown should be hidden: Zoner
-- announces subzones itself, or this is a zone entry (the zone text differs from
-- the last settled one), where the native subzone line would sit beside
-- Zoner's card. Same-zone subzone changes with `subzones` off keep the
-- native line. Blizzard reads GetZoneText at the same event, so it is valid here.
function Events.ShouldHideSubzoneBanner()
  if not nativeHidingOn() then
    return false
  end
  if ns.Get("subzones") then
    return true
  end
  local zoneText = try(_G.GetZoneText)
  if type(zoneText) ~= "string" or ns.IsSecret(zoneText) or zoneText == "" then
    return false
  end
  return zoneText ~= settledZone
end

local function installNativeHook()
  -- Protected like the install: a Hide failure must never surface as a Lua
  -- error on the native banner's OnShow.
  local function hideZoneBanner(frame)
    if nativeHidingOn() then
      pcall(frame.Hide, frame)
      -- A zone entry shows this frame first (ZoneText_OnEvent), so a subzone
      -- banner an earlier same-zone step left visible is cleared now. Blizzard's
      -- following Show() is then a hidden-to-shown transition and the subzone
      -- hook below decides.
      if Events.ShouldHideSubzoneBanner() then
        hideNativeSubzoneBanner()
      end
    end
  end
  local function hideSubzoneBanner(frame)
    if Events.ShouldHideSubzoneBanner() then
      pcall(frame.Hide, frame)
    end
  end
  -- Both hooks or neither: the status is set last, and nativeHidingOn() reads
  -- it, so a half-installed pair stays inert and the status describes reality.
  local ok = pcall(function()
    local zoneFrame, subzoneFrame = _G.ZoneTextFrame, _G.SubZoneTextFrame
    if not (zoneFrame and subzoneFrame) then
      error("native zone text frames missing")
    end
    zoneFrame:HookScript("OnShow", hideZoneBanner)
    subzoneFrame:HookScript("OnShow", hideSubzoneBanner)
  end)
  ns.nativeHook = ok and "ok" or "unavailable"
end

---------------------------------------------------------------------------
-- Settings launcher (Options > AddOns). Optional: the add-on works without it.
---------------------------------------------------------------------------

local function openSettings()
  if ns.Options and ns.Options.Open then
    -- Close the game's panel first or the custom window opens behind it. Close,
    -- not HideUIPanel: only Close asks about unapplied changes (Blizzard's own path).
    local panel = _G.SettingsPanel
    if panel and not flag(try(_G.InCombatLockdown)) then
      pcall(panel.Close, panel)
    end
    ns.Options.Open()
  else
    ns.Print(L["The settings window is not available."])
  end
end

local function registerSettingsLauncher()
  pcall(function()
    local settingsApi = _G.Settings
    if not (settingsApi and settingsApi.RegisterCanvasLayoutCategory and settingsApi.RegisterAddOnCategory) then
      return
    end
    local canvas = CreateFrame("Frame")
    local title = canvas:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(L["Zoner settings"])
    local button = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
    button:SetSize(200, 26)
    button:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -16)
    button:SetText(L["Open Zoner settings"])
    button:SetScript("OnClick", openSettings)
    local category = settingsApi.RegisterCanvasLayoutCategory(canvas, "Zoner")
    settingsApi.RegisterAddOnCategory(category)
  end)
end

---------------------------------------------------------------------------
-- Event handlers
---------------------------------------------------------------------------

local handlers = {}

function handlers.ADDON_LOADED(name)
  if name ~= ADDON or ready then
    return
  end
  welcomePending = ns.InitSavedVariables()
  ready = true
  -- Blizzard's banner frames exist by now (they load with the base UI), so the
  -- hook is in place before the first zone event can show them.
  installNativeHook()
end

function handlers.PLAYER_LOGIN()
  if not ready then
    return
  end
  registerSettingsLauncher()
  -- Printed here rather than in ADDON_LOADED: the chat frame is not reliably
  -- ready that early.
  if welcomePending then
    welcomePending = false
    ns.Print(L["Welcome aboard. /zoner opens settings, /zoner preview shows what you will see."])
  end
end

function handlers.PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)
  if not ready then
    return
  end
  -- Assigned, not only set, so every world entry starts from its own state. The
  -- flag is consumed by the first settled evaluation, or cleared by evaluate when
  -- the retry finds no zone text at all.
  reloadPending = isReloadingUi == true
  schedule()
end

function handlers.PLAYER_LEAVING_WORLD()
  generation = generation + 1
  -- OnUpdate does not run during a loading screen: a card still on screen would
  -- freeze and resume, stale, after the new world appears.
  local announcer = ns.Announcer
  if announcer and announcer.Hide then
    announcer.Hide(true)
  end
end

local function onZoneEvent()
  if ready then
    schedule()
  end
end
handlers.ZONE_CHANGED_NEW_AREA = onZoneEvent
handlers.ZONE_CHANGED = onZoneEvent
handlers.ZONE_CHANGED_INDOORS = onZoneEvent

function handlers.PLAYER_REGEN_DISABLED()
  local announcer = ns.Announcer
  if ready and ns.Get("suppressCombat") and announcer and announcer.Hide then
    announcer.Hide(false)
  end
end

local function relayout()
  local announcer = ns.Announcer
  if announcer and announcer.Relayout then
    announcer.Relayout()
  end
end

-- A new UI scale or resolution also changes how many UI units one physical
-- pixel is, which the settings window's hairline borders are snapped to.
local function relayoutScreen()
  relayout()
  if ns.Options and ns.Options.Resnap then
    ns.Options.Resnap()
  end
end
handlers.UI_SCALE_CHANGED = relayoutScreen
handlers.DISPLAY_SIZE_CHANGED = relayoutScreen

-- Test and diagnostic entry point; the frame's OnEvent script calls the same function.
function Events.OnEvent(event, ...)
  local handler = handlers[event]
  if handler then
    handler(...)
  end
end

ns.RegisterCallback("SETTING_CHANGED", function(key, value)
  if key == "mode" and value == "disabled" then
    -- No generation bump: a pending evaluation still has to run so settledZone
    -- stays honest, and Rules answers "disabled" for it. Clearing the screen is
    -- all that is needed now.
    local announcer = ns.Announcer
    if announcer and announcer.Hide then
      announcer.Hide(true)
    end
  elseif LAYOUT_KEYS[key] then
    relayout()
  end
end)

local frame = CreateFrame("Frame")
for event in pairs(handlers) do
  frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(_, event, ...)
  Events.OnEvent(event, ...)
end)
