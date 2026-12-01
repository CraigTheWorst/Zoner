local ADDON, ns = ...
local L = ns.L

-- Single optional debug handle (CONTRACT: nothing may depend on it).
_G.Zoner = ns

-- Path prefix of every file the add-on loads at run time (fonts, art). Built from
-- the real folder name so a manually renamed install ("Zoner-main") still draws.
ns.PATH = "Interface\\AddOns\\" .. ADDON .. "\\"

local SCHEMA_VERSION = 1

-- The visit history is a set of zone keys with no timestamps, so it cannot evict
-- "oldest first". 2000 keys is far beyond the zones (plus subzones) one character
-- can see, yet keeps ZonerCharDB to a few tens of KB if a corrupt or hostile
-- file is loaded. Past the cap, arbitrary entries are dropped; the only cost is
-- that a dropped zone counts as unvisited once more.
local MAX_VISITED = 2000
ns.MAX_VISITED = MAX_VISITED

local CHAT_PREFIX = "|cffF0C966Zoner|r"

-- Secret values (RESEARCH-API 10) must never be compared, formatted or stored.
-- issecretvalue may not exist on every client build, hence the lazy lookup.
function ns.IsSecret(value)
  local check = _G.issecretvalue
  return type(check) == "function" and check(value) == true
end

---------------------------------------------------------------------------
-- Schema: the single source for defaults, validation, the Options UI and tests
---------------------------------------------------------------------------

ns.schema = {}
ns.settingKeys = {} -- stable display order; pairs(ns.schema) is unordered

local function define(key, spec)
  ns.schema[key] = spec
  ns.settingKeys[#ns.settingKeys + 1] = key
end

local function enum(key, default, values)
  local valueSet = {}
  for _, value in ipairs(values) do
    valueSet[value] = true
  end
  define(key, { type = "enum", default = default, values = values, valueSet = valueSet })
end

local function number(key, default, min, max, step)
  define(key, { type = "number", default = default, min = min, max = max, step = step })
end

local function bool(key, default)
  define(key, { type = "bool", default = default })
end

enum("mode", "cinematic", { "cinematic", "minimal", "disabled" })
enum("lastActiveMode", "cinematic", { "cinematic", "minimal" })
enum("frequency", "always", { "always", "session", "character" })
number("cooldown", 30, 0, 120, 5)
number("duration", 3.5, 1.5, 8, 0.5)
number("fadeIn", 0.8, 0.2, 2.0, 0.1)
number("fadeOut", 1.2, 0.3, 3.0, 0.1)
number("scale", 1.0, 0.5, 2.0, 0.05)
number("textSize", 1.0, 0.7, 1.5, 0.05)
number("posX", 0, -40, 40, 1)
number("posY", 22, -45, 45, 1)
number("opacity", 1.0, 0.2, 1.0, 0.05)
bool("showTerritory", true)
bool("showLevels", true)
bool("showDecor", true)
bool("showEmblem", true)
bool("showDanger", true)
bool("subzones", false)
bool("suppressCombat", true)
bool("suppressRaid", true)
bool("suppressDungeon", false)
bool("suppressBattleground", true)
bool("suppressArena", true)
bool("hideNativeZoneText", true)

ns.defaults = {}
for _, key in ipairs(ns.settingKeys) do
  ns.defaults[key] = ns.schema[key].default
end

-- ns.Validate(key, value) -> ok, cleaned
-- ok=false: the value is unusable (unknown key, wrong type, NaN, secret) and
-- `cleaned` is the default (nil for an unknown key). ok=true: `cleaned` is what
-- should be stored; numbers outside their range are clamped, not rejected.
function ns.Validate(key, value)
  local spec = ns.schema[key]
  if not spec then
    return false, nil
  end
  if ns.IsSecret(value) then
    return false, spec.default
  end
  if spec.type == "bool" then
    if type(value) == "boolean" then
      return true, value
    end
  elseif spec.type == "enum" then
    if type(value) == "string" and spec.valueSet[value] then
      return true, value
    end
  elseif type(value) == "number" and value == value then -- value == value rejects NaN
    return true, math.max(spec.min, math.min(spec.max, value))
  end
  return false, spec.default
end

---------------------------------------------------------------------------
-- Callbacks
---------------------------------------------------------------------------

local callbacks = {}

function ns.RegisterCallback(event, fn)
  local list = callbacks[event]
  if not list then
    list = {}
    callbacks[event] = list
  end
  list[#list + 1] = fn
end

local function reportError(err)
  local getHandler = _G.geterrorhandler
  local handler = type(getHandler) == "function" and getHandler()
  if handler then
    -- A throwing handler must not leave delivery switched off for ever.
    pcall(handler, err)
  end
end

local fireQueue, firstQueued, lastQueued, delivering = {}, 1, 0, false

-- A failing listener goes to the game's error handler and must not stop the
-- remaining listeners or the setting write that triggered it. An event raised
-- by a listener (a re-entrant ns.Set) waits until the current event has reached
-- every listener, so all of them see the events in the order the values were
-- stored and end on the value that is stored.
function ns:Fire(event, ...)
  lastQueued = lastQueued + 1
  fireQueue[lastQueued] = { event = event, count = select("#", ...), ... }
  if delivering then
    return
  end
  delivering = true
  while firstQueued <= lastQueued do
    local entry = fireQueue[firstQueued]
    fireQueue[firstQueued] = nil
    firstQueued = firstQueued + 1
    local list = callbacks[entry.event]
    for index = 1, list and #list or 0 do
      local ok, err = pcall(list[index], unpack(entry, 1, entry.count))
      if not ok then
        reportError(err)
      end
    end
  end
  fireQueue, firstQueued, lastQueued, delivering = {}, 1, 0, false
end

---------------------------------------------------------------------------
-- Saved variables
---------------------------------------------------------------------------

-- Runtime visit/cooldown memory handed to Rules. charVisited is re-pointed at
-- ZonerCharDB.visited by InitSavedVariables; until then a throwaway table
-- keeps every consumer safe.
ns.state = { now = 0, session = {}, lastShown = {}, charVisited = {} }

local function cleanSettings(raw)
  local clean = {}
  local source = type(raw) == "table" and raw or {}
  for _, key in ipairs(ns.settingKeys) do
    local ok, cleaned = ns.Validate(key, source[key])
    -- An explicit if/else, not `ok and cleaned or default`: when the stored
    -- value is a legitimate false the and/or form falls through to the default,
    -- which silently turned every default-true boolean back on at load.
    if ok then
      clean[key] = cleaned
    else
      clean[key] = ns.schema[key].default
    end
  end
  -- toggle must always have a mode to return to
  if clean.mode ~= "disabled" then
    clean.lastActiveMode = clean.mode
  end
  return clean
end

local function cleanVisited(raw)
  local clean = {}
  if type(raw) == "table" then
    local count = 0
    for key, value in pairs(raw) do
      if count >= MAX_VISITED then
        break
      end
      if type(key) == "string" and key ~= "" and value == true then
        clean[key] = true
        count = count + 1
      end
    end
  end
  return clean
end

local function clearTable(tbl)
  for key in pairs(tbl) do
    tbl[key] = nil
  end
end

-- Called once from ADDON_LOADED for this add-on, never at file load (RESEARCH-API
-- 7: the engine only fills the saved globals right before that event). Returns
-- true when ZonerDB did not exist, so the caller can greet a new user.
-- Version 1 is the first layout, so there is nothing older to migrate; unknown
-- keys, wrong types and out-of-range values are repaired field by field. A future
-- migration must read db.schema before cleanSettings and stamp the version only
-- after migrating.
function ns.InitSavedVariables()
  local db = _G.ZonerDB
  local created = type(db) ~= "table"
  if created then
    db = {}
  end
  local settings = cleanSettings(db.settings)
  clearTable(db)
  db.schema = SCHEMA_VERSION
  db.settings = settings
  _G.ZonerDB = db

  local charDB = _G.ZonerCharDB
  if type(charDB) ~= "table" then
    charDB = {}
  end
  local visited = cleanVisited(charDB.visited)
  clearTable(charDB)
  charDB.schema = SCHEMA_VERSION
  charDB.visited = visited
  _G.ZonerCharDB = charDB

  ns.db = db
  ns.charDB = charDB
  ns.state.charVisited = visited
  return created
end

-- Keeps the persisted history under MAX_VISITED. `keepKey` (the entry just
-- committed) is never the one evicted. Returns the number of entries removed.
function ns.TrimVisited(keepKey)
  local visited = ns.state.charVisited
  local count = 0
  for _ in pairs(visited) do
    count = count + 1
  end
  local removed = 0
  for key in pairs(visited) do
    if count - removed <= MAX_VISITED then
      break
    end
    if key ~= keepKey then
      visited[key] = nil
      removed = removed + 1
    end
  end
  return removed
end

---------------------------------------------------------------------------
-- Settings access
---------------------------------------------------------------------------

-- The live settings table (read-only by convention: write through ns.Set so
-- validation and callbacks run). Before initialisation: the defaults.
function ns.GetSettings()
  return ns.db and ns.db.settings or ns.defaults
end

function ns.Get(key)
  local spec = ns.schema[key]
  if not spec then
    return nil
  end
  local value = ns.GetSettings()[key]
  if value == nil then
    return spec.default
  end
  return value
end

-- Writes an already-validated value; returns true if it changed anything.
local function store(key, cleaned)
  local settings = ns.db.settings
  if settings[key] == cleaned then
    return false
  end
  settings[key] = cleaned
  -- Mode and lastActiveMode are written together so a listener on "mode" never
  -- sees them out of step.
  if key == "mode" and cleaned ~= "disabled" and settings.lastActiveMode ~= cleaned then
    settings.lastActiveMode = cleaned
    ns:Fire("SETTING_CHANGED", "lastActiveMode", cleaned)
  end
  ns:Fire("SETTING_CHANGED", key, cleaned)
  return true
end

-- ns.Set(key, value) -> ok, err   (err: "unknown setting" | "invalid value" | "not ready")
function ns.Set(key, value)
  if not ns.schema[key] then
    return false, "unknown setting"
  end
  if not ns.db then
    return false, "not ready"
  end
  local ok, cleaned = ns.Validate(key, value)
  if not ok then
    return false, "invalid value"
  end
  store(key, cleaned)
  return true
end

function ns.SetMode(mode)
  return ns.Set("mode", mode)
end

-- disabled <-> the last cinematic/minimal mode. Returns the mode now in force.
function ns.ToggleEnabled()
  if ns.Get("mode") == "disabled" then
    ns.Set("mode", ns.Get("lastActiveMode"))
  else
    ns.Set("mode", "disabled")
  end
  return ns.Get("mode")
end

-- Settings only; visit history is untouched. Prints its own confirmation so the
-- slash command and the Options button cannot disagree.
function ns.RestoreDefaults()
  if not ns.db then
    return false
  end
  for _, key in ipairs(ns.settingKeys) do
    store(key, ns.schema[key].default)
  end
  ns.Print(L["Settings are back to their defaults."])
  ns:Fire("RESET", "settings")
  return true
end

-- Forgets this character's visit history and the session/cooldown memory.
-- Returns how many zones were forgotten; prints its own confirmation.
function ns.ResetVisits()
  local visited = ns.state.charVisited
  local forgotten = 0
  for key in pairs(visited) do
    visited[key] = nil
    forgotten = forgotten + 1
  end
  ns.Rules.ResetSession(ns.state)
  if forgotten == 1 then
    ns.Print(L["Forgot 1 zone this character had visited."])
  else
    ns.Print(L.Fmt("Forgot %d zones this character had visited.", forgotten))
  end
  ns:Fire("RESET", "visits")
  return forgotten
end

---------------------------------------------------------------------------
-- Chat, payloads, preview
---------------------------------------------------------------------------

-- Formats only when arguments are supplied, so literal text containing "%" is safe.
-- One concatenated string: the game's print joins arguments with a space, plain
-- Lua with a tab.
function ns.Print(message, ...)
  if select("#", ...) > 0 then
    message = string.format(message, ...)
  end
  print(CHAT_PREFIX .. " " .. message)
end

-- The presentation mode: never "disabled", so a preview shown while
-- announcements are off still renders in the last active style.
function ns.EffectiveMode()
  local mode = ns.Get("mode")
  if mode == "disabled" then
    return ns.Get("lastActiveMode")
  end
  return mode
end

-- Builds the Announcer payload (CONTRACT) from a Zone.Get() result. `mode` is
-- the effective mode at hand-over; `followMode` tells the Announcer to resolve it
-- again when the card starts, because a card can wait behind the dip while the
-- player changes the mode.
function ns.MakePayload(info, kind, preview)
  return {
    kind = kind,
    mode = ns.EffectiveMode(),
    followMode = true,
    zone = info.zone,
    subzone = info.subzone,
    territory = info.territory,
    territoryLabel = info.territoryLabel,
    minLevel = info.minLevel,
    maxLevel = info.maxLevel,
    danger = info.danger,
    preview = preview == true,
  }
end

-- Used only when the client reports no zone text (e.g. a preview from the login
-- screen); never fed to Rules and never a real announcement.
local function sampleInfo()
  return {
    zone = L["Sample Vale"],
    subzone = "",
    territory = "contested",
    territoryLabel = L.GlobalOr("CONTESTED_TERRITORY", L["Contested Territory"]),
    minLevel = 20,
    maxLevel = 30,
    danger = false,
  }
end

-- Shows a sample announcement, bypassing Rules. Returns true if it was handed to
-- the Announcer. `silent` omits the "announcements are off" chat line, for the
-- debounced live preview that follows every settled slider change.
function ns.Preview(silent)
  if ns.Get("mode") == "disabled" and not silent then
    ns.Print(L["Announcements are off, so this is a preview only."])
  end
  local announcer = ns.Announcer
  if not (announcer and announcer.Show) then
    return false
  end
  local info = ns.Zone and ns.Zone.Get() or sampleInfo()
  announcer.Show(ns.MakePayload(info, "zone", true))
  return true
end
