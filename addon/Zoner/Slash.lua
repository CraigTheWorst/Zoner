local ADDON, ns = ...
local L = ns.L

local Slash = {}
ns.Slash = Slash

-- Help rows: command, then the description key in Locale.lua. DESIGN 9 shows the
-- description starting one column after the 20-character command column.
local HELP = {
  { "/zoner", "open settings" },
  { "/zoner toggle", "turn announcements on or off" },
  { "/zoner preview", "show a sample announcement" },
  { "/zoner minimal", "switch to minimal mode" },
  { "/zoner cinematic", "switch to cinematic mode" },
  { "/zoner status", "what Zoner sees here, and why it did or did not announce" },
  { "/zoner reset", "forget visited zones (asks you to confirm)" },
  { "/zoner help", "this list" },
}

-- Returns (command, argument, typed): both lower-cased and trimmed for matching,
-- plus the first word as the user typed it for the "unknown command" reply.
function Slash.Parse(message)
  local trimmed = tostring(message or ""):match("^%s*(.-)%s*$")
  local typed, rest = trimmed:match("^(%S+)%s*(.*)$")
  if not typed then
    return "", "", ""
  end
  return typed:lower(), rest:lower(), typed
end

function Slash.HelpLines()
  local lines = {}
  for index, row in ipairs(HELP) do
    lines[index] = string.format("%-20s %s", row[1], L[row[2]])
  end
  return lines
end

local function orNA(value)
  if value == nil then
    return L["n/a"]
  end
  return tostring(value)
end

local function yesNo(value)
  if value == nil then
    return L["n/a"]
  end
  return value and L["yes"] or L["no"]
end

-- Two lines: what the add-on sees right now (also the in-game verification aid),
-- then the settings and hook state that explain what it will do about it.
function Slash.Status()
  local info = ns.Zone.Get()
  local decision = ns.Events.GetLastDecision()

  local zone, subzone, territory, levels, danger
  if info then
    zone = info.zone
    if info.subzone ~= "" then
      subzone = " (" .. info.subzone .. ")"
    end
    territory = info.territory
    if info.territoryLabel then
      territory = territory .. " (" .. info.territoryLabel .. ")"
    end
    if info.minLevel and info.maxLevel then
      levels = L.LevelSpan(info.minLevel, info.maxLevel)
    end
    danger = yesNo(info.danger)
  end

  ns.Print(L.Fmt(
    "Zone: %s%s, territory: %s, levels: %s, danger: %s, last decision: %s",
    orNA(zone), subzone or "", orNA(territory), orNA(levels), orNA(danger),
    orNA(decision and decision.reason)))
  ns.Print(L.Fmt(
    "Mode: %s, frequency: %s, native zone text hook: %s",
    ns.Get("mode"), ns.Get("frequency"), ns.nativeHook))
end

local commands = {}

commands[""] = function()
  if ns.Options and ns.Options.Open then
    ns.Options.Open()
  else
    ns.Print(L["The settings window is not available."])
  end
end

function commands.toggle()
  local mode = ns.ToggleEnabled()
  if mode == "disabled" then
    ns.Print(L["Announcements off. /zoner toggle turns them back on."])
  else
    ns.Print(L.Fmt("Announcements on (%s mode).", mode))
  end
end

function commands.preview()
  ns.Preview()
end

function commands.minimal()
  ns.SetMode("minimal")
  ns.Print(L["Minimal mode."])
end

function commands.cinematic()
  ns.SetMode("cinematic")
  ns.Print(L["Cinematic mode."])
end

function commands.status()
  Slash.Status()
end

-- Destructive, so it takes a second, explicit word (DESIGN 9).
function commands.reset(argument)
  if argument == "confirm" then
    ns.ResetVisits()
  else
    ns.Print(L["This forgets every zone this character has visited. Type /zoner reset confirm to go ahead."])
  end
end

function commands.help()
  for _, line in ipairs(Slash.HelpLines()) do
    ns.Print(line)
  end
end

function Slash.Handle(message)
  local command, argument, typed = Slash.Parse(message)
  local run = commands[command]
  -- Before the saved variables exist nothing can be read or changed, so nothing
  -- may claim to have been.
  if command ~= "help" and not ns.db then
    ns.Print(L["Zoner is not ready yet."])
    return
  end
  if run then
    run(argument)
    return
  end
  -- "|" starts chat escape sequences; doubling it prints the typed text literally.
  ns.Print(L.Fmt("I do not know \"%s\". /zoner help lists what is available.", (typed:gsub("|", "||"))))
end

SLASH_ZONER1 = "/zoner"
SlashCmdList["ZONER"] = Slash.Handle

-- /zn is a convenience alias: skipped when another add-on already claims it under
-- any key. The key is namespaced so it cannot collide with another add-on's own.
local ALIAS = "/zn"

local function aliasIsTaken()
  for name, value in pairs(_G) do
    if type(name) == "string" and name:find("^SLASH_") and type(value) == "string"
        and value:lower() == ALIAS then
      return true
    end
  end
  return false
end

if not aliasIsTaken() then
  SLASH_ZONERZN1 = ALIAS
  SlashCmdList["ZONERZN"] = Slash.Handle
end
