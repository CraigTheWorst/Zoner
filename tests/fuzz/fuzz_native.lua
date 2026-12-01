-- MOD differential fuzz: the add-on running beside Blizzard's REAL ZoneText.lua / FadingFrame.lua.
-- AUTOMATED, harness-only (mock client around the real exported Blizzard Lua; not in-game evidence).
-- Run: luajit tests/fuzz/fuzz_native.lua [firstSeed] [seedCount] [steps]
--
-- World A = the add-on loaded. World B = the same client with NO add-on (what the player would see without it).
-- Both receive identical zone events and clock steps. Invariants after every settled event:
--   enabled := mode ~= "disabled" and hideNativeZoneText
--   Zone banner: enabled => hidden. Not enabled => A equals B.
--   Subzone banner: enabled and (subzones on, or the event was a zone entry) => hidden.
--                   enabled, subzones off, same-zone step  => A equals B (Blizzard's line is untouched).
--                   not enabled => A equals B.
-- "A equals B" is only asserted on isolated steps (both worlds quiet beforehand) so earlier hiding cannot
-- legitimately make the two diverge; the hidden-ness invariants are asserted on every step.
local H = dofile("tests/harness/client.lua")
local BLIZZARD = "reference/wow-ui-source/Interface/AddOns/"

local firstSeed = tonumber(arg and arg[1]) or 1
local seedCount = tonumber(arg and arg[2]) or 100
local steps = tonumber(arg and arg[3]) or 150

local function native(withAddon)
  local h = H.new()
  h.pvp = { "contested", false, nil }
  local e = h.env
  for _, name in ipairs({ "ZoneTextString", "PVPInfoTextString", "SubZoneTextString", "PVPArenaTextString" }) do
    local onZoneFrame = name == "ZoneTextString" or name == "PVPInfoTextString"
    e[name] = (onZoneFrame and e.ZoneTextFrame or e.SubZoneTextFrame):CreateFontString(name, "ARTWORK")
  end
  e.EventToastManagerFrame = { IsCurrentlyToasting = function() return false end }
  for _, path in ipairs({ BLIZZARD .. "Blizzard_FrameXMLUtil/FadingFrame.lua", BLIZZARD .. "Blizzard_FrameXML/Mainline/ZoneText.lua" }) do
    local chunk = assert(loadfile(path)); setfenv(chunk, e); chunk()
  end
  e.ZoneText_OnLoad(e.ZoneTextFrame)
  e.SubZoneText_OnLoad(e.SubZoneTextFrame)
  e.ZoneTextFrame:SetScript("OnEvent", e.ZoneText_OnEvent)
  e.ZoneTextFrame:SetScript("OnUpdate", e.FadingFrame_OnUpdate)
  e.SubZoneTextFrame:SetScript("OnUpdate", e.FadingFrame_OnUpdate)
  if withAddon then h:load(); h:boot(true) else h:advance(0.25) end
  return h
end

local ZONES = { "Elwynn Forest", "Westfall", "Duskwood", "Dun Morogh", "Tirisfal Glades", "Ironforge" }
local SUBS = { "", "Goldshire", "Northshire Valley", "Sentinel Hill", "Moonbrook", "Lakeshire", "Brill" }
local function pick(list) return list[math.random(#list)] end

local checked, isolatedChecked, failures = 0, 0, 0

local function runSeed(seed)
  math.randomseed(seed)
  local A, B = native(true), native(false)
  local ns = A.env.Zoner
  local zone, sub = A.zone, A.subzone -- the harness client starts inside a zone, and boot(true) settles it silently
  local function both(fn) fn(A); fn(B) end
  local function shown(h, name) return h.env[name]:IsShown() == true end

  for step = 1, steps do
    -- settings are the add-on's only (B has no add-on). A banner that is ALREADY on screen when the player turns
    -- the option on or off simply fades out on its own (no OnShow fires), which is not a defect: so a settings
    -- change makes this an isolated step (both banners cleared first).
    local changed = false
    if math.random(5) == 1 then ns.Set("subzones", math.random(2) == 1); changed = true end
    if math.random(7) == 1 then ns.Set("hideNativeZoneText", math.random(4) ~= 1); changed = true end
    if math.random(9) == 1 then ns.SetMode(pick({ "cinematic", "minimal", "disabled" })); changed = true end
    local isolated = changed or math.random(2) == 1
    if isolated then
      both(function(h) h.env.ZoneTextFrame:Hide(); h.env.SubZoneTextFrame:Hide(); h:advance(0.5) end)
    else
      both(function(h) h:advance(math.random() * 1.2) end)
    end

    local newZone, newSub, event
    if math.random(3) == 1 then
      newZone, newSub, event = zone, pick(SUBS), "ZONE_CHANGED"            -- same-zone subzone step
    else
      newZone, newSub, event = pick(ZONES), pick(SUBS), pick({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS" })
    end
    local zoneEntry = newZone ~= zone
    -- the add-on only treats a zone TEXT change (against its settled zone) as an entry
    local enabled = ns.Get("mode") ~= "disabled" and ns.Get("hideNativeZoneText")
    local subzonesOn = ns.Get("subzones")
    both(function(h) h:setZone(newZone, newSub); h:emit(event) end)
    -- check at the instant Blizzard's handler ran (before the debounce, before the fade) and after the debounce
    for _, when in ipairs({ "at event", "after debounce" }) do
      if when == "after debounce" then both(function(h) h:advance(0.3) end) end
      checked = checked + 1
      local where = string.format("seed %d step %d (%s) %s->%s %q/%q enabled=%s subzones=%s zoneEntry=%s",
        seed, step, when, tostring(zone), newZone, newSub, "", tostring(enabled), tostring(subzonesOn), tostring(zoneEntry))
      if enabled then
        if shown(A, "ZoneTextFrame") then error(where .. ": zone banner visible while Zoner is the authority", 0) end
        if (subzonesOn or zoneEntry) and shown(A, "SubZoneTextFrame") then
          error(where .. ": subzone banner visible beside Zoner's card (subzones on or zone entry)", 0)
        end
      end
      if isolated then
        if (not enabled) or (not subzonesOn and not zoneEntry) then
          for _, name in ipairs({ "ZoneTextFrame", "SubZoneTextFrame" }) do
            local skip = enabled and name == "ZoneTextFrame"
            if not skip and when == "at event" and shown(A, name) ~= shown(B, name) then
              error(where .. ": " .. name .. " differs from native (A=" .. tostring(shown(A, name)) .. ", B=" .. tostring(shown(B, name)) .. ")", 0)
            end
          end
          isolatedChecked = isolatedChecked + 1
        end
      end
      local clean, why = pcall(A.assertClean, A)
      if not clean then error(where .. ": " .. tostring(why), 0) end
    end
    zone, sub = newZone, newSub
  end
end

for seed = firstSeed, firstSeed + seedCount - 1 do
  local ok, err = pcall(runSeed, seed)
  if not ok then failures = failures + 1; print("FAIL " .. tostring(err)); if failures >= 5 then break end end
end
print(string.format("native fuzz: seeds %d..%d, %d invariant checks (%d isolated A==native comparisons), %d failing seeds",
  firstSeed, firstSeed + seedCount - 1, checked, isolatedChecked, failures))
if isolatedChecked == 0 then print("FAIL native fuzz made no isolated comparisons: not exercising the policy"); os.exit(1) end
os.exit(failures == 0 and 0 or 1)
