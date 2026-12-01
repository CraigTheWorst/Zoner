local ADDON, ns = ...
local L = ns.L

-- The only file that talks to zone, map and PvP APIs. Everything it returns comes
-- from the client at call time; there is no zone or level table anywhere.

-- A zone counts as dangerous when its lowest recommended level is at least this
-- many levels above the player's. Five is the usual "skull-level" margin in WoW's
-- own difficulty colouring; it is a product decision, not an engine value.
local DANGER_GAP = 5

-- Sanity bound for client-reported zone levels. WoW levels are small integers;
-- anything above this is corrupt or unexpected data and is discarded rather than
-- shown. It is not a game rule and is deliberately far above any real cap.
local MAX_PLAUSIBLE_LEVEL = 1000

local Zone = { DANGER_GAP = DANGER_GAP, MAX_PLAUSIBLE_LEVEL = MAX_PLAUSIBLE_LEVEL }
ns.Zone = Zone

local isSecret = ns.IsSecret

-- Calls an optional client function; nil results when it is missing, errors or
-- yields nothing. Callers still validate every value they get back.
local function try(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  local ok, a, b, c = pcall(fn, ...)
  if ok then
    return a, b, c
  end
  return nil
end

local function isValidLevel(value)
  return type(value) == "number"
    and not isSecret(value)
    and value >= 1
    and value <= MAX_PLAUSIBLE_LEVEL
    and value % 1 == 0 -- also rejects NaN
end

-- Returns minLevel, maxLevel when both are usable player levels with min <= max,
-- otherwise nil (RESEARCH-API 4: absent, zero and reversed values are real).
function Zone.ValidLevels(minLevel, maxLevel)
  if isValidLevel(minLevel) and isValidLevel(maxLevel) and minLevel <= maxLevel then
    return minLevel, maxLevel
  end
  return nil
end

-- True only when the zone's lowest level is known and at least DANGER_GAP above
-- the player's. Unknown data is "not dangerous", never a guess.
function Zone.IsDanger(minLevel, playerLevel)
  if not (isValidLevel(minLevel) and isValidLevel(playerLevel)) then
    return false
  end
  return minLevel - playerLevel >= DANGER_GAP
end

-- Maps C_PvP.GetZonePVPInfo() output to (territory theme, label|nil)
-- (CONTRACT / RESEARCH-API 3). Neutral is a visual fallback only: it never has a
-- label, and ownership is never inferred from the player's own faction.
function Zone.Classify(pvpType, factionName)
  if type(pvpType) ~= "string" or isSecret(pvpType) then
    return "neutral", nil
  end

  if pvpType == "sanctuary" then
    return "sanctuary", L.GlobalOr("SANCTUARY_TERRITORY", L["Sanctuary"])
  elseif pvpType == "contested" then
    return "contested", L.GlobalOr("CONTESTED_TERRITORY", L["Contested Territory"])
  elseif pvpType == "arena" then
    -- Territory type "arena" is free-for-all territory, not an instanced arena.
    return "ffa", L.GlobalOr("FREE_FOR_ALL_TERRITORY", L["Free-For-All Territory"])
  elseif pvpType == "combat" then
    return "combat", L.GlobalOr("COMBAT_ZONE", L["Combat Zone"])
  elseif pvpType == "friendly" or pvpType == "hostile" then
    if type(factionName) ~= "string" or factionName == "" or isSecret(factionName) then
      return "neutral", nil
    end
    local template = L.GlobalOr("FACTION_CONTROLLED_TERRITORY", L["%s Territory"])
    local ok, label = pcall(string.format, template, factionName)
    if not ok then
      label = string.format(L["%s Territory"], factionName)
    end
    local territory = "neutral"
    if factionName == L.GlobalOr("FACTION_ALLIANCE", L["Alliance"]) then
      territory = "alliance"
    elseif factionName == L.GlobalOr("FACTION_HORDE", L["Horde"]) then
      territory = "horde"
    end
    return territory, label
  end

  return "neutral", nil
end

-- A non-secret string that contains something other than whitespace, or nil.
local function readText(fn)
  local text = try(fn)
  if type(text) == "string" and not isSecret(text) and text:find("%S") then
    return text
  end
  return nil
end

local function readMapID()
  local api = _G.C_Map
  local mapID = type(api) == "table" and try(api.GetBestMapForUnit, "player")
  if type(mapID) == "number" and not isSecret(mapID) then
    return mapID
  end
  return nil
end

-- Player levels only (pet levels are the 3rd and 4th returns and are ignored);
-- no parent-map inheritance, so a missing range stays missing.
local function readLevels(mapID)
  local api = _G.C_Map
  if not mapID or type(api) ~= "table" then
    return nil, nil
  end
  local minLevel, maxLevel = try(api.GetMapLevels, mapID)
  return Zone.ValidLevels(minLevel, maxLevel)
end

local function readPlayerLevel()
  local level = try(_G.UnitLevel, "player")
  if isValidLevel(level) then
    return level
  end
  return nil
end

-- Zone.Get() -> info | nil  (shape: docs/CONTRACT.md). nil means there is no zone
-- text to announce yet; callers may retry once.
function Zone.Get()
  local zone = readText(_G.GetZoneText)
  if not zone then
    return nil
  end

  -- Blizzard's own banner skips a subzone that repeats the zone name; so do we,
  -- otherwise a capital city would announce itself twice.
  local subzone = readText(_G.GetSubZoneText) or ""
  if subzone == zone then
    subzone = ""
  end

  local pvpApi = _G.C_PvP
  local pvpType, _, factionName = try(type(pvpApi) == "table" and pvpApi.GetZonePVPInfo)
  local territory, territoryLabel = Zone.Classify(pvpType, factionName)

  local mapID = readMapID()
  local minLevel, maxLevel = readLevels(mapID)

  return {
    zone = zone,
    subzone = subzone,
    key = "n:" .. zone,
    mapID = mapID,
    territory = territory,
    territoryLabel = territoryLabel,
    minLevel = minLevel,
    maxLevel = maxLevel,
    danger = Zone.IsDanger(minLevel, readPlayerLevel()),
  }
end
