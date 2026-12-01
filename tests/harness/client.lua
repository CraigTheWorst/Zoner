-- Strict WoW Forever client model for LuaJIT / Lua 5.1 (HARNESS-ONLY, not the game).
-- Run scripts from the project root: luajit tests/scenarios/<file>.lua
--
-- Strictness (never weaken to make a test pass):
--   * widget methods and events are gated by the generated documentation inventory
--   * C_* namespaces and global functions exist only when documented AND modelled;
--     a documented-but-unmodelled one raises, so a new API use cannot pass silently
--   * Blizzard's own frames are protected for protected-annotated methods
--   * UnregisterEvent / UnregisterAllEvents always raise (contract: never used)
--   * secret values raise on comparison, arithmetic, concatenation, indexing, tostring
local API = dofile("tests/harness/widget_api.lua")
local Widgets = dofile("tests/harness/widgets.lua")
local Saved = dofile("tests/harness/saved.lua")

local H = {}
H.__index = H
H.Saved = Saved

-- enUS values of the GlobalStrings the add-on reads. The export in reference/ does
-- not contain GlobalStrings, so these are UNVERIFIED test data. Tests override them.
H.GLOBAL_STRINGS = {
  SANCTUARY_TERRITORY = "Sanctuary", CONTESTED_TERRITORY = "Contested Territory",
  FREE_FOR_ALL_TERRITORY = "Free-For-All Territory", COMBAT_ZONE = "Combat Zone",
  FACTION_CONTROLLED_TERRITORY = "%s Territory", FACTION_ALLIANCE = "Alliance",
  FACTION_HORDE = "Horde", UNIT_LEVEL_TEMPLATE = "Level %d", LEVEL = "Level",
  STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF",
}

-- Globals the documentation cannot list because they are engine primitives or
-- Blizzard Lua, each modelled below: CreateFrame/CreateFont/hooksecurefunc/
-- geterrorhandler/print are native and omitted from the generated docs; Settings.*
-- is Lua in Blizzard_Settings_Shared.
local ENGINE_ALLOWED = { CreateFrame = true, CreateFont = true, hooksecurefunc = true,
  geterrorhandler = true, print = true, CreateColor = true }

local EPSILON = 1e-9

local function newSecret(client, realType)
  local function refuse() error("attempt to use a secret value", 2) end
  local secret = setmetatable({}, {
    __lt = refuse, __le = refuse, __add = refuse, __sub = refuse, __mul = refuse, __div = refuse,
    __mod = refuse, __pow = refuse, __unm = refuse, __concat = refuse, __len = refuse,
    __index = refuse, __newindex = refuse, __call = refuse, __tostring = refuse,
  })
  client.secrets[secret] = realType
  return secret
end

local function strictNamespace(client, name, implemented)
  local documented = assert(API.namespaces[name], name .. " is not a documented namespace")
  for key in pairs(implemented) do
    assert(documented[key], "harness models undocumented " .. name .. "." .. key)
  end
  return setmetatable(implemented, { __index = function(_, key)
    if documented[key] then
      Widgets.violate(client, "Documented but unmodelled API " .. name .. "." .. tostring(key))
    end
    Widgets.violate(client, "Undocumented API " .. name .. "." .. tostring(key))
  end })
end

local function copyTable(source)
  local copy = {}
  for key, value in pairs(source) do copy[key] = value end
  return copy
end

function H.new(opts)
  opts = opts or {}
  local client = setmetatable({
    objects = {}, timers = {}, timerSeq = 0, now = opts.startTime or 1000, violations = {},
    luaErrors = {}, updateInstalls = 0, hookCount = 0, chat = {}, secrets = {},
    protectedCalls = {}, nilReads = {}, globalWrites = {}, locale = opts.locale or "enUS",
    physical = { opts.width or 1920, opts.height or 1080 }, uiScale = opts.uiScale or 1,
    uiModel = opts.uiModel or "units768", files = {},
    -- the simulated world; tests change these between events
    zone = "Elwynn Forest", subzone = "", pvp = { "friendly", false, "Alliance" },
    mapID = 37, levels = { 1, 10, 0, 0, n = 4 }, playerLevel = 5, combat = false,
    affecting = false, instance = "none", battleground = false, arena = false,
    fontFailure = false,
  }, H)
  local env = {}
  client.env = env
  env._G = env

  -- Lua standard library as the client exposes it (no os, io, debug, require).
  for _, key in ipairs({ "assert", "error", "ipairs", "pairs", "next", "select", "tonumber",
    "unpack", "pcall", "xpcall", "setmetatable", "getmetatable", "rawget", "rawset",
    "rawequal" }) do
    env[key] = _G[key]
  end
  env.math, env.string, env.table = copyTable(math), copyTable(string), copyTable(table)
  env.type = function(value)
    local realType = client.secrets[value]
    if realType then return realType end
    return type(value)
  end
  env.issecretvalue = function(value) return client.secrets[value] ~= nil end
  env.tostring = function(value)
    if client.secrets[value] then error("attempt to use a secret value", 2) end
    return tostring(value)
  end

  setmetatable(env, {
    __index = function(_, key)
      if type(key) == "string" then
        if API.globals[key] and not ENGINE_ALLOWED[key] then
          Widgets.violate(client, "Documented but unmodelled global function " .. key)
        end
        if API.namespaces[key] then
          Widgets.violate(client, "Documented but unmodelled namespace " .. key)
        end
        client.nilReads[key] = (client.nilReads[key] or 0) + 1
      end
      return nil
    end,
    __newindex = function(self, key, value)
      client.globalWrites[tostring(key)] = true
      rawset(self, key, value)
    end,
  })

  -- Time, errors, chat -------------------------------------------------------
  env.GetTime = function() return client.now end
  env.GetLocale = function() return client.locale end
  env.geterrorhandler = function()
    return function(err) client.luaErrors[#client.luaErrors + 1] = tostring(err) end
  end
  env.print = function(...)
    local parts = {}
    for index = 1, select("#", ...) do parts[index] = tostring((select(index, ...))) end
    client.chat[#client.chat + 1] = table.concat(parts, " ")
  end
  env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) client.chat[#client.chat + 1] = text end }

  -- Screen -----------------------------------------------------------------
  env.GetPhysicalScreenSize = function() return client.physical[1], client.physical[2] end

  -- World reads (documented functions) -------------------------------------
  env.GetZoneText = function() return client.zone end
  env.GetSubZoneText = function() return client.subzone end
  env.UnitLevel = function(unit)
    if unit == "player" then return client.playerLevel end
    return nil
  end
  env.UnitFactionGroup = function() return "Alliance", "Alliance" end
  env.IsInInstance = function() return client.instance ~= "none", client.instance end
  env.InCombatLockdown = function() return client.combat end
  env.UnitAffectingCombat = function() return client.affecting end

  env.C_Timer = strictNamespace(client, "C_Timer", { After = function(delay, callback)
    assert(type(delay) == "number" and type(callback) == "function", "C_Timer.After(number, function)")
    client.timerSeq = client.timerSeq + 1
    client.timers[#client.timers + 1] = { at = client.now + delay, seq = client.timerSeq, fn = callback }
  end })
  env.C_Map = strictNamespace(client, "C_Map", {
    GetBestMapForUnit = function() return client.mapID end,
    GetMapLevels = function()
      if not client.levels then return end
      return unpack(client.levels, 1, client.levels.n or 4)
    end,
  })
  env.C_PvP = strictNamespace(client, "C_PvP", {
    GetZonePVPInfo = function()
      if not client.pvp then return end
      return unpack(client.pvp, 1, 3)
    end,
    IsBattleground = function() return client.battleground end,
    IsArena = function() return client.arena end,
  })
  env.C_AddOns = strictNamespace(client, "C_AddOns", {
    GetAddOnMetadata = function(name, field)
      if name == "Zoner" and field == "Version" then return "1.0.0" end
    end,
  })

  -- Frames -------------------------------------------------------------------
  env.CreateFrame = function(kind, name, parent, template)
    if template and template:find("Secure") then
      Widgets.violate(client, "Secure template forbidden: " .. template)
    end
    if template and template ~= "UIPanelButtonTemplate" then
      Widgets.violate(client, "Unmodelled template " .. template)
    end
    return Widgets.new(client, kind, name, parent or env.UIParent, true)
  end
  env.CreateFont = function(name)
    if rawget(env, name) then error("CreateFont: global '" .. name .. "' already exists", 2) end
    return Widgets.new(client, "Font", name, nil, true)
  end
  env.UIParent = Widgets.new(client, "Frame", "UIParent", nil, false)
  env.UIParent.protected = true
  client:layoutUIParent()
  env.GameTooltip = Widgets.new(client, "GameTooltip", "GameTooltip", env.UIParent, false)
  if not opts.noNativeZoneText then
    env.ZoneTextFrame = Widgets.new(client, "Frame", "ZoneTextFrame", env.UIParent, false)
    env.SubZoneTextFrame = Widgets.new(client, "Frame", "SubZoneTextFrame", env.UIParent, false)
    env.ZoneTextFrame.shown, env.SubZoneTextFrame.shown = false, false
  end
  env.UISpecialFrames, env.SlashCmdList = {}, {}

  -- CreateColor is Blizzard Lua (Blizzard_SharedXMLBase/Color.lua:3), absent from the generated docs. It returns a
  -- table with r, g, b, a (SetRGBA); only those fields matter here. (MOD, T13: Options.lua's wash gradient.)
  env.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
  if not opts.noGlobalStrings then
    for key, value in pairs(opts.globalStrings or H.GLOBAL_STRINGS) do env[key] = value end
  end
  if not opts.noSettings then
    env.SettingsPanel = Widgets.new(client, "Frame", "SettingsPanel", env.UIParent, false)
    -- SettingsPanelMixin:Close is Blizzard Lua (Blizzard_SettingsPanel.lua:256-262), absent from the generated
    -- docs, so it is a plain field on the model, not a documented widget method.
    env.SettingsPanel.Close = function(panel)
      client.settingsCloseCalls = (client.settingsCloseCalls or 0) + 1
      panel:Hide()
    end
    env.Settings = {
      RegisterCanvasLayoutCategory = function(frame, name)
        assert(type(frame) == "table" and frame.kind == "Frame" and type(name) == "string")
        client.settingsCanvas = frame
        return { ID = 123, name = name }
      end,
      RegisterAddOnCategory = function(category)
        assert(type(category) == "table" and category.ID)
        client.settingsCategory = category
      end,
      OpenToCategory = function(id) client.settingsOpened = id end,
    }
  end
  env.hooksecurefunc = function(target, key, hook)
    if type(target) == "string" then target, key, hook = env, target, key end
    local original = assert(target[key], "hooksecurefunc: nothing to hook")
    target[key] = function(...) local result = original(...); hook(...); return result end
  end

  -- SavedVariables as the client hands them over before ADDON_LOADED.
  env.ZonerDB, env.ZonerCharDB = opts.account, opts.character
  client.baseline = {}
  for key in pairs(env) do client.baseline[key] = true end
  client.baseline.ZonerDB, client.baseline.ZonerCharDB = nil, nil
  client.globalWrites = {}
  return client
end

function H:layoutUIParent()
  local physW, physH = self.physical[1], self.physical[2]
  local height
  if self.uiModel == "pixel" then
    height = physH / self.uiScale -- model B: 1 unit is 1 pixel at scale 1.0
  else
    height = 768 / self.uiScale   -- model A: Blizzard's 768-unit reference height
  end
  local ui = self.env.UIParent
  ui.height, ui.width, ui.scale = height, height * physW / physH, self.uiScale
end

function H:setScreen(width, height, uiScale)
  self.physical = { width, height }
  self.uiScale = uiScale or self.uiScale
  self:layoutUIParent()
end

function H:secret(realType) return newSecret(self, realType or "number") end

-- Loading and event flow ---------------------------------------------------------
function H:tocFiles(root)
  local files = {}
  for line in io.lines(root .. "/Zoner.toc") do
    local trimmed = line:match("^%s*(.-)%s*$")
    if trimmed ~= "" and trimmed:sub(1, 1) ~= "#" then files[#files + 1] = trimmed end
  end
  return files
end

-- Loads every TOC file in order with the (addonName, addonTable) varargs.
function H:load(root)
  root = root or os.getenv("WF_ADDON") or "addon/Zoner"
  self.ns, self.files = {}, self:tocFiles(root)
  for _, file in ipairs(self.files) do
    if not file:match("%.lua$") then error("TOC lists an unsupported file type: " .. file) end
    local chunk, err = loadfile(root .. "/" .. file)
    if not chunk then error("cannot load " .. file .. ": " .. tostring(err), 0) end
    setfenv(chunk, self.env)
    chunk("Zoner", self.ns)
  end
  return self.ns
end

-- Fires an event to every frame registered for it, in creation order. Handler
-- errors propagate (no pcall) so the calling test fails with a real traceback.
function H:emit(event, ...)
  assert(API.events[event], "harness emitted undocumented event " .. event)
  local targets = {}
  for _, object in ipairs(self.objects) do
    if object.events[event] and object.scripts.OnEvent then targets[#targets + 1] = object end
  end
  for _, object in ipairs(targets) do object.scripts.OnEvent(object, event, ...) end
  return #targets
end

local function nextDueTimer(client, limit)
  local best, bestIndex
  for index, timer in ipairs(client.timers) do
    if timer.at <= limit + EPSILON
      and (not best or timer.at < best.at or (timer.at == best.at and timer.seq < best.seq)) then
      best, bestIndex = timer, index
    end
  end
  return best, bestIndex
end

local function runTimers(client, limit)
  while true do
    local timer, index = nextDueTimer(client, limit)
    if not timer then return end
    table.remove(client.timers, index)
    if timer.at > client.now then client.now = timer.at end
    local ok, err = xpcall(timer.fn, debug.traceback)
    if not ok then
      client.luaErrors[#client.luaErrors + 1] = "C_Timer callback: " .. tostring(err)
      error(err, 0)
    end
  end
end

-- One rendered frame: timers due by then, then OnUpdate of every visible frame.
function H:frame(step)
  local target = self.now + step
  runTimers(self, target)
  self.now = target
  local active = {}
  for _, object in ipairs(self.objects) do
    if object.scripts.OnUpdate then active[#active + 1] = object end
  end
  for _, object in ipairs(active) do
    local handler = object.scripts.OnUpdate
    if handler and object:IsVisible() then handler(object, step) end
  end
end

-- Advances the clock by `seconds` in frames of `step` (default 1/60).
function H:advance(seconds, step)
  step = step or (1 / 60)
  local remaining = seconds
  while remaining > EPSILON do
    local slice = math.min(step, remaining)
    self:frame(slice)
    remaining = remaining - slice
  end
  runTimers(self, self.now)
end

-- ADDON_LOADED -> PLAYER_LOGIN -> PLAYER_ENTERING_WORLD, then the debounce.
function H:boot(reload)
  self:emit("ADDON_LOADED", "Zoner")
  self:emit("PLAYER_LOGIN")
  self:emit("PLAYER_ENTERING_WORLD", not reload, reload and true or false)
  self:advance(0.25)
end

function H:setZone(zone, subzone) self.zone, self.subzone = zone, subzone or "" end

-- A settled zone change as the client reports it.
function H:visit(zone, subzone, event)
  self:setZone(zone, subzone)
  self:emit(event or "ZONE_CHANGED_NEW_AREA")
  self:advance(0.25)
end

-- Runs a chat command through the add-on's registered slash handler(s).
function H:chat_command(text)
  local word, rest = text:match("^(%S+)%s*(.*)$")
  for key, value in pairs(self.env) do
    local name = type(key) == "string" and key:match("^SLASH_(%u[%u%d_]-)%d+$")
    if name and value == word then
      local handler = assert(self.env.SlashCmdList[name], "slash alias without handler: " .. name)
      handler(rest)
      return true
    end
  end
  return false
end

function H:chatText() return table.concat(self.chat, "\n") end

-- SavedVariables: what the client would write at logout ----------------------
function H:logout()
  return Saved.encode(rawget(self.env, "ZonerDB")), Saved.encode(rawget(self.env, "ZonerCharDB"))
end

-- A fresh Lua state (as /reload or a new session) reading the saved text back.
-- `overrides` replaces fields of the original constructor options.
function H:relaunch(overrides, accountText, characterText)
  local opts = copyTable(self.opts or {})
  for key, value in pairs(overrides or {}) do opts[key] = value end
  if accountText == nil then accountText, characterText = self:logout() end
  opts.account, opts.character = Saved.decode(accountText), Saved.decode(characterText)
  local fresh = H.new(opts)
  fresh.opts = opts
  fresh.zone, fresh.subzone, fresh.pvp, fresh.levels = self.zone, self.subzone, self.pvp, self.levels
  fresh.mapID, fresh.playerLevel = self.mapID, self.playerLevel
  fresh.now = self.now + 1
  return fresh
end

-- Convenience: construct, load and (unless opts.noBoot) boot in one call.
function H.start(opts)
  opts = opts or {}
  local client = H.new(opts)
  client.opts = opts
  if opts.beforeLoad then opts.beforeLoad(client) end
  client:load()
  if not opts.noBoot then client:boot(opts.reload) end
  return client
end

-- Assertions the runner applies after every test ---------------------------------
function H:assertClean()
  if #self.violations > 0 then error("strictness violations: " .. table.concat(self.violations, "; "), 0) end
  if #self.luaErrors > 0 then error("Lua errors: " .. table.concat(self.luaErrors, "; "), 0) end
end

function H:onUpdateCount()
  local count = 0
  for _, object in ipairs(self.objects) do
    if object.scripts.OnUpdate then count = count + 1 end
  end
  return count
end

function H:idle()
  for _, object in ipairs(self.objects) do
    if object.scripts.OnUpdate then
      error("OnUpdate still installed on " .. tostring(object.name or object.kind), 0)
    end
  end
end

function H:registeredEvents()
  local list = {}
  for _, object in ipairs(self.objects) do
    for event in pairs(object.events) do list[#list + 1] = event end
  end
  table.sort(list)
  return list
end

-- Globals the add-on added, minus the contract's whitelist. ZonerSettingsFrame
-- is a deliberately named frame (UISpecialFrames needs a global name for Esc-close);
-- ZonerFont* are named font objects: CreateFont(name) creates a global by design
-- of the client API, so the prefix is the only containment available (report N-02).
local ALLOWED_LEAK = { Zoner = true, ZonerDB = true, ZonerCharDB = true,
  ZonerSettingsFrame = true, ZonerFontTitle = true, ZonerFontBody = true,
  ZonerFontSmall = true, ZonerFontMuted = true,
  SLASH_ZONER1 = true, SLASH_ZONERZN1 = true }
function H:leaks()
  local leaks, seen = {}, {}
  local function consider(key)
    key = tostring(key)
    if not seen[key] and not self.baseline[key] and not ALLOWED_LEAK[key] then
      seen[key] = true
      leaks[#leaks + 1] = key
    end
  end
  for key in pairs(self.env) do consider(key) end
  for key in pairs(self.globalWrites) do consider(key) end
  table.sort(leaks)
  return leaks
end

return H
