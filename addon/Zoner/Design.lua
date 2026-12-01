local ADDON, ns = ...

-- The numbers of docs/DESIGN.md as code: faces and glyph coverage (3), palette
-- (4), layout metrics (5) and the animation timeline (7). Everything here is a
-- pure function of its arguments so tests can check it without a client;
-- Announcer.lua draws with it and re-exports it as ns.Announcer.*.
local Design = {}
ns.Design = Design

local FONT_DIR = ns.PATH .. "Fonts\\"
local FONT_FILES = {
  welcome = FONT_DIR .. "IMFeENit28P.ttf",
  name = FONT_DIR .. "Cinzel-Bold.ttf",
  line = FONT_DIR .. "Cinzel-Regular.ttf",
}
local NON_LATIN_LOCALES = { ruRU = true, koKR = true, zhCN = true, zhTW = true }

-- DESIGN 3.6: code points proven present in all three faces.
local WHITELIST = {
  { 0x20, 0x7E }, { 0xA0, 0xFF }, { 0x152, 0x153 }, { 0x160, 0x161 }, { 0x178, 0x178 },
  { 0x17D, 0x17E }, { 0x2013, 0x2014 }, { 0x2018, 0x2019 }, { 0x201C, 0x201D },
}

-- Legibility floors are absolute (DESIGN 10.1). The caps are the 1080p limits
-- and grow with the screen (see ComputeMetrics), so the proportions hold at
-- any resolution and UI scale.
local NAME_MIN_HEIGHT, NAME_MAX_HEIGHT = 24, 128
local WELCOME_MIN_HEIGHT, WELCOME_MAX_HEIGHT = 14, 64
local LINE_MIN_HEIGHT, LINE_MAX_HEIGHT = 12, 60
local SHRINK_FLOOR = 0.60
-- divider-arm.tga is 512 x 16 (make_media.py): the arm keeps this aspect.
local ARM_ASPECT = 32

-- DESIGN 4. Floats, not hex. `emblem` is the file under Media/.
local EMBLEM_CONTESTED = "emblem-contested.tga"
local THEMES = {
  alliance = { primary = { 0.788, 0.867, 1.000 }, secondary = { 0.612, 0.753, 0.961 }, accent = { 0.902, 0.745, 0.333 }, shadow = { 0.016, 0.039, 0.102 }, emblem = "emblem-alliance.tga" },
  horde = { primary = { 0.941, 0.541, 0.471 }, secondary = { 0.878, 0.643, 0.408 }, accent = { 0.812, 0.541, 0.290 }, shadow = { 0.102, 0.024, 0.016 }, emblem = "emblem-horde.tga" },
  contested = { primary = { 1.000, 0.761, 0.278 }, secondary = { 0.949, 0.875, 0.643 }, accent = { 0.902, 0.725, 0.290 }, shadow = { 0.102, 0.063, 0.016 }, emblem = EMBLEM_CONTESTED },
  sanctuary = { primary = { 0.957, 0.969, 0.980 }, secondary = { 0.737, 0.784, 0.831 }, accent = { 0.847, 0.878, 0.914 }, shadow = { 0.027, 0.043, 0.071 }, emblem = "emblem-sanctuary.tga" },
  neutral = { primary = { 0.706, 0.847, 0.627 }, secondary = { 0.839, 0.776, 0.529 }, accent = { 0.788, 0.690, 0.373 }, shadow = { 0.024, 0.063, 0.039 }, emblem = "emblem-neutral.tga" },
  ffa = { primary = { 1.000, 0.290, 0.239 }, secondary = { 0.949, 0.710, 0.682 }, accent = { 0.851, 0.220, 0.180 }, shadow = { 0.110, 0.016, 0.012 }, emblem = EMBLEM_CONTESTED },
}
THEMES.combat = THEMES.ffa
local DANGER_COLOUR = { 1.000, 0.604, 0.235 }
local DANGER_SHADOW = { 0.420, 0.071, 0.047 }

-- DESIGN 5.1-5.3: reference sizes in ru. Minimal and subzone variants only list
-- what they have; a missing entry means the element does not exist there.
-- ruleGap is a fraction of the name's line box, which includes the font descent
-- (0.37 em for Cinzel) that capitals never use, so it is small. It was tuned on
-- a SIMULATED line box: re-check the name-to-rule look in game
-- (docs/IN-GAME-VALIDATION.md).
local LAYOUTS = {
  cinematic = {
    name = 76, welcome = 34, territory = 30, level = 26, danger = 24, glyph = 22,
    maxWidth = { 0.62, 1.15 }, divider = { 1.10, 560, 1100 }, ornament = { 96, 24 }, emblem = 56,
    ruleGap = 0.02, bareGap = 0.12, firstGap = 10,
  },
  minimal = {
    name = 44, territory = 24,
    maxWidth = { 0.50, 0.90 }, divider = { 0.9, 240, 560 }, ornament = { 48, 12 },
    ruleGap = 0.02, firstGap = 8,
  },
  ["cinematic-subzone"] = {
    name = 50,
    maxWidth = { 0.50, 0.90 }, divider = { 0.9, 300, 700 }, ornament = { 64, 16 },
    ruleGap = 0.02,
  },
  ["minimal-subzone"] = {
    name = 36,
    maxWidth = { 0.50, 0.90 },
  },
}

local function clamp(value, low, high)
  if value < low then
    return low
  elseif value > high then
    return high
  end
  return value
end

local function clamp01(value)
  return clamp(value, 0, 1)
end

---------------------------------------------------------------------------
-- Fonts
---------------------------------------------------------------------------

local function isWhitelisted(text)
  local index, length = 1, #text
  while index <= length do
    local lead = text:byte(index)
    local continuation, codepoint
    if lead < 0x80 then
      continuation, codepoint = 0, lead
    elseif lead >= 0xC2 and lead <= 0xDF then
      continuation, codepoint = 1, lead - 0xC0
    elseif lead >= 0xE0 and lead <= 0xEF then
      continuation, codepoint = 2, lead - 0xE0
    elseif lead >= 0xF0 and lead <= 0xF4 then
      continuation, codepoint = 3, lead - 0xF0
    else
      return false
    end
    for offset = 1, continuation do
      local byte = text:byte(index + offset)
      if not byte or byte < 0x80 or byte > 0xBF then
        return false
      end
      codepoint = codepoint * 64 + (byte - 0x80)
    end
    if continuation == 2 and codepoint < 0x800 then
      return false -- overlong encoding
    end
    local allowed = false
    for _, range in ipairs(WHITELIST) do
      if codepoint >= range[1] and codepoint <= range[2] then
        allowed = true
        break
      end
    end
    if not allowed then
      return false
    end
    index = index + continuation + 1
  end
  return true
end

-- role: "welcome" | "name" | "line". Returns the font file and whether it is one
-- of ours. The client font covers every locale and any glyph our faces lack.
-- Only a non-empty string is a usable font path; anything else (nil, a stray
-- table or number) would be passed straight into SetFont.
local function standardFont()
  local path = _G.STANDARD_TEXT_FONT
  if type(path) == "string" and path ~= "" then
    return path
  end
  return "Fonts\\FRIZQT__.TTF"
end

function Design.ChooseFont(locale, text, role)
  local custom = FONT_FILES[role or "name"]
  if not custom or NON_LATIN_LOCALES[locale] or type(text) ~= "string" or not isWhitelisted(text) then
    return standardFont(), false
  end
  return custom, true
end

---------------------------------------------------------------------------
-- Pure layout maths
---------------------------------------------------------------------------

-- screenW/screenH are UIParent's size in UI units (UI scale already inside);
-- physicalH is the real pixel height, used only for the one-pixel shadow floor.
function Design.ComputeMetrics(screenW, screenH, settings, variant, physicalH)
  local cfg = LAYOUTS[variant] or LAYOUTS.cinematic
  local ru = screenH / 1080
  local scale, textSize = settings.scale or 1, settings.textSize or 1
  local ruS = ru * scale
  local textScale = ruS * textSize
  local pixel = (type(physicalH) == "number" and physicalH > 0) and screenH / physicalH or ru
  local capGrowth = math.max(1, ru)
  local welcomeMax, lineMax = WELCOME_MAX_HEIGHT * capGrowth, LINE_MAX_HEIGHT * capGrowth
  local metrics = {
    cfg = cfg, ru = ru, ruS = ruS, pixel = pixel,
    nameMin = NAME_MIN_HEIGHT,
    nameHeight = clamp(cfg.name * textScale, NAME_MIN_HEIGHT, NAME_MAX_HEIGHT * capGrowth),
    welcomeMin = WELCOME_MIN_HEIGHT, welcomeMax = welcomeMax,
    welcomeHeight = cfg.welcome and clamp(cfg.welcome * textScale, WELCOME_MIN_HEIGHT, welcomeMax) or 0,
    lineMin = LINE_MIN_HEIGHT, lineMax = lineMax,
    territoryHeight = cfg.territory and clamp(cfg.territory * textScale, LINE_MIN_HEIGHT, lineMax) or 0,
    levelHeight = cfg.level and clamp(cfg.level * textScale, LINE_MIN_HEIGHT, lineMax) or 0,
    dangerHeight = cfg.danger and clamp(cfg.danger * textScale, LINE_MIN_HEIGHT, lineMax) or 0,
    maxW = math.min(cfg.maxWidth[1] * screenW, cfg.maxWidth[2] * screenH),
    nameShadow = math.max(2.5 * ru, pixel),
    lineShadow = math.max(1.5 * ru, pixel),
    ornamentShadow = math.max(1.5 * ru, pixel),
    armHeight = 12 * ruS,
    armGap = 10 * ruS,
    glyph = (cfg.glyph or 0) * ruS,
    glyphGap = 8 * ruS,
    firstGap = (cfg.firstGap or 0) * ruS,
    levelGap = 4 * ruS,
    dangerGap = 8 * ruS,
  }
  if cfg.divider then
    metrics.dividerFactor = cfg.divider[1]
    metrics.dividerMin, metrics.dividerMax = cfg.divider[2] * ruS, cfg.divider[3] * ruS
    metrics.ornamentW, metrics.ornamentH = cfg.ornament[1] * ruS, cfg.ornament[2] * ruS
  end
  metrics.emblemSize = (cfg.emblem or 0) * ruS
  return metrics
end

-- DESIGN 5.1: shrink to the 0.60 floor, then wrap. Returns height, wrap. Never
-- truncates; `minHeight` keeps the accessibility floor (DESIGN 10.1).
function Design.FitName(width, maxW, nominalHeight, minHeight)
  if not (width > maxW) then
    return nominalHeight, false
  end
  local floor = math.max(nominalHeight * SHRINK_FLOOR, minHeight or 0)
  local fitted = nominalHeight * maxW / width
  if fitted >= floor then
    return fitted, false
  end
  return floor, true
end

-- DESIGN 5.1 hierarchy: every line under the name keeps its reference share of
-- the name as it is actually drawn (after shrinking or wrapping), within its
-- absolute floor and the screen-scaled cap, so name : next line holds for long
-- names. `line` is "welcome", "territory", "level" or "danger"; returns 0
-- where the variant has no such line.
function Design.LineHeight(metrics, fittedNameHeight, line)
  local cfg = metrics.cfg
  if not cfg[line] then
    return 0
  end
  local low, high = metrics.lineMin, metrics.lineMax
  if line == "welcome" then
    low, high = metrics.welcomeMin, metrics.welcomeMax
  end
  return clamp(fittedNameHeight * cfg[line] / cfg.name, low, high)
end

function Design.WelcomeHeight(metrics, fittedNameHeight)
  return Design.LineHeight(metrics, fittedNameHeight, "welcome")
end

-- One divider arm at the texture's native aspect, so the beads are neither
-- squashed nor stretched: the height follows the width up to `maxHeight`, never
-- below one physical pixel (`hairline`), and the width never exceeds what the
-- height allows. Returns width, height.
function Design.ArmSize(armWidth, maxHeight, hairline)
  local height = math.max(hairline, math.min(armWidth / ARM_ASPECT, maxHeight))
  return math.min(armWidth, height * ARM_ASPECT), height
end

-- Seconds into the timeline at which the name starts to appear. A replacing
-- announcement starts there, so the gap after the dip is the dip only.
function Design.NameStart(variant, fadeIn)
  if variant == "cinematic" then
    return 0.15 * fadeIn
  elseif variant == "cinematic-subzone" then
    return 0.15 * 0.75 * fadeIn
  end
  return 0
end

function Design.GetTheme(territory)
  return THEMES[territory] or THEMES.neutral
end

---------------------------------------------------------------------------
-- Timeline (DESIGN 7): pure, allocation-free after load. The returned table is
-- reused by the next call, so copy what you need.
---------------------------------------------------------------------------

local ELEMENTS = { "welcome", "name", "arms", "centre", "territory", "level", "danger" }
local timeline = { total = 0, holdStart = 0, finished = false }
for _, key in ipairs(ELEMENTS) do
  timeline[key] = { alpha = 0, yOffset = 0, progress = 0 }
end

local function outCubic(p)
  local rest = 1 - clamp01(p)
  return 1 - rest * rest * rest
end

local function inCubic(p)
  p = clamp01(p)
  return p * p * p
end

local function inOutSine(p)
  return 0.5 - 0.5 * math.cos(math.pi * clamp01(p))
end

local function phase(t, start, duration)
  if duration <= 0 then
    return t >= start and 1 or 0
  end
  return clamp01((t - start) / duration)
end

-- yOffset is in ru (positive = up): an entering element starts `drift` below.
local function enter(entry, eased, drift)
  entry.alpha, entry.progress, entry.yOffset = eased, eased, -drift * (1 - eased)
end

local function absent(entry)
  entry.alpha, entry.progress, entry.yOffset = 0, 0, 0
end

-- variant: "cinematic" | "cinematic-subzone" | "minimal" ("minimal-subzone" is
-- the same alpha-only motion). fadeIn/hold/fadeOut are the F, D, O settings.
function Design.Timeline(variant, fadeIn, hold, fadeOut, t)
  local r = timeline
  local outDuration, retractArms
  if variant == "minimal" or variant == "minimal-subzone" then
    local f = math.max(0.2, 0.5 * fadeIn)
    outDuration = math.max(0.3, 0.6 * fadeOut)
    r.holdStart = 1.3 * f + 0.6 * hold
    r.total = r.holdStart + outDuration
    enter(r.name, outCubic(phase(t, 0, f)), 0)
    enter(r.arms, outCubic(phase(t, 0.2 * f, f)), 0)
    r.arms.progress = 1 -- the rule only fades, it is not drawn out
    enter(r.centre, r.arms.alpha, 0)
    enter(r.territory, outCubic(phase(t, 0.3 * f, f)), 0)
    absent(r.welcome)
    absent(r.level)
    absent(r.danger)
  else
    local subzone = variant == "cinematic-subzone"
    local k = subzone and 0.75 or 1
    local f, d = fadeIn * k, hold * k
    outDuration = fadeOut * k
    retractArms = true
    r.holdStart = 1.15 * f + d
    r.total = r.holdStart + outDuration
    enter(r.name, outCubic(phase(t, 0.15 * f, f)), subzone and 6 or 10)
    r.arms.alpha = outCubic(phase(t, 0.45 * f, 0.5 * f))
    r.arms.progress = outCubic(phase(t, 0.45 * f, f))
    r.arms.yOffset = 0
    enter(r.centre, outCubic(phase(t, 0.45 * f, 0.6 * f)), 0)
    if subzone then
      absent(r.welcome)
      absent(r.territory)
      absent(r.level)
      absent(r.danger)
    else
      enter(r.welcome, outCubic(phase(t, 0, f)), 6)
      enter(r.territory, outCubic(phase(t, 0.8 * f, 0.8 * f)), 6)
      enter(r.level, outCubic(phase(t, 0.95 * f, 0.8 * f)), 6)
      enter(r.danger, outCubic(phase(t, 1.10 * f, 0.8 * f)), 0)
    end
  end

  r.finished = t >= r.total
  local sinceHold = t - r.holdStart
  if sinceHold > 0 then
    local fade = 1 - inOutSine(phase(sinceHold, 0, outDuration))
    for index = 1, #ELEMENTS do
      local entry = r[ELEMENTS[index]]
      entry.alpha = entry.alpha * fade
    end
    if retractArms then
      r.arms.progress = r.arms.progress * (1 - inCubic(phase(sinceHold, 0, 0.7 * outDuration)))
    end
  end
  return r
end

Design.StandardFont = standardFont
Design.THEMES = THEMES
Design.LAYOUTS = LAYOUTS
Design.DANGER_COLOUR = DANGER_COLOUR
Design.DANGER_SHADOW = DANGER_SHADOW
Design.ELEMENTS = ELEMENTS
Design.clamp = clamp
Design.clamp01 = clamp01
Design.inOutSine = inOutSine
