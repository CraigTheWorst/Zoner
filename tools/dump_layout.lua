-- Layout oracle for tools/render_preview.py. SIMULATED-preview tooling, not shipped.
--
-- Loads the REAL add-on files (Locale, Core, Zone, Design, Announcer, Options) into
-- a fake global environment exactly the way tests/unit/run_unit.lua does
-- (loadfile + setfenv, stub frames from tests/unit/stub_frames.lua), drives the
-- real Announcer / Options code and dumps what the code decided: font faces and
-- heights, text, colours, anchor points, sizes, texture coordinates, alpha.
--
-- The one thing luajit cannot do is measure a TTF, so GetStringWidth/Height ask
-- the parent process (Pillow, same TTF files) over stdout/stdin:
--   Lua -> Python   M <TAB> face <TAB> size <TAB> wrapWidth <TAB> text
--   Python -> Lua   width <TAB> lineHeight <TAB> line1 US line2 ...     (US = \31)
-- Everything else is request/response on the same pipe:
--   Python -> Lua   RUN <TAB> <lua table literal>       -> Lua answers  R <TAB> <json>
--   Python -> Lua   QUIT
-- Run from the project root, normally by render_preview.py.

local root = (arg and arg[0] or ""):match("^(.*)/tools/[^/]*$") or "."
local ADDON_DIR = root .. "/addon/Zoner/"
local Stub = dofile(root .. "/tests/unit/stub_frames.lua")

---------------------------------------------------------------------------
-- JSON out
---------------------------------------------------------------------------

local function encode(value)
  local kind = type(value)
  if kind == "number" then
    if value ~= value or value == math.huge or value == -math.huge then return "null" end
    if value == math.floor(value) and math.abs(value) < 1e15 then return string.format("%d", value) end
    return string.format("%.9g", value)
  elseif kind == "string" then
    return '"' .. value:gsub('[%c"\\]', function(c)
      return string.format("\\u%04x", c:byte())
    end) .. '"'
  elseif kind == "boolean" then
    return tostring(value)
  elseif kind == "table" then
    local out = {}
    if value[1] ~= nil or next(value) == nil then
      for index = 1, #value do out[index] = encode(value[index]) end
      return "[" .. table.concat(out, ",") .. "]"
    end
    for key, item in pairs(value) do
      out[#out + 1] = encode(tostring(key)) .. ":" .. encode(item)
    end
    return "{" .. table.concat(out, ",") .. "}"
  end
  return "null"
end

---------------------------------------------------------------------------
-- Text measurement over the pipe
---------------------------------------------------------------------------

local measureCache = {}

local function measure(face, size, wrapWidth, text)
  local key = table.concat({ face, string.format("%.4f", size), string.format("%.3f", wrapWidth), text }, "\t")
  local hit = measureCache[key]
  if hit then return hit[1], hit[2], hit[3] end
  io.write("M\t", key, "\n")
  io.flush()
  local reply = assert(io.read("*l"), "parent process closed the pipe")
  local width, lineHeight, rest = reply:match("^([^\t]+)\t([^\t]+)\t(.*)$")
  local lines = {}
  for piece in (rest .. "\31"):gmatch("(.-)\31") do lines[#lines + 1] = piece end
  measureCache[key] = { tonumber(width), tonumber(lineHeight), lines }
  return tonumber(width), tonumber(lineHeight), lines
end

local function basename(path)
  return path and (path:match("([^\\/]+)$") or path)
end

---------------------------------------------------------------------------
-- World: the add-on loaded into a fake client
---------------------------------------------------------------------------

local function modelFontString(fontString)
  function fontString.SetFont(self, face, size, flags)
    self.font = { face = face, size = size, flags = flags }
    return true
  end
  function fontString.SetWordWrap(self, wrap) self.wordWrap = wrap end
  function fontString.SetSpacing(self, spacing) self.spacing = spacing end
  local function wrapWidth(self) return (self.wordWrap and self.width > 0) and self.width or 0 end
  function fontString.GetStringWidth(self)
    local width, _, lines = measure(self.font.face, self.font.size, wrapWidth(self), self.text)
    self.measuredLines = lines
    return width
  end
  function fontString.GetStringHeight(self)
    local _, lineHeight, lines = measure(self.font.face, self.font.size, wrapWidth(self), self.text)
    self.measuredLines, self.lineHeight = lines, lineHeight
    return #lines * lineHeight + (#lines - 1) * (self.spacing or 0)
  end
  return fontString
end

local function newWorld(spec)
  local stub = Stub.new()
  local width, height = spec.w or 1920, spec.h or 1080
  local physicalH = spec.phys or height
  stub.globals.UIParent:SetSize(width, height)
  stub.screen = { math.floor(physicalH * width / height + 0.5), physicalH }
  stub.effectiveScale = 768 / height -- one physical pixel = (height / physicalH) units

  local world = { timers = {}, stub = stub, printed = {} }
  local env = setmetatable({}, { __index = _G })
  env._G = env
  world.env = env
  for key, value in pairs(stub.globals) do env[key] = value end
  env.print = function(message) world.printed[#world.printed + 1] = message end
  env.SlashCmdList = {}
  env.GetTime = function() return 100 end
  env.GetLocale = function() return spec.locale or "enUS" end
  env.C_Timer = { After = function(seconds, fn) world.timers[#world.timers + 1] = { seconds = seconds, fn = fn } end }

  local rawCreateFrame = stub.globals.CreateFrame
  env.CreateFrame = function(...)
    local frame = rawCreateFrame(...)
    local createFontString, createTexture = frame.CreateFontString, frame.CreateTexture
    function frame.CreateFontString(self, ...)
      return modelFontString(createFontString(self, ...))
    end
    function frame.CreateTexture(self, _, layer, _, sublevel)
      local texture = createTexture(self)
      texture.layer, texture.sublevel = layer, sublevel or 0
      return texture
    end
    return frame
  end

  world.ns = {}
  for _, name in ipairs(spec.files) do
    local chunk = assert(loadfile(ADDON_DIR .. name .. ".lua"))
    setfenv(chunk, env)
    chunk("Zoner", world.ns)
  end
  world.ns.InitSavedVariables()
  for key, value in pairs(spec.settings or {}) do
    local ok, err = world.ns.Set(key, value)
    assert(ok, "ns.Set(" .. key .. ") refused: " .. tostring(err))
  end
  return world
end

---------------------------------------------------------------------------
-- Dumps
---------------------------------------------------------------------------

local function lastCall(object, name)
  for index = #object.calls, 1, -1 do
    local call = object.calls[index]
    if call[1] == name then return call end
  end
end

local function rgba(call)
  if not call then return nil end
  return { call[2], call[3], call[4], call[5] }
end

local function point(object)
  local last = object.points[#object.points]
  if not last then return nil end
  return { point = last[1], x = last[4] or 0, y = last[5] or 0 }
end

-- Output order of the parts in the dump (the consumers index by position).
-- The parts themselves come from Announcer.Inspect() by name, so the add-on's
-- creation order no longer matters; an unknown or missing part fails loudly.
local PART_NAMES = {
  "armLeftShadow", "armRightShadow", "centreShadow", "glyphShadow",
  "armLeft", "armRight", "centre", "glyph",
  "welcome", "name", "territory", "level", "danger",
}

local function dumpPart(name, child)
  local part = { name = name, kind = child.kind, shown = child.shown, alpha = child.alpha, layer = child.layer,
    point = point(child), w = child.width, h = child.height }
  if child.kind == "texture" then
    part.file = basename(child.texture)
    part.vertex = rgba(lastCall(child, "SetVertexColor"))
    local coords = lastCall(child, "SetTexCoord")
    part.texCoord = coords and { coords[2], coords[3], coords[4], coords[5] } or { 0, 1, 0, 1 }
  else
    if not child.font then -- a line that was never needed has never been styled
      part.shown = false
      return part
    end
    part.text = child.text
    part.face = basename(child.font.face)
    part.size = child.font.size
    part.flags = child.font.flags
    part.colour = child.textColour
    part.shadowColour = rgba(lastCall(child, "SetShadowColor"))
    local offset = lastCall(child, "SetShadowOffset")
    part.shadowOffset = offset and { offset[2], offset[3] } or nil
    part.wordWrap, part.spacing = child.wordWrap, child.spacing
    part.stringWidth = child.GetStringWidth(child)
    part.stringHeight = child.GetStringHeight(child)
    part.lines = child.measuredLines
    part.lineHeight = child.lineHeight
  end
  return part
end

local function copyTimeline(r)
  local copy = { total = r.total, holdStart = r.holdStart, finished = r.finished }
  for _, key in ipairs({ "welcome", "name", "arms", "centre", "territory", "level", "danger" }) do
    copy[key] = { alpha = r[key].alpha, yOffset = r[key].yOffset, progress = r[key].progress }
  end
  return copy
end

local function scalars(tbl)
  local out = {}
  for key, value in pairs(tbl) do
    if type(value) == "number" or type(value) == "string" then out[key] = value end
  end
  return out
end

---------------------------------------------------------------------------
-- Scenario: announce
---------------------------------------------------------------------------

local ANNOUNCE_FILES = { "Locale", "Core", "Zone", "Design", "Announcer" }
local STEP = 0.05

local function runAnnounce(spec)
  local world = newWorld({ w = spec.w, h = spec.h, phys = spec.phys, locale = spec.locale,
    settings = spec.settings, files = ANNOUNCE_FILES })
  local ns, stub = world.ns, world.stub
  local Announcer = ns.Announcer
  local payload = spec.payload
  if spec.pvp then -- same classification the add-on does for C_PvP.GetZonePVPInfo()
    payload.territory, payload.territoryLabel = ns.Zone.Classify(spec.pvp[1], spec.pvp[2])
  end
  assert(Announcer.Show(payload), "Announcer.Show refused the payload")
  local handles = Announcer.Inspect()
  local frame = handles.frame
  local partCount = 0
  for _ in pairs(handles.parts) do partCount = partCount + 1 end
  assert(partCount == #PART_NAMES, "Announcer part count changed: " .. partCount)

  local out = { frames = {}, screen = { spec.w or 1920, spec.h or 1080, spec.phys or spec.h or 1080 },
    territory = payload.territory, territoryLabel = payload.territoryLabel }
  local clock = 0
  for _, target in ipairs(spec.ts or { 0 }) do
    while clock < target - 1e-9 and frame.scripts.OnUpdate do
      local step = math.min(STEP, target - clock)
      frame.scripts.OnUpdate(frame, step)
      clock = clock + step
    end
    local snapshot = { t = target, frameAlpha = frame.alpha, shown = frame.shown, parts = {} }
    local anchor = frame.points[#frame.points]
    snapshot.anchor = { x = anchor[4], y = anchor[5] }
    for index, name in ipairs(PART_NAMES) do
      snapshot.parts[index] = dumpPart(name, assert(handles.parts[name], "Announcer part missing: " .. name).obj)
    end
    local variant = spec.timelineVariant
    if variant then
      local settings = ns.GetSettings()
      snapshot.timeline = copyTimeline(Announcer.Timeline(variant, settings.fadeIn, settings.duration, settings.fadeOut, target))
    end
    out.frames[#out.frames + 1] = snapshot
  end
  if spec.metricsVariant then
    local settings = ns.GetSettings()
    out.metrics = scalars(Announcer.ComputeMetrics(spec.w or 1920, spec.h or 1080, settings, spec.metricsVariant, spec.phys))
  end
  out.settings = scalars(ns.GetSettings())
  return out
end

---------------------------------------------------------------------------
-- Scenario: timeline (pure)
---------------------------------------------------------------------------

local function runTimeline(spec)
  local world = newWorld({ files = ANNOUNCE_FILES })
  local Timeline = world.ns.Announcer.Timeline
  local out = { frames = {} }
  for _, t in ipairs(spec.ts) do
    local copy = copyTimeline(Timeline(spec.variant, spec.F, spec.D, spec.O, t))
    copy.t = t
    out.frames[#out.frames + 1] = copy
  end
  return out
end

---------------------------------------------------------------------------
-- Scenario: fit (pure name-fit helper, no frames)
---------------------------------------------------------------------------

local function runFit(spec)
  local world = newWorld({ files = ANNOUNCE_FILES })
  local height, wrap = world.ns.Announcer.FitName(spec.width, spec.maxW, spec.nominal, spec.minHeight)
  return { height = height, wrap = wrap }
end

---------------------------------------------------------------------------
-- Scenario: themes (the palette tables as loaded from Design.lua)
---------------------------------------------------------------------------

local function runThemes()
  local Design = newWorld({ files = ANNOUNCE_FILES }).ns.Design
  local out = { themes = {}, danger = Design.DANGER_COLOUR, dangerShadow = Design.DANGER_SHADOW }
  for name, theme in pairs(Design.THEMES) do
    out.themes[name] = { primary = theme.primary, secondary = theme.secondary, accent = theme.accent, shadow = theme.shadow }
  end
  return out
end

---------------------------------------------------------------------------
-- Scenario: replace (DESIGN 7.3, a second Show while one is in flight)
---------------------------------------------------------------------------

local function nameState(frame, Announcer)
  local name = Announcer.Inspect().parts.name.obj
  return { text = name.text, shown = name.shown, alpha = name.alpha, frameAlpha = frame.alpha }
end

local function runReplace(spec)
  local world = newWorld({ w = spec.w, h = spec.h, files = ANNOUNCE_FILES, settings = spec.settings })
  local Announcer = world.ns.Announcer
  assert(Announcer.Show(spec.first), "first payload refused")
  local frame = world.stub.frames[1]
  local function drive(seconds)
    local done = 0
    while done < seconds - 1e-9 and frame.scripts.OnUpdate do
      local step = math.min(STEP, seconds - done)
      frame.scripts.OnUpdate(frame, step)
      done = done + step
    end
  end
  drive(spec.at)
  local out = { before = nameState(frame, Announcer), samples = {} }
  assert(Announcer.Show(spec.second), "second payload refused")
  local clock = 0
  for _, target in ipairs(spec.ts) do
    drive(target - clock)
    clock = target
    local state = nameState(frame, Announcer)
    state.t = target
    state.running = frame.scripts.OnUpdate ~= nil
    out.samples[#out.samples + 1] = state
  end
  return out
end

---------------------------------------------------------------------------
-- Scenario: options window
---------------------------------------------------------------------------

local OPTIONS_FILES = { "Locale", "Core", "Rules", "Design", "Options" }

local function runOptions(spec)
  local world = newWorld({ w = spec.w, h = spec.h, phys = spec.phys, settings = spec.settings, files = OPTIONS_FILES })
  local ns, stub = world.ns, world.stub
  ns.Preview = function() end
  ns.Options.Open()
  local parts = ns.Options.Inspect()
  -- Advance the 0.14 s arrive tween, and then the 0.18 s underline slide that a
  -- tab click starts, to their ends: the window is opaque, the underline rests.
  local driver
  for _, frame in ipairs(stub.frames) do
    if frame.scripts.OnUpdate then driver = frame end
  end
  local function settleTweens()
    while driver and driver.scripts.OnUpdate do driver.scripts.OnUpdate(driver, 0.05) end
  end
  settleTweens()
  local tab = parts.tabs[spec.tab or 1]
  tab.scripts.OnClick(tab)
  settleTweens()
  local hovered
  if spec.hoverKey then
    for _, record in ipairs(parts.rows) do
      if record.key == spec.hoverKey or record.label == spec.hoverKey then hovered = record end
    end
    assert(hovered, "no row " .. spec.hoverKey)
    hovered.frame:Fire("OnEnter")
    for _, timer in ipairs(world.timers) do
      if timer.seconds == 0.3 then timer.fn() end
    end
  end

  local ids, list = {}, {}
  local function register(object)
    if object and not ids[object] then
      list[#list + 1] = object
      ids[object] = #list
    end
  end
  local function walk(object)
    register(object)
    for _, child in ipairs(object.children) do walk(child) end
    if object.thumb then register(object.thumb) end
  end
  walk(stub.globals.UIParent)

  local out = { objects = {}, window = ids[parts.window] }
  for index, object in ipairs(list) do
    -- Options stores widgets in fields named like engine state (`button.text` is a
    -- FontString), so only plain values are copied.
    local function plain(value, expected) return type(value) == expected and value or nil end
    local entry = { id = index, kind = object.kind, frameType = object.frameType, parent = object.parent and ids[object.parent],
      shown = object.shown, alpha = object.alpha, w = object.width, h = object.height, layer = object.layer,
      sublevel = object.sublevel, colour = plain(object.colour, "table"), texture = basename(plain(object.texture, "string")),
      text = plain(object.text, "string"), textColour = plain(object.textColour, "table"), points = {},
      level = object.level, strata = object.strata }
    if object.fontObject then
      entry.font = { size = object.fontObject.font.size, flags = object.fontObject.font.flags, name = object.fontObject.name }
    end
    local justify = lastCall(object, "SetJustifyH")
    entry.justify = justify and justify[2]
    for _, args in ipairs(object.points) do
      local p = { point = args[1] }
      if args[1] == "ALL" then
        p.all = true
      elseif type(args[2]) == "table" then
        p.rel, p.relPoint, p.x, p.y = ids[args[2]], args[3] or args[1], args[4] or 0, args[5] or 0
      else
        p.x, p.y = args[2] or 0, args[3] or 0
      end
      entry.points[#entry.points + 1] = p
    end
    if object.frameType == "Slider" then
      entry.slider = { value = object.value, min = object.minValue, max = object.maxValue, thumb = object.thumb and ids[object.thumb] }
    end
    if object.scrollChild then entry.scrollChild = ids[object.scrollChild] end
    out.objects[index] = entry
  end
  out.tabs, out.pages = {}, {}
  for index, tabFrame in ipairs(parts.tabs) do out.tabs[index] = ids[tabFrame] end
  for index, page in ipairs(parts.pages) do out.pages[index] = { scroll = ids[page.scroll], content = ids[page.content] } end
  out.rows = {}
  for index, record in ipairs(parts.rows) do
    out.rows[index] = { tab = record.tab, kind = record.kind, key = record.key, label = record.label, tip = record.tip,
      frame = ids[record.frame], control = record.control and ids[record.control], disabled = record.disabled }
  end
  out.tooltip = stub.tooltip.shown ~= false and #stub.tooltip.lines > 0 and { lines = stub.tooltip.lines, anchor = stub.tooltip.anchor,
    owner = stub.tooltip.owner and ids[stub.tooltip.owner] } or nil
  out.window = ids[parts.window]
  out.screen = { spec.w or 1920, spec.h or 1080 }
  return out
end

---------------------------------------------------------------------------
-- Command loop
---------------------------------------------------------------------------

local RUNNERS = { announce = runAnnounce, timeline = runTimeline, fit = runFit, options = runOptions, replace = runReplace,
  themes = runThemes }

while true do
  local line = io.read("*l")
  if not line or line == "QUIT" then break end
  local literal = assert(line:match("^RUN\t(.*)$"), "bad command: " .. line)
  local spec = assert(loadstring("return " .. literal))()
  local ok, result = pcall(RUNNERS[spec.type], spec)
  if ok then
    io.write("R\t", encode(result), "\n")
  else
    io.write("E\t", encode(tostring(result)), "\n")
  end
  io.flush()
end
