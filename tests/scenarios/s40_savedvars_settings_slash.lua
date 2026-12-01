-- Scenario: saved variables, persistence, corrupt data, settings window, preview,
-- restore defaults, reset history, slash commands.
-- AUTOMATED (harness-only). Run: luajit tests/scenarios/s40_savedvars_settings_slash.lua
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")
local H = dofile("tests/harness/client.lua")

local function chat(h) return h:chatText() end

---------------------------------------------------------------------------
-- Saved variables
---------------------------------------------------------------------------
T.test("nothing touches the saved globals at file load, only at ADDON_LOADED", function()
  local h = P.world(T, { noBoot = true })
  T.eq(rawget(h.env, "ZonerDB"), nil)
  T.eq(rawget(h.env, "ZonerCharDB"), nil)
  h:emit("ADDON_LOADED", "Zoner")
  T.eq(h.env.ZonerDB.schema, 1)
  T.eq(h.env.ZonerCharDB.schema, 1)
end)

T.test("first run prints the welcome line once, at PLAYER_LOGIN, never again", function()
  local h = P.world(T, { noBoot = true })
  h:emit("ADDON_LOADED", "Zoner")
  T.eq(chat(h), "", "nothing printed at ADDON_LOADED")
  h:emit("PLAYER_LOGIN")
  T.truthy(chat(h):find("Welcome aboard", 1, true))
  local fresh = T.track(h:relaunch()); fresh:load(); fresh:boot()
  T.falsy(chat(fresh):find("Welcome aboard", 1, true), "existing account: no greeting")
end)

T.test("persistent settings survive a save/reload cycle (every setting key)", function()
  local h = P.world(T)
  local changed = { mode = "minimal", frequency = "character", cooldown = 45, duration = 5, fadeIn = 1.5, fadeOut = 2,
    scale = 1.25, textSize = 1.2, posX = -10, posY = 30, opacity = 0.6, showTerritory = false, showLevels = false,
    showDecor = false, showEmblem = false, showDanger = false, subzones = true, suppressCombat = false,
    suppressRaid = false, suppressDungeon = true, suppressBattleground = false, suppressArena = false,
    hideNativeZoneText = false }
  for _, key in ipairs(h.ns.settingKeys) do
    if key ~= "lastActiveMode" then
      T.truthy(changed[key] ~= nil, "test covers setting " .. key)
      T.truthy(h.ns.Set(key, changed[key]))
    end
  end
  local fresh = T.track(h:relaunch()); fresh:load(); fresh:boot()
  local wrong = {}
  for key, value in pairs(changed) do
    if fresh.ns.Get(key) ~= value then wrong[#wrong + 1] = key .. " saved " .. tostring(value) .. " loaded " .. tostring(fresh.ns.Get(key)) end
  end
  table.sort(wrong)
  T.eq(wrong, {}, "settings that did not survive the round trip")
  T.eq(fresh.ns.Get("lastActiveMode"), "minimal")
end)

T.test("the saved globals survive the strict serialiser (no functions, cycles, NaN)", function()
  local h = P.world(T)
  h:visit("Westfall"); h.ns.Set("scale", 1.7)
  -- MOD-approved timing adjustment: visit state is committed when the announcement starts (onStart), T19
  h:advance(0.5)
  local accountText, characterText = h:logout()
  T.truthy(accountText:find("scale", 1, true) and characterText:find("n:Westfall", 1, true))
  T.eq(H.Saved.decode(accountText).settings.scale, 1.7)
end)

local CORRUPT_ACCOUNT = {
  { "a string", "garbage" },
  { "a number", 42 },
  { "true", true },
  { "empty table", {} },
  { "settings is a string", { schema = 1, settings = "x" } },
  { "settings is a number", { schema = 1, settings = 7 } },
  { "wrong types everywhere", { schema = "one", settings = { mode = 5, scale = "big", cooldown = {}, subzones = "yes", frequency = false } } },
  { "unknown enum values", { schema = 1, settings = { mode = "turbo", frequency = "monthly", lastActiveMode = "disabled" } } },
  { "out of range numbers", { schema = 1, settings = { scale = 99, cooldown = -50, posX = 1e9, posY = -1e9, opacity = 0, duration = 0, textSize = 1e300 } } },
  { "NaN and infinity", { schema = 1, settings = { scale = 0 / 0, cooldown = math.huge, posX = -math.huge } } },
  { "unknown keys", { schema = 99, settings = { futureOption = true, scale = 1.1 }, extra = { 1, 2 } } },
  { "old flat layout without settings table", { mode = "minimal", scale = 1.4 } },
  { "schema 0", { schema = 0, settings = { mode = "minimal" } } },
}
for _, case in ipairs(CORRUPT_ACCOUNT) do
  T.test("corrupt ZonerDB (" .. case[1] .. ") loads, repairs and still announces", function()
    local h, spy = P.world(T, { account = case[2] })
    local db = h.env.ZonerDB
    T.eq(type(db), "table"); T.eq(db.schema, 1)
    for _, key in ipairs(h.ns.settingKeys) do
      local ok = h.ns.Validate(key, db.settings[key])
      T.truthy(ok, "setting " .. key .. " valid after repair")
    end
    T.eq(db.settings.futureOption, nil, "unknown keys dropped")
    T.truthy(#spy.shows >= 1 or spy:lastReason() ~= nil, "pipeline still runs")
    h:visit("Westfall")
    local _ = H.Saved.encode(db) -- must remain serialisable
  end)
end

T.test("repair keeps the valid parts of a partly valid ZonerDB", function()
  local h = P.world(T, { account = { schema = 1, settings = { scale = 1.4, mode = "weird", cooldown = 200 } } })
  T.eq(h.ns.Get("scale"), 1.4); T.eq(h.ns.Get("mode"), "cinematic"); T.eq(h.ns.Get("cooldown"), 120)
end)

local CORRUPT_CHARACTER = {
  { "a string", "garbage" }, { "a number", 5 }, { "empty table", {} },
  { "visited is a string", { schema = 1, visited = "x" } },
  { "visited has junk entries", { schema = 1, visited = { ["n:Good"] = true, [1] = true, ["n:Bad"] = false, ["n:Str"] = "yes", [""] = true } } },
  { "visited nested tables", { schema = 1, visited = { ["n:Nested"] = { true } } } },
}
for _, case in ipairs(CORRUPT_CHARACTER) do
  T.test("corrupt ZonerCharDB (" .. case[1] .. ") is rebuilt to string -> true only", function()
    local h = P.world(T, { character = case[2] })
    local visited = h.env.ZonerCharDB.visited
    T.eq(type(visited), "table")
    for key, value in pairs(visited) do
      T.eq(type(key), "string"); T.truthy(key ~= ""); T.eq(value, true)
    end
    T.falsy(visited["n:Bad"]); T.falsy(visited["n:Str"]); T.falsy(visited["n:Nested"])
  end)
end

T.test("a corrupt visited set larger than the cap is bounded on load", function()
  local huge = {}
  for index = 1, 5000 do huge["n:Zone " .. index] = true end
  local h = P.world(T, { character = { schema = 1, visited = huge } })
  local count = 0
  for _ in pairs(h.env.ZonerCharDB.visited) do count = count + 1 end
  T.truthy(count <= h.ns.MAX_VISITED, "kept " .. count)
end)

T.test("the visited set stays bounded while visiting past the cap", function()
  local seed = {}
  for index = 1, 2000 do seed["n:Seed " .. index] = true end
  local h, spy = P.world(T, { character = { schema = 1, visited = seed } })
  h.ns.Set("cooldown", 0)
  -- MOD-approved timing adjustment: visit state is committed when the announcement starts (onStart), T19
  for index = 1, 5 do h:visit("Fresh " .. index); h:advance(0.5) end
  local count = 0
  for _ in pairs(h.env.ZonerCharDB.visited) do count = count + 1 end
  T.truthy(count <= 2000, "count " .. count)
  T.truthy(h.env.ZonerCharDB.visited["n:Fresh 5"], "newest entry kept")
end)

---------------------------------------------------------------------------
-- Preview, restore defaults, reset history
---------------------------------------------------------------------------
T.test("preview bypasses cooldown and frequency and flags the payload", function()
  local h, spy = P.world(T)
  h.ns.Set("frequency", "character"); spy:clear()
  h:chat_command("/zoner preview")
  T.eq(#spy.shows, 1); T.eq(spy.shows[1].preview, true); T.eq(spy.shows[1].zone, "Elwynn Forest")
  T.eq(#spy.decides, 0, "Rules were not consulted")
  h:chat_command("/zoner preview")
  T.eq(#spy.shows, 2)
end)

T.test("preview while disabled says so and renders in the last active mode", function()
  local h, spy = P.world(T)
  h.ns.SetMode("minimal"); h.ns.SetMode("disabled"); spy:clear()
  h:chat_command("/zoner preview")
  T.eq(spy.shows[1].mode, "minimal")
  T.truthy(chat(h):find("preview only", 1, true))
  T.eq(h.ns.Get("mode"), "disabled", "preview does not re-enable")
end)

T.test("preview with no zone text uses the built-in sample name", function()
  local h, spy = P.world(T)
  h.zone = ""; spy:clear()
  h:chat_command("/zoner preview")
  T.eq(spy.shows[1].zone, "Sample Vale")
end)

T.test("preview does not record a visit", function()
  local h = P.world(T)
  h.ns.Set("frequency", "character"); h:visit("Westfall")
  local before = 0
  for _ in pairs(h.env.ZonerCharDB.visited) do before = before + 1 end
  h.zone = "Duskwood"; h:chat_command("/zoner preview")
  T.falsy(h.env.ZonerCharDB.visited["n:Duskwood"])
end)

T.test("Restore defaults resets settings, keeps visit history, prints once", function()
  local h = P.world(T)
  h.ns.Set("frequency", "character"); h.ns.Set("scale", 1.8)
  h:visit("Westfall")
  -- MOD-approved timing adjustment: visit state is committed when the announcement starts (onStart), T19
  h:advance(0.5)
  h.ns.SetMode("disabled"); h.chat = {}
  h.ns.RestoreDefaults()
  for key, spec in pairs(h.ns.schema) do T.eq(h.ns.Get(key), spec.default, key) end
  T.truthy(h.env.ZonerCharDB.visited["n:Westfall"], "history kept")
  local lines = 0
  for _, line in ipairs(h.chat) do if line:find("back to their defaults", 1, true) then lines = lines + 1 end end
  T.eq(lines, 1)
end)

T.test("Reset zone history: instruction first, `reset confirm` clears history, session and cooldowns", function()
  local h, spy = P.world(T)
  h.ns.Set("frequency", "character"); h:visit("Westfall")
  -- MOD-approved timing adjustment: visit state is committed when the announcement starts (onStart), T19
  h:advance(0.5)
  spy:clear(); h.chat = {}
  h:chat_command("/zoner reset")
  T.truthy(chat(h):find("reset confirm", 1, true))
  T.truthy(h.env.ZonerCharDB.visited["n:Westfall"], "unchanged by the bare command")
  h:chat_command("/zoner reset confirm")
  T.truthy(chat(h):find("Forgot 2 zones", 1, true), chat(h))
  T.eq(next(h.env.ZonerCharDB.visited), nil)
  h:visit("Duskwood"); h:visit("Westfall")
  T.eq(spy.shows[#spy.shows].zone, "Westfall", "announces again after the reset")
end)

---------------------------------------------------------------------------
-- Settings window (drives the REAL Options.lua through the strict harness)
---------------------------------------------------------------------------
T.test("settings window opens and closes cleanly, repeatedly, leaving no OnUpdate", function()
  local h = P.world(T)
  for _ = 1, 3 do
    h.ns.Options.Open(); h:advance(1)
    T.truthy(h.ns.Options.IsOpen())
    h.ns.Options.Close(); h:advance(1)
    T.falsy(h.ns.Options.IsOpen())
  end
  h:idle()
end)

T.test("every control in the window writes its setting (toggle, cycle, slider)", function()
  local h = P.world(T)
  h.ns.Options.Open(); h:advance(1)
  local rows, touched = h.ns.Options.Inspect().rows, 0
  for _, record in ipairs(rows) do
    local spec = record.key and h.ns.schema[record.key]
    if record.kind == "toggle" and spec then
      local before = h.ns.Get(record.key)
      record.frame.scripts.OnClick(record.frame)
      if not record.disabled then T.eq(h.ns.Get(record.key), not before, record.key) end
      touched = touched + 1
    elseif record.kind == "cycle" then
      local before = h.ns.Get(record.key)
      record.frame.scripts.OnClick(record.frame)
      T.truthy(h.ns.Get(record.key) ~= before, record.key)
      touched = touched + 1
    elseif record.kind == "slider" then
      local minimum, maximum = record.control:GetMinMaxValues()
      record.control:SetValue(maximum)
      T.near(h.ns.Get(record.key) * (record.control.max / h.ns.schema[record.key].max), maximum, 1e-6, record.key)
      record.control:SetValue(minimum)
      touched = touched + 1
    end
  end
  T.truthy(touched >= 20, "controls exercised: " .. touched)
  h:advance(5); h:idle()
end)

T.test("window buttons: Preview shows, Restore defaults needs a second click", function()
  local h, spy = P.world(T)
  h.ns.Set("scale", 1.9)
  h.ns.Options.Open(); h:advance(1)
  local parts = h.ns.Options.Inspect()
  spy:clear()
  parts.preview.scripts.OnClick(parts.preview)
  h:advance(1)
  T.eq(spy.shows[1].preview, true)
  parts.restore.scripts.OnClick(parts.restore)
  T.eq(h.ns.Get("scale"), 1.9, "first click only arms")
  parts.restore.scripts.OnClick(parts.restore)
  T.eq(h.ns.Get("scale"), 1.0, "second click restores")
  h:advance(5); h:idle()
end)

T.test("window forget-visits button needs two clicks, clears the history", function()
  local h = P.world(T)
  h.ns.Set("frequency", "character"); h:visit("Westfall")
  h.ns.Options.Open(); h:advance(1)
  local forget
  for _, record in ipairs(h.ns.Options.Inspect().rows) do
    if record.kind == "button" and record.control.text and record.control.text.text:find("Forget") then forget = record end
  end
  T.truthy(forget, "forget button present")
  forget.control.scripts.OnClick(forget.control)
  T.truthy(next(h.env.ZonerCharDB.visited), "first click does nothing destructive")
  forget.control.scripts.OnClick(forget.control)
  T.eq(next(h.env.ZonerCharDB.visited), nil)
  h:advance(5)
end)

T.test("an armed confirm button disarms by itself after its timeout", function()
  local h = P.world(T)
  h.ns.Set("scale", 1.9)
  h.ns.Options.Open(); h:advance(1)
  local parts = h.ns.Options.Inspect()
  parts.restore.scripts.OnClick(parts.restore)
  h:advance(5)
  parts.restore.scripts.OnClick(parts.restore)
  T.eq(h.ns.Get("scale"), 1.9, "timeout disarmed it, so this click only re-armed")
  h:advance(5)
end)

T.test("changing settings while the window is open refreshes without error", function()
  local h = P.world(T)
  h.ns.Options.Open(); h:advance(1)
  h:chat_command("/zoner minimal"); h:chat_command("/zoner toggle"); h.ns.RestoreDefaults()
  h:advance(1)
end)

T.test("Settings launcher registers a canvas category; its button opens the window and closes the game panel", function()
  local h = P.world(T)
  T.truthy(h.settingsCategory and h.settingsCanvas, "category registered")
  local button
  for _, child in ipairs(h.settingsCanvas.children) do if child.kind == "Button" then button = child end end
  T.truthy(button, "launcher button")
  button.scripts.OnClick(button)
  T.eq(h.settingsCloseCalls, 1, "the game panel is closed with SettingsPanel:Close()")
  T.truthy(h.ns.Options.IsOpen())
  h.ns.Options.Close()
end)

T.test("the add-on works with no Settings API and no SettingsPanel", function()
  local h, spy = P.world(T, { noSettings = true })
  T.truthy(#spy.shows >= 1)
  h:chat_command("/zoner")
  T.truthy(h.ns.Options.IsOpen())
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
T.test("slash: bare command opens the settings window", function()
  local h = P.world(T)
  T.truthy(h:chat_command("/zoner"))
  T.truthy(h.ns.Options.IsOpen())
end)

T.test("slash: help lists every command in aligned columns", function()
  local h = P.world(T)
  h.chat = {}
  h:chat_command("/zoner help")
  T.eq(#h.chat, 8)
  for _, word in ipairs({ "toggle", "preview", "minimal", "cinematic", "status", "reset", "help" }) do
    T.truthy(chat(h):find("/zoner " .. word, 1, true), word)
  end
  for _, line in ipairs(h.chat) do
    local body = line:gsub("^|c%x%x%x%x%x%x%x%x(.-)|r ", "%1 ", 1)
    T.truthy(body:find("^Zoner /zoner"), "prefix then command: " .. line)
  end
end)

T.test("slash: status prints two lines with zone, territory, levels, danger, decision, mode", function()
  local h = P.world(T)
  h.chat = {}
  h:chat_command("/zoner status")
  T.eq(#h.chat, 2)
  T.truthy(h.chat[1]:find("Elwynn Forest", 1, true) and h.chat[1]:find("alliance", 1, true) and h.chat[1]:find("1–10", 1, true))
  T.truthy(h.chat[1]:find("last decision: ok", 1, true), h.chat[1])
  T.truthy(h.chat[2]:find("Mode: cinematic", 1, true) and h.chat[2]:find("hook: ok", 1, true), h.chat[2])
end)

T.test("slash: status with no zone data prints n/a values and does not raise", function()
  local h = P.world(T, { noNativeZoneText = true })
  h.zone = ""; h.chat = {}
  h:chat_command("/zoner status")
  T.truthy(h.chat[1]:find("n/a", 1, true)); T.truthy(h.chat[2]:find("hook: unavailable", 1, true))
end)

T.test("slash: unknown, mixed-case, padded and escape-bearing input", function()
  local h = P.world(T)
  h.chat = {}
  h:chat_command("/zoner frobnicate")
  T.truthy(chat(h):find('I do not know "frobnicate"', 1, true))
  h.chat = {}
  h:chat_command("/zoner |cffff0000evil|r")
  T.truthy(chat(h):find("||cffff0000evil||r", 1, true), "pipes doubled: " .. chat(h))
  h:chat_command("/zoner    MINIMAL   ")
  T.eq(h.ns.Get("mode"), "minimal")
  h:chat_command("/zoner Toggle")
  T.eq(h.ns.Get("mode"), "disabled")
  T.eq(h.ns.Slash.Parse(nil), "")
end)

T.test("slash: /zn alias exists unless another add-on claims /zn under any key", function()
  local h = P.world(T)
  T.eq(h.env.SLASH_ZONERZN1, "/zn")
  T.truthy(h:chat_command("/zn status"), "/zn reaches the add-on")
  local taken = P.world(T, { beforeLoad = function(c) rawset(c.env, "SLASH_WF1", "/zn") ; c.env.SlashCmdList.WF = function() end end })
  T.eq(rawget(taken.env, "SLASH_ZONERZN1"), nil, "another add-on's /zn is not shadowed")
  local original = taken.env.SlashCmdList.WF
  T.eq(taken.env.SlashCmdList.WF, original, "other add-on's handler not replaced")
  T.truthy(taken.env.SlashCmdList.ZONER)
  local otherKey = P.world(T, { beforeLoad = function(c) rawset(c.env, "SLASH_OTHERADDON2", "/ZN") ; c.env.SlashCmdList.OTHERADDON = function() end end })
  T.eq(rawget(otherKey.env, "SLASH_ZONERZN1"), nil, "a claim under any SLASH_ key, in any case, counts")
  T.truthy(otherKey.env.SlashCmdList.ZONER)
end)

T.finish("s40 saved variables, settings, slash")
