-- Scenario: missing / hostile client data, territory classification, levels, danger.
-- AUTOMATED (harness-only). Run: luajit tests/scenarios/s30_missing_data.lua
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")

local function contains(list, wanted)
  for _, item in ipairs(list) do if item == wanted then return true end end
  return false
end

-- Boots a world, applies `setup`, visits Westfall and returns (h, spy, payload|nil).
local function arrive(opts, setup)
  local h, spy = P.world(T, opts)
  h.ns.Set("cooldown", 0)
  if setup then setup(h) end
  h:advance(10); spy:clear()
  h:visit("Westfall")
  return h, spy, spy.shows[1]
end

---------------------------------------------------------------------------
-- Missing zone info
---------------------------------------------------------------------------
for _, case in ipairs({ { "empty zone text", "" }, { "whitespace zone text", "   " }, { "nil zone text", nil } }) do
  T.test("missing zone info: " .. case[1] .. " announces nothing and raises nothing", function()
    local h, spy = P.world(T)
    h:advance(10); spy:clear()
    h.zone = case[2]
    h:emit("ZONE_CHANGED_NEW_AREA"); h:advance(2)
    T.eq(#spy.shows, 0)
    T.eq(#h.timers, 0)
    T.eq(h.ns.Zone.Get(), nil)
  end)
end

T.test("a secret zone text is treated as missing", function()
  local h, spy = P.world(T)
  h:advance(10); spy:clear()
  h.zone = h:secret("string")
  h:emit("ZONE_CHANGED_NEW_AREA"); h:advance(2)
  T.eq(#spy.shows, 0)
end)

T.test("a secret subzone text is ignored, the zone still announces", function()
  local h, spy = P.world(T)
  h:advance(10); spy:clear()
  h:setZone("Westfall", h:secret("string"))
  T.truthy(h.env.issecretvalue(h.subzone), "secret still present at evaluation")
  h:emit("ZONE_CHANGED_NEW_AREA"); h:advance(0.25)
  local payload = spy.shows[1]
  T.truthy(payload and payload.zone == "Westfall")
  T.eq(payload.subzone, "")
end)

T.test("GetZonePVPInfo returning nothing: neutral visuals, no territory line", function()
  local h, _, payload = arrive({}, function(h) h.pvp = false end)
  T.eq(payload.territory, "neutral"); T.eq(payload.territoryLabel, nil)
  local texts = P.texts(h)
  T.falsy(contains(texts, "Neutral Territory"), "never print a neutral label")
  T.truthy(contains(texts, "Westfall"))
end)

T.test("GetZonePVPInfo raising an error degrades to neutral", function()
  local _, _, payload = arrive({}, function(h)
    rawset(h.env.C_PvP, "GetZonePVPInfo", function() error("client failure") end)
  end)
  T.eq(payload.territory, "neutral")
end)

T.test("C_PvP and C_Map entirely absent still announce the name", function()
  local h, spy = P.world(T, { noBoot = true })
  rawset(h.env, "C_PvP", false); rawset(h.env, "C_Map", false)
  h:boot()
  T.truthy(#spy.shows >= 1, "announced at login")
  T.eq(spy.shows[1].territory, "neutral"); T.eq(spy.shows[1].minLevel, nil)
end)

local BAD_LEVELS = {
  { "nothing returned", false },
  { "zeros", { 0, 0, 0, 0, n = 4 } },
  { "reversed", { 30, 10, 0, 0, n = 4 } },
  { "negative", { -5, 10, 0, 0, n = 4 } },
  { "fractional", { 1.5, 10, 0, 0, n = 4 } },
  { "huge", { 1, 100000, 0, 0, n = 4 } },
  { "strings", { "1", "10", 0, 0, n = 4 } },
  { "only pet levels", { 0, 0, 5, 9, n = 4 } },
  { "one value only", { 5, n = 1 } },
  { "NaN", { 0 / 0, 10, 0, 0, n = 4 } },
}
for _, case in ipairs(BAD_LEVELS) do
  T.test("levels " .. case[1] .. ": no level line, no danger", function()
    local h, _, payload = arrive({}, function(h) h.levels = case[2]; h.playerLevel = 5 end)
    T.eq(payload.minLevel, nil, "minLevel")
    T.eq(payload.danger, false)
    for _, text in ipairs(P.texts(h)) do T.falsy(text:find("Level", 1, true) or text:find("Dangerous", 1, true), "text: " .. text) end
  end)
end

T.test("levels that are secret values are rejected without being compared", function()
  local _, _, payload = arrive({}, function(h)
    h.levels = { h:secret("number"), h:secret("number"), 0, 0, n = 4 }
  end)
  T.eq(payload.minLevel, nil); T.eq(payload.danger, false)
end)

T.test("a secret map id is ignored (no levels), a nil map id too", function()
  for _, mapID in ipairs({ "secret", "nil" }) do
    local _, _, payload = arrive({}, function(h)
      h.mapID = mapID == "secret" and h:secret("number") or nil
    end)
    T.eq(payload.minLevel, nil, mapID)
  end
end)

T.test("valid levels are shown, singular range for equal levels", function()
  local h = arrive({}, function(h) h.levels = { 10, 20, 0, 0, n = 4 } end)
  T.truthy(contains(P.texts(h), "Level 10–20"))
  local h2 = arrive({}, function(h) h.levels = { 12, 12, 0, 0, n = 4 } end)
  T.truthy(contains(P.texts(h2), "Level 12"))
end)

T.test("pet levels never leak into the player range", function()
  local _, _, payload = arrive({}, function(h) h.levels = { 10, 20, 1, 3, n = 4 } end)
  T.eq({ payload.minLevel, payload.maxLevel }, { 10, 20 })
end)

---------------------------------------------------------------------------
-- Danger flag
---------------------------------------------------------------------------
T.test("danger: only when the minimum level is 5 or more above the player", function()
  for _, case in ipairs({ { 5, 9, false }, { 5, 10, true }, { 5, 11, true }, { 10, 10, false }, { 30, 10, false } }) do
    local _, _, payload = arrive({}, function(h) h.levels = { case[2], 40, 0, 0, n = 4 }; h.playerLevel = case[1] end)
    T.eq(payload.danger, case[3], "player " .. case[1] .. " min " .. case[2])
  end
end)

T.test("danger needs a valid player level: -1, 0, nil, secret are all not dangerous", function()
  for _, bad in ipairs({ -1, 0, "nil", "secret" }) do
    local _, _, payload = arrive({}, function(h)
      h.levels = { 40, 50, 0, 0, n = 4 }
      if bad == "nil" then h.playerLevel = nil elseif bad == "secret" then h.playerLevel = h:secret("number") else h.playerLevel = bad end
    end)
    T.eq(payload.danger, false, tostring(bad))
  end
end)

T.test("danger line draws only with showDanger on", function()
  local h = arrive({}, function(h) h.levels = { 40, 50, 0, 0, n = 4 }; h.playerLevel = 5 end)
  T.truthy(contains(P.texts(h), "Dangerous for your level"))
  local h2 = arrive({}, function(h)
    h.levels = { 40, 50, 0, 0, n = 4 }; h.playerLevel = 5; h.ns.Set("showDanger", false)
  end)
  T.falsy(contains(P.texts(h2), "Dangerous for your level"))
end)

T.test("showTerritory and showLevels toggles hide their lines", function()
  local h = arrive({}, function(h) h.ns.Set("showTerritory", false); h.ns.Set("showLevels", false) end)
  local texts = P.texts(h)
  T.falsy(contains(texts, "Alliance Territory")); T.falsy(contains(texts, "Level 1–10"))
  T.truthy(contains(texts, "Westfall"))
end)

---------------------------------------------------------------------------
-- Territory classification (real Zone.Classify and the full Zone.Get path)
---------------------------------------------------------------------------
local ENGLISH_CASES = {
  { "sanctuary", nil, "sanctuary", "Sanctuary" },
  { "contested", nil, "contested", "Contested Territory" },
  { "arena", nil, "ffa", "Free-For-All Territory" },
  { "combat", nil, "combat", "Combat Zone" },
  { "friendly", "Alliance", "alliance", "Alliance Territory" },
  { "hostile", "Horde", "horde", "Horde Territory" },
  { "friendly", "Horde", "horde", "Horde Territory" },
  { "hostile", "Alliance", "alliance", "Alliance Territory" },
  { "friendly", "Gilnean Resistance", "neutral", "Gilnean Resistance Territory" },
  { "friendly", nil, "neutral", nil },
  { "hostile", "", "neutral", nil },
  { "unknown-type", "Alliance", "neutral", nil },
  { "", nil, "neutral", nil },
  { "sanctuary", "Horde", "sanctuary", "Sanctuary" },
}
for _, case in ipairs(ENGLISH_CASES) do
  T.test(("classify enUS: %s / %s"):format(case[1], tostring(case[2])), function()
    local h, _, payload = arrive({}, function(h) h.pvp = { case[1], false, case[2] } end)
    T.eq(payload.territory, case[3]); T.eq(payload.territoryLabel, case[4])
    T.eq({ h.ns.Zone.Classify(case[1], case[2]) }, { case[3], case[4] })
  end)
end

T.test("classify with non-string / secret inputs", function()
  local h = P.world(T)
  T.eq({ h.ns.Zone.Classify(nil, nil) }, { "neutral" })
  T.eq({ h.ns.Zone.Classify(42, "Alliance") }, { "neutral" })
  T.eq({ h.ns.Zone.Classify("friendly", h:secret("string")) }, { "neutral" })
  T.eq({ h.ns.Zone.Classify(h:secret("string"), nil) }, { "neutral" })
end)

local GERMAN = {
  FACTION_ALLIANCE = "Allianz", FACTION_HORDE = "Horde", FACTION_CONTROLLED_TERRITORY = "Gebiet: %s",
  SANCTUARY_TERRITORY = "Zuflucht", CONTESTED_TERRITORY = "Umkämpftes Gebiet",
  FREE_FOR_ALL_TERRITORY = "Jeder gegen Jeden", COMBAT_ZONE = "Kampfzone", UNIT_LEVEL_TEMPLATE = "Stufe %d",
}
T.test("non-English client strings: owners are matched on the localized faction name", function()
  local opts = { locale = "deDE", globalStrings = GERMAN }
  local _, _, alliance = arrive(opts, function(h) h.pvp = { "friendly", false, "Allianz" } end)
  T.eq(alliance.territory, "alliance"); T.eq(alliance.territoryLabel, "Gebiet: Allianz")
  local _, _, horde = arrive(opts, function(h) h.pvp = { "hostile", false, "Horde" } end)
  T.eq(horde.territory, "horde"); T.eq(horde.territoryLabel, "Gebiet: Horde")
  local _, _, english = arrive(opts, function(h) h.pvp = { "friendly", false, "Alliance" } end)
  T.eq(english.territory, "neutral", "an English owner name does not match the German client's Allianz")
  T.eq(english.territoryLabel, "Gebiet: Alliance")
  local _, _, unknown = arrive(opts, function(h) h.pvp = { "contested", false, nil } end)
  T.eq(unknown.territoryLabel, "Umkämpftes Gebiet")
end)

T.test("non-English level template is used for the level line", function()
  local h = arrive({ locale = "deDE", globalStrings = GERMAN }, function(h) h.levels = { 1, 10, 0, 0, n = 4 } end)
  local seen
  for _, text in ipairs(P.texts(h)) do if text:find("1", 1, true) and text:find("10", 1, true) then seen = text end end
  T.truthy(seen, "level line present: " .. table.concat(P.texts(h), " | "))
end)

T.test("GlobalStrings nil: English fallbacks from Locale.lua keep working", function()
  local opts = { noGlobalStrings = true }
  local h, _, payload = arrive(opts, function(h) h.pvp = { "friendly", false, "Alliance" } end)
  T.eq(payload.territory, "alliance"); T.eq(payload.territoryLabel, "Alliance Territory")
  T.truthy(contains(P.texts(h), "Level 1–10"))
  for pvpType, label in pairs({ sanctuary = "Sanctuary", contested = "Contested Territory",
    arena = "Free-For-All Territory", combat = "Combat Zone" }) do
    local _, _, shown = arrive(opts, function(w) w.pvp = { pvpType, false, nil } end)
    T.eq(shown.territoryLabel, label, pvpType)
  end
end)

T.test("GlobalStrings of the wrong type or format are tolerated", function()
  local broken = { FACTION_CONTROLLED_TERRITORY = "%d %d %d", SANCTUARY_TERRITORY = 12, UNIT_LEVEL_TEMPLATE = "no placeholder",
    FACTION_ALLIANCE = {}, FACTION_HORDE = false, CONTESTED_TERRITORY = "" }
  local h, _, payload = arrive({ globalStrings = broken }, function(h) h.pvp = { "friendly", false, "Alliance" } end)
  T.truthy(payload, "still announces")
  T.eq(payload.territoryLabel ~= nil, true)
  local _, _, sanctuary = arrive({ globalStrings = broken }, function(w) w.pvp = { "sanctuary", false, nil } end)
  T.eq(sanctuary.territoryLabel, "Sanctuary", "non-string global falls back")
  T.truthy(h.ns.L.LevelRange(1, 10))
end)

T.test("a faction name the territory line cannot format never raises", function()
  local _, _, payload = arrive({ globalStrings = { FACTION_CONTROLLED_TERRITORY = "%s %s" } },
    function(h) h.pvp = { "friendly", false, "Alliance" } end)
  T.truthy(payload)
end)

T.test("territory theme and emblem follow classification (alliance/horde/sanctuary)", function()
  for _, case in ipairs({ { { "friendly", false, "Alliance" }, "alliance" }, { { "hostile", false, "Horde" }, "horde" },
    { { "sanctuary" }, "sanctuary" }, { { "contested" }, "contested" } }) do
    local h, _, payload = arrive({}, function(w) w.pvp = case[1] end)
    T.eq(payload.territory, case[2])
    local theme = h.ns.Announcer.GetTheme(payload.territory)
    T.truthy(theme and theme.primary, "theme for " .. case[2])
  end
end)

T.finish("s30 missing data and territory")
