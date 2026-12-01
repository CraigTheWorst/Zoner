local ADDON, ns = ...
local L = ns.L

-- The settings window (DESIGN 8). Everything is built from ns.schema plus the
-- LAYOUT table below, on first Open, from plain textures and font strings: no
-- templates, no backdrops, no per-setting code. The only OnUpdate is the
-- tween driver, and it exists only while a tween is running.
local Options = {}
ns.Options = Options

local FALLBACK_VERSION = "1.0.0"
local WINDOW_NAME = "ZonerSettingsFrame"
local HEADER_MARK = ns.PATH .. "Media\\zoner-header.tga"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local CROSS = "\195\151" -- U+00D7, written as bytes so the file stays pure ASCII

local WINDOW_WIDTH, WINDOW_HEIGHT = 520, 540
local TITLE_HEIGHT = 40
local TAB_WIDTH, TAB_HEIGHT, TAB_STRIDE, TAB_TOP = 92, 26, 96, 44
local UNDERLINE_INSET = 8
local PAGE_LEFT, PAGE_TOP, PAGE_RIGHT, PAGE_BOTTOM = 14, 80, 22, 40
local PAGE_WIDTH = WINDOW_WIDTH - PAGE_LEFT - PAGE_RIGHT
local PAGE_HEIGHT = WINDOW_HEIGHT - PAGE_TOP - PAGE_BOTTOM
local ROW_HEIGHT = 30
local CONTROL_WIDTH, SLIDER_HEIGHT, VALUE_WIDTH = 150, 14, 44
-- The window opens this far (of the screen width) from the middle, on the side
-- the announcement is not on, so the live preview stays uncovered.
local PLACEMENT_OFFSET = 0.30

local ARRIVE_SECONDS = 0.14
local UNDERLINE_SECONDS = 0.18
local BORDER_TWEEN_SECONDS = 0.12
local TOOLTIP_DELAY = 0.3
local PREVIEW_DELAY = 0.5
local CONFIRM_SECONDS = 4

local COLOUR = {
  window = { 0.055, 0.055, 0.065 },
  panel = { 0.09, 0.09, 0.105 },
  border = { 0.18, 0.18, 0.21 },
  text = { 0.91, 0.91, 0.93 },
  muted = { 0.60, 0.60, 0.65 },
  dim = { 0.49, 0.49, 0.54 },
  accent = { 0.941, 0.788, 0.400 },
  danger = { 0.702, 0.149, 0.118 },
}
local WINDOW_ALPHA = 0.98
-- A barely-there light-to-dark wash over the window body and a one-pixel
-- highlight under the gold top line (DESIGN 1, the studio chrome).
local WASH_TOP = { 1, 1, 1, 0.035 }
local WASH_BOTTOM = { 0, 0, 0, 0.16 }
local HIGHLIGHT_ALPHA = 0.08
local TOP_LINE_HEIGHT = 2
local SHADOW_ALPHAS = { 0.34, 0.22, 0.13, 0.07, 0.035, 0.015 }
local SHADOW_RING_WIDTH = 2

---------------------------------------------------------------------------
-- Layout: what DESIGN 8.1-8.3 shows, in order. Each row names a schema key;
-- type, range and step come from ns.schema, never from here.
---------------------------------------------------------------------------

local MODE_NAMES = { cinematic = "Cinematic", minimal = "Minimal", disabled = "Disabled" }
local FREQUENCY_NAMES = {
  always = "Every visit",
  session = "First visit each session",
  character = "First visit per character",
}

local PERCENT = "%d%%"

local LAYOUT = {
  {
    id = "look", label = "Look", livePreview = true,
    rows = {
      { kind = "caption", label = "Announcement" },
      { kind = "cycle", key = "mode", label = "Display mode", names = MODE_NAMES,
        tip = "Cinematic shows the full title card. Minimal shows just the zone name, quietly. Disabled turns announcements off without removing the add-on." },
      { kind = "caption", label = "Size and position" },
      { kind = "slider", key = "textSize", label = "Text size", format = PERCENT, factor = 100,
        tip = "Makes the lettering larger or smaller. Ornaments keep their size." },
      { kind = "slider", key = "scale", label = "Overall scale", format = PERCENT, factor = 100,
        tip = "Scales the whole announcement: text, divider and emblem. Does not change this window." },
      { kind = "slider", key = "posX", label = "Horizontal position", format = PERCENT,
        tip = "Moves the announcement sideways. 0 is the middle of the screen, negative is left." },
      { kind = "slider", key = "posY", label = "Vertical position", format = PERCENT,
        tip = "Moves the zone name up or down. 0 is the middle of the screen, higher is up." },
      { kind = "slider", key = "opacity", label = "Opacity", format = PERCENT, factor = 100,
        tip = "How solid the announcement is. Lower it to make it more subtle." },
      { kind = "caption", label = "Content" },
      { kind = "toggle", key = "showTerritory", label = "Territory line",
        tip = "Shows the kind of territory, for example Alliance Territory or Sanctuary, when the game reports it." },
      { kind = "toggle", key = "showLevels", label = "Level range",
        tip = "Shows the recommended level range when the game provides one. Nothing is shown when it does not." },
      { kind = "toggle", key = "showDanger", label = "Danger indicator",
        tip = "Adds a warning line when the zone's levels are well above yours. It is not a territory type." },
      { kind = "toggle", key = "showDecor", label = "Decorative elements",
        tip = "Shows the ornamental divider." },
      { kind = "toggle", key = "showEmblem", label = "Emblem on the divider", needs = "showDecor",
        tip = "Shows a small emblem in the middle of the divider. Needs Decorative elements." },
    },
  },
  {
    id = "timing", label = "Timing", livePreview = true,
    rows = {
      { kind = "caption", label = "When to announce" },
      { kind = "cycle", key = "frequency", label = "Announcement frequency", names = FREQUENCY_NAMES,
        tip = "Every visit: whenever you enter a different zone. First visit each session: once per zone until you log out or reload. First visit per character: once per zone, ever, for this character." },
      { kind = "toggle", key = "subzones", label = "Subzone announcements",
        tip = "Also announces smaller areas inside a zone, such as towns and landmarks." },
      { kind = "slider", key = "cooldown", label = "Cooldown", format = "%d s", zeroText = "Off",
        tip = "The same zone will not be announced again within this many seconds. Stops repeats when you hop back and forth over a border." },
      { kind = "caption", label = "Timing" },
      { kind = "slider", key = "duration", label = "Duration", format = "%.1f s",
        tip = "How long the zone name stays fully visible, not counting the fades." },
      { kind = "slider", key = "fadeIn", label = "Fade in", format = "%.1f s",
        tip = "How long the announcement takes to appear." },
      { kind = "slider", key = "fadeOut", label = "Fade out", format = "%.1f s",
        tip = "How long the announcement takes to disappear." },
      { kind = "caption", label = "History" },
      { kind = "button", action = "forgetVisits", label = "Forget the zones this character has visited",
        tip = "Clears the first-visit record and the cooldown timers for this character and this session. Settings are not changed." },
    },
  },
  {
    id = "behaviour", label = "Behaviour",
    rows = {
      { kind = "caption", label = "Stay quiet" },
      { kind = "toggle", key = "suppressCombat", label = "In combat",
        tip = "No announcements while you are in combat. Missed ones are dropped, not shown later." },
      { kind = "toggle", key = "suppressRaid", label = "In raids",
        tip = "No announcements inside raid instances." },
      { kind = "toggle", key = "suppressDungeon", label = "In dungeons",
        tip = "No announcements inside dungeon instances." },
      { kind = "toggle", key = "suppressBattleground", label = "In battlegrounds",
        tip = "No announcements inside battlegrounds." },
      { kind = "toggle", key = "suppressArena", label = "In arenas",
        tip = "No announcements inside arenas." },
      { kind = "caption", label = "The game's own zone text" },
      { kind = "toggle", key = "hideNativeZoneText", label = "Hide the game's own zone text",
        tip = "Hides Blizzard's zone name banner while Zoner is on, so you do not see two. The subzone line is hidden too when Zoner announces subzones or you enter a new zone. Everything comes back when Zoner is disabled." },
      { kind = "caption", label = "Reset" },
      { kind = "button", action = "restoreDefaults", label = "Put every setting back to its default",
        tip = "Restores all settings on every tab. Zone history is not touched." },
    },
  },
}

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------

local parts -- everything the window is made of; nil until the first Open

local function round4(value)
  return math.floor(value * 10000 + 0.5) / 10000
end

-- Snaps to the schema step so float noise (0.30000000000000004) never reaches
-- the saved variables; ns.Set still clamps to the range.
local function snapToStep(spec, value)
  local steps = math.floor((value - spec.min) / spec.step + 0.5)
  return round4(spec.min + steps * spec.step)
end

local function addonVersion()
  local addOns = _G.C_AddOns
  if type(addOns) == "table" and type(addOns.GetAddOnMetadata) == "function" then
    local ok, version = pcall(addOns.GetAddOnMetadata, ADDON, "Version")
    if ok and type(version) == "string" and version ~= "" then
      return version
    end
  end
  return FALLBACK_VERSION
end

-- One physical pixel in `frame` units (RESEARCH-API 8: 768 / physical height,
-- divided by the effective scale); 1 when the client cannot say.
local function pixel(frame)
  local getSize = _G.GetPhysicalScreenSize
  if type(getSize) ~= "function" then
    return 1
  end
  local _, height = getSize()
  local scale = frame:GetEffectiveScale()
  if type(height) ~= "number" or type(scale) ~= "number" or ns.IsSecret(scale)
      or height <= 0 or scale <= 0 then
    return 1
  end
  return (768 / height) / scale
end

local function setTextColour(fontString, colour)
  fontString:SetTextColor(colour[1], colour[2], colour[3])
end

local fonts

-- Own font objects with unique names: Blizzard's fonts are never touched.
local function makeFonts()
  local face = ns.Design.StandardFont()
  local function make(name, size)
    local font = _G.CreateFont(name)
    font:SetFont(face, size, "")
    return font
  end
  return {
    body = make("ZonerFontBody", 12),
    small = make("ZonerFontSmall", 10),
    muted = make("ZonerFontMuted", 11),
    title = make("ZonerFontTitle", 15),
  }
end

local function newText(parent, font, colour, layer)
  local text = parent:CreateFontString(nil, layer or "OVERLAY")
  text:SetFontObject(font)
  setTextColour(text, colour)
  return text
end

---------------------------------------------------------------------------
-- Tweens: one driver frame whose OnUpdate exists only while something moves
---------------------------------------------------------------------------

local tweens = {}
local driver

local function advance(_, elapsed)
  local running = {}
  for index = 1, #tweens do
    local tween = tweens[index]
    if not tween.cancelled then
      tween.time = tween.time + elapsed
      local progress = math.min(tween.time / tween.duration, 1)
      tween.step(progress)
      if progress < 1 then
        running[#running + 1] = tween
      end
    end
  end
  tweens = running
  if #tweens == 0 then
    driver:SetScript("OnUpdate", nil)
  end
end

local function cancelTween(owner, key)
  for _, tween in ipairs(tweens) do
    if tween.owner == owner and tween.key == key then
      tween.cancelled = true
    end
  end
end

-- `step(progress)` is called with 0..1; the last call is always exactly 1.
local function animate(owner, key, duration, step)
  cancelTween(owner, key)
  driver = driver or CreateFrame("Frame")
  tweens[#tweens + 1] = { owner = owner, key = key, duration = duration, time = 0, step = step }
  driver:SetScript("OnUpdate", advance)
end

---------------------------------------------------------------------------
-- Flat panels: a fill plus four hairline edges, re-snapped to whole pixels
---------------------------------------------------------------------------

local panels = {}

local function newPanel(frame, fill, border, fillAlpha)
  local panel = { fill = frame:CreateTexture(nil, "BACKGROUND"), edges = {} }
  panel.fill:SetColorTexture(fill[1], fill[2], fill[3], fillAlpha or 1)
  for index = 1, 4 do
    panel.edges[index] = frame:CreateTexture(nil, "BORDER")
  end

  function panel:SetBorder(r, g, b)
    for _, edge in ipairs(self.edges) do
      edge:SetColorTexture(r, g, b, 1)
    end
  end

  function panel:Snap()
    local px = pixel(frame)
    local top, bottom, left, right = unpack(self.edges)
    top:ClearAllPoints()
    top:SetPoint("TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", 0, 0)
    top:SetHeight(px)
    bottom:ClearAllPoints()
    bottom:SetPoint("BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(px)
    left:ClearAllPoints()
    left:SetPoint("TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", 0, 0)
    left:SetWidth(px)
    right:ClearAllPoints()
    right:SetPoint("TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", 0, 0)
    right:SetWidth(px)
    self.fill:ClearAllPoints()
    self.fill:SetPoint("TOPLEFT", px, -px)
    self.fill:SetPoint("BOTTOMRIGHT", -px, px)
  end

  panel:SetBorder(border[1], border[2], border[3])
  panel:Snap()
  panels[#panels + 1] = panel
  return panel
end

local function snapPanels()
  for _, panel in ipairs(panels) do
    panel:Snap()
  end
end

-- Six hollow rings outside the window, each softer than the one inside it.
local function newShadow(window)
  local shadow = CreateFrame("Frame", nil, window)
  shadow:SetFrameLevel(math.max(window:GetFrameLevel() - 1, 0))
  shadow:SetPoint("TOPLEFT", window, "TOPLEFT", 0, -4)
  shadow:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", 0, -4)
  for ring, alpha in ipairs(SHADOW_ALPHAS) do
    local outer = ring * SHADOW_RING_WIDTH
    local inner = outer - SHADOW_RING_WIDTH
    local function strip()
      local texture = shadow:CreateTexture(nil, "BACKGROUND")
      texture:SetColorTexture(0, 0, 0, alpha)
      return texture
    end
    local top, bottom, left, right = strip(), strip(), strip(), strip()
    top:SetPoint("TOPLEFT", -outer, outer)
    top:SetPoint("TOPRIGHT", outer, outer)
    top:SetHeight(SHADOW_RING_WIDTH)
    bottom:SetPoint("BOTTOMLEFT", -outer, -outer)
    bottom:SetPoint("BOTTOMRIGHT", outer, -outer)
    bottom:SetHeight(SHADOW_RING_WIDTH)
    left:SetPoint("TOPLEFT", -outer, inner)
    left:SetPoint("BOTTOMLEFT", -outer, -inner)
    left:SetWidth(SHADOW_RING_WIDTH)
    right:SetPoint("TOPRIGHT", outer, inner)
    right:SetPoint("BOTTOMRIGHT", outer, -inner)
    right:SetWidth(SHADOW_RING_WIDTH)
  end
  return shadow
end

---------------------------------------------------------------------------
-- Flat button: panel + hairline border that tweens to the accent on hover
---------------------------------------------------------------------------

local function retargetBorder(button)
  local target = button.forcedBorder or (button.hovered and COLOUR.accent) or button.restingBorder
  local from = { unpack(button.borderNow) }
  animate(button, "border", BORDER_TWEEN_SECONDS, function(progress)
    local now = button.borderNow
    for channel = 1, 3 do
      now[channel] = from[channel] + (target[channel] - from[channel]) * progress
    end
    button.panel:SetBorder(now[1], now[2], now[3])
  end)
end

local function newButton(parent, label, width, height, restingBorder)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(width, height)
  button.restingBorder = restingBorder or COLOUR.border
  button.borderNow = { unpack(button.restingBorder) }
  button.panel = newPanel(button, COLOUR.panel, button.restingBorder)
  button.text = newText(button, fonts.small, COLOUR.text)
  button.text:SetPoint("LEFT", 4, 0)
  button.text:SetPoint("RIGHT", -4, 0)
  button.text:SetJustifyH("CENTER")
  -- A long localised label is cut off at the button edge instead of wrapping.
  button.text:SetWordWrap(false)
  button.text:SetMaxLines(1)
  button.text:SetText(label)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetScript("OnEnter", function(self)
    self.hovered = true
    retargetBorder(self)
  end)
  button:SetScript("OnLeave", function(self)
    self.hovered = false
    retargetBorder(self)
  end)
  button.Retarget = retargetBorder
  return button
end

---------------------------------------------------------------------------
-- Tooltips and hover (one hovered row at a time)
---------------------------------------------------------------------------

local hoverRecord, tipOwner
local tipToken = 0

local function hideTooltip()
  if tipOwner then
    local tooltip = _G.GameTooltip
    if tooltip:GetOwner() == tipOwner then
      tooltip:Hide()
    end
    tipOwner = nil
  end
end

local function showTooltip(record)
  local tooltip = _G.GameTooltip
  tooltip:SetOwner(record.frame, "ANCHOR_RIGHT")
  tooltip:SetText(record.label, 1, 1, 1)
  tooltip:AddLine(record.tip, COLOUR.muted[1], COLOUR.muted[2], COLOUR.muted[3], true)
  tooltip:Show()
  tipOwner = record.frame
end

local function enterRecord(record)
  hoverRecord = record
  record.frame.tint:Show()
  tipToken = tipToken + 1
  local token = tipToken
  C_Timer.After(TOOLTIP_DELAY, function()
    if token == tipToken and hoverRecord == record then
      showTooltip(record)
    end
  end)
end

local function leaveRecord(record)
  if hoverRecord == record then
    hoverRecord = nil
  end
  record.frame.tint:Hide()
  tipToken = tipToken + 1
  hideTooltip()
end

-- A control inside a row takes the mouse from the row, so it reports the same
-- hover to the row's record.
local function forwardHover(control, record)
  control:HookScript("OnEnter", function() enterRecord(record) end)
  control:HookScript("OnLeave", function() leaveRecord(record) end)
end

---------------------------------------------------------------------------
-- Live preview and settings changes
---------------------------------------------------------------------------

local previewToken = 0

-- One timer per change, but only the newest one still holds the current token
-- when it fires, so a burst of changes yields exactly one preview.
local function schedulePreview()
  previewToken = previewToken + 1
  local token = previewToken
  C_Timer.After(PREVIEW_DELAY, function()
    -- A live preview must not undo Disable, however the mode got there.
    if token == previewToken and ns.Get("mode") ~= "disabled" then
      ns.Preview(true)
    end
  end)
end

local function previewNow()
  previewToken = previewToken + 1
  ns.Preview()
end

-- Every control writes through here: ns.Set validates and clamps, the control
-- then shows what was actually stored. Switching to Disabled does not preview:
-- Events has just hidden the announcement and a preview would undo that.
local function changeSetting(record, value)
  local before = ns.Get(record.key)
  local ok = ns.Set(record.key, value)
  if ok and record.livePreview and ns.Get(record.key) ~= before
      and not (record.key == "mode" and ns.Get("mode") == "disabled") then
    schedulePreview()
  end
  record.refresh()
end

---------------------------------------------------------------------------
-- Confirm pattern: first click arms for four seconds, second click performs
---------------------------------------------------------------------------

local function newConfirm(action)
  local confirm = { bound = {}, armed = false, token = 0 }

  local function show()
    for _, entry in ipairs(confirm.bound) do
      entry.button.text:SetText(confirm.armed and L["Click again to confirm"] or entry.idleLabel)
      entry.button.forcedBorder = confirm.armed and COLOUR.danger or nil
      entry.button:Retarget()
    end
  end

  function confirm:Disarm()
    self.token = self.token + 1
    if self.armed then
      self.armed = false
      show()
    end
  end

  function confirm:Click()
    if self.armed then
      self:Disarm()
      action()
      return
    end
    self.armed = true
    self.token = self.token + 1
    local token = self.token
    show()
    -- A timer from an earlier arming sees a newer token and does nothing.
    C_Timer.After(CONFIRM_SECONDS, function()
      if self.token == token then
        self:Disarm()
      end
    end)
  end

  function confirm:Bind(button, idleLabel)
    self.bound[#self.bound + 1] = { button = button, idleLabel = idleLabel }
    button:SetScript("OnClick", function() confirm:Click() end)
  end

  return confirm
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

local function newRecord(page, spec, index, clickable)
  local row = CreateFrame(clickable and "Button" or "Frame", nil, page.content)
  row:SetSize(PAGE_WIDTH, ROW_HEIGHT)
  row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
  local record = {
    frame = row, tab = page.id, kind = spec.kind, key = spec.key, tip = spec.tip and L[spec.tip],
    label = L[spec.label], livePreview = page.livePreview,
  }

  local divider = row:CreateTexture(nil, "BORDER")
  divider:SetPoint("BOTTOMLEFT", 0, 0)
  divider:SetPoint("BOTTOMRIGHT", 0, 0)
  divider:SetHeight(1)
  divider:SetColorTexture(1, 1, 1, 0.035)

  if clickable then
    row.tint = row:CreateTexture(nil, "BACKGROUND")
    row.tint:SetAllPoints()
    row.tint:SetColorTexture(1, 0.9, 0.7, 0.05)
    row.tint:Hide()
    row:SetScript("OnEnter", function() enterRecord(record) end)
    row:SetScript("OnLeave", function() leaveRecord(record) end)
  end
  return record
end

local function newLabel(record)
  local label = newText(record.frame, fonts.body, COLOUR.text)
  label:SetPoint("LEFT", 10, 0)
  label:SetJustifyH("LEFT")
  label:SetText(record.label)
  record.labelText = label
  return label
end

local builders = {}

-- 2x10 accent tick and an uppercase 10 px muted label.
function builders.caption(page, spec, index)
  local row = CreateFrame("Frame", nil, page.content)
  row:SetSize(PAGE_WIDTH, ROW_HEIGHT)
  row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
  local tick = row:CreateTexture(nil, "ARTWORK")
  tick:SetSize(2, 10)
  tick:SetPoint("LEFT", 8, -4)
  tick:SetColorTexture(COLOUR.accent[1], COLOUR.accent[2], COLOUR.accent[3], 1)
  local label = newText(row, fonts.small, COLOUR.muted)
  label:SetPoint("LEFT", 16, -4)
  label:SetText(L[spec.label]:upper())
  return { frame = row, tab = page.id, kind = "caption", label = L[spec.label], text = label, refresh = function() end }
end

function builders.toggle(page, spec, index)
  local record = newRecord(page, spec, index, true)
  local row = record.frame
  local label = newLabel(record)

  local box = CreateFrame("Frame", nil, row)
  box:SetSize(18, 18)
  box:SetPoint("RIGHT", -8, 0)
  newPanel(box, COLOUR.panel, COLOUR.border)
  local fill = box:CreateTexture(nil, "OVERLAY")
  fill:SetPoint("TOPLEFT", 3, -3)
  fill:SetPoint("BOTTOMRIGHT", -3, 3)
  fill:SetColorTexture(COLOUR.accent[1], COLOUR.accent[2], COLOUR.accent[3], 1)
  record.control = box
  record.fill = fill

  function record.refresh()
    fill:SetShown(ns.Get(spec.key) == true)
    -- A toggle that depends on another setting is greyed while that one is off.
    record.disabled = spec.needs ~= nil and not ns.Get(spec.needs)
    box:SetAlpha(record.disabled and 0.4 or 1)
    setTextColour(label, record.disabled and COLOUR.dim or COLOUR.text)
  end
  row:SetScript("OnClick", function()
    if not record.disabled then
      changeSetting(record, not ns.Get(spec.key))
    end
  end)
  return record
end

function builders.cycle(page, spec, index)
  local record = newRecord(page, spec, index, true)
  local row = record.frame
  newLabel(record)
  local values = ns.schema[spec.key].values

  local button = newButton(row, "", CONTROL_WIDTH, 22)
  button:SetPoint("RIGHT", -8, 0)
  record.control = button
  forwardHover(button, record)

  function record.refresh()
    button.text:SetText(L[spec.names[ns.Get(spec.key)]])
  end
  -- Left click moves forward, right click backward, both wrap around.
  local function step(direction)
    local position = 1
    for candidate, value in ipairs(values) do
      if value == ns.Get(spec.key) then
        position = candidate
      end
    end
    position = (position - 1 + direction) % #values + 1
    changeSetting(record, values[position])
  end
  button:SetScript("OnClick", function(_, mouseButton)
    step(mouseButton == "RightButton" and -1 or 1)
  end)
  row:SetScript("OnClick", function() step(1) end)
  return record
end

local function formatSlider(spec, setting)
  if spec.zeroText and setting == 0 then
    return L[spec.zeroText]
  end
  return L.Fmt(spec.format, round4(setting * (spec.factor or 1)))
end

function builders.slider(page, spec, index)
  local record = newRecord(page, spec, index, true)
  local row = record.frame
  newLabel(record)
  local schema = ns.schema[spec.key]
  local factor = spec.factor or 1

  local value = newText(row, fonts.muted, COLOUR.muted)
  value:SetPoint("RIGHT", -8, 0)
  value:SetWidth(VALUE_WIDTH)
  value:SetJustifyH("RIGHT")

  local slider = CreateFrame("Slider", nil, row)
  slider:SetOrientation("HORIZONTAL")
  slider:SetSize(CONTROL_WIDTH, SLIDER_HEIGHT)
  slider:SetPoint("RIGHT", value, "LEFT", -8, 0)
  local track = slider:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints()
  track:SetColorTexture(COLOUR.panel[1], COLOUR.panel[2], COLOUR.panel[3], 1)
  slider:SetThumbTexture(WHITE)
  local thumb = slider:GetThumbTexture()
  thumb:SetSize(8, SLIDER_HEIGHT)
  thumb:SetColorTexture(COLOUR.accent[1], COLOUR.accent[2], COLOUR.accent[3], 1)
  slider:SetMinMaxValues(round4(schema.min * factor), round4(schema.max * factor))
  slider:SetValueStep(round4(schema.step * factor))
  if slider.SetObeyStepOnDrag then
    slider:SetObeyStepOnDrag(true)
  end
  forwardHover(slider, record)
  record.control = slider
  record.valueText = value

  local updating = false
  function record.refresh()
    local setting = ns.Get(spec.key)
    updating = true
    slider:SetValue(round4(setting * factor))
    updating = false
    value:SetText(formatSlider(spec, setting))
  end
  slider:SetScript("OnValueChanged", function(_, position)
    if not updating then
      changeSetting(record, snapToStep(schema, position / factor))
    end
  end)
  return record
end

function builders.button(page, spec, index)
  local record = newRecord(page, spec, index, true)
  local button = newButton(record.frame, record.label, 300, 22)
  button:SetPoint("LEFT", 8, 0)
  forwardHover(button, record)
  record.control = button
  record.refresh = function() end
  return record
end

---------------------------------------------------------------------------
-- Pages, tabs and the scroll bar
---------------------------------------------------------------------------

local function newScrollBar(window)
  local bar = CreateFrame("Frame", nil, window)
  bar:SetWidth(4)
  bar:SetPoint("TOPRIGHT", -10, -PAGE_TOP)
  bar:SetPoint("BOTTOMRIGHT", -10, PAGE_BOTTOM)
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints()
  track:SetColorTexture(COLOUR.panel[1], COLOUR.panel[2], COLOUR.panel[3], 1)
  bar.thumb = bar:CreateTexture(nil, "ARTWORK")
  bar.thumb:SetWidth(4)
  bar.thumb:SetColorTexture(COLOUR.border[1] * 2, COLOUR.border[2] * 2, COLOUR.border[3] * 2, 1)
  return bar
end

local function newPage(window, tab)
  local page = { id = tab.id, livePreview = tab.livePreview, offset = 0 }
  page.scroll = CreateFrame("ScrollFrame", nil, window)
  page.scroll:SetPoint("TOPLEFT", PAGE_LEFT, -PAGE_TOP)
  page.scroll:SetPoint("BOTTOMRIGHT", -PAGE_RIGHT, PAGE_BOTTOM)
  page.content = CreateFrame("Frame", nil, page.scroll)
  page.content:SetSize(PAGE_WIDTH, #tab.rows * ROW_HEIGHT)
  page.scroll:SetScrollChild(page.content)
  page.range = math.max(0, #tab.rows * ROW_HEIGHT - PAGE_HEIGHT)
  page.bar = newScrollBar(window)

  function page:Update()
    self.scroll:SetVerticalScroll(self.offset)
    if self.range == 0 or not self.scroll:IsShown() then
      self.bar:Hide()
      return
    end
    local height = math.max(24, PAGE_HEIGHT * PAGE_HEIGHT / (PAGE_HEIGHT + self.range))
    self.bar.thumb:SetHeight(height)
    self.bar.thumb:ClearAllPoints()
    self.bar.thumb:SetPoint("TOP", 0, -(PAGE_HEIGHT - height) * self.offset / self.range)
    self.bar:Show()
  end

  page.scroll:EnableMouseWheel(true)
  page.scroll:SetScript("OnMouseWheel", function(_, delta)
    page.offset = math.max(0, math.min(page.range, page.offset - delta * ROW_HEIGHT))
    page:Update()
  end)
  return page
end

-- The active tab and a hovered one read white, the others muted.
local function paintTab(position)
  local tab = parts.tabs[position]
  local lit = tab.hovered or parts.activeTab == position
  setTextColour(tab.text, lit and { 1, 1, 1 } or COLOUR.muted)
end

-- One accent underline for the whole tab row. It sits under the tab's left
-- inset and glides there; the tween driver drops its OnUpdate when it is done.
local function placeUnderline(left)
  parts.underlineLeft = left
  parts.underline:ClearAllPoints()
  parts.underline:SetPoint("BOTTOMLEFT", parts.window, "TOPLEFT", left, -(TAB_TOP + TAB_HEIGHT))
end

local function underlineLeftOf(position)
  return PAGE_LEFT + TAB_STRIDE * (position - 1) + UNDERLINE_INSET
end

local function slideUnderline(position)
  local target = underlineLeftOf(position)
  local from = parts.underlineLeft
  if not from or not parts.window:IsShown() then
    cancelTween(parts.underline, "slide")
    placeUnderline(target)
    return
  end
  animate(parts.underline, "slide", UNDERLINE_SECONDS, function(progress)
    placeUnderline(from + (target - from) * progress)
  end)
end

local function selectTab(position)
  parts.activeTab = position
  for index, page in ipairs(parts.pages) do
    page.scroll:SetShown(index == position)
    paintTab(index)
    page:Update()
  end
  slideUnderline(position)
  tipToken = tipToken + 1
  hideTooltip()
end

local function newTab(window, index, label)
  local tab = CreateFrame("Button", nil, window)
  tab:SetSize(TAB_WIDTH, TAB_HEIGHT)
  tab:SetPoint("TOPLEFT", PAGE_LEFT + TAB_STRIDE * (index - 1), -TAB_TOP)
  tab.text = newText(tab, fonts.body, COLOUR.muted)
  tab.text:SetPoint("CENTER", 0, 0)
  tab.text:SetText(L[label])
  tab:SetScript("OnClick", function() selectTab(index) end)
  tab:SetScript("OnEnter", function(self)
    self.hovered = true
    paintTab(index)
  end)
  tab:SetScript("OnLeave", function(self)
    self.hovered = false
    paintTab(index)
  end)
  return tab
end

local function newUnderline(window)
  local underline = window:CreateTexture(nil, "OVERLAY")
  underline:SetSize(TAB_WIDTH - 2 * UNDERLINE_INSET, 2)
  underline:SetColorTexture(COLOUR.accent[1], COLOUR.accent[2], COLOUR.accent[3], 1)
  return underline
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local function refreshAll()
  for _, record in ipairs(parts.rows) do
    record.refresh()
  end
end

-- Which side the window opens on: away from the announcement, so the live
-- preview is not under it. An announcement left of the middle (negative posX)
-- sends the window right; the middle and the right send it left. The offset is
-- clamped so the whole window stays on the screen.
local function windowOffset()
  local width = _G.UIParent:GetWidth()
  local side = ns.Get("posX") < 0 and 1 or -1
  local reach = math.max(0, (width - WINDOW_WIDTH) / 2)
  return side * math.min(PLACEMENT_OFFSET * width, reach)
end

local function placeWindow(window)
  window:ClearAllPoints()
  window:SetPoint("CENTER", _G.UIParent, "CENTER", windowOffset(), 0)
end

-- Vertical gradient from `bottom` up to `top` ({ r, g, b, a } each). The client
-- takes colour tables (type colorRGBA in its API documentation); where it
-- rejects the call the texture gets the average colour instead. The white base
-- comes first: SetGradient tints what the texture already is.
local function paintGradient(texture, top, bottom)
  -- Blizzard's own callers pass CreateColor mixins; a plain colorRGBA table is the fallback.
  local function colour(c)
    if type(_G.CreateColor) == "function" then
      return _G.CreateColor(c[1], c[2], c[3], c[4])
    end
    return { r = c[1], g = c[2], b = c[3], a = c[4] }
  end
  texture:SetColorTexture(1, 1, 1, 1)
  local painted = pcall(function()
    texture:SetGradient("VERTICAL", colour(bottom), colour(top))
  end)
  if not painted then
    texture:SetColorTexture((top[1] + bottom[1]) / 2, (top[2] + bottom[2]) / 2,
      (top[3] + bottom[3]) / 2, (top[4] + bottom[4]) / 2)
  end
end

-- Depth on the flat window: the wash over the body, then the highlight just
-- under the gold top line (the line itself would hide anything at the very top).
local function newDepth(window)
  local wash = window:CreateTexture(nil, "BACKGROUND", nil, 1)
  wash:SetPoint("TOPLEFT", 1, -1)
  wash:SetPoint("BOTTOMRIGHT", -1, 1)
  paintGradient(wash, WASH_TOP, WASH_BOTTOM)

  local highlight = window:CreateTexture(nil, "BORDER")
  highlight:SetColorTexture(1, 1, 1, HIGHLIGHT_ALPHA)
  panels[#panels + 1] = {
    Snap = function()
      highlight:ClearAllPoints()
      highlight:SetPoint("TOPLEFT", 1, -(1 + TOP_LINE_HEIGHT))
      highlight:SetPoint("TOPRIGHT", -1, -(1 + TOP_LINE_HEIGHT))
      highlight:SetHeight(pixel(window))
    end,
  }
  panels[#panels].Snap()
end

local function buildChrome(window)
  window:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
  window:SetFrameStrata("DIALOG")
  window:SetToplevel(true)
  window:SetClampedToScreen(true)
  window:SetMovable(true)
  window:EnableMouse(true)
  window:RegisterForDrag("LeftButton")
  window:SetScript("OnDragStart", window.StartMoving)
  window:SetScript("OnDragStop", function(frame)
    frame:StopMovingOrSizing()
    parts.dragged = true
  end)

  newShadow(window)
  newPanel(window, COLOUR.window, COLOUR.border, WINDOW_ALPHA)
  newDepth(window)

  local bar = window:CreateTexture(nil, "BACKGROUND", nil, 2)
  bar:SetPoint("TOPLEFT", 1, -2)
  bar:SetPoint("TOPRIGHT", -1, -2)
  bar:SetHeight(TITLE_HEIGHT - 2)
  bar:SetColorTexture(1, 1, 1, 0.025)

  local line = window:CreateTexture(nil, "ARTWORK")
  line:SetPoint("TOPLEFT", 1, -1)
  line:SetPoint("TOPRIGHT", -1, -1)
  line:SetHeight(TOP_LINE_HEIGHT)
  line:SetColorTexture(COLOUR.accent[1], COLOUR.accent[2], COLOUR.accent[3], 1)

  local mark = window:CreateTexture(nil, "ARTWORK")
  mark:SetSize(24, 24)
  mark:SetPoint("TOPLEFT", 12, -10)
  mark:SetTexture(HEADER_MARK)

  local title = newText(window, fonts.title, COLOUR.accent)
  title:SetPoint("TOPLEFT", 44, -13)
  title:SetText(L["Zoner settings"])
  local version = newText(window, fonts.body, COLOUR.dim)
  version:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 8, 0)
  version:SetText("v" .. addonVersion())

  local close = newButton(window, CROSS, 22, 22)
  close:SetPoint("TOPRIGHT", -9, -9)
  close:SetScript("OnClick", function() window:Hide() end)
  parts.close = close
  parts.title = title
  parts.version = version
end

local function buildFooter(window)
  local restoreConfirm = parts.confirm.restoreDefaults
  local preview = newButton(window, L["Preview"], 96, 22, COLOUR.accent)
  preview:SetPoint("BOTTOMLEFT", PAGE_LEFT, 12)
  preview:SetScript("OnClick", previewNow)

  local restore = newButton(window, L["Restore defaults"], 130, 22)
  restore:SetPoint("LEFT", preview, "RIGHT", 8, 0)
  restoreConfirm:Bind(restore, L["Restore defaults"])

  local hint = newText(window, fonts.small, COLOUR.dim)
  hint:SetPoint("BOTTOMRIGHT", -PAGE_LEFT, 16)
  hint:SetText(L["Changes apply straight away."])

  parts.preview, parts.restore, parts.hint = preview, restore, hint
end

local function onHide()
  parts.dragged = false
  -- A live preview still waiting out its debounce must not draw after close.
  previewToken = previewToken + 1
  tipToken = tipToken + 1
  hoverRecord = nil
  hideTooltip()
  cancelTween(parts.window, "arrive")
  parts.window:SetAlpha(1)
  cancelTween(parts.underline, "slide")
  placeUnderline(underlineLeftOf(parts.activeTab))
  for index, tab in ipairs(parts.tabs) do
    tab.hovered = false
    paintTab(index)
  end
  for _, confirm in pairs(parts.confirm) do
    confirm:Disarm()
  end
  for _, record in ipairs(parts.rows) do
    if record.frame.tint then
      record.frame.tint:Hide()
    end
  end
end

local function build()
  fonts = makeFonts()
  parts = { rows = {}, pages = {}, tabs = {} }
  parts.confirm = {
    restoreDefaults = newConfirm(function() ns.RestoreDefaults() end),
    forgetVisits = newConfirm(function() ns.ResetVisits() end),
  }

  local window = CreateFrame("Frame", WINDOW_NAME, _G.UIParent)
  parts.window = window
  buildChrome(window)

  for index, tab in ipairs(LAYOUT) do
    parts.tabs[index] = newTab(window, index, tab.label)
    local page = newPage(window, tab)
    parts.pages[index] = page
    for position, spec in ipairs(tab.rows) do
      local record = builders[spec.kind](page, spec, position)
      parts.rows[#parts.rows + 1] = record
      if spec.action then
        parts.confirm[spec.action]:Bind(record.control, record.label)
      end
    end
  end
  buildFooter(window)
  parts.underline = newUnderline(window)

  window:SetScript("OnShow", function()
    snapPanels()
    refreshAll()
  end)
  window:SetScript("OnHide", onHide)
  if type(_G.UISpecialFrames) == "table" then
    table.insert(_G.UISpecialFrames, WINDOW_NAME)
  end
  selectTab(1)
  window:Hide()
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

function Options.IsOpen()
  return parts ~= nil and parts.window:IsShown() == true
end

function Options.Open()
  if not parts then
    build()
  end
  local window = parts.window
  window:Raise()
  if window:IsShown() then
    return
  end
  placeWindow(window)
  window:SetAlpha(0)
  window:Show()
  animate(window, "arrive", ARRIVE_SECONDS, function(progress)
    window:SetAlpha(progress)
  end)
end

function Options.Close()
  if parts then
    parts.window:Hide()
  end
end

function Options.Toggle()
  if Options.IsOpen() then
    Options.Close()
  else
    Options.Open()
  end
end

-- Handles to the built widgets, for the unit tests; nil before the first Open.
function Options.Inspect()
  return parts
end

-- Re-snaps the hairline borders after the UI scale or resolution changed while
-- the window exists (OnShow only runs when it opens).
function Options.Resnap()
  if parts then
    snapPanels()
  end
end

-- Settings can change while the window is open (/zoner minimal, another
-- add-on, a reset), so every control re-reads its value.
local function onSettingsChanged()
  if parts and parts.window:IsShown() then
    refreshAll()
  end
end

-- The window keeps to the side away from the announcement while the player
-- moves it with Horizontal position, unless the player put the window
-- somewhere themselves. Only the anchor changes; the arrival tween is not
-- replayed.
local function followAnnouncement()
  if parts and parts.window:IsShown() and not parts.dragged then
    placeWindow(parts.window)
  end
end

ns.RegisterCallback("SETTING_CHANGED", function(key, value)
  if key == "mode" and value == "disabled" then
    -- Cancels a live preview still waiting out its debounce.
    previewToken = previewToken + 1
  end
  onSettingsChanged()
  if key == "posX" then
    followAnnouncement()
  end
end)
ns.RegisterCallback("RESET", function(what)
  onSettingsChanged()
  if what == "settings" then
    followAnnouncement()
  end
end)
