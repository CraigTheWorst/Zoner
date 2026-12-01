-- Strict widget model for the Zoner QA harness (HARNESS-ONLY: nothing here is
-- the real client). Every widget type is gated by tests/harness/widget_api.lua,
-- which tools/gen_widget_api.py generates from the 1.60.1.71139 API documentation:
--   * a method that the documentation does not list for the widget type raises
--   * a documented method this model does not implement raises (never silently ok)
--   * a protected-annotated method on a PROTECTED frame raises (see below)
-- Nothing here weakens that gate; allow-list entries are listed in EXTRAS.
local API = dofile("tests/harness/widget_api.lua")

local W = {}

-- Documentation type used to gate each kind of object. Inheritance between the
-- documentation types is an explicit, ASSUMED edge list in gen_widget_api.py.
local DOC_TYPE = {
  Frame = "SimpleFrameAPI", Button = "SimpleButtonAPI", Slider = "SimpleSliderAPI",
  ScrollFrame = "SimpleScrollFrameAPI", FontString = "SimpleFontStringAPI",
  Texture = "SimpleTextureAPI", Font = "SimpleFontAPI", AnimationGroup = "SimpleAnimGroupAPI",
  Alpha = "SimpleAnimAlphaAPI", Translation = "SimpleAnimTranslationAPI",
  Scale = "SimpleAnimScaleAPI", GameTooltip = "SimpleFrameAPI",
}

-- Allow-list: methods the add-on may call that the generated docs do not list.
-- Each is justified by Blizzard's own UI source in reference/wow-ui-source.
local EXTRAS = {
  -- GameTooltip is a native widget whose own methods are not in the generated docs;
  -- Blizzard_GameTooltip/Mainline/GameTooltip.lua calls all of these on tooltips.
  GameTooltip = { SetOwner = true, GetOwner = true, SetText = true, AddLine = true, ClearLines = true },
}

local function violate(client, message)
  client.violations[#client.violations + 1] = message
  error(message, 3)
end
W.violate = violate

local function fire(object, script, ...)
  local handler = object.scripts[script]
  if handler then handler(object, ...) end
  local hooks = object.hooks[script]
  if hooks then
    for _, hook in ipairs(hooks) do hook(object, ...) end
  end
end

local M = {} -- method implementations shared by every widget type

-- Wrapper per (documentation type, method) for protected-annotated methods, built
-- once so a lookup allocates nothing (the perf run measures the add-on, not the mock).
local protectedWrappers = {}
local function protectedWrapper(docType, kind, key, impl)
  local byKey = protectedWrappers[docType]
  if not byKey then byKey = {}; protectedWrappers[docType] = byKey end
  local wrapper = byKey[key]
  if not wrapper then
    wrapper = function(this, ...)
      local client = this.client
      client.protectedCalls[key] = (client.protectedCalls[key] or 0) + 1
      if this.protected then
        violate(client, "Protected method " .. kind .. ":" .. key .. " on protected frame " .. tostring(this.name))
      end
      return impl(this, ...)
    end
    byKey[key] = wrapper
  end
  return wrapper
end

local function newObject(client, kind, name, parent, owned)
  local docType = assert(DOC_TYPE[kind], "no documentation type for " .. tostring(kind))
  assert(API.widgets[docType], "generated API has no " .. docType)
  local object = {
    kind = kind, name = name, parent = parent, client = client, owned = owned,
    protected = false, scripts = {}, hooks = {}, events = {}, points = {}, npoints = 0, children = {},
    shown = true, alpha = 1, width = 0, height = 0, scale = 1, level = 1, value = 0,
    text = "", fontSize = 12, attrs = {},
  }
  setmetatable(object, { __index = function(self, key)
    if type(key) ~= "string" or not key:match("^%u") then return nil end
    local documented = API.widgets[docType][key] or (EXTRAS[kind] and EXTRAS[kind][key])
    if not documented then
      violate(client, "Undocumented method " .. kind .. ":" .. key)
    end
    local impl = M[key]
    if not impl then
      violate(client, "Documented but unmodelled method " .. kind .. ":" .. key)
    end
    if API.protected_methods[docType][key] then
      -- The documentation marks these as restricted for PROTECTED frames. An
      -- add-on's own non-secure frame may use them (EnableMouse, SetPoint ...),
      -- a protected frame may not, and every use is counted for the report.
      return protectedWrapper(docType, kind, key, impl)
    end
    return impl
  end })
  client.objects[#client.objects + 1] = object
  if parent then parent.children[#parent.children + 1] = object end
  if name then client.env[name] = object end
  return object
end
W.new = newObject
W.fire = fire

-- Creation -----------------------------------------------------------------
function M:CreateTexture(name) return newObject(self.client, "Texture", name, self, self.owned) end
function M:CreateFontString(name) return newObject(self.client, "FontString", name, self, self.owned) end
function M:CreateAnimationGroup(name) return newObject(self.client, "AnimationGroup", name, self, self.owned) end
function M:CreateAnimation(kind, name) return newObject(self.client, kind, name, self, self.owned) end

-- Identity and tree -------------------------------------------------------
function M:GetParent() return self.parent end
function M:GetName() return self.name end
function M:GetObjectType() return self.kind end

-- Scripts and events --------------------------------------------------------
function M:SetScript(script, handler)
  self.scripts[script] = handler
  if script == "OnUpdate" and handler then
    self.client.updateInstalls = self.client.updateInstalls + 1
  end
end
function M:GetScript(script) return self.scripts[script] end
function M:HookScript(script, handler)
  self.hooks[script] = self.hooks[script] or {}
  table.insert(self.hooks[script], handler)
  self.client.hookCount = self.client.hookCount + 1
end
function M:HasScript() return true end
function M:RegisterEvent(event)
  if not API.events[event] then violate(self.client, "Undocumented event " .. tostring(event)) end
  self.events[event] = true
end
-- The contract forbids unregistering anything (RESEARCH-API 1: forbidden-aspect
-- and taint risk), so any call is a violation, own frames included.
function M:UnregisterEvent(event)
  violate(self.client, "Forbidden UnregisterEvent(" .. tostring(event) .. ") on " .. tostring(self.name or self.kind))
end
function M:UnregisterAllEvents()
  violate(self.client, "Forbidden UnregisterAllEvents on " .. tostring(self.name or self.kind))
end
function M:IsEventRegistered(event) return self.events[event] == true end

-- Visibility ------------------------------------------------------------------
function M:Show() if not self.shown then self.shown = true; fire(self, "OnShow") end end
function M:Hide() if self.shown then self.shown = false; fire(self, "OnHide") end end
function M:SetShown(v) if v then self:Show() else self:Hide() end end
function M:IsShown() return self.shown end
function M:IsVisible()
  if not self.shown then return false end
  return not self.parent or self.parent:IsVisible()
end

-- Geometry --------------------------------------------------------------------
function M:SetSize(w, h) self.width, self.height = w, h end
function M:SetWidth(w) self.width = w end
function M:SetHeight(h) self.height = h end
function M:GetWidth() return self.width end
function M:GetHeight() return self.height end
function M:GetSize() return self.width, self.height end
-- Setters store into tables created once per object and overwritten afterwards, so
-- the model itself allocates nothing per call and tests/perf/perf_harness.lua
-- measures the add-on's allocations, not the mock's.
local function store(object, field, a, b, c, d)
  local slot = object[field]
  if not slot then slot = {}; object[field] = slot end
  slot[1], slot[2], slot[3], slot[4] = a, b, c, d
end

-- The nine anchor points the client accepts (FramePointDocumentation / UI "FramePoint").
local ANCHOR_POINTS = {
  TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true,
  RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local function addPoint(self, point, relativeTo, relativePoint, x, y)
  local count = self.npoints + 1
  self.npoints = count
  local record = self.points[count]
  if not record then record = {}; self.points[count] = record end
  record[1], record[2], record[3], record[4], record[5] = point, relativeTo, relativePoint, x, y
end

-- SetPoint(point [, relativeTo] [, relativePoint] [, x, y]) normalised to
-- point, relativeTo, relativePoint, x, y. An unknown point name is an error, as
-- in the client.
function M:SetPoint(point, a, b, c, d)
  local relativeTo, relativePoint, x, y = self.parent, point, 0, 0
  if type(a) == "number" then
    x, y = a, b
  elseif type(b) == "number" then
    relativeTo, x, y = a, b, c
  else
    relativeTo = a or self.parent
    relativePoint = b or point
    x, y = c or 0, d or 0
  end
  if not ANCHOR_POINTS[point] then
    error("SetPoint: invalid anchor point " .. tostring(point), 2)
  end
  if not ANCHOR_POINTS[relativePoint] then
    error("SetPoint: invalid relative anchor point " .. tostring(relativePoint), 2)
  end
  addPoint(self, point, relativeTo, relativePoint, x, y)
end
function M:ClearAllPoints() self.npoints = 0 end
function M:SetAllPoints(other)
  self.npoints = 0
  addPoint(self, "ALL", other or self.parent, "ALL", 0, 0)
end
function M:GetPoint(index)
  local record = self.points[index or 1]
  if not record or (index or 1) > self.npoints then return end
  return record[1], record[2], record[3], record[4], record[5]
end
function M:GetNumPoints() return self.npoints end
function M:SetAlpha(v) self.alpha = v end
function M:GetAlpha() return self.alpha end
function M:SetScale(v) self.scale = v end
function M:GetScale() return self.scale end
function M:GetEffectiveScale()
  return self.scale * (self.parent and self.parent:GetEffectiveScale() or 1)
end
function M:GetCenter() return self.width / 2, self.height / 2 end
function M:SetParent(parent) self.parent = parent end

-- Frame behaviour -------------------------------------------------------------
function M:EnableMouse(v) self.mouse = v and true or false end
function M:IsMouseEnabled() return self.mouse == true end
function M:EnableKeyboard(v) self.keyboard = v and true or false end
function M:IsKeyboardEnabled() return self.keyboard == true end
function M:EnableMouseWheel(v) self.wheel = v and true or false end
function M:SetFrameStrata(v) self.strata = v end
function M:GetFrameStrata() return self.strata or "MEDIUM" end
function M:SetFrameLevel(v) self.level = v end
function M:GetFrameLevel() return self.level end
function M:Raise() self.raised = (self.raised or 0) + 1 end

-- Text --------------------------------------------------------------------------
function M:SetText(v) self.text = v == nil and "" or v end
function M:GetText() return self.text end
-- Returns the client's boolean success; client.fontFailure simulates a refused file.
function M:SetFont(face, size, flags)
  self.face, self.fontSize, self.flags = face, size, flags
  return not self.client.fontFailure
end
function M:GetFont() return self.face, self.fontSize, self.flags end
function M:SetFontObject(v) self.fontObject = v end
-- Width model: a fixed fraction of the font height per byte; the real metrics of
-- the shipped TTFs are NEEDS-INGAME.
function M:GetStringWidth() return #self.text * self.fontSize * 0.55 end
-- Widest drawn line: the unwrapped width, capped by the fixed width while wrapping.
function M:GetWrappedWidth()
  local width = self:GetStringWidth()
  if self.wordWrap and self.width > 0 then width = math.min(width, self.width) end
  return width
end
function M:GetStringHeight()
  local lines = 1
  if self.wordWrap and self.width > 0 then
    lines = math.max(1, math.ceil(self:GetStringWidth() / self.width))
  end
  return lines * self.fontSize * 1.2
end
function M:SetTextColor(r, g, b, a) store(self, "colour", r, g, b, a) end
function M:SetShadowColor(r, g, b, a) store(self, "shadow", r, g, b, a) end
function M:SetShadowOffset(x, y) self.shadowX, self.shadowY = x, y end
function M:SetWordWrap(v) self.wordWrap = v end

-- Textures ------------------------------------------------------------------------
function M:SetTexture(v) self.texture = v end
function M:GetTexture() return self.texture end
function M:SetColorTexture(r, g, b, a) self.solid = true; store(self, "colour", r, g, b, a) end
function M:SetVertexColor(r, g, b, a) store(self, "colour", r, g, b, a) end
-- SetGradient(orientation, minColor, maxColor): signature from SimpleTextureBaseAPIDocumentation.lua:439-449
-- (Orientation enum, two colorRGBA values; Blizzard's own callers pass CreateColor(...) mixins, e.g.
-- Blizzard_NamePlates.lua:657). Strict here: wrong orientation or a colour without numeric r,g,b is an error,
-- as the client would reject it. (MOD, fix wave 2: added when Options.lua started using it.)
function M:SetGradient(orientation, minColour, maxColour)
  if orientation ~= "HORIZONTAL" and orientation ~= "VERTICAL" then
    error("SetGradient: bad orientation " .. tostring(orientation), 2)
  end
  for index = 1, 2 do
    local colour
    if index == 1 then colour = minColour else colour = maxColour end
    if type(colour) ~= "table" or type(colour.r) ~= "number" or type(colour.g) ~= "number" or type(colour.b) ~= "number"
      or (colour.a ~= nil and type(colour.a) ~= "number") then
      error("SetGradient: colour must be a colorRGBA table with numeric r, g, b", 2)
    end
  end
  self.gradient = { orientation = orientation, min = minColour, max = maxColour, onSolidBase = self.solid == true }
end
local function finite(value)
  return type(value) == "number" and value == value and math.abs(value) < math.huge
end
function M:SetTexCoord(a, b, c, d, ...)
  -- This model supports the four-coordinate form used by Zoner only.
  assert(select("#", ...) == 0, "SetTexCoord: only four-coordinate form modelled")
  assert(finite(a) and finite(b) and finite(c) and finite(d), "SetTexCoord: finite numeric coordinates required")
  store(self, "texCoord", a, b, c, d)
end
function M:SetDrawLayer(layer) self.layer = layer end
function M:SetBlendMode(mode) self.blend = mode end

-- Slider / scroll -------------------------------------------------------------------
function M:SetThumbTexture(v)
  self.thumb = newObject(self.client, "Texture", nil, self, self.owned)
  if type(v) == "string" then self.thumb.texture = v end
end
function M:GetThumbTexture() return self.thumb end
function M:SetMinMaxValues(a, b) self.min, self.max = a, b end
function M:GetMinMaxValues() return self.min, self.max end
function M:SetValue(v)
  if self.value ~= v then
    self.value = v
    fire(self, "OnValueChanged", v)
  end
end
function M:GetValue() return self.value end
function M:SetScrollChild(v) self.scrollChild = v end
function M:SetVerticalScroll(v) self.scroll = v end
function M:GetVerticalScroll() return self.scroll or 0 end
function M:GetVerticalScrollRange() return 0 end

-- Tooltip ---------------------------------------------------------------------------
function M:SetOwner(owner) self.owner = owner end
function M:GetOwner() return self.owner end
function M:AddLine(v) self.lines = self.lines or {}; self.lines[#self.lines + 1] = v end
function M:ClearLines() self.lines = {}; self.text = "" end

-- Animation groups --------------------------------------------------------------------
function M:Play() self.playing = true end
function M:Stop() self.playing = false end
function M:IsPlaying() return self.playing == true end

-- Setters whose value no test observes: documented, stored, never rendered. They
-- still pass through the documentation gate above before reaching this table.
for _, key in ipairs({ "SetJustifyH", "SetJustifyV", "SetNonSpaceWrap", "SetMaxLines", "SetSpacing",
  "SetOrientation", "SetValueStep", "SetObeyStepOnDrag", "SetMovable", "SetClampedToScreen",
  "SetToplevel", "RegisterForDrag", "RegisterForClicks", "StartMoving", "StopMovingOrSizing",
  "SetDuration", "SetOrder", "SetFromAlpha", "SetToAlpha", "SetOffset", "SetScaleFrom",
  "SetScaleTo", "SetSmoothing", "SetLooping", "SetEnabled", "Enable", "Disable",
  "SetHitRectInsets", "SetClipsChildren", "SetIgnoreParentScale", "SetPropagateMouseClicks",
  "SetPropagateMouseMotion", "SetMouseClickEnabled", "SetMouseMotionEnabled" }) do
  M[key] = function(self, a, b, c, d)
    local slot = self.attrs[key]
    if not slot then slot = {}; self.attrs[key] = slot end
    slot[1], slot[2], slot[3], slot[4] = a, b, c, d
  end
end
function M:IsEnabled() return self.attrs.SetEnabled == nil or self.attrs.SetEnabled[1] ~= false end

W.methods = M
return W
