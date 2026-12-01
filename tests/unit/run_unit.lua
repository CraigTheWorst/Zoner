-- Zoner core self-tests. Run from the project root:  luajit tests/unit/run_unit.lua
-- AUTOMATED evidence only: a mock client, not the real game. Each add-on file is
-- loaded into its own fake global environment, so a leaked global shows up as a
-- new key in that environment.

local ROOT = "addon/Zoner/"
local ALL_FILES = { "Locale", "Core", "Zone", "Rules", "Events", "Slash" }
local PREFIX = "|cffF0C966Zoner|r "

local passed, failed = 0, 0

local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
    print("PASS  " .. name)
  else
    failed = failed + 1
    print("FAIL  " .. name .. "\n      " .. tostring(err))
  end
end

local function show(value)
  if type(value) ~= "table" then
    return tostring(value)
  end
  local parts = {}
  for k, v in pairs(value) do
    parts[#parts + 1] = tostring(k) .. "=" .. show(v)
  end
  table.sort(parts)
  return "{" .. table.concat(parts, ",") .. "}"
end

local function eq(actual, expected, label)
  if show(actual) ~= show(expected) then
    error((label or "values differ") .. ": expected " .. show(expected) .. ", got " .. show(actual), 2)
  end
end

local function truthy(value, label)
  if not value then
    error((label or "expected a truthy value") .. ", got " .. show(value), 2)
  end
end

---------------------------------------------------------------------------
-- Mock client
---------------------------------------------------------------------------

local function newFrame()
  local frame = { events = {}, scripts = {}, hooks = {}, hides = 0 }
  function frame:RegisterEvent(event) self.events[event] = true end
  function frame:SetScript(name, fn) self.scripts[name] = fn end
  function frame:HookScript(name, fn) self.hooks[name] = fn end
  function frame:Hide() self.hides = self.hides + 1 end
  -- every other widget method is a no-op that returns the frame (chaining)
  return setmetatable(frame, { __index = function() return function(self) return self end end })
end

-- Builds a fake global environment with a controllable world, loads the add-on
-- files into it and gives tests handles to drive and inspect everything.
local function boot(files, preset, addonName)
  addonName = addonName or "Zoner"
  local w = { printed = {}, timers = {}, frames = {}, shown = {}, hidden = {}, relayouts = 0, time = 100 }
  w.zone = {
    zone = "Elwynn Forest", sub = "Goldshire", pvp = { "friendly", false, "Alliance" },
    level = 10, map = 37, levels = { 1, 10, 0, 0 }, combat = false,
    instance = { false, "none" }, bg = false, arena = false,
  }
  local env = setmetatable({}, { __index = _G })
  env._G = env
  w.env = env
  env.print = function(message) w.printed[#w.printed + 1] = message end
  env.SlashCmdList = {}
  env.GetTime = function() return w.time end
  env.C_Timer = { After = function(seconds, fn) w.timers[#w.timers + 1] = { seconds = seconds, fn = fn } end }
  env.CreateFrame = function()
    local frame = newFrame()
    w.frames[#w.frames + 1] = frame
    return frame
  end
  env.GetZoneText = function() return w.zone.zone end
  env.GetSubZoneText = function() return w.zone.sub end
  env.UnitLevel = function() return w.zone.level end
  env.InCombatLockdown = function() return w.zone.combat end
  env.UnitAffectingCombat = function() return false end
  env.IsInInstance = function() return unpack(w.zone.instance) end
  env.C_PvP = {
    GetZonePVPInfo = function() return unpack(w.zone.pvp or {}) end,
    IsBattleground = function() return w.zone.bg end,
    IsArena = function() return w.zone.arena end,
  }
  env.C_Map = {
    GetBestMapForUnit = function() return w.zone.map end,
    GetMapLevels = function() return unpack(w.zone.levels or {}) end,
  }
  env.ZoneTextFrame = newFrame()
  env.SubZoneTextFrame = newFrame()
  for key, value in pairs(preset or {}) do
    env[key] = value
  end

  local baseline = {}
  for key in pairs(env) do baseline[key] = true end

  w.baseline = baseline
  w.ns = {}
  for _, name in ipairs(files or ALL_FILES) do
    local chunk = assert(loadfile(ROOT .. name .. ".lua"))
    setfenv(chunk, env)
    chunk(addonName, w.ns)
  end

  w.leaked = {}
  for key in pairs(env) do
    if not baseline[key] then w.leaked[#w.leaked + 1] = key end
  end
  table.sort(w.leaked)

  function w.lines()
    local lines = {}
    for index, line in ipairs(w.printed) do
      assert(line:sub(1, #PREFIX) == PREFIX, "chat line without the Zoner prefix: " .. line)
      lines[index] = line:sub(#PREFIX + 1)
    end
    return lines
  end
  function w.flush() -- run the timers that exist right now, not ones they create
    local batch = w.timers
    w.timers = {}
    for _, timer in ipairs(batch) do timer.fn() end
    return #batch
  end
  function w.announcer()
    w.ns.Announcer = {
      -- An idle Announcer starts every payload at once.
      Show = function(payload)
        w.shown[#w.shown + 1] = payload
        if payload.onStart then payload.onStart() end
      end,
      Hide = function(instant) w.hidden[#w.hidden + 1] = instant end,
      Relayout = function() w.relayouts = w.relayouts + 1 end,
    }
  end
  function w.start() -- what the client does before the first world entry
    w.ns.Events.OnEvent("ADDON_LOADED", addonName)
    w.ns.Events.OnEvent("PLAYER_LOGIN")
  end
  function w.zoneEvent(event) w.ns.Events.OnEvent(event or "ZONE_CHANGED_NEW_AREA") end
  function w.enter(zone, sub, time)
    w.zone.zone, w.zone.sub = zone, sub or ""
    if time then w.time = time end
    w.zoneEvent()
    w.flush()
  end
  return w
end

local function settingsCopy(overrides)
  local w = boot({ "Locale", "Core" })
  local copy = {}
  for key, value in pairs(w.ns.defaults) do copy[key] = value end
  for key, value in pairs(overrides or {}) do copy[key] = value end
  return copy
end

---------------------------------------------------------------------------
-- Schema, validation, saved variables
---------------------------------------------------------------------------

test("schema defaults match CONTRACT", function()
  local ns = boot({ "Locale", "Core" }).ns
  eq(#ns.settingKeys, 24, "setting count")
  local expected = {
    mode = "cinematic", lastActiveMode = "cinematic", frequency = "always", cooldown = 30,
    duration = 3.5, fadeIn = 0.8, fadeOut = 1.2, scale = 1.0, textSize = 1.0, posX = 0, posY = 22,
    opacity = 1.0, showTerritory = true, showLevels = true, showDecor = true, showEmblem = true,
    showDanger = true, subzones = false, suppressCombat = true, suppressRaid = true,
    suppressDungeon = false, suppressBattleground = true, suppressArena = true, hideNativeZoneText = true,
  }
  eq(ns.defaults, expected, "defaults")
  eq(ns.Get("posY"), 22, "Get before init returns the default")
end)

test("schema ranges match CONTRACT", function()
  local ns = boot({ "Locale", "Core" }).ns
  local ranges = {
    cooldown = { 0, 120, 5 }, duration = { 1.5, 8, 0.5 }, fadeIn = { 0.2, 2.0, 0.1 },
    fadeOut = { 0.3, 3.0, 0.1 }, scale = { 0.5, 2.0, 0.05 }, textSize = { 0.7, 1.5, 0.05 },
    posX = { -40, 40, 1 }, posY = { -45, 45, 1 }, opacity = { 0.2, 1.0, 0.05 },
  }
  for key, range in pairs(ranges) do
    local spec = ns.schema[key]
    eq({ spec.min, spec.max, spec.step }, range, key)
  end
  eq(ns.schema.mode.values, { "cinematic", "minimal", "disabled" })
  eq(ns.schema.lastActiveMode.values, { "cinematic", "minimal" })
  eq(ns.schema.frequency.values, { "always", "session", "character" })
end)

test("Validate clamps, rejects and never throws", function()
  local ns = boot({ "Locale", "Core" }).ns
  eq({ ns.Validate("cooldown", 500) }, { true, 120 })
  eq({ ns.Validate("cooldown", -5) }, { true, 0 })
  eq({ ns.Validate("scale", 0) }, { true, 0.5 })
  eq({ ns.Validate("scale", math.huge) }, { true, 2.0 })
  eq({ ns.Validate("scale", -math.huge) }, { true, 0.5 })
  eq({ ns.Validate("posX", 12.5) }, { true, 12.5 })
  eq({ ns.Validate("scale", 0 / 0) }, { false, 1.0 }, "NaN")
  eq({ ns.Validate("scale", "big") }, { false, 1.0 })
  eq({ ns.Validate("scale", nil) }, { false, 1.0 })
  eq({ ns.Validate("mode", "bogus") }, { false, "cinematic" })
  eq({ ns.Validate("mode", 3) }, { false, "cinematic" })
  eq({ ns.Validate("lastActiveMode", "disabled") }, { false, "cinematic" })
  eq({ ns.Validate("frequency", "character") }, { true, "character" })
  eq({ ns.Validate("subzones", "true") }, { false, false })
  eq({ ns.Validate("subzones", 1) }, { false, false })
  eq({ ns.Validate("subzones", true) }, { true, true })
  eq({ ns.Validate("nonsense", 1) }, { false, nil })
end)

test("Validate rejects secret values", function()
  local ns = boot({ "Locale", "Core" }, { issecretvalue = function(v) return v == "SECRET" end }).ns
  eq({ ns.Validate("mode", "SECRET") }, { false, "cinematic" })
end)

test("init: fresh install creates defaults and reports first run", function()
  local w = boot({ "Locale", "Core", "Rules" })
  eq(w.ns.InitSavedVariables(), true, "created")
  eq(w.env.ZonerDB.schema, 1)
  eq(w.env.ZonerDB.settings, w.ns.defaults)
  eq(w.env.ZonerCharDB, { schema = 1, visited = {} })
  eq(w.ns.InitSavedVariables(), false, "second init is not a first run")
end)

test("init: corrupt ZonerDB is repaired field by field", function()
  local w = boot({ "Locale", "Core", "Rules" }, {
    ZonerDB = {
      schema = 99, junk = true,
      settings = { mode = "bogus", cooldown = 1e9, scale = "big", unknown = 1, subzones = "yes", posY = -100, frequency = "session" },
    },
  })
  eq(w.ns.InitSavedVariables(), false)
  local s = w.env.ZonerDB.settings
  eq(s.mode, "cinematic"); eq(s.cooldown, 120); eq(s.scale, 1.0); eq(s.subzones, false)
  eq(s.posY, -45); eq(s.frequency, "session"); eq(s.unknown, nil)
  eq(w.env.ZonerDB.junk, nil, "unknown top-level key dropped")
  eq(w.env.ZonerDB.schema, 1)
end)

test("init: non-table saved variables are replaced", function()
  local w = boot({ "Locale", "Core", "Rules" }, { ZonerDB = "garbage", ZonerCharDB = 42 })
  eq(w.ns.InitSavedVariables(), true)
  eq(type(w.env.ZonerDB.settings), "table")
  eq(w.env.ZonerCharDB.visited, {})
end)

test("init: visited is rebuilt when corrupt and junk entries are dropped", function()
  local w = boot({ "Locale", "Core", "Rules" }, { ZonerCharDB = { visited = "nope" } })
  w.ns.InitSavedVariables()
  eq(w.env.ZonerCharDB.visited, {})
  local w2 = boot({ "Locale", "Core", "Rules" }, {
    ZonerCharDB = { visited = { ["n:Elwynn Forest"] = true, [5] = true, [""] = true, ["n:Bad"] = "x", ["n:False"] = false } },
  })
  w2.ns.InitSavedVariables()
  eq(w2.env.ZonerCharDB.visited, { ["n:Elwynn Forest"] = true })
  truthy(w2.ns.state.charVisited == w2.env.ZonerCharDB.visited, "state shares the saved table")
end)

test("init: visited growth is bounded on load and by TrimVisited", function()
  local big = {}
  for i = 1, 2500 do big["n:Zone" .. i] = true end
  local w = boot({ "Locale", "Core", "Rules" }, { ZonerCharDB = { visited = big } })
  w.ns.InitSavedVariables()
  local count = 0
  for _ in pairs(w.env.ZonerCharDB.visited) do count = count + 1 end
  eq(count, 2000, "capped at load")
  local visited = w.ns.state.charVisited
  visited["n:Fresh"] = true
  eq(w.ns.TrimVisited("n:Fresh"), 1, "one entry evicted")
  eq(visited["n:Fresh"], true, "the just-committed key survives")
  eq(w.ns.TrimVisited("n:Fresh"), 0, "already at the cap")
end)

test("init: lastActiveMode follows a non-disabled mode", function()
  local w = boot({ "Locale", "Core", "Rules" }, { ZonerDB = { settings = { mode = "minimal", lastActiveMode = "cinematic" } } })
  w.ns.InitSavedVariables()
  eq(w.env.ZonerDB.settings.lastActiveMode, "minimal")
  local w2 = boot({ "Locale", "Core", "Rules" }, { ZonerDB = { settings = { mode = "disabled", lastActiveMode = "minimal" } } })
  w2.ns.InitSavedVariables()
  eq(w2.env.ZonerDB.settings.mode, "disabled")
  eq(w2.env.ZonerDB.settings.lastActiveMode, "minimal")
end)

test("Set/Get validate, clamp and fire callbacks only on change", function()
  local w = boot({ "Locale", "Core", "Rules" })
  local ns = w.ns
  eq({ ns.Set("cooldown", 10) }, { false, "not ready" })
  ns.InitSavedVariables()
  local events = {}
  ns.RegisterCallback("SETTING_CHANGED", function(key, value) events[#events + 1] = key .. "=" .. tostring(value) end)
  eq({ ns.Set("cooldown", 500) }, { true })
  eq(ns.Get("cooldown"), 120)
  eq({ ns.Set("mode", "bogus") }, { false, "invalid value" })
  eq({ ns.Set("nonsense", 1) }, { false, "unknown setting" })
  ns.Set("cooldown", 120)
  eq(events, { "cooldown=120" }, "unchanged value fires nothing")
end)

test("a failing callback goes to the error handler and does not block others", function()
  local reported = {}
  local w = boot({ "Locale", "Core", "Rules" }, { geterrorhandler = function() return function(err) reported[#reported + 1] = err end end })
  w.ns.InitSavedVariables()
  local reached = false
  w.ns.RegisterCallback("SETTING_CHANGED", function() error("boom") end)
  w.ns.RegisterCallback("SETTING_CHANGED", function() reached = true end)
  w.ns.Set("duration", 5)
  truthy(reached, "second callback ran")
  eq(#reported, 1)
  eq(w.ns.Get("duration"), 5, "value was saved")
end)

test("SetMode keeps lastActiveMode; ToggleEnabled round-trips", function()
  local w = boot({ "Locale", "Core", "Rules" })
  local ns = w.ns
  ns.InitSavedVariables()
  ns.SetMode("minimal")
  eq(ns.Get("lastActiveMode"), "minimal")
  eq(ns.ToggleEnabled(), "disabled")
  eq(ns.Get("lastActiveMode"), "minimal", "kept while disabled")
  eq(ns.ToggleEnabled(), "minimal")
  eq({ ns.SetMode("bogus") }, { false, "invalid value" })
  eq(ns.Get("mode"), "minimal")
end)

test("RestoreDefaults restores settings only and says so", function()
  local w = boot({ "Locale", "Core", "Rules" })
  local ns = w.ns
  ns.InitSavedVariables()
  ns.Set("scale", 1.5); ns.Set("mode", "disabled"); ns.Set("subzones", true)
  ns.state.charVisited["n:A"] = true
  local resets = {}
  ns.RegisterCallback("RESET", function(scope) resets[#resets + 1] = scope end)
  ns.RestoreDefaults()
  eq(w.env.ZonerDB.settings, ns.defaults)
  eq(ns.state.charVisited, { ["n:A"] = true })
  eq(resets, { "settings" })
  eq(w.lines(), { "Settings are back to their defaults." })
end)

test("ResetVisits clears history, session and cooldowns and reports the count", function()
  local w = boot({ "Locale", "Core", "Rules" })
  local ns = w.ns
  ns.InitSavedVariables()
  local visited = ns.state.charVisited
  visited["n:A"], visited["n:B"] = true, true
  ns.state.session["n:A"], ns.state.lastShown["n:A"] = true, 5
  eq(ns.ResetVisits(), 2)
  eq(visited, {})
  truthy(ns.state.charVisited == visited and w.env.ZonerCharDB.visited == visited, "same table kept")
  eq(ns.state.session, {}); eq(ns.state.lastShown, {})
  eq(w.lines(), { "Forgot 2 zones this character had visited." })
end)

test("Print adds the prefix and only formats when given arguments", function()
  local w = boot({ "Locale", "Core" })
  w.ns.Print("100% sure")
  w.ns.Print("%d things", 3)
  eq(w.printed, { PREFIX .. "100% sure", PREFIX .. "3 things" })
end)

test("Preview bypasses Rules, flags the payload and respects disabled mode", function()
  local w = boot()
  w.announcer(); w.start()
  local ns = w.ns
  eq(ns.Preview(), true)
  local p = w.shown[1]
  eq({ p.preview, p.kind, p.mode, p.zone, p.territory, p.territoryLabel, p.minLevel, p.maxLevel, p.danger },
    { true, "zone", "cinematic", "Elwynn Forest", "alliance", "Alliance Territory", 1, 10, false })
  eq(ns.state.charVisited, {}, "preview never records a visit")
  ns.SetMode("minimal"); ns.SetMode("disabled")
  w.printed = {}
  ns.Preview()
  eq(w.lines(), { "Announcements are off, so this is a preview only." })
  eq(w.shown[2].mode, "minimal", "disabled previews in the last active mode")
  w.zone.zone = ""
  ns.Preview()
  eq(w.shown[3].zone, "Sample Vale", "sample name when the client has no zone text")
  eq(w.shown[3].preview, true)
  ns.Announcer = nil
  eq(ns.Preview(), false, "no Announcer: nothing to show, no error")
end)

---------------------------------------------------------------------------
-- Zone
---------------------------------------------------------------------------

test("Zone.Classify: every pvpType, nil and empty", function()
  local Zone = boot({ "Locale", "Core", "Zone" }).ns.Zone
  eq({ Zone.Classify(nil, nil) }, { "neutral" })
  eq({ Zone.Classify("", nil) }, { "neutral" })
  eq({ Zone.Classify("unknown", "Alliance") }, { "neutral" })
  eq({ Zone.Classify("neutral") }, { "neutral" })
  eq({ Zone.Classify(5) }, { "neutral" })
  eq({ Zone.Classify("sanctuary") }, { "sanctuary", "Sanctuary" })
  eq({ Zone.Classify("contested") }, { "contested", "Contested Territory" })
  eq({ Zone.Classify("arena") }, { "ffa", "Free-For-All Territory" })
  eq({ Zone.Classify("combat") }, { "combat", "Combat Zone" })
end)

test("Zone.Classify: friendly/hostile with and without a faction name", function()
  local Zone = boot({ "Locale", "Core", "Zone" }).ns.Zone
  eq({ Zone.Classify("friendly", "Alliance") }, { "alliance", "Alliance Territory" })
  eq({ Zone.Classify("hostile", "Horde") }, { "horde", "Horde Territory" })
  eq({ Zone.Classify("friendly", "Horde") }, { "horde", "Horde Territory" }, "owner comes from the name, not the word")
  eq({ Zone.Classify("hostile", "Alliance") }, { "alliance", "Alliance Territory" })
  eq({ Zone.Classify("friendly", "Some Guild") }, { "neutral", "Some Guild Territory" })
  eq({ Zone.Classify("friendly", nil) }, { "neutral" })
  eq({ Zone.Classify("hostile", "") }, { "neutral" })
  eq({ Zone.Classify("hostile", 7) }, { "neutral" })
end)

test("Zone.Classify: localised GlobalStrings, bad templates, secrets", function()
  local Zone = boot({ "Locale", "Core", "Zone" }, {
    SANCTUARY_TERRITORY = "Zuflucht", FACTION_ALLIANCE = "Allianz", FACTION_HORDE = "Horde",
    FACTION_CONTROLLED_TERRITORY = "Gebiet: %s",
  }).ns.Zone
  eq({ Zone.Classify("sanctuary") }, { "sanctuary", "Zuflucht" })
  eq({ Zone.Classify("friendly", "Allianz") }, { "alliance", "Gebiet: Allianz" })
  eq({ Zone.Classify("friendly", "Alliance") }, { "neutral", "Gebiet: Alliance" }, "English name is not the localised faction")
  local broken = boot({ "Locale", "Core", "Zone" }, { FACTION_CONTROLLED_TERRITORY = "%d broken" }).ns.Zone
  eq({ broken.Classify("friendly", "Horde") }, { "horde", "Horde Territory" })
  local secret = boot({ "Locale", "Core", "Zone" }, { issecretvalue = function(v) return v == "SECRET" end }).ns.Zone
  eq({ secret.Classify("SECRET") }, { "neutral" })
  eq({ secret.Classify("friendly", "SECRET") }, { "neutral" })
end)

test("Zone.ValidLevels: zero, reversed, nil, huge, fractional, secret", function()
  local Zone = boot({ "Locale", "Core", "Zone" }, { issecretvalue = function(v) return v == 77 end }).ns.Zone
  eq({ Zone.ValidLevels(1, 10) }, { 1, 10 })
  eq({ Zone.ValidLevels(5, 5) }, { 5, 5 })
  eq({ Zone.ValidLevels(0, 10) }, {})
  eq({ Zone.ValidLevels(1, 0) }, {})
  eq({ Zone.ValidLevels(-1, 10) }, {})
  eq({ Zone.ValidLevels(10, 1) }, {})
  eq({ Zone.ValidLevels(nil, nil) }, {})
  eq({ Zone.ValidLevels(1, nil) }, {})
  eq({ Zone.ValidLevels(1, 1e9) }, {})
  eq({ Zone.ValidLevels(1, math.huge) }, {})
  eq({ Zone.ValidLevels(0 / 0, 10) }, {})
  eq({ Zone.ValidLevels(1.5, 3) }, {})
  eq({ Zone.ValidLevels("1", "10") }, {})
  eq({ Zone.ValidLevels(77, 80) }, {}, "secret")
end)

test("Zone.IsDanger uses the documented gap", function()
  local Zone = boot({ "Locale", "Core", "Zone" }).ns.Zone
  eq(Zone.DANGER_GAP, 5)
  eq(Zone.IsDanger(15, 10), true, "exactly the gap")
  eq(Zone.IsDanger(14, 10), false)
  eq(Zone.IsDanger(60, 10), true)
  eq(Zone.IsDanger(nil, 10), false)
  eq(Zone.IsDanger(15, nil), false)
  eq(Zone.IsDanger(0, 1), false)
  eq(Zone.IsDanger(15, -1), false, "unknown player level")
  eq(Zone.IsDanger(math.huge, 10), false)
end)

test("Zone.Get: full info, keys and level handling", function()
  local w = boot({ "Locale", "Core", "Zone" })
  local info = w.ns.Zone.Get()
  eq(info, {
    zone = "Elwynn Forest", subzone = "Goldshire", key = "n:Elwynn Forest", mapID = 37,
    territory = "alliance", territoryLabel = "Alliance Territory", minLevel = 1, maxLevel = 10, danger = false,
  })
  w.zone.levels = { 20, 30, 0, 0 }
  eq(w.ns.Zone.Get().danger, true, "level 20 zone for a level 10 player")
  w.zone.map = 1519
  eq(w.ns.Zone.Get().key, "n:Elwynn Forest", "map id never changes the key")
  w.zone.levels = { 0, 0, 5, 10 }
  local pet = w.ns.Zone.Get()
  eq({ pet.minLevel, pet.maxLevel, pet.danger }, { nil, nil, false }, "pet levels are never used")
  w.zone.levels = {}
  eq(w.ns.Zone.Get().minLevel, nil, "GetMapLevels returned nothing")
  w.zone.levels = { 12, 6 }
  eq(w.ns.Zone.Get().minLevel, nil, "reversed range")
end)

test("Zone.Get: missing or hostile data never errors", function()
  local w = boot({ "Locale", "Core", "Zone" })
  local Zone = w.ns.Zone
  w.zone.zone = ""
  eq(Zone.Get(), nil, "empty zone text")
  w.zone.zone = "   "
  eq(Zone.Get(), nil, "blank zone text")
  w.zone.zone = "Stormwind City"; w.zone.sub = "Stormwind City"
  eq(Zone.Get().subzone, "", "subzone repeating the zone is dropped")
  w.zone.pvp = {}
  eq({ Zone.Get().territory, Zone.Get().territoryLabel }, { "neutral" }, "GetZonePVPInfo returned nothing")
  w.env.C_Map = nil
  local bare = Zone.Get()
  eq({ bare.mapID, bare.minLevel, bare.danger }, { nil, nil, false }, "no C_Map")
  w.env.C_Map = { GetBestMapForUnit = function() error("map api failed") end, GetMapLevels = function() error("x") end }
  eq(Zone.Get().mapID, nil, "map API errors are contained")
  w.env.C_PvP = nil
  eq(Zone.Get().territory, "neutral", "no C_PvP")
  w.env.GetZoneText = function() error("zone api failed") end
  eq(Zone.Get(), nil, "GetZoneText error")
  w.env.GetZoneText = nil
  eq(Zone.Get(), nil, "no GetZoneText")
  w.env.GetZoneText = function() return "Secret Zone" end
  w.env.issecretvalue = function(v) return v == "Secret Zone" end
  eq(Zone.Get(), nil, "secret zone text")
  w.env.UnitLevel = function() return -1 end
  w.env.issecretvalue = nil
  w.zone.levels = { 50, 60 }
  w.env.C_Map = { GetBestMapForUnit = function() return 1 end, GetMapLevels = function() return 50, 60 end }
  eq(Zone.Get().danger, false, "unknown player level is never dangerous")
end)

---------------------------------------------------------------------------
-- Rules
---------------------------------------------------------------------------

local function ruleSetup(overrides)
  local w = boot({ "Locale", "Core", "Rules" })
  local info = { zone = "Elwynn Forest", subzone = "Goldshire", key = "n:Elwynn Forest" }
  local state = { now = 1000, session = {}, lastShown = {}, charVisited = {} }
  return w.ns.Rules, settingsCopy(overrides), info, state
end

test("Rules is pure: loads and runs with no client globals", function()
  local strict = setmetatable({}, {
    __index = function(_, key) if key == "type" then return type end error("Rules touched global " .. tostring(key)) end,
    __newindex = function(_, key) error("Rules wrote global " .. tostring(key)) end,
  })
  local ns = {}
  local chunk = assert(loadfile(ROOT .. "Rules.lua"))
  setfenv(chunk, strict)
  chunk("Zoner", ns)
  local defaults = settingsCopy()
  local state = { now = 1, session = {}, lastShown = {}, charVisited = {} }
  local info = { key = "n:A", subzone = "" }
  eq({ ns.Rules.Decide(defaults, info, "zone", state, {}) }, { true, "ok" })
  ns.Rules.Commit(defaults, info, "zone", state)
  ns.Rules.ResetSession(state)
end)

test("Rules.Key: zone and subzone keys", function()
  local Rules, _, info = ruleSetup()
  eq(Rules.Key(info, "zone"), "n:Elwynn Forest")
  eq(Rules.Key(info, "subzone"), "n:Elwynn Forest/Goldshire")
end)

test("Rules.Decide: disabled and no-info", function()
  local Rules, s, info, state = ruleSetup()
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { true, "ok" })
  s.mode = "disabled"
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { false, "disabled" })
  s.mode = "minimal"
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { true, "ok" })
  eq({ Rules.Decide(s, nil, "zone", state, {}) }, { false, "no-info" })
  eq({ Rules.Decide(s, {}, "zone", state, {}) }, { false, "no-info" })
  eq({ Rules.Decide(s, { key = "" }, "zone", state, {}) }, { false, "no-info" })
  eq({ Rules.Decide(s, info, "bogus", state, {}) }, { false, "no-info" })
  s.mode = "disabled"
  eq({ Rules.Decide(s, nil, "zone", state, {}) }, { false, "disabled" }, "disabled wins")
end)

test("Rules.Decide: subzones", function()
  local Rules, s, info, state = ruleSetup()
  eq({ Rules.Decide(s, info, "subzone", state, {}) }, { false, "subzones-off" })
  s.subzones = true
  eq({ Rules.Decide(s, info, "subzone", state, {}) }, { true, "ok" })
  info.subzone = ""
  eq({ Rules.Decide(s, info, "subzone", state, {}) }, { false, "no-info" })
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { true, "ok" }, "zone kind does not need a subzone")
end)

test("Rules.Decide: each suppression reason, on and off", function()
  local Rules, s, info, state = ruleSetup()
  local cases = {
    { "combat", "suppressCombat", { inCombat = true }, true },
    { "raid", "suppressRaid", { instanceType = "raid" }, true },
    { "dungeon", "suppressDungeon", { instanceType = "party" }, false },
    { "battleground", "suppressBattleground", { isBattleground = true }, true },
    { "battleground", "suppressBattleground", { instanceType = "pvp" }, true },
    { "arena", "suppressArena", { isArena = true }, true },
    { "arena", "suppressArena", { instanceType = "arena" }, true },
  }
  for _, case in ipairs(cases) do
    local reason, setting, env, defaultOn = case[1], case[2], case[3], case[4]
    s[setting] = true
    eq({ Rules.Decide(s, info, "zone", state, env) }, { false, reason }, reason .. " on")
    s[setting] = false
    eq({ Rules.Decide(s, info, "zone", state, env) }, { true, "ok" }, reason .. " off")
    s[setting] = defaultOn
  end
  eq({ Rules.Decide(s, info, "zone", state, { instanceType = "scenario" }) }, { true, "ok" }, "unknown instance types are not suppressed")
  eq({ Rules.Decide(s, info, "zone", state, { instanceType = "none" }) }, { true, "ok" })
  eq({ Rules.Decide(s, info, "zone", state, nil) }, { true, "ok" }, "missing env")
  s.subzones = true
  eq({ Rules.Decide(s, info, "subzone", state, { inCombat = true }) }, { false, "combat" }, "subzones are suppressed too")
end)

test("Rules.Decide/Commit: frequency always, session, character", function()
  local Rules, s, info, state = ruleSetup({ cooldown = 0 })
  Rules.Commit(s, info, "zone", state)
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { true, "ok" }, "always")
  s.frequency = "session"
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { false, "frequency-session" })
  s.frequency = "character"
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { false, "frequency-character" })
  Rules.ResetSession(state)
  s.frequency = "session"
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { true, "ok" }, "ResetSession forgets the session")
  s.frequency = "character"
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { false, "frequency-character" }, "character history survives ResetSession")
  local other = { key = "n:Duskwood", subzone = "" }
  eq({ Rules.Decide(s, other, "zone", state, {}) }, { true, "ok" }, "other zones are still new")
end)

test("Rules: a suppressed announcement never burns a first visit", function()
  local Rules, s, info, state = ruleSetup({ frequency = "character", cooldown = 0 })
  for _, env in ipairs({ { inCombat = true }, { instanceType = "raid" }, { isArena = true } }) do
    local show = Rules.Decide(s, info, "zone", state, env)
    eq(show, false)
  end
  eq(state.charVisited, {}, "Decide leaves the history untouched")
  eq(state.session, {})
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { true, "ok" }, "still a first visit afterwards")
  Rules.Commit(s, info, "zone", state)
  eq(state.charVisited, { ["n:Elwynn Forest"] = true })
  eq(state.session, { ["n:Elwynn Forest"] = true })
  eq(state.lastShown, { ["n:Elwynn Forest"] = 1000 })
end)

test("Rules.Decide: cooldown", function()
  local Rules, s, info, state = ruleSetup({ cooldown = 30 })
  Rules.Commit(s, info, "zone", state) -- shown at 1000
  state.now = 1029
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { false, "cooldown" })
  state.now = 1030
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { true, "ok" }, "cooldown is exclusive of the boundary")
  state.now = 1005
  s.cooldown = 0
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { true, "ok" }, "cooldown 0 is off")
  s.cooldown = 30
  state.now = 500
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { true, "ok" }, "a clock that went backwards does not freeze the zone")
  state.now = 1005
  eq({ Rules.Decide(s, { key = "n:Other", subzone = "" }, "zone", state, {}) }, { true, "ok" }, "cooldown is per key")
  s.subzones = true
  eq({ Rules.Decide(s, info, "subzone", state, {}) }, { true, "ok" }, "subzone has its own key")
  Rules.Commit(s, info, "subzone", state)
  eq(state.lastShown["n:Elwynn Forest/Goldshire"], 1005)
end)

test("Rules.Decide: precedence follows the contract order", function()
  local Rules, s, info, state = ruleSetup({ frequency = "session", cooldown = 30 })
  Rules.Commit(s, info, "zone", state)
  state.now = 1001
  eq({ Rules.Decide(s, info, "zone", state, {}) }, { false, "frequency-session" }, "frequency before cooldown")
  eq({ Rules.Decide(s, info, "zone", state, { inCombat = true, instanceType = "raid" }) }, { false, "combat" }, "suppression before frequency")
  eq({ Rules.Decide(s, info, "zone", state, { instanceType = "raid", isBattleground = true }) }, { false, "raid" })
  s.subzones = false
  eq({ Rules.Decide(s, info, "subzone", state, { inCombat = true }) }, { false, "subzones-off" }, "subzones-off before suppression")
end)

---------------------------------------------------------------------------
-- Events orchestration
---------------------------------------------------------------------------

test("Events: registers the contract events and runs before-Announcer without errors", function()
  local w = boot()
  local registered = {}
  for event in pairs(w.frames[#w.frames].events) do registered[#registered + 1] = event end
  table.sort(registered)
  eq(registered, {
    "ADDON_LOADED", "DISPLAY_SIZE_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_LOGIN",
    "PLAYER_REGEN_DISABLED", "UI_SCALE_CHANGED", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA",
  })
  local eventFrame = w.frames[#w.frames]
  eventFrame.scripts.OnEvent(eventFrame, "ADDON_LOADED", "SomeOtherAddon")
  eq(w.ns.db, nil, "other add-ons' ADDON_LOADED is ignored")
  eventFrame.scripts.OnEvent(eventFrame, "ADDON_LOADED", "Zoner")
  truthy(w.ns.db, "own ADDON_LOADED initialises saved variables")
  w.ns.Events.OnEvent("PLAYER_LOGIN")
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false)
  w.flush()
  eq(w.ns.Events.GetLastDecision().reason, "ok", "decided even with no Announcer")
  eq(w.ns.state.charVisited, {}, "nothing committed when nothing was shown")
end)

test("Events: nothing happens before ADDON_LOADED", function()
  local w = boot()
  w.announcer()
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false)
  w.zoneEvent()
  eq(#w.timers, 0)
  eq(#w.shown, 0)
end)

test("Events: first-run welcome is printed once at login", function()
  local w = boot()
  w.ns.Events.OnEvent("ADDON_LOADED", "Zoner")
  eq(#w.printed, 0, "nothing printed before the chat frame is ready")
  w.ns.Events.OnEvent("PLAYER_LOGIN")
  w.ns.Events.OnEvent("PLAYER_LOGIN")
  eq(w.lines(), { "Welcome aboard. /zoner opens settings, /zoner preview shows what you will see." })
  local returning = boot(nil, { ZonerDB = { schema = 1, settings = {} } })
  returning.start()
  eq(#returning.printed, 0, "no welcome for an existing install")
end)

test("Events: login announces once after the debounce", function()
  local w = boot()
  w.announcer(); w.start()
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false)
  eq(#w.timers, 1)
  eq(w.timers[1].seconds, 0.2)
  eq(#w.shown, 0, "nothing before the timer fires")
  w.flush()
  eq(#w.shown, 1)
  local p = w.shown[1]
  eq({ p.kind, p.preview, p.mode, p.zone, p.subzone }, { "zone", false, "cinematic", "Elwynn Forest", "Goldshire" })
  eq(w.ns.state.charVisited, { ["n:Elwynn Forest"] = true })
  eq(w.ns.Events.GetLastDecision(), { kind = "zone", reason = "ok", show = true, zone = "Elwynn Forest" })
end)

test("Events: a burst of events produces one announcement for the settled zone", function()
  local w = boot()
  w.announcer(); w.start()
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false)
  w.flush()
  w.zone.zone, w.zone.sub = "Westfall", ""
  w.zoneEvent("ZONE_CHANGED_NEW_AREA"); w.zoneEvent("ZONE_CHANGED"); w.zoneEvent("ZONE_CHANGED_INDOORS")
  eq(#w.timers, 3)
  w.zone.zone = "Duskwood"
  eq(w.flush(), 3)
  eq(#w.shown, 2)
  eq(w.shown[2].zone, "Duskwood", "only the zone that settled is announced")
  eq(w.timers, {}, "no further timers")
end)

test("Events: same zone is deduplicated whatever the event name", function()
  local w = boot()
  w.announcer(); w.start()
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false); w.flush()
  for _, event in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }) do
    w.zoneEvent(event); w.flush()
  end
  w.zone.map = 1520 -- a dungeon floor or phase under the same zone text
  w.zoneEvent(); w.flush()
  eq(#w.shown, 1)
end)

test("Events: subzone announcements follow the setting and the settled subzone", function()
  local w = boot()
  w.announcer(); w.start()
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false); w.flush()
  w.enter("Elwynn Forest", "Northshire Abbey")
  eq(#w.shown, 1)
  eq(w.ns.Events.GetLastDecision().reason, "ok", "subzones-off is not recorded over the last meaningful decision")
  w.ns.Set("subzones", true)
  w.enter("Elwynn Forest", "Goldshire")
  eq(#w.shown, 2)
  eq({ w.shown[2].kind, w.shown[2].subzone }, { "subzone", "Goldshire" })
  w.enter("Elwynn Forest", "")
  eq(#w.shown, 2, "leaving a subzone for empty text announces nothing")
  w.enter("Westfall", "Sentinel Hill")
  eq({ #w.shown, w.shown[3].kind }, { 3, "zone" }, "a new zone wins over its subzone")
end)

test("Events: cooldown drops a quick return, a later return is announced", function()
  local w = boot()
  w.announcer(); w.start()
  w.time = 100
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false); w.flush()
  w.enter("Westfall", "", 110)
  w.enter("Elwynn Forest", "", 115)
  eq(#w.shown, 2)
  eq(w.ns.Events.GetLastDecision().reason, "cooldown")
  w.enter("Westfall", "", 200)
  eq(#w.shown, 3)
end)

test("Events: frequency character persists across a simulated relog", function()
  local w = boot()
  w.announcer(); w.start()
  w.ns.Set("frequency", "character")
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false); w.flush()
  eq(#w.shown, 1)
  local saved = { ZonerDB = w.env.ZonerDB, ZonerCharDB = w.env.ZonerCharDB }
  local again = boot(nil, saved)
  again.announcer(); again.start()
  again.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false); again.flush()
  eq(#again.shown, 0)
  eq(again.ns.Events.GetLastDecision().reason, "frequency-character")
end)

test("Events: /reload records the zone without announcing", function()
  local w = boot(nil, { ZonerDB = { schema = 1, settings = {} } })
  w.announcer(); w.start()
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", false, true); w.flush()
  eq(#w.shown, 0, "no announcement after reload")
  w.zoneEvent(); w.flush()
  eq(#w.shown, 0, "settled zone was recorded")
  w.enter("Westfall", "")
  eq(#w.shown, 1, "a real zone change afterwards is announced")
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", false, false)
  w.zone.zone = "Duskwood"; w.flush()
  eq(#w.shown, 2, "a portal / instance world entry is announced")
end)

test("Events: empty zone text retries once, then gives up silently", function()
  local w = boot()
  w.announcer(); w.start()
  w.zone.zone = ""
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false)
  eq(w.flush(), 1)
  eq(#w.timers, 1, "one retry scheduled")
  eq(w.timers[1].seconds, 0.2)
  eq(w.flush(), 1)
  eq(#w.timers, 0, "no second retry")
  eq(#w.shown, 0)
  eq(w.ns.Events.GetLastDecision(), nil)
  w.zone.zone = "Elwynn Forest"
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false)
  w.flush()
  eq(#w.shown, 1)
  local late = boot()
  late.announcer(); late.start()
  late.zone.zone = ""
  late.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false); late.flush()
  late.zone.zone = "Westfall"
  late.flush()
  eq(late.shown[1].zone, "Westfall", "the retry picks up text that arrived late")
end)

test("Events: leaving the world and disabling cancel pending work", function()
  local w = boot()
  w.announcer(); w.start()
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false)
  w.ns.Events.OnEvent("PLAYER_LEAVING_WORLD")
  w.flush()
  eq(#w.shown, 0)
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false)
  w.ns.SetMode("disabled")
  w.flush()
  eq(#w.shown, 0)
  eq(w.hidden, { true, true }, "leaving the world and disabling each hide instantly")
  w.enter("Westfall", "")
  eq(w.ns.Events.GetLastDecision().reason, "disabled")
  eq(#w.shown, 0)
end)

test("Events: suppression drops announcements without burning visits", function()
  local w = boot()
  w.announcer(); w.start()
  w.ns.Set("frequency", "character")
  w.zone.combat = true
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false); w.flush()
  eq({ #w.shown, w.ns.Events.GetLastDecision().reason }, { 0, "combat" })
  w.zone.combat = false
  w.zoneEvent(); w.flush()
  eq(#w.shown, 0, "no backlog once combat ends")
  eq(w.ns.state.charVisited, {}, "first visit not burned")
  w.zone.instance = { true, "raid" }
  w.enter("Molten Core", "")
  eq(w.ns.Events.GetLastDecision().reason, "raid")
  w.zone.instance = { true, "party" }
  w.enter("Deadmines", "")
  eq({ #w.shown, w.shown[1].zone }, { 1, "Deadmines" }, "dungeon announcements are on by default")
  w.zone.instance = { true, "pvp" }
  w.enter("Warsong Gulch", "")
  eq(w.ns.Events.GetLastDecision().reason, "battleground")
  w.zone.instance = { true, "arena" }
  w.zone.arena = true
  w.enter("Ruins of Lordaeron", "")
  eq(w.ns.Events.GetLastDecision().reason, "arena")
end)

test("Events: combat start hides an announcement in flight only when suppressing", function()
  local w = boot()
  w.announcer(); w.start()
  w.ns.Events.OnEvent("PLAYER_REGEN_DISABLED")
  eq(w.hidden, { false })
  w.ns.Set("suppressCombat", false)
  w.ns.Events.OnEvent("PLAYER_REGEN_DISABLED")
  eq(#w.hidden, 1)
end)

test("Events: relayout on scale/size events and layout setting changes", function()
  local w = boot()
  w.announcer(); w.start()
  w.ns.Events.OnEvent("UI_SCALE_CHANGED")
  w.ns.Events.OnEvent("DISPLAY_SIZE_CHANGED")
  eq(w.relayouts, 2)
  w.ns.Set("scale", 1.25); w.ns.Set("posY", 30); w.ns.Set("opacity", 0.5)
  eq(w.relayouts, 5)
  w.ns.Set("subzones", true)
  eq(w.relayouts, 5, "non-layout settings do not relayout")
  w.ns.Announcer = nil
  w.ns.Events.OnEvent("UI_SCALE_CHANGED")
end)

test("Events: native zone text hook is flag-gated and reversible", function()
  local w = boot()
  w.start()
  eq(w.ns.nativeHook, "ok")
  local zoneFrame, subFrame = w.env.ZoneTextFrame, w.env.SubZoneTextFrame
  truthy(zoneFrame.hooks.OnShow and subFrame.hooks.OnShow, "both frames hooked via HookScript")
  eq(zoneFrame.events, {}, "no event registration was touched")
  zoneFrame.hooks.OnShow(zoneFrame)
  eq(zoneFrame.hides, 1)
  w.ns.Set("hideNativeZoneText", false)
  zoneFrame.hooks.OnShow(zoneFrame)
  eq(zoneFrame.hides, 1, "option off: Blizzard's text stays")
  w.ns.Set("hideNativeZoneText", true); w.ns.SetMode("disabled")
  local subHides = subFrame.hides -- the zone hook above also cleared a visible subzone banner
  subFrame.hooks.OnShow(subFrame)
  eq(subFrame.hides, subHides, "disabled: Blizzard's text stays")
  w.ns.SetMode("minimal")
  subFrame.hooks.OnShow(subFrame)
  eq(subFrame.hides, subHides + 1)

  local missing = boot()
  missing.env.ZoneTextFrame = nil
  missing.start()
  eq(missing.ns.nativeHook, "unavailable")
  local broken = boot()
  broken.env.ZoneTextFrame.HookScript = function() error("forbidden") end
  broken.start()
  eq(broken.ns.nativeHook, "unavailable")
end)

test("Events: the native subzone banner stays unless Zoner shows something beside it (A1)", function()
  local w = boot()
  w.announcer(); w.start()
  local zoneFrame, subFrame = w.env.ZoneTextFrame, w.env.SubZoneTextFrame
  local function hidden(frame) -- the banner is shown: how many times did the hook hide it?
    local before = frame.hides
    frame.hooks.OnShow(frame)
    return frame.hides - before
  end
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false); w.flush() -- Elwynn Forest is settled

  -- subzones off, only the subzone changes inside the settled zone: Blizzard's line stays
  w.zone.sub = "Northshire Abbey"
  eq(w.ns.Events.ShouldHideSubzoneBanner(), false)
  eq(hidden(subFrame), 0, "same-zone subzone change keeps the native subzone banner")
  eq(hidden(zoneFrame), 1, "the zone name banner is always Zoner's to replace")

  -- subzones off, a zone entry (zone text differs from the settled one): both go
  w.zone.zone = "Westfall"
  eq(w.ns.Events.ShouldHideSubzoneBanner(), true)
  eq(hidden(subFrame), 1, "zone entry: the native subzone line would sit beside the card")
  eq(hidden(zoneFrame), 1)

  -- subzones on: Zoner announces them, so the native line always goes
  w.enter("Westfall", "Sentinel Hill")
  eq(hidden(subFrame), 0, "settled again, subzones off")
  w.ns.Set("subzones", true)
  eq(w.ns.Events.ShouldHideSubzoneBanner(), true)
  eq(hidden(subFrame), 1)
  eq(hidden(zoneFrame), 1)
  w.ns.Set("subzones", false)

  -- zone text the client cannot give: keep the native line, never raise
  for _, bad in ipairs({ "", false, 42 }) do
    w.env.GetZoneText = function() return bad end
    eq(w.ns.Events.ShouldHideSubzoneBanner(), false, "unusable zone text: " .. tostring(bad))
  end
  w.env.GetZoneText = function() error("boom") end
  eq(hidden(subFrame), 0)
  w.env.GetZoneText = nil
  eq(hidden(subFrame), 0)
  w.env.GetZoneText = function() return w.zone.zone end

  -- option off or Zoner disabled: neither banner is touched, whatever else is set
  w.zone.zone = "Duskwood"
  w.ns.Set("subzones", true)
  w.ns.Set("hideNativeZoneText", false)
  eq({ hidden(zoneFrame), hidden(subFrame), w.ns.Events.ShouldHideSubzoneBanner() }, { 0, 0, false })
  w.ns.Set("hideNativeZoneText", true)
  w.ns.SetMode("disabled")
  eq({ hidden(zoneFrame), hidden(subFrame), w.ns.Events.ShouldHideSubzoneBanner() }, { 0, 0, false })
  w.ns.SetMode("minimal")
  eq({ hidden(zoneFrame), hidden(subFrame) }, { 1, 1 })
end)

test("Events: the native hook is installed at ADDON_LOADED, not at PLAYER_LOGIN (A17)", function()
  local w = boot()
  w.ns.Events.OnEvent("ADDON_LOADED", "SomeOtherAddon")
  eq(w.ns.nativeHook, "unavailable")
  truthy(w.env.ZoneTextFrame.hooks.OnShow == nil, "another add-on's load installs nothing")
  w.ns.Events.OnEvent("ADDON_LOADED", "Zoner")
  eq(w.ns.nativeHook, "ok")
  truthy(w.env.ZoneTextFrame.hooks.OnShow and w.env.SubZoneTextFrame.hooks.OnShow, "hooked before PLAYER_LOGIN")
  local hook = w.env.ZoneTextFrame.hooks.OnShow
  w.ns.Events.OnEvent("PLAYER_LOGIN")
  w.ns.Events.OnEvent("ADDON_LOADED", "Zoner")
  truthy(w.env.ZoneTextFrame.hooks.OnShow == hook, "login and a repeated ADDON_LOADED do not hook again")
end)

test("Events: leaving the world hides a card on screen instantly (A2)", function()
  local w = boot()
  w.announcer(); w.start()
  w.ns.Events.OnEvent("PLAYER_LEAVING_WORLD")
  eq(w.hidden, { true })
  w.ns.Announcer = nil
  w.ns.Events.OnEvent("PLAYER_LEAVING_WORLD") -- no Announcer yet: nothing to hide, no error
end)

test("Events: the launcher closes the game's panel with SettingsPanel:Close, out of combat only (A3)", function()
  local closes, hideUiPanels = 0, 0
  local w = boot(nil, {
    Settings = {
      RegisterCanvasLayoutCategory = function() return { id = 1 } end,
      RegisterAddOnCategory = function() end,
    },
    SettingsPanel = { Close = function() closes = closes + 1 end },
    HideUIPanel = function() hideUiPanels = hideUiPanels + 1 end,
  })
  w.start()
  local opened = 0
  w.ns.Options = { Open = function() opened = opened + 1 end }
  local function click()
    for _, frame in ipairs(w.frames) do
      if frame.scripts.OnClick then frame.scripts.OnClick(frame) end
    end
  end
  click()
  eq({ closes, hideUiPanels, opened }, { 1, 0, 1 })
  w.zone.combat = true
  click()
  eq({ closes, hideUiPanels, opened }, { 1, 0, 2 }, "in combat the game's panel is left alone")
  w.zone.combat = false
  w.env.SettingsPanel.Close = function() error("refused") end
  click()
  eq(opened, 3, "a failing Close never stops the window from opening")
  w.env.SettingsPanel = {}
  click()
  eq(opened, 4, "a panel without Close is tolerated")
end)

test("Events: subzone noise never overwrites the last meaningful decision (A5)", function()
  local w = boot()
  w.announcer(); w.start()
  w.zone.combat = true
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false); w.flush()
  eq(w.ns.Events.GetLastDecision().reason, "combat")
  w.zone.combat = false
  w.enter("Elwynn Forest", "Northshire Abbey")
  w.enter("Elwynn Forest", "Goldshire")
  eq(w.ns.Events.GetLastDecision().reason, "combat", "two subzone steps with subzones off change nothing")
  w.enter("Westfall", "")
  eq(w.ns.Events.GetLastDecision().reason, "ok", "a real decision still records")
end)

test("Preview: the explicit one says so while announcements are off, the live one stays quiet (A4)", function()
  local w = boot()
  w.announcer(); w.start()
  w.ns.SetMode("disabled")
  w.printed = {}
  for _ = 1, 5 do
    eq(w.ns.Preview(true), true)
  end
  eq(#w.printed, 0, "five live previews print nothing")
  eq(#w.shown, 5, "yet each one still draws")
  w.ns.Preview()
  eq(w.lines(), { "Announcements are off, so this is a preview only." })
  w.ns.SetMode("cinematic")
  w.printed = {}
  w.ns.Preview(); w.ns.Preview(true)
  eq(#w.printed, 0, "nothing to explain while announcements are on")
end)

test("Core: the media path is built from the folder the add-on loaded from (A9)", function()
  local w = boot({ "Locale", "Core", "Design" })
  eq(w.ns.PATH, "Interface\\AddOns\\Zoner\\")
  eq(w.ns.Design.ChooseFont("enUS", "Elwynn", "name"), "Interface\\AddOns\\Zoner\\Fonts\\Cinzel-Bold.ttf")
  local renamed = boot({ "Locale", "Core", "Design" }, nil, "Zoner-main")
  eq(renamed.ns.PATH, "Interface\\AddOns\\Zoner-main\\")
  eq(renamed.ns.Design.ChooseFont("enUS", "Elwynn", "name"), "Interface\\AddOns\\Zoner-main\\Fonts\\Cinzel-Bold.ttf")
  local all = boot(nil, nil, "Zoner-main")
  all.ns.Events.OnEvent("ADDON_LOADED", "Zoner")
  eq(all.ns.db, nil, "the folder name, not the literal one, identifies this add-on")
  all.ns.Events.OnEvent("ADDON_LOADED", "Zoner-main")
  truthy(all.ns.db, "ADDON_LOADED for the real folder name initialises")
end)

test("Events: settings launcher registers through the public Settings API", function()
  local registered = {}
  local w = boot(nil, {
    Settings = {
      RegisterCanvasLayoutCategory = function(frame, name) registered.canvas = name; return { id = 1 } end,
      RegisterAddOnCategory = function(category) registered.category = category end,
    },
  })
  w.start()
  eq(registered, { canvas = "Zoner", category = { id = 1 } })
  local opened = 0
  w.ns.Options = { Open = function() opened = opened + 1 end }
  local clicks = 0
  for _, frame in ipairs(w.frames) do
    if frame.scripts.OnClick then frame.scripts.OnClick(frame); clicks = clicks + 1 end
  end
  eq({ clicks, opened }, { 1, 1 })
  local none = boot()
  none.start() -- no Settings table: silently skipped
end)

---------------------------------------------------------------------------
-- Slash
---------------------------------------------------------------------------

test("Slash.Parse", function()
  local Slash = boot().ns.Slash
  eq({ Slash.Parse("") }, { "", "", "" })
  eq({ Slash.Parse("   ") }, { "", "", "" })
  eq({ Slash.Parse(nil) }, { "", "", "" })
  eq({ Slash.Parse("TOGGLE") }, { "toggle", "", "TOGGLE" })
  eq({ Slash.Parse("  reset   CONFIRM  ") }, { "reset", "confirm", "reset" })
  eq({ Slash.Parse("preview now please") }, { "preview", "now please", "preview" })
end)

test("Slash: registers /zoner and /zn (only when nobody else claims /zn)", function()
  local w = boot()
  eq({ w.env.SLASH_ZONER1, w.env.SLASH_ZONERZN1 }, { "/zoner", "/zn" })
  truthy(w.env.SlashCmdList.ZONER and w.env.SlashCmdList.ZONERZN)
  eq(w.env.SLASH_WF1, nil, "the generic SLASH_WF key is not used")
  eq(w.env.SlashCmdList.WF, nil)
  for _, claim in ipairs({
    { SLASH_WF1 = "/zn" },
    { SLASH_OTHERADDON2 = "/ZN" },
    { SLASH_OTHERADDON1 = "/other", SLASH_OTHERADDON3 = "/zn" },
  }) do
    local taken = boot(nil, claim)
    eq(taken.env.SLASH_ZONERZN1, nil, "does not hijack /zn claimed under any key")
    eq(taken.env.SlashCmdList.ZONERZN, nil)
    truthy(taken.env.SlashCmdList.ZONER)
  end
  local unrelated = boot(nil, { SLASH_OTHERADDON1 = "/wfx", SOMEGLOBAL = "/zn" })
  eq(unrelated.env.SLASH_ZONERZN1, "/zn", "only SLASH_* globals that equal /zn count")
end)

test("Slash: help text matches DESIGN section 9 exactly", function()
  local w = boot()
  w.start(); w.printed = {}
  w.env.SlashCmdList.ZONER("help")
  eq(w.lines(), {
    "/zoner               open settings",
    "/zoner toggle        turn announcements on or off",
    "/zoner preview       show a sample announcement",
    "/zoner minimal       switch to minimal mode",
    "/zoner cinematic     switch to cinematic mode",
    "/zoner status        what Zoner sees here, and why it did or did not announce",
    "/zoner reset         forget visited zones (asks you to confirm)",
    "/zoner help          this list",
  })
end)

test("Slash: unknown command text and escaping", function()
  local w = boot()
  w.start(); w.printed = {}
  w.ns.Slash.Handle("Frobnicate now")
  w.ns.Slash.Handle("|cffff0000x")
  eq(w.lines(), {
    'I do not know "Frobnicate". /zoner help lists what is available.',
    'I do not know "||cffff0000x". /zoner help lists what is available.',
  })
end)

test("Slash: settings, toggle, minimal, cinematic, preview", function()
  local w = boot()
  w.announcer(); w.start(); w.printed = {}
  w.ns.Slash.Handle("")
  eq(w.lines(), { "The settings window is not available." }, "Options.lua absent")
  local opened = 0
  w.ns.Options = { Open = function() opened = opened + 1 end }
  w.ns.Slash.Handle("")
  eq(opened, 1)
  w.printed = {}
  w.ns.Slash.Handle("minimal"); w.ns.Slash.Handle("cinematic")
  w.ns.Slash.Handle("toggle"); w.ns.Slash.Handle("TOGGLE")
  eq(w.lines(), {
    "Minimal mode.", "Cinematic mode.",
    "Announcements off. /zoner toggle turns them back on.",
    "Announcements on (cinematic mode).",
  })
  w.ns.Slash.Handle("preview")
  eq(w.shown[#w.shown].preview, true)
end)

test("Slash: reset needs an explicit confirm", function()
  local w = boot()
  w.start()
  w.ns.state.charVisited["n:A"], w.ns.state.charVisited["n:B"] = true, true
  w.printed = {}
  w.ns.Slash.Handle("reset")
  eq(w.lines(), { "This forgets every zone this character has visited. Type /zoner reset confirm to go ahead." })
  eq(w.ns.state.charVisited, { ["n:A"] = true, ["n:B"] = true })
  w.printed = {}
  w.ns.Slash.Handle("reset CONFIRM")
  eq(w.lines(), { "Forgot 2 zones this character had visited." })
  eq(w.ns.state.charVisited, {})
end)

test("Slash: status reports what the add-on sees and the last decision", function()
  local w = boot()
  w.announcer(); w.start()
  w.printed = {}
  w.ns.Slash.Handle("status")
  eq(w.lines(), {
    "Zone: Elwynn Forest (Goldshire), territory: alliance (Alliance Territory), levels: 1\226\128\14710, danger: no, last decision: n/a",
    "Mode: cinematic, frequency: always, native zone text hook: ok",
  })
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false); w.flush()
  w.zone.zone, w.zone.sub, w.zone.pvp, w.zone.levels = "Void", "", {}, {}
  w.printed = {}
  w.ns.Slash.Handle("status")
  eq(w.lines()[1], "Zone: Void, territory: neutral, levels: n/a, danger: no, last decision: ok")
  w.zone.zone = ""
  w.printed = {}
  w.ns.Slash.Handle("status")
  eq(w.lines()[1], "Zone: n/a, territory: n/a, levels: n/a, danger: n/a, last decision: ok")
end)

---------------------------------------------------------------------------
-- Locale and global hygiene
---------------------------------------------------------------------------

test("Locale: fallbacks, Fmt and level text", function()
  local L = boot({ "Locale" }).ns.L
  eq(L["Welcome to"], "Welcome to")
  eq(L["a key nobody defined"], "a key nobody defined")
  eq(L.Fmt("Forgot %d zones this character had visited.", 3), "Forgot 3 zones this character had visited.")
  eq(L.Fmt("Level %d", "not a number"), "Level %d", "a bad format never throws")
  eq(L.LevelRange(1, 10), "Level 1\226\128\14710")
  eq(L.LevelRange(12, 12), "Level 12")
  eq(L.LevelSpan(5, 9), "5\226\128\1479")
  local localised = boot({ "Locale" }, { LEVEL = "Stufe", UNIT_LEVEL_TEMPLATE = "Stufe %d" }).ns.L
  eq(localised.LevelRange(5, 9), "Stufe 5\226\128\1479")
  eq(localised.LevelRange(7, 7), "Stufe 7")
  local broken = boot({ "Locale" }, { UNIT_LEVEL_TEMPLATE = "%s %s %s" }).ns.L
  eq(broken.LevelRange(7, 7), "Level 7")
end)

test("no accidental globals: loading every file writes only the documented ones", function()
  local w = boot()
  eq(w.leaked, { "SLASH_ZONER1", "SLASH_ZONERZN1", "Zoner" })
  truthy(w.env.Zoner == w.ns, "debug handle is the namespace")
  w.announcer(); w.start()
  w.ns.Events.OnEvent("PLAYER_ENTERING_WORLD", true, false); w.flush()
  w.ns.Slash.Handle("status"); w.ns.Slash.Handle("preview"); w.ns.Slash.Handle("toggle")
  local allowed = { SLASH_ZONER1 = true, SLASH_ZONERZN1 = true, Zoner = true, ZonerDB = true, ZonerCharDB = true }
  for key in pairs(w.env) do
    if not w.baseline[key] and not allowed[key] then
      error("unexpected global written at runtime: " .. tostring(key))
    end
  end
  eq(w.env.ZonerDB.schema, 1)
end)

-- Options window tests live in their own file; they share this harness.
dofile("tests/unit/test_options.lua")({ test = test, eq = eq, truthy = truthy, show = show, boot = boot })

-- Announcer and Design tests, same harness.
dofile("tests/unit/test_announcer.lua")({ test = test, eq = eq, truthy = truthy, show = show, boot = boot })

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
