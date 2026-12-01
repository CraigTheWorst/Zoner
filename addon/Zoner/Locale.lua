local ADDON, ns = ...

-- Strings are keyed by their own English text, so a missing translation (and any
-- string a sibling file asks for that is not listed here) shows readable English
-- instead of an identifier. Only enUS ships in 1.0.0; a translation overrides values.
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

-- Welcome / announcement text
L["Welcome to"] = "Welcome to"
L["Dangerous for your level"] = "Dangerous for your level"
L["Level"] = "Level"
L["Level %d"] = "Level %d"
L["Sample Vale"] = "Sample Vale"

-- English fallbacks for Blizzard GlobalStrings (RESEARCH-API 3: their definitions
-- are not in the UI export, so they must never be formatted unguarded).
L["Sanctuary"] = "Sanctuary"
L["Contested Territory"] = "Contested Territory"
L["Free-For-All Territory"] = "Free-For-All Territory"
L["Combat Zone"] = "Combat Zone"
L["%s Territory"] = "%s Territory"
L["Alliance"] = "Alliance"
L["Horde"] = "Horde"

-- Settings window and launcher
L["Zoner settings"] = "Zoner settings"
L["Open Zoner settings"] = "Open Zoner settings"
L["The settings window is not available."] = "The settings window is not available."
L["Click again to confirm"] = "Click again to confirm"
L["Preview"] = "Preview"
L["Restore defaults"] = "Restore defaults"
L["Changes apply straight away."] = "Changes apply straight away."

-- Settings window: tabs, captions, labels, value text
L["Look"] = "Look"
L["Timing"] = "Timing"
L["Behaviour"] = "Behaviour"
L["Announcement"] = "Announcement"
L["Size and position"] = "Size and position"
L["Content"] = "Content"
L["When to announce"] = "When to announce"
L["History"] = "History"
L["Stay quiet"] = "Stay quiet"
L["The game's own zone text"] = "The game's own zone text"
L["Reset"] = "Reset"
L["Display mode"] = "Display mode"
L["Cinematic"] = "Cinematic"
L["Minimal"] = "Minimal"
L["Disabled"] = "Disabled"
L["Text size"] = "Text size"
L["Overall scale"] = "Overall scale"
L["Horizontal position"] = "Horizontal position"
L["Vertical position"] = "Vertical position"
L["Opacity"] = "Opacity"
L["Territory line"] = "Territory line"
L["Level range"] = "Level range"
L["Danger indicator"] = "Danger indicator"
L["Decorative elements"] = "Decorative elements"
L["Emblem on the divider"] = "Emblem on the divider"
L["Announcement frequency"] = "Announcement frequency"
L["Every visit"] = "Every visit"
L["First visit each session"] = "First visit each session"
L["First visit per character"] = "First visit per character"
L["Subzone announcements"] = "Subzone announcements"
L["Cooldown"] = "Cooldown"
L["Duration"] = "Duration"
L["Fade in"] = "Fade in"
L["Fade out"] = "Fade out"
L["Forget the zones this character has visited"] = "Forget the zones this character has visited"
L["In combat"] = "In combat"
L["In raids"] = "In raids"
L["In dungeons"] = "In dungeons"
L["In battlegrounds"] = "In battlegrounds"
L["In arenas"] = "In arenas"
L["Hide the game's own zone text"] = "Hide the game's own zone text"
L["Put every setting back to its default"] = "Put every setting back to its default"
L["%d%%"] = "%d%%"
L["%d s"] = "%d s"
L["%.1f s"] = "%.1f s"
L["Off"] = "Off"

-- Settings window tooltips
L["Cinematic shows the full title card. Minimal shows just the zone name, quietly. Disabled turns announcements off without removing the add-on."] = "Cinematic shows the full title card. Minimal shows just the zone name, quietly. Disabled turns announcements off without removing the add-on."
L["Makes the lettering larger or smaller. Ornaments keep their size."] = "Makes the lettering larger or smaller. Ornaments keep their size."
L["Scales the whole announcement: text, divider and emblem. Does not change this window."] = "Scales the whole announcement: text, divider and emblem. Does not change this window."
L["Moves the announcement sideways. 0 is the middle of the screen, negative is left."] = "Moves the announcement sideways. 0 is the middle of the screen, negative is left."
L["Moves the zone name up or down. 0 is the middle of the screen, higher is up."] = "Moves the zone name up or down. 0 is the middle of the screen, higher is up."
L["How solid the announcement is. Lower it to make it more subtle."] = "How solid the announcement is. Lower it to make it more subtle."
L["Shows the kind of territory, for example Alliance Territory or Sanctuary, when the game reports it."] = "Shows the kind of territory, for example Alliance Territory or Sanctuary, when the game reports it."
L["Shows the recommended level range when the game provides one. Nothing is shown when it does not."] = "Shows the recommended level range when the game provides one. Nothing is shown when it does not."
L["Adds a warning line when the zone's levels are well above yours. It is not a territory type."] = "Adds a warning line when the zone's levels are well above yours. It is not a territory type."
L["Shows the ornamental divider."] = "Shows the ornamental divider."
L["Shows a small emblem in the middle of the divider. Needs Decorative elements."] = "Shows a small emblem in the middle of the divider. Needs Decorative elements."
L["Every visit: whenever you enter a different zone. First visit each session: once per zone until you log out or reload. First visit per character: once per zone, ever, for this character."] = "Every visit: whenever you enter a different zone. First visit each session: once per zone until you log out or reload. First visit per character: once per zone, ever, for this character."
L["Also announces smaller areas inside a zone, such as towns and landmarks."] = "Also announces smaller areas inside a zone, such as towns and landmarks."
L["The same zone will not be announced again within this many seconds. Stops repeats when you hop back and forth over a border."] = "The same zone will not be announced again within this many seconds. Stops repeats when you hop back and forth over a border."
L["How long the zone name stays fully visible, not counting the fades."] = "How long the zone name stays fully visible, not counting the fades."
L["How long the announcement takes to appear."] = "How long the announcement takes to appear."
L["How long the announcement takes to disappear."] = "How long the announcement takes to disappear."
L["Clears the first-visit record and the cooldown timers for this character and this session. Settings are not changed."] = "Clears the first-visit record and the cooldown timers for this character and this session. Settings are not changed."
L["No announcements while you are in combat. Missed ones are dropped, not shown later."] = "No announcements while you are in combat. Missed ones are dropped, not shown later."
L["No announcements inside raid instances."] = "No announcements inside raid instances."
L["No announcements inside dungeon instances."] = "No announcements inside dungeon instances."
L["No announcements inside battlegrounds."] = "No announcements inside battlegrounds."
L["No announcements inside arenas."] = "No announcements inside arenas."
L["Hides Blizzard's zone name banner while Zoner is on, so you do not see two. The subzone line is hidden too when Zoner announces subzones or you enter a new zone. Everything comes back when Zoner is disabled."] = "Hides Blizzard's zone name banner while Zoner is on, so you do not see two. The subzone line is hidden too when Zoner announces subzones or you enter a new zone. Everything comes back when Zoner is disabled."
L["Restores all settings on every tab. Zone history is not touched."] = "Restores all settings on every tab. Zone history is not touched."

-- Chat feedback
L["Welcome aboard. /zoner opens settings, /zoner preview shows what you will see."] = "Welcome aboard. /zoner opens settings, /zoner preview shows what you will see."
L["Announcements on (%s mode)."] = "Announcements on (%s mode)."
L["Announcements off. /zoner toggle turns them back on."] = "Announcements off. /zoner toggle turns them back on."
L["Cinematic mode."] = "Cinematic mode."
L["Minimal mode."] = "Minimal mode."
L["Zoner is not ready yet."] = "Zoner is not ready yet."
L["Announcements are off, so this is a preview only."] = "Announcements are off, so this is a preview only."
L["Settings are back to their defaults."] = "Settings are back to their defaults."
L["Forgot 1 zone this character had visited."] = "Forgot 1 zone this character had visited."
L["Forgot %d zones this character had visited."] = "Forgot %d zones this character had visited."
L["This forgets every zone this character has visited. Type /zoner reset confirm to go ahead."] = "This forgets every zone this character has visited. Type /zoner reset confirm to go ahead."
L["I do not know \"%s\". /zoner help lists what is available."] = "I do not know \"%s\". /zoner help lists what is available."

-- /zoner status
L["Zone: %s%s, territory: %s, levels: %s, danger: %s, last decision: %s"] = "Zone: %s%s, territory: %s, levels: %s, danger: %s, last decision: %s"
L["Mode: %s, frequency: %s, native zone text hook: %s"] = "Mode: %s, frequency: %s, native zone text hook: %s"
L["n/a"] = "n/a"
L["yes"] = "yes"
L["no"] = "no"

-- /zoner help (command column is built in Slash.lua)
L["open settings"] = "open settings"
L["turn announcements on or off"] = "turn announcements on or off"
L["show a sample announcement"] = "show a sample announcement"
L["switch to minimal mode"] = "switch to minimal mode"
L["switch to cinematic mode"] = "switch to cinematic mode"
L["what Zoner sees here, and why it did or did not announce"] = "what Zoner sees here, and why it did or did not announce"
L["forget visited zones (asks you to confirm)"] = "forget visited zones (asks you to confirm)"
L["this list"] = "this list"

-- Text of a Blizzard GlobalString when the client defines it as a non-empty
-- string, otherwise the English fallback.
function L.GlobalOr(globalName, fallback)
  local value = _G[globalName]
  if type(value) == "string" and value ~= "" then
    return value
  end
  return fallback
end

-- string.format that cannot throw: a translated or client-supplied template with
-- the wrong placeholders yields the template itself rather than a Lua error.
function L.Fmt(key, ...)
  local template = L[key]
  local ok, text = pcall(string.format, template, ...)
  if ok then
    return text
  end
  return template
end

local EN_DASH = "\226\128\147" -- U+2013, written as bytes so the file stays pure ASCII

-- "1<en dash>10" for a range, "12" when both ends are equal.
-- Arguments must already be valid integers (Zone.ValidLevels guarantees that).
function L.LevelSpan(minLevel, maxLevel)
  if minLevel == maxLevel then
    return tostring(minLevel)
  end
  return minLevel .. EN_DASH .. maxLevel
end

-- "Level 1<en dash>10" for a range; "Level 12" (UNIT_LEVEL_TEMPLATE) for one value.
function L.LevelRange(minLevel, maxLevel)
  if minLevel == maxLevel then
    local template = L.GlobalOr("UNIT_LEVEL_TEMPLATE", L["Level %d"])
    local ok, text = pcall(string.format, template, minLevel)
    if ok then
      return text
    end
    return string.format(L["Level %d"], minLevel)
  end
  return L.GlobalOr("LEVEL", L["Level"]) .. " " .. L.LevelSpan(minLevel, maxLevel)
end
