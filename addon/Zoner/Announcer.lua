local ADDON, ns = ...
local L = ns.L
local Design = ns.Design

-- The floating announcement (DESIGN 5, 7, 10): text and ornaments only, no
-- panel. One frame, built on the first Show and reused for ever. Layout, fonts,
-- palette and the timeline come from Design.lua; this file owns the frame, the
-- placement of every part and the animation driver.
local Announcer = {}
ns.Announcer = Announcer

Announcer.ChooseFont = Design.ChooseFont
Announcer.ComputeMetrics = Design.ComputeMetrics
Announcer.FitName = Design.FitName
Announcer.Timeline = Design.Timeline
Announcer.GetTheme = Design.GetTheme

local MEDIA = ns.PATH .. "Media\\"
local FONT_FLAGS = "OUTLINE" -- never THICKOUTLINE (fills Cinzel's serifs), never none
local SHADOW_ALPHA = 0.85
local ORNAMENT_SHADOW_ALPHA = 0.6
local WRAP_SPACING = 0.95
local DIP_SECONDS, HIDE_SECONDS = 0.25, 0.15
-- The danger glyph is centred on the text's cap height, which sits a little
-- above the centre of the line box (ascent and descent), as a share of the text size.
local GLYPH_CAP_LIFT = 0.05
-- The stack keeps this clear of every screen edge, in ru.
local EDGE_MARGIN = 4
-- A long frame (loading screen, alt-tab) must not skip the fade-in.
local MAX_STEP = 0.1

local THEMES, LAYOUTS = Design.THEMES, Design.LAYOUTS
local DANGER_COLOUR, DANGER_SHADOW = Design.DANGER_COLOUR, Design.DANGER_SHADOW
local ELEMENTS = Design.ELEMENTS
local clamp, clamp01, inOutSine = Design.clamp, Design.clamp01, Design.inOutSine
local standardFont = Design.StandardFont

---------------------------------------------------------------------------
-- Frame and parts (created once)
---------------------------------------------------------------------------

local frame
local parts = {}    -- name -> { obj, point, x, y }
local elements = {} -- key -> { parts = {...}, active, lastAlpha, lastShift, lastProgress }

local function newPart(name, obj)
  local part = { obj = obj, point = "CENTER", x = 0, y = 0 }
  parts[name] = part
  return part
end

local function newText(name)
  local text = frame:CreateFontString(nil, "OVERLAY")
  text:SetJustifyH("CENTER")
  text:SetWordWrap(false)
  return newPart(name, text)
end

local function newTexture(name, layer, file, r, g, b, a)
  local texture = frame:CreateTexture(nil, layer)
  if file then
    texture:SetTexture(MEDIA .. file)
  end
  if r then
    texture:SetVertexColor(r, g, b, a)
  end
  return newPart(name, texture)
end

local function newElement(key, ...)
  elements[key] = { key = key, parts = { ... } }
end

local function ensureFrame()
  if frame then
    return
  end
  frame = CreateFrame("Frame", nil, UIParent)
  frame:SetFrameStrata("LOW")
  frame:EnableMouse(false)
  frame:SetSize(1, 1)
  frame:Hide()

  local shadow = ORNAMENT_SHADOW_ALPHA
  newTexture("armLeftShadow", "BACKGROUND", "divider-arm.tga", 0, 0, 0, shadow)
  newTexture("armRightShadow", "BACKGROUND", "divider-arm.tga", 0, 0, 0, shadow)
  newTexture("centreShadow", "BACKGROUND", nil, 0, 0, 0, shadow)
  newTexture("glyphShadow", "BACKGROUND", "danger-mark.tga", DANGER_SHADOW[1], DANGER_SHADOW[2], DANGER_SHADOW[3], 1)
  newTexture("armLeft", "ARTWORK", "divider-arm.tga")
  newTexture("armRight", "ARTWORK", "divider-arm.tga")
  newTexture("centre", "ARTWORK")
  newTexture("glyph", "ARTWORK", "danger-mark.tga", DANGER_COLOUR[1], DANGER_COLOUR[2], DANGER_COLOUR[3], 1)
  for _, key in ipairs({ "welcome", "name", "territory", "level", "danger" }) do
    newText(key)
  end
  parts.armLeft.point, parts.armLeftShadow.point = "RIGHT", "RIGHT"
  parts.armRight.point, parts.armRightShadow.point = "LEFT", "LEFT"

  newElement("welcome", parts.welcome)
  newElement("name", parts.name)
  newElement("arms", parts.armLeftShadow, parts.armRightShadow, parts.armLeft, parts.armRight)
  newElement("centre", parts.centreShadow, parts.centre)
  newElement("territory", parts.territory)
  newElement("level", parts.level)
  newElement("danger", parts.danger, parts.glyphShadow, parts.glyph)
end

---------------------------------------------------------------------------
-- Resolving a payload into what will be drawn
---------------------------------------------------------------------------

local view = {}
local playMode -- the mode of the card being drawn; fixed when it starts so a relayout cannot change it
local ARM_NAMES = { "armLeft", "armRight" }
local LINES = { "territory", "level" }

-- The live settings with every number the Announcer does arithmetic on read
-- through ns.Validate (default when invalid, clamped to range): a value written
-- into the settings table behind ns.Set must not raise inside a texture call.
-- One reused table; the caller reads it at once.
local NUMERIC_SETTINGS = { "fadeIn", "duration", "fadeOut", "opacity", "scale", "textSize", "posX", "posY" }
local readable = {}

local function readSettings()
  local live = ns.GetSettings()
  for key, value in pairs(live) do
    readable[key] = value
  end
  for _, key in ipairs(NUMERIC_SETTINGS) do
    local _, cleaned = ns.Validate(key, live[key])
    readable[key] = cleaned
  end
  return readable
end

local function nonEmpty(value)
  return type(value) == "string" and value ~= ""
end

local function levelText(payload)
  local zone = ns.Zone
  local low, high = payload.minLevel, payload.maxLevel
  if not (zone and zone.ValidLevels and zone.ValidLevels(low, high)) then
    return nil
  end
  return L.LevelRange(low, high)
end

local function displayName(payload)
  local name
  if payload.kind == "subzone" then
    name = payload.subzone
  else
    name = payload.zone
  end
  return nonEmpty(name) and name or nil
end

-- Fills the shared `view` table. Missing data means a nil field: the line is
-- not drawn and the stack closes up (DESIGN 5.1), never a placeholder.
local function resolveView(payload, settings)
  local subzone = payload.kind == "subzone"
  local minimal = playMode == "minimal"
  view.layout = (minimal and "minimal" or "cinematic") .. (subzone and "-subzone" or "")
  view.timeline = minimal and "minimal" or (subzone and "cinematic-subzone" or "cinematic")
  view.name = displayName(payload)
  view.theme = THEMES[payload.territory] or THEMES.neutral
  local cfg = LAYOUTS[view.layout]
  view.welcome = cfg.welcome and L["Welcome to"] or nil
  view.territory = cfg.territory and settings.showTerritory and nonEmpty(payload.territoryLabel) and payload.territoryLabel or nil
  view.level = cfg.level and settings.showLevels and levelText(payload) or nil
  view.danger = cfg.danger and settings.showDanger and payload.danger == true and L["Dangerous for your level"] or nil
  view.rule = cfg.divider ~= nil and settings.showDecor == true
  view.emblem = view.rule and cfg.emblem ~= nil and settings.showEmblem == true
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------

local opacity, shiftUnit = 1, 1 -- shiftUnit: UI units per ru of drift

local function setHeight(part, height)
  part.obj:SetFont(part.fontPath, height, FONT_FLAGS)
end

local function styleText(part, role, text, height, colour, shadowOffset)
  local fontString = part.obj
  local path = Announcer.ChooseFont(GetLocale(), text, role)
  if fontString:SetFont(path, height, FONT_FLAGS) == false then
    path = standardFont()
    fontString:SetFont(path, height, FONT_FLAGS)
  end
  part.fontPath = path
  local shadow = view.theme.shadow
  fontString:SetTextColor(colour[1], colour[2], colour[3], 1)
  fontString:SetShadowColor(shadow[1], shadow[2], shadow[3], SHADOW_ALPHA)
  fontString:SetShadowOffset(shadowOffset, -shadowOffset)
  fontString:SetText(text)
end

local function setActive(key, active)
  local element = elements[key]
  element.active = active
  element.lastAlpha, element.lastShift, element.lastProgress = nil, nil, nil
  for _, part in ipairs(element.parts) do
    part.obj:SetShown(active)
  end
end

-- Places a line below `cursor` (the bottom edge of the previous element, y up).
-- Returns the new bottom edge.
local function stackLine(part, cursor, gap, boxHeight)
  part.x, part.y = 0, cursor - gap - boxHeight / 2
  return cursor - gap - boxHeight
end

-- Returns the distance from the frame centre to the outer end of the arms.
local function layoutDivider(m, nameWidth, slotY, slotW, slotH)
  local theme = view.theme
  local accent = theme.accent
  local length = clamp(nameWidth * m.dividerFactor, m.dividerMin, m.dividerMax)
  local wantedWidth = math.max((length - slotW - 2 * m.armGap) / 2, 0)
  local armWidth, armHeight = Design.ArmSize(wantedWidth, m.armHeight, m.pixel)
  local inner, drop = slotW / 2 + m.armGap, m.ornamentShadow
  local arms = elements.arms
  arms.armWidth, arms.armHeight = armWidth, armHeight
  for _, name in ipairs(ARM_NAMES) do
    local part, shadowPart = parts[name], parts[name .. "Shadow"]
    local sign = name == "armRight" and 1 or -1
    part.x, part.y = sign * inner, slotY
    shadowPart.x, shadowPart.y = sign * inner + drop, slotY - drop
    part.obj:SetHeight(armHeight)
    shadowPart.obj:SetHeight(armHeight)
    part.obj:SetVertexColor(accent[1], accent[2], accent[3], 1)
  end
  local centre, centreShadow = parts.centre, parts.centreShadow
  local file = view.emblem and theme.emblem or "divider-centre.tga"
  centre.obj:SetTexture(MEDIA .. file)
  centreShadow.obj:SetTexture(MEDIA .. file)
  centre.obj:SetVertexColor(accent[1], accent[2], accent[3], 1)
  centre.obj:SetSize(slotW, slotH)
  centreShadow.obj:SetSize(slotW, slotH)
  centre.x, centre.y = 0, slotY
  centreShadow.x, centreShadow.y = m.ornamentShadow, slotY - m.ornamentShadow
  return inner + armWidth
end

-- Returns the width of the whole row.
local function layoutDangerRow(m, y, dangerHeight)
  local text = parts.danger
  local textWidth = text.obj:GetStringWidth()
  local rowWidth = m.glyph + m.glyphGap + textWidth
  local glyphX = -rowWidth / 2 + m.glyph / 2
  local glyphY = y + GLYPH_CAP_LIFT * dangerHeight
  text.x, text.y = -rowWidth / 2 + m.glyph + m.glyphGap + textWidth / 2, y
  parts.glyph.x, parts.glyph.y = glyphX, glyphY
  parts.glyphShadow.x, parts.glyphShadow.y = glyphX + m.lineShadow, glyphY - m.lineShadow
  parts.glyph.obj:SetSize(m.glyph, m.glyph)
  parts.glyphShadow.obj:SetSize(m.glyph, m.glyph)
  return rowWidth
end

-- The centre that keeps a span of `below` and `above` around it inside a
-- screen of `size` (centred on 0) with `margin` to spare. A span too large for
-- the screen is centred instead of pinned to one edge.
local function keepOnScreen(centre, size, below, above, margin)
  local low, high = -size / 2 + margin + below, size / 2 - margin - above
  if low > high then
    return (low + high) / 2
  end
  return clamp(centre, low, high)
end

-- Width of the widest drawn line of a wrapped string. GetStringWidth is the
-- unwrapped width; anything unusable from GetWrappedWidth falls back to it.
local function wrappedWidth(fontString)
  if type(fontString.GetWrappedWidth) == "function" then
    local width = fontString:GetWrappedWidth()
    if type(width) == "number" and width > 0 then
      return width
    end
  end
  return fontString:GetStringWidth()
end

-- Positions are relative to the frame centre, which is the zone name's centre
-- (the stable anchor, DESIGN 5), so optional lines never move the name.
local function configure(payload)
  local settings = readSettings()
  local width, height = UIParent:GetWidth(), UIParent:GetHeight()
  local getPhysicalSize = _G.GetPhysicalScreenSize
  local _, physicalH
  if type(getPhysicalSize) == "function" then
    _, physicalH = getPhysicalSize()
  end
  resolveView(payload, settings)
  local m = Announcer.ComputeMetrics(width, height, settings, view.layout, physicalH)
  local theme = view.theme
  opacity, shiftUnit = settings.opacity or 1, m.ruS

  local name = parts.name
  styleText(name, "name", view.name, m.nameHeight, theme.primary, m.nameShadow)
  name.obj:SetWidth(0)
  name.obj:SetWordWrap(false)
  local fitted, wrap = Announcer.FitName(name.obj:GetStringWidth(), m.maxW, m.nameHeight, m.nameMin)
  if fitted ~= m.nameHeight then
    setHeight(name, fitted)
  end
  if wrap then
    name.obj:SetWidth(m.maxW)
    name.obj:SetWordWrap(true)
    name.obj:SetSpacing((WRAP_SPACING - 1) * fitted)
  else
    name.obj:SetSpacing(0)
  end
  local nameBox = name.obj:GetStringHeight()
  -- A wrapped string is as wide as its widest line, not as its unwrapped length.
  local nameWidth = math.min(wrap and wrappedWidth(name.obj) or name.obj:GetStringWidth(), m.maxW)
  local top, halfWidth = nameBox / 2, nameWidth / 2 -- extent of the stack around the frame centre
  name.x, name.y = 0, 0
  setActive("name", true)

  setActive("welcome", view.welcome ~= nil)
  if view.welcome then
    local welcome = parts.welcome
    styleText(welcome, "welcome", view.welcome, Design.WelcomeHeight(m, fitted), theme.secondary, m.lineShadow)
    welcome.x = 0
    welcome.y = nameBox / 2 - 0.10 * nameBox + welcome.obj:GetStringHeight() / 2
    top = welcome.y + welcome.obj:GetStringHeight() / 2
    halfWidth = math.max(halfWidth, welcome.obj:GetStringWidth() / 2)
  end

  -- Everything below the name hangs from `cursor`, the bottom edge so far.
  local cursor = -nameBox / 2
  local cfg = m.cfg
  local firstGap = cfg.bareGap and cfg.bareGap * nameBox or m.firstGap
  setActive("arms", view.rule)
  setActive("centre", view.rule)
  if view.rule then
    local slotW = view.emblem and m.emblemSize or m.ornamentW
    local slotH = view.emblem and m.emblemSize or m.ornamentH
    local slotY = cursor - cfg.ruleGap * nameBox - slotH / 2
    halfWidth = math.max(halfWidth, layoutDivider(m, nameWidth, slotY, slotW, slotH))
    cursor = slotY - slotH / 2
    firstGap = m.firstGap
  end

  local stacked = false
  for _, line in ipairs(LINES) do
    local text = view[line]
    setActive(line, text ~= nil)
    if text then
      local part = parts[line]
      styleText(part, "line", text, Design.LineHeight(m, fitted, line), theme.secondary, m.lineShadow)
      cursor = stackLine(part, cursor, stacked and m.levelGap or firstGap, part.obj:GetStringHeight())
      halfWidth = math.max(halfWidth, part.obj:GetStringWidth() / 2)
      stacked = true
    end
  end

  setActive("danger", view.danger ~= nil)
  if view.danger then
    local part = parts.danger
    local dangerHeight = Design.LineHeight(m, fitted, "danger")
    styleText(part, "line", view.danger, dangerHeight, DANGER_COLOUR, m.lineShadow)
    local rowHeight = math.max(part.obj:GetStringHeight(), m.glyph)
    cursor = cursor - (stacked and m.dangerGap or firstGap) - rowHeight
    halfWidth = math.max(halfWidth, layoutDangerRow(m, cursor + rowHeight / 2, dangerHeight) / 2)
  end

  local margin = EDGE_MARGIN * m.ru
  local centreX = keepOnScreen((settings.posX or 0) / 100 * width, width, halfWidth, halfWidth, margin)
  local centreY = keepOnScreen((settings.posY or 0) / 100 * height, height, -cursor, top, margin)
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", UIParent, "CENTER", centreX, centreY)
  return settings
end

---------------------------------------------------------------------------
-- Animation driver
---------------------------------------------------------------------------

local state = "idle" -- idle | play | ramp
local current, pending
local clock, mul = 0, 1       -- timeline time; extra frame-alpha multiplier
local rampClock, rampLength, rampFrom = 0, 0, 1
local playVariant, fadeIn, hold, fadeOut = "cinematic", 0.8, 3.5, 1.2
local start

local function placeElement(element, shift)
  for _, part in ipairs(element.parts) do
    part.obj:ClearAllPoints()
    part.obj:SetPoint(part.point, frame, "CENTER", part.x, part.y + shift)
  end
end

local function setArmProgress(element, progress)
  local armWidth = math.max(progress * element.armWidth, 0.5) -- 0 would mean "unsized"
  local left, right = parts.armLeft.obj, parts.armRight.obj
  local leftShadow, rightShadow = parts.armLeftShadow.obj, parts.armRightShadow.obj
  left:SetWidth(armWidth)
  leftShadow:SetWidth(armWidth)
  right:SetWidth(armWidth)
  rightShadow:SetWidth(armWidth)
  -- the left arm is the same texture mirrored: its texture coordinates run right to left
  left:SetTexCoord(progress, 0, 0, 1)
  leftShadow:SetTexCoord(progress, 0, 0, 1)
  right:SetTexCoord(0, progress, 0, 1)
  rightShadow:SetTexCoord(0, progress, 0, 1)
end

-- Writes only what changed since the last frame, so the hold phase is free.
local function applyTimeline(r)
  for index = 1, #ELEMENTS do
    local key = ELEMENTS[index]
    local element = elements[key]
    if element.active then
      local entry = r[key]
      local shift = entry.yOffset * shiftUnit
      if element.lastShift ~= shift then
        element.lastShift = shift
        placeElement(element, shift)
      end
      if element.lastAlpha ~= entry.alpha then
        element.lastAlpha = entry.alpha
        for _, part in ipairs(element.parts) do
          part.obj:SetAlpha(entry.alpha)
        end
      end
      if key == "arms" and element.lastProgress ~= entry.progress then
        element.lastProgress = entry.progress
        setArmProgress(element, entry.progress)
      end
    end
  end
end

local function setFrameAlpha()
  frame:SetAlpha(opacity * mul)
end

local function finish()
  state, current, pending = "idle", nil, nil
  mul = 1
  frame:SetScript("OnUpdate", nil)
  frame:Hide()
end

local function startRamp(seconds)
  state, rampClock, rampLength, rampFrom = "ramp", 0, seconds, mul
end

local function onUpdate(_, elapsed)
  if elapsed > MAX_STEP then
    elapsed = MAX_STEP
  end
  if state == "play" then
    clock = clock + elapsed
    local r = Announcer.Timeline(playVariant, fadeIn, hold, fadeOut, clock)
    applyTimeline(r)
    if r.finished then
      finish()
    end
  elseif state == "ramp" then
    rampClock = rampClock + elapsed
    local progress = clamp01(rampClock / rampLength)
    mul = rampFrom * (1 - inOutSine(progress))
    setFrameAlpha()
    if progress >= 1 then
      local waiting = pending
      pending = nil
      if waiting then
        start(waiting, true)
      else
        finish()
      end
    end
  end
end

-- Lays the payload out and starts its timeline at t = 0. A payload that takes
-- over after the dip starts where the name begins to appear, so "Welcome to"
-- and the name return together and the gap on screen is the dip alone.
-- `payload.onStart`, if set, runs once the announcement is on screen.
function start(payload, replacing)
  current, pending = payload, nil
  playMode = payload.followMode and ns.EffectiveMode() or payload.mode
  local settings = configure(payload)
  playVariant = view.timeline
  fadeIn, hold, fadeOut = settings.fadeIn, settings.duration, settings.fadeOut
  state, clock, mul = "play", replacing and Design.NameStart(playVariant, fadeIn) or 0, 1
  setFrameAlpha()
  applyTimeline(Announcer.Timeline(playVariant, fadeIn, hold, fadeOut, clock))
  frame:Show()
  frame:SetScript("OnUpdate", onUpdate)
  -- Last, so a callback that errors or re-enters Show finds a consistent state.
  if type(payload.onStart) == "function" then
    pcall(payload.onStart)
  end
end

---------------------------------------------------------------------------
-- Public API (CONTRACT)
---------------------------------------------------------------------------

-- A Show while one is in flight dips the current one (never two stacks at once)
-- and the LAST payload received during the dip is the one that plays.
function Announcer.Show(payload)
  if type(payload) ~= "table" or not displayName(payload) then
    return false
  end
  -- The Announcer reads a payload later (after the dip, on every Relayout), so
  -- it keeps its own copy: the caller's table can change without effect.
  local copy = {}
  for key, value in pairs(payload) do
    copy[key] = value
  end
  payload = copy
  ensureFrame()
  if state == "idle" then
    start(payload)
    return true
  end
  -- A preview is a sample of the look: it must not replace a real card that is
  -- already waiting, or the zone would be seen but never committed as visited.
  if payload.preview and pending and not pending.preview then
    return false
  end
  pending = payload
  if state == "play" then
    startRamp(DIP_SECONDS)
  end
  return true
end

-- Forgets the card waiting behind the dip unless it is for `zoneName`: the
-- player has since settled somewhere else. A card already on screen stays.
function Announcer.DropQueued(zoneName)
  if pending and pending.zone ~= zoneName then
    pending = nil
  end
end

function Announcer.Hide(instant)
  local hadPending = pending ~= nil
  pending = nil
  if state == "idle" then
    return
  end
  if instant then
    finish()
  elseif state == "play" or hadPending then
    startRamp(HIDE_SECONDS)
  end
end

function Announcer.IsShowing()
  return state ~= "idle"
end

-- Re-applies settings (scale, position, sizes, opacity, fonts) to what is on
-- screen without restarting its timeline.
function Announcer.Relayout()
  if state == "idle" or not current then
    return
  end
  configure(current)
  applyTimeline(Announcer.Timeline(playVariant, fadeIn, hold, fadeOut, clock))
  setFrameAlpha()
end

-- Handles to the frame, its parts (name -> { obj, point, x, y }) and elements,
-- for the tests and the preview tooling; nil before the first Show.
function Announcer.Inspect()
  if not frame then
    return nil
  end
  return { frame = frame, parts = parts, elements = elements }
end
