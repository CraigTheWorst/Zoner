-- Permissive widget mock for the UI files (Options, Announcer). AUTOMATED
-- evidence only: it models the state the tests need (shown, alpha, size, text,
-- colours, scripts and hooks, slider values, tooltip lines) and records every
-- other call, so a missing method fails loudly in the real client, not here.
--
--   local stub = Stub.new()      -- stub.globals goes into boot's `preset`
--   stub.frames                  -- every frame created, in order
--   stub.named[name]             -- frames created with a global name
--   stub.fonts[name]             -- { face, size, flags } of every CreateFont
--   stub.tooltip                 -- GameTooltip: owner, anchor, lines, shown
--   obj:Fire(script, ...)        -- runs the script and then its hooks

local Stub = {}

-- Methods are capitalised, fields are not: asking for an unset lowercase
-- field (like `row.tint` on a frame that never got one) must give nil, as in
-- the game.
local function isMethodName(key)
  return type(key) == "string" and key:match("^%u") ~= nil
end

local function newObject(stub, kind, parent, name)
  local object = {
    kind = kind, parent = parent, name = name, shown = true, alpha = 1, width = 0, height = 0,
    points = {}, scripts = {}, hooks = {}, children = {}, calls = {}, strata = "MEDIUM", level = 1,
    value = 0, minValue = 0, maxValue = 1, step = 0, verticalScroll = 0, text = "", textColour = nil,
    colour = nil,
  }
  if parent and parent.level then
    object.level = parent.level + 1
  end

  local methods = {}

  function methods:CreateTexture() local t = newObject(stub, "texture", self); self.children[#self.children + 1] = t; return t end
  function methods:CreateFontString() local f = newObject(stub, "fontstring", self); self.children[#self.children + 1] = f; return f end
  function methods:GetParent() return self.parent end

  function methods:Show()
    if not self.shown then
      self.shown = true
      if self.scripts.OnShow then self:Fire("OnShow") end
    end
  end
  function methods:Hide()
    if self.shown then
      self.shown = false
      if self.scripts.OnHide then self:Fire("OnHide") end
    end
  end
  function methods:SetShown(flag) if flag then self:Show() else self:Hide() end end
  function methods:IsShown() return self.shown end
  function methods:IsVisible() return self.shown end

  function methods:SetScript(scriptName, fn) self.scripts[scriptName] = fn end
  function methods:GetScript(scriptName) return self.scripts[scriptName] end
  function methods:HookScript(scriptName, fn)
    self.hooks[scriptName] = self.hooks[scriptName] or {}
    table.insert(self.hooks[scriptName], fn)
  end
  function methods:Fire(scriptName, ...)
    if self.scripts[scriptName] then self.scripts[scriptName](self, ...) end
    for _, fn in ipairs(self.hooks[scriptName] or {}) do fn(self, ...) end
  end

  function methods:SetSize(w, h) self.width, self.height = w, h end
  function methods:SetWidth(w) self.width = w end
  function methods:SetHeight(h) self.height = h end
  function methods:GetWidth() return self.width end
  function methods:GetHeight() return self.height end
  function methods:SetPoint(...) table.insert(self.points, { ... }) end
  function methods:ClearAllPoints() self.points = {} end
  function methods:SetAllPoints() self.points = { { "ALL" } } end

  function methods:SetAlpha(alpha) self.alpha = alpha end
  function methods:GetAlpha() return self.alpha end
  function methods:GetEffectiveScale() return stub.effectiveScale end
  function methods:GetFrameLevel() return self.level end
  function methods:SetFrameLevel(level) self.level = level end
  function methods:SetFrameStrata(strata) self.strata = strata end
  function methods:GetFrameStrata() return self.strata end

  function methods:SetText(text) self.text = text end
  function methods:GetText() return self.text end
  function methods:SetTextColor(r, g, b, a) self.textColour = { r, g, b, a } end
  function methods:SetFontObject(font) self.fontObject = font end
  function methods:SetFont(face, size, flags)
    self.font = { face = face, size = size, flags = flags }
    return true
  end

  function methods:SetColorTexture(r, g, b, a) self.colour = { r, g, b, a } end
  function methods:SetTexture(path) self.texture = path end

  function methods:SetThumbTexture(path)
    self.thumb = newObject(stub, "texture", self)
    self.thumb.texture = path
  end
  function methods:GetThumbTexture() return self.thumb end
  function methods:SetMinMaxValues(min, max) self.minValue, self.maxValue = min, max end
  function methods:SetValueStep(step) self.step = step end
  function methods:GetValue() return self.value end
  -- Like the engine, a changed value reaches OnValueChanged (also for SetValue
  -- calls the add-on makes itself, which is why Options guards that).
  function methods:SetValue(value)
    if value ~= self.value then
      self.value = value
      if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
    end
  end

  function methods:SetScrollChild(child) self.scrollChild = child end
  function methods:SetVerticalScroll(offset) self.verticalScroll = offset end
  function methods:GetVerticalScroll() return self.verticalScroll end

  function methods:StartMoving() end
  function methods:StopMovingOrSizing() end

  -- Records the call like any method; `stub.rejectGradient` makes it raise, as
  -- a client that does not accept the arguments would.
  function methods:SetGradient(...)
    if stub.rejectGradient then error("SetGradient: unsupported arguments") end
    self.calls[#self.calls + 1] = { "SetGradient", ... }
  end

  return setmetatable(object, {
    __index = function(self, key)
      if methods[key] then return methods[key] end
      if not isMethodName(key) then return nil end
      -- any other widget method: remember the call and chain
      return function(target, ...)
        target.calls[#target.calls + 1] = { key, ... }
        return target
      end
    end,
  })
end

function Stub.new()
  local stub = { frames = {}, named = {}, fonts = {}, effectiveScale = 1, screen = { 1920, 1080 } }

  local function createFrame(frameType, name, parent)
    local frame = newObject(stub, "frame", parent, name)
    frame.frameType = frameType
    stub.frames[#stub.frames + 1] = frame
    if name then stub.named[name] = frame end
    if parent and parent.children then parent.children[#parent.children + 1] = frame end
    return frame
  end

  local uiParent = createFrame("Frame", "UIParent")
  uiParent:SetSize(stub.screen[1], stub.screen[2])
  stub.frames[#stub.frames] = nil -- UIParent pre-exists the add-on; only add-on frames are counted

  local tooltip = newObject(stub, "tooltip")
  tooltip.shown, tooltip.lines = false, {}
  function tooltip:SetOwner(owner, anchor) self.owner, self.anchor, self.lines = owner, anchor, {} end
  function tooltip:ClearLines() self.lines = {} end
  function tooltip:SetText(text, r, g, b) self.lines[#self.lines + 1] = { text = text, colour = { r, g, b }, title = true } end
  function tooltip:AddLine(text, r, g, b, wrap) self.lines[#self.lines + 1] = { text = text, colour = { r, g, b }, wrap = wrap } end
  function tooltip:GetOwner() return self.owner end
  function tooltip:IsOwned(frame) return self.owner == frame end
  function tooltip:Hide() self.shown, self.owner = false, nil end
  stub.tooltip = tooltip

  stub.globals = {
    CreateFrame = createFrame,
    UIParent = uiParent,
    GameTooltip = tooltip,
    UISpecialFrames = {},
    STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF",
    GetPhysicalScreenSize = function() return stub.screen[1], stub.screen[2] end,
    CreateFont = function(name)
      local font = newObject(stub, "font", nil, name)
      stub.fonts[name] = font
      return font
    end,
  }
  return stub
end

return Stub
