-- MOD soak/fuzz: random sessions through the strict harness. AUTOMATED, harness-only (no in-game evidence).
-- Run: luajit tests/fuzz/fuzz_session.lua [firstSeed] [seedCount] [stepsPerSeed]
-- Invariants checked after EVERY action: no Lua error, no strictness violation (undocumented API call).
-- Invariants checked at the end of each seed after the client is left alone for 30 s:
--   no OnUpdate installed, no pending timers, frame/texture count did not grow after warm-up,
--   at most ONE announcement frame ever existed, settings still validate against the schema.
local H = dofile("tests/harness/client.lua")

local firstSeed = tonumber(arg and arg[1]) or 1
local seedCount = tonumber(arg and arg[2]) or 200
local steps = tonumber(arg and arg[3]) or 300

local ZONES = {
  "Elwynn Forest", "Westfall", "Zul'Gurub", "Küstenstraße", "Un'Goro Crater", "Dun Morogh", "Ironforge", "Orgrimmar",
  "The Sunken Temple of the Forgotten Zoners and Lost Pilgrims", "Тирисфальские леса", "艾尔文森林", "A", "   ", "",
  string.rep("W", 120), "Ƒoo Bar", "Tirisfal Glades",
}
local SUBZONES = { "", "", "", "Goldshire", "Northshire Abbey", "Lion's Pride Inn", "Ƒoo", string.rep("s", 80) }
local PVP = {
  { "friendly", false, "Alliance" }, { "hostile", false, "Horde" }, { "contested", false, nil }, { "sanctuary", false, nil },
  { "arena", false, nil }, { "combat", false, nil }, { "friendly", false, "" }, { "", false, nil }, { "weird", true, "X" }, false,
}
local LEVELS = {
  { 1, 10, 0, 0, n = 4 }, { 10, 20, 0, 0, n = 4 }, { 0, 0, 0, 0, n = 4 }, { 40, 30, 0, 0, n = 4 }, { 60, 70, 1, 2, n = 4 },
  { nil, nil, n = 0 }, { 1e9, 1e9, 0, 0, n = 4 }, { -5, 10, 0, 0, n = 4 },
}
local EVENTS = { "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }
local COMMANDS = { "", "toggle", "preview", "minimal", "cinematic", "status", "reset", "reset confirm", "help", "bogus",
  "RESET   CONFIRM", "|cffff0000red|r", string.rep("x", 300), "toggle toggle", "  preview  " }
local SCREENS = { { 1280, 720, 1 }, { 1920, 1080, 1 }, { 2560, 1440, 0.64 }, { 3840, 2160, 1.2 }, { 3440, 1440, 1 }, { 800, 600, 0.64 } }
local INSTANCES = { "none", "party", "raid", "pvp", "arena", "scenario", "interior", "weird" }

local function pick(list) return list[math.random(#list)] end

local function randomValue(spec)
  local roll = math.random(10)
  if roll == 1 then return nil end
  if roll == 2 then return (spec.type == "bool") and "yes" or true end
  if roll == 3 then return 0 / 0 end
  if roll == 4 then return 1e300 end
  if roll == 5 then return {} end
  if spec.type == "bool" then return math.random(2) == 1 end
  if spec.type == "enum" then return math.random(5) == 1 and "nope" or pick(spec.values) end
  return spec.min + (spec.max - spec.min) * math.random() * (math.random(8) == 1 and 3 or 1) - (math.random(8) == 1 and 5 or 0)
end

local failures, totalSteps = 0, 0
local activity = { announcements = 0, chatLines = 0, timers = 0, frames = 0 }

local function runSeed(seed)
  math.randomseed(seed)
  local c = H.start({ width = 1920, height = 1080 })
  local ns = c.env.Zoner
  assert(ns, "debug handle missing")
  -- Build both lazy UIs before measuring: a per-Lua-state exact bound, not a
  -- 500-object allowance that can conceal several leaked announcement frames.
  ns.Options.Open(); ns.Options.Close(); c:advance(40)
  local warmObjects = #c.objects
  local log = {}
  local function act(name, fn)
    log[#log + 1] = name
    if #log > 12 then table.remove(log, 1) end
    local ok, err = pcall(fn)
    totalSteps = totalSteps + 1
    if not ok then error("seed " .. seed .. " action '" .. name .. "' raised: " .. tostring(err) .. "\nlast actions: " .. table.concat(log, " > "), 0) end
    local clean, why = pcall(c.assertClean, c)
    if not clean then error("seed " .. seed .. " after '" .. name .. "': " .. tostring(why) .. "\nlast actions: " .. table.concat(log, " > "), 0) end
  end

  for step = 1, steps do
    local roll = math.random(100)
    if roll <= 22 then
      act("visit", function() c:visit(pick(ZONES), pick(SUBZONES), pick(EVENTS)) end)
    elseif roll <= 34 then
      act("advance", function() c:advance(math.random() * 6, 0.02 + math.random() * 0.3) end)
    elseif roll <= 40 then
      act("pvp/levels", function()
        c.pvp = pick(PVP); c.levels = pick(LEVELS); c.playerLevel = math.random(1, 80)
        c.mapID = (math.random(6) == 1) and nil or math.random(1, 2000)
      end)
    elseif roll <= 48 then
      act("env", function()
        c.combat = math.random(3) == 1; c.affecting = math.random(4) == 1
        c.instance = pick(INSTANCES); c.battleground = c.instance == "pvp"; c.arena = c.instance == "arena"
        c:emit(c.combat and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
      end)
    elseif roll <= 62 then
      act("set", function()
        local key = pick(ns.settingKeys)
        ns.Set(key, randomValue(ns.schema[key]))
      end)
    elseif roll <= 72 then
      act("slash", function() c:chat_command("/zoner " .. pick(COMMANDS)) end)
    elseif roll <= 76 then
      act("screen", function()
        local s = pick(SCREENS); c:setScreen(s[1], s[2], s[3])
        c:emit(math.random(2) == 1 and "DISPLAY_SIZE_CHANGED" or "UI_SCALE_CHANGED")
      end)
    elseif roll <= 82 then
      act("world", function()
        local r = math.random(4)
        if r == 1 then c:emit("PLAYER_ENTERING_WORLD", false, true)
        elseif r == 2 then c:emit("PLAYER_ENTERING_WORLD", true, false)
        elseif r == 3 then c:emit("PLAYER_LEAVING_WORLD")
        else c:emit("PLAYER_ENTERING_WORLD", false, false) end
        c:advance(math.random() * 0.5)
      end)
    elseif roll <= 86 then
      act("empty zone burst", function()
        c.zone = ""; for _ = 1, math.random(1, 10) do c:emit(pick(EVENTS)) end
        c:advance(math.random() * 0.6); c.zone = pick(ZONES)
      end)
    elseif roll <= 90 then
      act("options", function()
        if ns.Options then if math.random(2) == 1 then ns.Options.Open() else ns.Options.Close() end end
      end)
    elseif roll <= 93 then
      act("save/reload", function()
        local fresh = c:relaunch({}); fresh:load(); fresh:boot(math.random(2) == 1)
        c = fresh; ns = c.env.Zoner
        ns.Options.Open(); ns.Options.Close(); ns.Preview(true); c:advance(40)
        warmObjects = #c.objects
      end)
    elseif roll <= 96 then
      act("restore/reset", function() if math.random(2) == 1 then ns.RestoreDefaults() else ns.ResetVisits() end end)
    else
      act("burst", function()
        for _ = 1, 60 do c:setZone(pick(ZONES), pick(SUBZONES)); c:emit(pick(EVENTS)) end
        c:advance(0.1 + math.random())
      end)
    end
    if #c.objects ~= warmObjects then error("object growth after full warm-up at seed " .. seed, 0) end
  end

  -- leave the client alone: everything must come to rest
  act("rest", function() c.combat, c.affecting = false, false; c.zone = "Westfall"; c:advance(40, 0.25) end)
  local okIdle, why = pcall(c.idle, c)
  if not okIdle then error("seed " .. seed .. ": " .. tostring(why), 0) end
  if #c.timers ~= 0 then error("seed " .. seed .. ": " .. #c.timers .. " timers still pending after 40 s of rest", 0) end
  -- every setting still passes the schema's own validation
  for _, key in ipairs(ns.settingKeys) do
    local ok = ns.Validate(key, ns.Get(key))
    if not ok then error("seed " .. seed .. ": stored setting " .. key .. " is invalid: " .. tostring(ns.Get(key)), 0) end
  end
  -- the visit history stays bounded
  local count = 0
  for _ in pairs(ns.state.charVisited) do count = count + 1 end
  if count > ns.MAX_VISITED then error("seed " .. seed .. ": visit history exceeded its cap: " .. count, 0) end
  -- no object growth beyond warm-up (frames are built once; the settings window is the only late builder)
  if #c.objects ~= warmObjects then
    error("seed " .. seed .. ": object count grew from " .. warmObjects .. " to " .. #c.objects, 0)
  end
  local announcementFrames = 0
  for _, object in ipairs(c.objects) do
    if object.kind == "Frame" and object.owned and object.parent == c.env.UIParent then
      local strings = 0
      for _, child in ipairs(object.children) do if child.kind == "FontString" then strings = strings + 1 end end
      if strings >= 4 then announcementFrames = announcementFrames + 1 end
    end
  end
  assert(announcementFrames == 1, "expected exactly one announcement frame")
  activity.announcements = activity.announcements + c.updateInstalls
  activity.chatLines = activity.chatLines + #c.chat
  activity.frames = activity.frames + #c.objects
  return #c.objects
end

for seed = firstSeed, firstSeed + seedCount - 1 do
  local ok, err = pcall(runSeed, seed)
  if not ok then
    failures = failures + 1
    print("FAIL " .. tostring(err))
    if failures >= 5 then break end
  end
end
print(string.format("fuzz: seeds %d..%d, %d actions executed, %d failing seeds", firstSeed, firstSeed + seedCount - 1, totalSteps, failures))
print(string.format("activity proof (final client per seed only): %d OnUpdate installs (includes settings tweens), %d chat lines, %d objects", activity.announcements, activity.chatLines, activity.frames))
if activity.announcements == 0 then print("FAIL fuzz never played an announcement: the test is not exercising the add-on"); os.exit(1) end
os.exit(failures == 0 and 0 or 1)
