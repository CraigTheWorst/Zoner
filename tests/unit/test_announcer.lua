-- Announcer.lua / Design.lua tests, loaded by run_unit.lua (which passes in its helpers).
-- AUTOMATED evidence only: widgets are the permissive mock in stub_frames.lua, and
-- text is measured with a fake font (every byte is 0.6 x the font height wide, a
-- line is 1.2 x the height tall). That proves the arithmetic and the state
-- machine, not rendering, glyph coverage or real font metrics.

return function(h)
  local test, eq, truthy, boot = h.test, h.eq, h.truthy, h.boot
  local Stub = dofile("tests/unit/stub_frames.lua")

  local FILES = { "Locale", "Core", "Zone", "Design", "Announcer" }
  local FONT_DIR = "Interface\\AddOns\\Zoner\\Fonts\\"
  local MEDIA_DIR = "Interface\\AddOns\\Zoner\\Media\\"
  local CHAR_WIDTH, LINE_HEIGHT = 0.6, 1.2
  local EN_DASH = "\226\128\147"
  local NONE = {} -- payload override meaning "remove this field"
  local RULE_GAP = 0.02 -- fraction of the name's line box between the name and the rule (every variant)

  local function near(actual, expected, label, tolerance)
    if type(actual) ~= "number" or math.abs(actual - expected) > (tolerance or 1e-6) then
      error((label or "number") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
  end

  -----------------------------------------------------------------------
  -- Fixtures
  -----------------------------------------------------------------------

  -- A FontString that measures text with the fake font and can be told to
  -- reject a font file, like SetFont returning false in the client.
  local function modelFontString(fontString, world)
    function fontString.SetFont(self, face, size, flags)
      self.fontCalls = (self.fontCalls or 0) + 1
      if world.rejectFonts[face] then
        return false
      end
      self.font = { face = face, size = size, flags = flags }
      return true
    end
    function fontString.SetWordWrap(self, wrap) self.wordWrap = wrap end
    function fontString.SetSpacing(self, spacing) self.spacing = spacing end
    function fontString.GetStringWidth(self)
      local width = #self.text * self.font.size * CHAR_WIDTH
      if self.wordWrap and self.width > 0 then
        width = math.min(width, self.width)
      end
      return width
    end
    function fontString.GetWrappedWidth(self)
      world.wrappedCalls = (world.wrappedCalls or 0) + 1
      if world.wrappedWidth ~= nil then
        return world.wrappedWidth or nil -- false: the client gave no usable value
      end
      return self:GetStringWidth()
    end
    function fontString.GetStringHeight(self)
      local lines = 1
      local unwrapped = #self.text * self.font.size * CHAR_WIDTH
      if self.wordWrap and self.width > 0 and unwrapped > self.width then
        lines = math.ceil(unwrapped / self.width)
      end
      return lines * self.font.size * LINE_HEIGHT
    end
    return fontString
  end

  local function setup(options)
    options = options or {}
    local stub = Stub.new()
    local screenW, screenH = options.width or 1920, options.height or 1080
    stub.globals.UIParent:SetSize(screenW, screenH)
    stub.screen = { options.physicalW or screenW, options.physicalH or screenH }
    local world = { rejectFonts = {} }

    local rawCreateFrame = stub.globals.CreateFrame
    local preset = {}
    for key, value in pairs(stub.globals) do preset[key] = value end
    preset.GetLocale = function() return options.locale or "enUS" end
    preset.CreateFrame = function(...)
      local frame = rawCreateFrame(...)
      local createFontString, createTexture = frame.CreateFontString, frame.CreateTexture
      function frame.CreateFontString(self, ...)
        return modelFontString(createFontString(self, ...), world)
      end
      function frame.CreateTexture(self, _, layer)
        local texture = createTexture(self)
        texture.layer = layer
        return texture
      end
      return frame
    end

    local w = boot(FILES, preset, options.addon)
    w.stub, w.world, w.uiParent = stub, world, stub.globals.UIParent
    w.ns.InitSavedVariables()
    w.announcer = w.ns.Announcer
    return w
  end

  local function payload(overrides)
    local result = {
      kind = "zone", mode = "cinematic", zone = "Elwynn Forest", subzone = "Goldshire",
      territory = "alliance", territoryLabel = "Alliance Territory", minLevel = 1, maxLevel = 10,
      danger = true, preview = false,
    }
    for key, value in pairs(overrides or {}) do
      if value == NONE then result[key] = nil else result[key] = value end
    end
    return result
  end

  local function announcementFrame(w) return w.stub.frames[1] end

  local function drive(w, seconds, step)
    step = step or 0.05
    local frame = announcementFrame(w)
    local elapsed = 0
    while elapsed < seconds - 1e-9 and frame.scripts.OnUpdate do
      frame.scripts.OnUpdate(frame, step)
      elapsed = elapsed + step
    end
  end

  -- Every FontString/Texture the announcement owns, by role.
  local function inspect(w)
    local frame = announcementFrame(w)
    local found = { lines = {}, textures = {}, texts = {} }
    for _, child in ipairs(frame.children) do
      if child.kind == "fontstring" and child.shown then
        found.lines[#found.lines + 1] = child
        found.texts[child.text] = child
      elseif child.kind == "texture" and child.shown then
        found.textures[#found.textures + 1] = child
      end
    end
    function found.texture(file, predicate)
      for _, texture in ipairs(found.textures) do
        if texture.texture == MEDIA_DIR .. file and predicate(texture) then return texture end
      end
    end
    return found
  end

  local function lastPoint(object) return object.points[#object.points] end
  -- show() would recurse through UIParent's parent/children cycle, so compare by field.
  local function expectAnchor(w, frame, x, y)
    local point = lastPoint(frame)
    eq({ point[1], point[3] }, { "CENTER", "CENTER" })
    truthy(point[2] == w.uiParent, "anchored to UIParent")
    near(point[4], x, "anchor x"); near(point[5], y, "anchor y")
  end
  local function lastCall(object, name)
    for index = #object.calls, 1, -1 do
      if object.calls[index][1] == name then return object.calls[index] end
    end
  end
  local function isShadowLayer(texture) return texture.layer == "BACKGROUND" end
  local function isMainLayer(texture) return texture.layer == "ARTWORK" end
  local function armTextures(found, pointName, layerTest)
    return found.texture("divider-arm.tga", function(t) return lastPoint(t)[1] == pointName and layerTest(t) end)
  end

  -- The pure helpers need no client; one world serves every pure test.
  local timelineWorld = boot(FILES, Stub.new().globals)
  local Timeline = timelineWorld.ns.Announcer.Timeline

  -- Timeline reuses its result table, so tests copy what they assert on.
  local function at(variant, fadeIn, hold, fadeOut, t)
    local r = Timeline(variant, fadeIn, hold, fadeOut, t)
    local copy = { total = r.total, holdStart = r.holdStart, finished = r.finished }
    for _, key in ipairs({ "welcome", "name", "arms", "centre", "territory", "level", "danger" }) do
      copy[key] = { alpha = r[key].alpha, yOffset = r[key].yOffset, progress = r[key].progress }
    end
    return copy
  end

  -----------------------------------------------------------------------
  -- Timeline (DESIGN 7)
  -----------------------------------------------------------------------

  test("Announcer.Timeline: cinematic defaults match DESIGN 7.1 (0.92 s, 4.42 s, 5.62 s)", function()
    local start = at("cinematic", 0.8, 3.5, 1.2, 0)
    near(start.holdStart, 4.42, "fade-out starts")
    near(start.total, 5.62, "finished")
    near(start.welcome.yOffset, -6, "welcome starts 6 ru lower")
    near(start.name.yOffset, -10, "name starts 10 ru lower")
    for _, key in ipairs({ "welcome", "name", "arms", "centre", "territory", "level", "danger" }) do
      near(start[key].alpha, 0, key .. " invisible at t=0")
    end

    near(at("cinematic", 0.8, 3.5, 1.2, 0.12).name.alpha, 0, "name starts at 0.15 F")
    truthy(at("cinematic", 0.8, 3.5, 1.2, 0.5).name.alpha > 0.5, "outCubic is front loaded")
    near(at("cinematic", 0.8, 3.5, 1.2, 0.92).name.alpha, 1, "name fully visible at 0.92 s")
    near(at("cinematic", 0.8, 3.5, 1.2, 0.92).name.yOffset, 0, "and in place")
    truthy(at("cinematic", 0.8, 3.5, 1.2, 0.91).name.alpha < 1, "but not before")
    near(at("cinematic", 0.8, 3.5, 1.2, 0.8).welcome.alpha, 1, "welcome done after F")
    near(at("cinematic", 0.8, 3.5, 1.2, 1.28).territory.alpha, 1, "territory 0.8 F + 0.8 F")
    near(at("cinematic", 0.8, 3.5, 1.2, 1.40).level.alpha, 1, "level 0.95 F + 0.8 F")
    near(at("cinematic", 0.8, 3.5, 1.2, 0.88).danger.alpha, 0, "danger starts at 1.10 F")
    near(at("cinematic", 0.8, 3.5, 1.2, 1.52).danger.alpha, 1, "all staggered parts finish by 1.90 F")
    near(at("cinematic", 0.8, 3.5, 1.2, 1.0).danger.yOffset, 0, "danger never drifts")
    near(at("cinematic", 0.8, 3.5, 1.2, 0.84).centre.alpha, 1, "centre 0.45 F + 0.6 F")
    near(at("cinematic", 0.8, 3.5, 1.2, 0.76).arms.alpha, 1, "arm alpha over the first 0.5 F")
    near(at("cinematic", 0.8, 3.5, 1.2, 1.16).arms.progress, 1, "arms drawn out after F")
    truthy(at("cinematic", 0.8, 3.5, 1.2, 0.7).arms.progress < 1, "arms are still drawing at 0.7 s")
  end)

  test("Announcer.Timeline: hold, fade-out and arm retraction", function()
    local hold = at("cinematic", 0.8, 3.5, 1.2, 4.0)
    for _, key in ipairs({ "welcome", "name", "arms", "centre", "territory", "level", "danger" }) do
      near(hold[key].alpha, 1, key .. " held at full alpha")
    end
    near(hold.arms.progress, 1)
    near(at("cinematic", 0.8, 3.5, 1.2, 4.42).name.alpha, 1, "still full at the hold end")
    -- 1 - inOutSine(0.5) is exactly one half
    near(at("cinematic", 0.8, 3.5, 1.2, 4.42 + 0.6).name.alpha, 0.5, "half way through the fade")
    near(at("cinematic", 0.8, 3.5, 1.2, 4.42 + 0.6).welcome.yOffset, 0, "no drift on the way out")
    -- arms retract over the first 0.7 O (0.84 s) with inCubic
    near(at("cinematic", 0.8, 3.5, 1.2, 4.42 + 0.42).arms.progress, 1 - 0.5 ^ 3, "arms 3/4 retracted at half of 0.7 O")
    near(at("cinematic", 0.8, 3.5, 1.2, 4.42 + 0.84).arms.progress, 0, "arms gone after 0.7 O")
    near(at("cinematic", 0.8, 3.5, 1.2, 4.42 + 0.84).name.alpha, 1 - (0.5 - 0.5 * math.cos(math.pi * 0.7)), "alpha at 0.7 O")
    local done = at("cinematic", 0.8, 3.5, 1.2, 5.62)
    near(done.name.alpha, 0)
    truthy(done.finished, "finished at 5.62 s")
    truthy(not at("cinematic", 0.8, 3.5, 1.2, 5.6).finished, "not finished before")
    local previous = 1
    for step = 0, 40 do
      local alpha = at("cinematic", 0.8, 3.5, 1.2, 4.42 + 1.2 * step / 40).territory.alpha
      truthy(alpha <= previous + 1e-12 and alpha >= 0, "monotonic fade-out")
      previous = alpha
    end
  end)

  test("Announcer.Timeline: other fade-in, duration and fade-out values", function()
    local slow = at("cinematic", 2.0, 8, 3.0, 0)
    near(slow.holdStart, 1.15 * 2.0 + 8, "hold starts at 1.15 F + D")
    near(slow.total, 1.15 * 2.0 + 8 + 3.0)
    near(at("cinematic", 2.0, 8, 3.0, 0.15 * 2.0 + 2.0).name.alpha, 1, "name full at 1.15 F")
    near(at("cinematic", 2.0, 8, 3.0, 1.9 * 2.0).danger.alpha, 1, "staggered parts end at 1.9 F")
    near(at("cinematic", 2.0, 8, 3.0, 5).level.alpha, 1)
    near(at("cinematic", 2.0, 8, 3.0, 1.15 * 2 + 8 + 1.5).name.alpha, 0.5, "half fade at O/2")
    local quick = at("cinematic", 0.2, 1.5, 0.3, 0)
    near(quick.total, 1.15 * 0.2 + 1.5 + 0.3)
    near(at("cinematic", 0.2, 1.5, 0.3, 0.15 * 0.2 + 0.2).name.alpha, 1)
    truthy(at("cinematic", 0.2, 1.5, 0.3, quick.total).finished)
    near(at("cinematic", 0.2, 1.5, 0.3, quick.total - 0.15).name.alpha, 0.5, "half fade at O/2 for O = 0.3")
  end)

  test("Announcer.Timeline: minimal is alpha only and about 3.3 s (DESIGN 7.2)", function()
    local start = at("minimal", 0.8, 3.5, 1.2, 0)
    near(start.holdStart, 0.52 + 2.10, "fade-out starts after the hold: 1.3 F' + 0.6 D")
    near(start.total, 0.52 + 2.10 + 0.72, "0.52 + 2.10 + 0.72")
    near(at("minimal", 0.8, 3.5, 1.2, 0.4).name.alpha, 1, "name fades over F' = 0.4")
    near(at("minimal", 0.8, 3.5, 1.2, 0.08).arms.alpha, 0, "rule starts at 0.2 F'")
    near(at("minimal", 0.8, 3.5, 1.2, 0.48).arms.alpha, 1, "rule fades over F'")
    near(at("minimal", 0.8, 3.5, 1.2, 0.12).territory.alpha, 0, "territory starts at 0.3 F'")
    near(at("minimal", 0.8, 3.5, 1.2, 0.52).territory.alpha, 1)
    for _, t in ipairs({ 0, 0.1, 0.3, 1, 2.5, 3.0, 3.3 }) do
      local frame = at("minimal", 0.8, 3.5, 1.2, t)
      for _, key in ipairs({ "name", "arms", "centre", "territory" }) do
        near(frame[key].yOffset, 0, key .. " has no drift at " .. t)
      end
      near(at("minimal", 0.8, 3.5, 1.2, 0.5).arms.progress, 1, "the rule is not drawn out")
      for _, key in ipairs({ "welcome", "level", "danger" }) do
        near(frame[key].alpha, 0, key .. " does not exist in minimal")
      end
    end
    near(at("minimal", 0.8, 3.5, 1.2, 3.0).arms.progress, 1, "no retraction on the way out")
    -- the floors: F' >= 0.2 and O' >= 0.3
    local floors = at("minimal", 0.2, 1.5, 0.3, 0)
    near(floors.holdStart, 1.3 * 0.2 + 0.9)
    near(floors.total, 1.3 * 0.2 + 0.9 + 0.3)
    near(at("minimal", 0.2, 1.5, 0.3, 0.26).name.alpha, 1)
    near(at("minimal-subzone", 0.8, 3.5, 1.2, 0).total, 3.34, "minimal subzone uses the same motion")
  end)

  test("Announcer.Timeline B1: the minimal name is fully visible mid-hold at the defaults", function()
    for _, variant in ipairs({ "minimal", "minimal-subzone" }) do
      for _, t in ipairs({ 1.5, 2.5 }) do
        local frame = at(variant, 0.8, 3.5, 1.2, t)
        near(frame.name.alpha, 1, variant .. " name alpha at " .. t .. " s")
        eq(frame.finished, false, variant .. " is still showing at " .. t .. " s")
      end
      near(at(variant, 0.8, 3.5, 1.2, 2.62).name.alpha, 1, variant .. " last full frame at holdStart")
      truthy(at(variant, 0.8, 3.5, 1.2, 3.0).name.alpha < 1, variant .. " fades only after the hold")
    end
    near(at("minimal", 0.8, 3.5, 1.2, 1.5).territory.alpha, 1, "the territory line is up mid-hold too")
  end)

  test("Announcer.Timeline: cinematic subzone is 7.1 at 0.75 x with a 6 ru drift and no extra rows", function()
    local r = at("cinematic-subzone", 0.8, 3.5, 1.2, 0)
    near(r.total, 5.62 * 0.75, "every duration x 0.75")
    near(r.holdStart, 4.42 * 0.75)
    near(r.name.yOffset, -6, "drift 6 ru")
    near(at("cinematic-subzone", 0.8, 3.5, 1.2, (0.15 + 1) * 0.6).name.alpha, 1, "name full at 0.15 F + F (F = 0.6)")
    for _, t in ipairs({ 0, 0.5, 1, 2, 3 }) do
      local frame = at("cinematic-subzone", 0.8, 3.5, 1.2, t)
      for _, key in ipairs({ "welcome", "territory", "level", "danger" }) do
        near(frame[key].alpha, 0, key .. " is absent from a subzone")
      end
    end
    near(at("cinematic-subzone", 0.8, 3.5, 1.2, 2.0).arms.alpha, 1)
    truthy(at("cinematic-subzone", 0.8, 3.5, 1.2, r.total).finished)
  end)

  test("Announcer.Timeline: pure, reuses one table, never allocates", function()
    local first = Timeline("cinematic", 0.8, 3.5, 1.2, 1)
    local second = Timeline("minimal", 0.8, 3.5, 1.2, 2)
    truthy(first == second, "the result table is reused")
    for step = 0, 400 do
      local r = Timeline("cinematic", 0.8, 3.5, 1.2, step * 0.0144)
      for _, key in ipairs({ "welcome", "name", "arms", "centre", "territory", "level", "danger" }) do
        truthy(r[key].alpha >= 0 and r[key].alpha <= 1, key .. " alpha stays in 0..1")
      end
    end
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for step = 1, 20000 do
      Timeline("cinematic", 0.8, 3.5, 1.2, (step % 600) * 0.01)
    end
    local grown = collectgarbage("count") - before
    collectgarbage("restart")
    truthy(grown < 16, "20000 timeline calls grew the heap by " .. grown .. " KB")
  end)

  -----------------------------------------------------------------------
  -- Metrics, name fitting, fonts
  -----------------------------------------------------------------------

  test("Announcer.ComputeMetrics: 1080p reference sizes (DESIGN 5.1)", function()
    local settings = { scale = 1, textSize = 1 }
    local m = timelineWorld.ns.Announcer.ComputeMetrics(1920, 1080, settings, "cinematic", 1080)
    near(m.ru, 1)
    near(m.nameHeight, 76)
    near(m.welcomeHeight, 34)
    near(m.territoryHeight, 30)
    near(m.levelHeight, 26)
    near(m.dangerHeight, 24)
    near(m.maxW, 1190.4, "0.62 x W = 1190 px at 1080p")
    near(m.nameShadow, 2.5)
    near(m.lineShadow, 1.5)
    near(m.pixel, 1)
    near(m.dividerMin, 560)
    near(m.dividerMax, 1100)
    near(m.dividerFactor, 1.10)
    near(m.emblemSize, 56)
    near(m.ornamentW, 96)
    near(m.ornamentH, 24)
    near(m.armHeight, 12)
    near(m.armGap, 10)
    near(m.glyph, 22)
    near(m.glyphGap, 8)
    near(m.firstGap, 10)
    near(m.levelGap, 4)
    near(m.dangerGap, 8)
  end)

  test("Announcer.ComputeMetrics: ru at 1440p, 4K, ultrawide and UI scale 0.64", function()
    local compute = timelineWorld.ns.Announcer.ComputeMetrics
    local settings = { scale = 1, textSize = 1 }
    local qhd = compute(2560, 1440, settings, "cinematic", 1440)
    near(qhd.ru, 4 / 3)
    near(qhd.nameHeight, 76 * 4 / 3)
    near(qhd.maxW, 0.62 * 2560, "width term wins at 16:9")
    near(qhd.emblemSize, 56 * 4 / 3)

    local ultrawide = compute(3440, 1440, settings, "cinematic", 1440)
    near(ultrawide.maxW, 1.15 * 1440, "the height term keeps ultrawide sane")
    near(ultrawide.nameHeight, qhd.nameHeight, "text does not depend on the width")

    -- 4K at UI scale 1.0: UIParent is 2160 units high, ru = 2; the 128 / 64 / 60
    -- effective-size limits of DESIGN 3.4 apply
    local uhd = compute(3840, 2160, settings, "cinematic", 2160)
    near(uhd.ru, 2)
    near(uhd.nameHeight, 152, "the 128 cap grows with ru: 128 x 2 = 256")
    near(uhd.welcomeHeight, 68)
    near(uhd.territoryHeight, 60)
    near(uhd.levelHeight, 52)
    near(uhd.dangerHeight, 48)
    near(uhd.emblemSize, 112, "ornaments are not clamped")
    near(uhd.pixel, 1)

    -- UI scale 0.64 at 1080p: UIParent is 3000 x 1687.5 units; one pixel is 1.5625 units
    local small = compute(3000, 1687.5, settings, "cinematic", 1080)
    near(small.ru, 1.5625)
    near(small.nameHeight, 76 * 1.5625)
    near(small.maxW, 0.62 * 3000)
    near(small.pixel, 1.5625)
    near(small.nameShadow, 2.5 * 1.5625)
    -- the same composition in physical pixels as at UI scale 1.0
    near(small.nameHeight / small.ru, 76)
  end)

  test("Announcer.ComputeMetrics: scale, text size, clamps and the one-pixel shadow floor", function()
    local compute = timelineWorld.ns.Announcer.ComputeMetrics
    local big = compute(1920, 1080, { scale = 2, textSize = 1 }, "cinematic", 1080)
    near(big.emblemSize, 112, "overall scale grows ornaments")
    near(big.armHeight, 24)
    near(big.dividerMin, 1120)
    near(big.nameHeight, 128, "152 clamps to 128")
    local larger = compute(1920, 1080, { scale = 1, textSize = 1.5 }, "cinematic", 1080)
    near(larger.nameHeight, 114)
    near(larger.emblemSize, 56, "text size must not grow the emblem")
    near(larger.armGap, 10)
    local floor = compute(1366, 768, { scale = 0.5, textSize = 0.7 }, "cinematic", 768)
    near(floor.nameHeight, 24, "never below 24")
    near(floor.welcomeHeight, 14)
    near(floor.territoryHeight, 12)
    near(floor.dangerHeight, 12)
    -- shadows never thinner than one physical pixel (UIParent 108 high on a 54 px screen: 2 units per pixel)
    local dense = compute(192, 108, { scale = 1, textSize = 1 }, "cinematic", 54)
    near(dense.nameShadow, 2)
    near(dense.lineShadow, 2)
    -- nil or zero physical size must not divide by zero
    near(compute(1920, 1080, {}, "cinematic", nil).pixel, 1)
    near(compute(1920, 1080, {}, "cinematic", 0).pixel, 1)
    near(compute(1920, 1080, {}, "cinematic").nameHeight, 76, "missing settings mean 1.0")
  end)

  test("Announcer.ComputeMetrics: minimal and subzone variants (DESIGN 5.2, 5.3)", function()
    local compute = timelineWorld.ns.Announcer.ComputeMetrics
    local settings = { scale = 1, textSize = 1 }
    local minimal = compute(1920, 1080, settings, "minimal", 1080)
    near(minimal.nameHeight, 44)
    near(minimal.territoryHeight, 24)
    near(minimal.welcomeHeight, 0, "no Welcome to")
    near(minimal.levelHeight, 0)
    near(minimal.dangerHeight, 0)
    near(minimal.maxW, 960, "min(0.50 W, 0.90 H)")
    near(minimal.dividerFactor, 0.9)
    near(minimal.dividerMin, 240)
    near(minimal.dividerMax, 560)
    near(minimal.ornamentW, 48)
    near(minimal.ornamentH, 12)
    near(minimal.emblemSize, 0)
    near(minimal.firstGap, 8)
    local subzone = compute(1920, 1080, settings, "cinematic-subzone", 1080)
    near(subzone.nameHeight, 50)
    near(subzone.maxW, 960)
    near(subzone.dividerMin, 300)
    near(subzone.dividerMax, 700)
    near(subzone.ornamentW, 64)
    near(subzone.ornamentH, 16)
    near(subzone.territoryHeight, 0)
    local quiet = compute(1920, 1080, settings, "minimal-subzone", 1080)
    near(quiet.nameHeight, 36)
    eq(quiet.ornamentW, nil, "minimal subzone has no ornament")
    near(compute(1920, 1080, settings, "no such variant", 1080).nameHeight, 76, "unknown variants use cinematic")
  end)

  test("Announcer.FitName: shrink to the 0.60 floor, then wrap, never truncate", function()
    local fit = timelineWorld.ns.Announcer.FitName
    local height, wrap = fit(800, 1000, 76)
    near(height, 76); eq(wrap, false, "fits as is")
    height, wrap = fit(1000, 1000, 76)
    near(height, 76); eq(wrap, false, "exactly maxW fits")
    height, wrap = fit(1500, 1000, 76)
    near(height, 76 * 1000 / 1500, "shrunk in proportion"); eq(wrap, false)
    height, wrap = fit(1666, 1000, 76)
    near(height, 76 * 1000 / 1666); eq(wrap, false, "just above the floor still shrinks")
    height, wrap = fit(2000, 1000, 76)
    near(height, 76 * 0.6, "held at the floor"); eq(wrap, true, "then wraps")
    height, wrap = fit(10000, 1000, 76)
    near(height, 76 * 0.6, "a very long name stays at the floor"); eq(wrap, true)
    height, wrap = fit(5000, 1000, 30, 24)
    near(height, 24, "the accessibility minimum beats the 0.60 floor"); eq(wrap, true)
    height, wrap = fit(0 / 0, 1000, 76)
    near(height, 76); eq(wrap, false, "an unusable measurement changes nothing")
    for width = 100, 6000, 137 do
      local fitted, wraps = fit(width, 1000, 76)
      truthy(fitted >= 76 * 0.6 - 1e-9 and fitted <= 76 + 1e-9, "height within [0.6, 1] x nominal")
      truthy(wraps == (width * 0.6 > 1000), "wrap exactly when the floor is still too wide")
      if not wraps then truthy(width * fitted / 76 <= 1000 + 1e-6, "never overflows when not wrapping") end
    end
  end)

  test("Announcer.ChooseFont: Latin locales use our faces, others and odd glyphs use the client font", function()
    local choose = timelineWorld.ns.Announcer.ChooseFont
    local standard = "Fonts\\FRIZQT__.TTF"
    local env = timelineWorld.env
    env.STANDARD_TEXT_FONT = standard
    local path, custom = choose("enUS", "Tirisfal Glades", "name")
    eq(path, FONT_DIR .. "Cinzel-Bold.ttf"); eq(custom, true)
    eq((choose("enUS", "Welcome to", "welcome")), FONT_DIR .. "IMFeENit28P.ttf")
    eq((choose("enUS", "Level 1" .. EN_DASH .. "10", "line")), FONT_DIR .. "Cinzel-Regular.ttf")
    eq((choose("enUS", "Tirisfal Glades")), FONT_DIR .. "Cinzel-Bold.ttf", "role defaults to the zone name face")
    eq((choose("deDE", "B\195\182hmen \195\156nd \195\159tra\195\159e", "name")), FONT_DIR .. "Cinzel-Bold.ttf", "German umlauts are covered")
    eq((choose("frFR", "\197\146uvre \195\137lys\195\169e", "name")), FONT_DIR .. "Cinzel-Bold.ttf", "U+0152 and accents are covered")
    eq((choose("enUS", "Zul\226\128\153Gurub \226\128\147 \226\128\156Hall\226\128\157", "name")), FONT_DIR .. "Cinzel-Bold.ttf", "typographic quotes and dashes are covered")
    for _, locale in ipairs({ "ruRU", "koKR", "zhCN", "zhTW" }) do
      path, custom = choose(locale, "Elwynn Forest", "name")
      eq(path, standard, locale .. " uses STANDARD_TEXT_FONT"); eq(custom, false)
      eq((choose(locale, "Welcome to", "welcome")), standard)
      eq((choose(locale, "Level 5", "line")), standard)
    end
    path, custom = choose("enUS", "Zone \226\130\172", "name") -- U+20AC is outside the whitelist
    eq(path, standard, "a non-whitelisted code point switches that line"); eq(custom, false)
    eq((choose("enUS", "\208\173\208\187\209\140\208\178\208\184\208\189\208\189", "name")), standard, "Cyrillic zone name in a Latin locale")
    eq((choose("enUS", "\228\184\173\230\150\135", "name")), standard, "CJK")
    eq((choose("enUS", "Bad \255 byte", "name")), standard, "invalid UTF-8")
    eq((choose("enUS", "Truncated \226\128", "name")), standard, "truncated UTF-8 sequence")
    eq((choose("enUS", "Overlong \224\129\129", "name")), standard, "overlong encoding")
    eq((choose("enUS", "Tab\tin name", "name")), standard, "control characters")
    eq((choose("enUS", nil, "name")), standard, "no text")
    eq((choose("enUS", "Name", "bogus-role")), standard, "unknown role")
    eq((choose(nil, "Name", "name")), FONT_DIR .. "Cinzel-Bold.ttf", "no locale is treated as Latin")
    env.STANDARD_TEXT_FONT = nil
    eq((choose("ruRU", "x", "name")), "Fonts\\FRIZQT__.TTF", "a missing global still yields a usable path")
  end)

  test("Announcer.GetTheme: palette floats per territory (DESIGN 4)", function()
    local theme = timelineWorld.ns.Announcer.GetTheme
    eq(theme("alliance").primary, { 0.788, 0.867, 1.000 })
    eq(theme("alliance").secondary, { 0.612, 0.753, 0.961 })
    eq(theme("alliance").accent, { 0.902, 0.745, 0.333 })
    eq(theme("alliance").shadow, { 0.016, 0.039, 0.102 })
    eq(theme("horde").primary, { 0.941, 0.541, 0.471 })
    eq(theme("horde").accent, { 0.812, 0.541, 0.290 })
    eq(theme("contested").primary, { 1.000, 0.761, 0.278 })
    eq(theme("contested").shadow, { 0.102, 0.063, 0.016 })
    eq(theme("sanctuary").primary, { 0.957, 0.969, 0.980 })
    eq(theme("sanctuary").accent, { 0.847, 0.878, 0.914 })
    eq(theme("neutral").primary, { 0.706, 0.847, 0.627 })
    eq(theme("neutral").secondary, { 0.839, 0.776, 0.529 })
    eq(theme("ffa").primary, { 1.000, 0.290, 0.239 })
    eq(theme("ffa").accent, { 0.851, 0.220, 0.180 })
    truthy(theme("combat") == theme("ffa"), "combat zones use the ffa theme")
    truthy(theme("nonsense") == theme("neutral"), "unknown territory falls back to neutral")
    truthy(theme(nil) == theme("neutral"))
    eq(theme("alliance").emblem, "emblem-alliance.tga")
    eq(theme("horde").emblem, "emblem-horde.tga")
    eq(theme("sanctuary").emblem, "emblem-sanctuary.tga")
    eq(theme("neutral").emblem, "emblem-neutral.tga")
    eq(theme("contested").emblem, "emblem-contested.tga")
    eq(theme("ffa").emblem, "emblem-contested.tga", "ffa and combat share the contested emblem")
  end)

  -----------------------------------------------------------------------
  -- The frame
  -----------------------------------------------------------------------

  test("Show builds one non-interactive LOW frame with the four DESIGN lines", function()
    local w = setup()
    eq(#w.stub.frames, 0, "nothing is created at load")
    truthy(w.announcer.Show(payload()), "Show accepts the payload")
    eq(#w.stub.frames, 1, "one frame")
    local frame = announcementFrame(w)
    truthy(frame.parent == w.uiParent, "parented to UIParent")
    eq(frame.strata, "LOW")
    eq(lastCall(frame, "EnableMouse")[2], false, "EnableMouse(false)")
    eq(lastCall(frame, "EnableKeyboard"), nil, "no keyboard")
    eq(lastCall(frame, "SetScript"), nil)
    local scriptNames = {}
    for name in pairs(frame.scripts) do scriptNames[#scriptNames + 1] = name end
    eq(scriptNames, { "OnUpdate" }, "the animation driver is the only script")
    for _, child in ipairs(frame.children) do
      eq(next(child.scripts), nil, "no scripts on parts")
      eq(next(child.hooks), nil)
    end
    truthy(frame.shown, "shown")
    truthy(w.announcer.IsShowing())

    local found = inspect(w)
    truthy(found.texts["Welcome to"], "Welcome to")
    truthy(found.texts["Elwynn Forest"], "zone name")
    truthy(found.texts["Alliance Territory"], "territory line")
    truthy(found.texts["Level 1" .. EN_DASH .. "10"], "level range with an en dash")
    truthy(found.texts["Dangerous for your level"], "danger line")
    eq(#found.lines, 5, "exactly these five lines")
  end)

  test("Show: faces, flags, colours and shadows per line (DESIGN 3, 4)", function()
    local w = setup()
    w.announcer.Show(payload())
    local found = inspect(w)
    local name = found.texts["Elwynn Forest"]
    eq(name.font, { face = FONT_DIR .. "Cinzel-Bold.ttf", size = 76, flags = "OUTLINE" })
    eq(found.texts["Welcome to"].font, { face = FONT_DIR .. "IMFeENit28P.ttf", size = 34, flags = "OUTLINE" })
    eq(found.texts["Alliance Territory"].font, { face = FONT_DIR .. "Cinzel-Regular.ttf", size = 30, flags = "OUTLINE" })
    eq(found.texts["Level 1" .. EN_DASH .. "10"].font, { face = FONT_DIR .. "Cinzel-Regular.ttf", size = 26, flags = "OUTLINE" })
    eq(found.texts["Dangerous for your level"].font, { face = FONT_DIR .. "Cinzel-Regular.ttf", size = 24, flags = "OUTLINE" })
    eq(name.textColour, { 0.788, 0.867, 1.000, 1 })
    eq(found.texts["Welcome to"].textColour, { 0.612, 0.753, 0.961, 1 })
    eq(found.texts["Alliance Territory"].textColour, { 0.612, 0.753, 0.961, 1 })
    eq(found.texts["Level 1" .. EN_DASH .. "10"].textColour, { 0.612, 0.753, 0.961, 1 })
    eq(found.texts["Dangerous for your level"].textColour, { 1.000, 0.604, 0.235, 1 }, "danger orange, not the theme")
    eq(lastCall(name, "SetShadowColor"), { "SetShadowColor", 0.016, 0.039, 0.102, 0.85 })
    eq(lastCall(name, "SetShadowOffset"), { "SetShadowOffset", 2.5, -2.5 })
    eq(lastCall(found.texts["Welcome to"], "SetShadowOffset"), { "SetShadowOffset", 1.5, -1.5 })
    eq(lastCall(found.texts["Alliance Territory"], "SetShadowColor"), { "SetShadowColor", 0.016, 0.039, 0.102, 0.85 })
    for _, line in ipairs(found.lines) do
      eq(lastCall(line, "SetJustifyH")[2], "CENTER")
      eq(line.font.flags, "OUTLINE")
    end
  end)

  test("Show: shadow offset never thinner than one physical pixel", function()
    local w = setup({ width = 192, height = 108, physicalH = 54 })
    w.announcer.Show(payload())
    local name = inspect(w).texts["Elwynn Forest"]
    eq(lastCall(name, "SetShadowOffset"), { "SetShadowOffset", 2, -2 }, "2.5 ru = 0.25 units, floored to a 2-unit pixel")
    local fallback = setup({ width = 1920, height = 1080 })
    fallback.stub.screen = { 0, 0 }
    fallback.announcer.Show(payload())
    eq(lastCall(inspect(fallback).texts["Elwynn Forest"], "SetShadowOffset"), { "SetShadowOffset", 2.5, -2.5 }, "a zero physical size falls back to ru")
    local missing = setup()
    missing.env.GetPhysicalScreenSize = nil
    missing.announcer.Show(payload())
    eq(lastCall(inspect(missing).texts["Elwynn Forest"], "SetShadowOffset"), { "SetShadowOffset", 2.5, -2.5 }, "no GetPhysicalScreenSize")
  end)

  test("Show: stack order and spacing follow DESIGN 5.1 numerically", function()
    local w = setup()
    w.announcer.Show(payload())
    drive(w, 2.0)
    local found = inspect(w)
    local nameBox = 76 * LINE_HEIGHT
    local function y(text) return lastPoint(found.texts[text])[5] end
    local expectedWelcome = nameBox / 2 - 0.10 * nameBox + 34 * LINE_HEIGHT / 2
    near(y("Elwynn Forest"), 0, "the zone name is the anchor")
    near(y("Welcome to"), expectedWelcome, "Welcome to sits 0.10 name heights inside the name top")
    local slotCentre = -nameBox / 2 - RULE_GAP * nameBox - 28
    local centre = found.texture("emblem-alliance.tga", isMainLayer)
    near(lastPoint(centre)[5], slotCentre, "emblem slot 0.02 name heights below the name")
    near(centre.width, 56); near(centre.height, 56)
    local territoryY = slotCentre - 28 - 10 - 30 * LINE_HEIGHT / 2
    near(y("Alliance Territory"), territoryY, "territory 10 ru below the slot")
    local levelY = territoryY - 30 * LINE_HEIGHT / 2 - 4 - 26 * LINE_HEIGHT / 2
    near(y("Level 1" .. EN_DASH .. "10"), levelY, "level 4 ru below territory")
    local rowHeight = 24 * LINE_HEIGHT
    local dangerY = levelY - 26 * LINE_HEIGHT / 2 - 8 - rowHeight / 2
    near(y("Dangerous for your level"), dangerY, "danger 8 ru below the last line")
    truthy(y("Welcome to") > y("Elwynn Forest") and y("Elwynn Forest") > lastPoint(centre)[5]
      and lastPoint(centre)[5] > y("Alliance Territory") and y("Alliance Territory") > y("Level 1" .. EN_DASH .. "10")
      and y("Level 1" .. EN_DASH .. "10") > y("Dangerous for your level"), "top to bottom order")

    -- the glyph sits left of the text with an 8 ru gap and the whole row is centred
    local text = found.texts["Dangerous for your level"]
    local textWidth = #text.text * 24 * CHAR_WIDTH
    local rowWidth = 22 + 8 + textWidth
    local glyph = found.texture("danger-mark.tga", isMainLayer)
    near(lastPoint(glyph)[4], -rowWidth / 2 + 11, "glyph at the left of the row")
    near(lastPoint(text)[4], -rowWidth / 2 + 30 + textWidth / 2, "text after the 8 ru gap")
    near(glyph.width, 22)
  end)

  test("Show: divider length rule, arm geometry and shadow clones (DESIGN 4, 5.1)", function()
    local w = setup()
    w.announcer.Show(payload())
    drive(w, 2.0)
    local found = inspect(w)
    local nameWidth = #"Elwynn Forest" * 76 * CHAR_WIDTH
    local length = math.max(560, math.min(1100, nameWidth * 1.10))
    local armWidth = (length - 56 - 20) / 2
    local right = armTextures(found, "LEFT", isMainLayer)
    local left = armTextures(found, "RIGHT", isMainLayer)
    near(right.width, armWidth, "right arm width")
    near(left.width, armWidth, "left arm width")
    near(right.height, armWidth / 32, "the arm keeps the texture's 32:1 aspect")
    near(lastPoint(right)[4], 38, "starts 10 ru from the 56 ru emblem")
    near(lastPoint(left)[4], -38)
    eq(lastCall(right, "SetTexCoord"), { "SetTexCoord", 0, 1, 0, 1 })
    eq(lastCall(left, "SetTexCoord"), { "SetTexCoord", 1, 0, 0, 1 }, "the left arm is the mirrored texture")
    eq(lastCall(right, "SetVertexColor"), { "SetVertexColor", 0.902, 0.745, 0.333, 1 }, "accent tint")
    local rightShadow = armTextures(found, "LEFT", isShadowLayer)
    eq(lastCall(rightShadow, "SetVertexColor"), { "SetVertexColor", 0, 0, 0, 0.6 }, "black 0.6 clone")
    near(lastPoint(rightShadow)[4], 38 + 1.5, "offset (1.5, -1.5)")
    near(lastPoint(rightShadow)[5], lastPoint(right)[5] - 1.5)
    near(rightShadow.width, armWidth)
    local emblem = found.texture("emblem-alliance.tga", isMainLayer)
    eq(lastCall(emblem, "SetVertexColor"), { "SetVertexColor", 0.902, 0.745, 0.333, 1 })
    eq(lastCall(found.texture("emblem-alliance.tga", isShadowLayer), "SetVertexColor"), { "SetVertexColor", 0, 0, 0, 0.6 })
    local glyph = found.texture("danger-mark.tga", isMainLayer)
    eq(lastCall(glyph, "SetVertexColor"), { "SetVertexColor", 1.000, 0.604, 0.235, 1 }, "glyph tinted #FF9A3C")
    eq(lastCall(found.texture("danger-mark.tga", isShadowLayer), "SetVertexColor"), { "SetVertexColor", 0.420, 0.071, 0.047, 1 }, "dark red clone")

    local long = setup()
    long.announcer.Show(payload({ zone = "Wolf" }))
    drive(long, 2.0)
    local clamped = armTextures(inspect(long), "LEFT", isMainLayer)
    near(clamped.width, (560 - 56 - 20) / 2, "short names keep the 560 ru minimum divider")
  end)

  test("Show: arms are drawn outward by cropping, not stretching (DESIGN 7.1)", function()
    local w = setup()
    w.announcer.Show(payload())
    local found = inspect(w)
    local right = armTextures(found, "LEFT", isMainLayer)
    local left = armTextures(found, "RIGHT", isMainLayer)
    near(right.alpha, 0, "arms start invisible")
    drive(w, 0.7)
    local progress = lastCall(right, "SetTexCoord")[3]
    truthy(progress > 0 and progress < 1, "partly drawn at 0.7 s: " .. progress)
    near(lastCall(left, "SetTexCoord")[2], progress, "left crop mirrors right")
    near(lastCall(left, "SetTexCoord")[3], 0)
    local fullWidth = (math.max(560, #"Elwynn Forest" * 76 * CHAR_WIDTH * 1.10) - 56 - 20) / 2
    near(right.width, progress * fullWidth, "width follows the crop so beads are not stretched")
    drive(w, 5.0)
    drive(w, 4.42 - 0.7 + 0.42 - 5.0 + 5.0, 0.01)
    local retracting = lastCall(right, "SetTexCoord")[3]
    truthy(retracting < 1, "arms retract during the fade-out")
  end)

  test("Show: every territory picks its theme, emblem and divider tint", function()
    local cases = {
      { "alliance", "emblem-alliance.tga", { 0.788, 0.867, 1.000 } },
      { "horde", "emblem-horde.tga", { 0.941, 0.541, 0.471 } },
      { "contested", "emblem-contested.tga", { 1.000, 0.761, 0.278 } },
      { "sanctuary", "emblem-sanctuary.tga", { 0.957, 0.969, 0.980 } },
      { "neutral", "emblem-neutral.tga", { 0.706, 0.847, 0.627 } },
      { "ffa", "emblem-contested.tga", { 1.000, 0.290, 0.239 } },
      { "combat", "emblem-contested.tga", { 1.000, 0.290, 0.239 } },
      { "something-new", "emblem-neutral.tga", { 0.706, 0.847, 0.627 } },
    }
    for _, case in ipairs(cases) do
      local w = setup()
      w.announcer.Show(payload({ territory = case[1] }))
      local found = inspect(w)
      truthy(found.texture(case[2], isMainLayer), case[1] .. " uses " .. case[2])
      local name = found.texts["Elwynn Forest"]
      eq({ name.textColour[1], name.textColour[2], name.textColour[3] }, case[3], case[1] .. " primary colour")
      local danger = found.texts["Dangerous for your level"]
      eq(danger.textColour, { 1.000, 0.604, 0.235, 1 }, case[1] .. ": danger keeps its own orange")
    end
  end)

  test("Show: missing data omits the line and closes the stack, no placeholders", function()
    local w = setup()
    w.announcer.Show(payload({ territory = "neutral", territoryLabel = NONE, minLevel = NONE, maxLevel = NONE, danger = false }))
    local found = inspect(w)
    eq(#found.lines, 2, "only Welcome to and the name")
    truthy(found.texts["Welcome to"] and found.texts["Elwynn Forest"])
    truthy(found.texture("emblem-neutral.tga", isMainLayer), "the divider still shows")
    for _, line in ipairs(found.lines) do
      truthy(line.text ~= "" and line.text ~= "?" and not line.text:find("Neutral"), "no placeholder text")
    end

    -- level present, territory missing: the level takes the territory's place under the slot
    local gap = setup()
    gap.announcer.Show(payload({ territoryLabel = NONE, danger = false }))
    drive(gap, 2.0)
    local lines = inspect(gap)
    local slotBottom = -76 * LINE_HEIGHT / 2 - RULE_GAP * 76 * LINE_HEIGHT - 56
    near(lastPoint(lines.texts["Level 1" .. EN_DASH .. "10"])[5], slotBottom - 10 - 26 * LINE_HEIGHT / 2, "level closes up to the 10 ru gap")

    -- a danger line with nothing but the slot above it
    local dangerOnly = setup()
    dangerOnly.announcer.Show(payload({ territoryLabel = NONE, minLevel = NONE, maxLevel = NONE }))
    drive(dangerOnly, 2.0)
    near(lastPoint(inspect(dangerOnly).texts["Dangerous for your level"])[5], slotBottom - 10 - 24 * LINE_HEIGHT / 2, "danger closes up too")

    local bad = setup()
    for _, levels in ipairs({ { 0, 0 }, { 10, 1 }, { -3, 5 }, { 1.5, 4 }, { "1", "5" }, { 5, NONE } }) do
      bad.announcer.Hide(true)
      bad.announcer.Show(payload({ minLevel = levels[1], maxLevel = levels[2], danger = false }))
      for _, line in ipairs(inspect(bad).lines) do
        truthy(not line.text:find("Level"), "invalid levels produce no level line: " .. tostring(levels[1]) .. "," .. tostring(levels[2]))
      end
    end
    bad.announcer.Hide(true)
    bad.announcer.Show(payload({ minLevel = 12, maxLevel = 12, danger = false }))
    truthy(inspect(bad).texts["Level 12"], "one value shows a single level")

    local empty = setup()
    empty.announcer.Show(payload({ territoryLabel = "", danger = NONE }))
    eq(inspect(empty).texts[""], nil, "an empty label is not a line")
    eq(#inspect(empty).lines, 3, "Welcome to, name and level")
  end)

  test("Show: settings switch lines and decoration off (showTerritory/Levels/Danger/Decor/Emblem)", function()
    local w = setup()
    local function lineCount() return #inspect(w).lines end
    w.ns.Set("showTerritory", false)
    w.announcer.Show(payload())
    eq(inspect(w).texts["Alliance Territory"], nil, "showTerritory off")
    w.announcer.Hide(true)
    w.ns.Set("showTerritory", true); w.ns.Set("showLevels", false)
    w.announcer.Show(payload())
    eq(inspect(w).texts["Level 1" .. EN_DASH .. "10"], nil, "showLevels off")
    w.announcer.Hide(true)
    w.ns.Set("showLevels", true); w.ns.Set("showDanger", false)
    w.announcer.Show(payload())
    eq(inspect(w).texts["Dangerous for your level"], nil, "showDanger off")
    eq(inspect(w).texture("danger-mark.tga", isMainLayer), nil, "and no glyph")
    w.announcer.Hide(true)
    w.ns.Set("showDanger", true); w.ns.Set("showEmblem", false)
    w.announcer.Show(payload())
    local found = inspect(w)
    local ornament = found.texture("divider-centre.tga", isMainLayer)
    truthy(ornament, "showEmblem off shows the centre ornament")
    near(ornament.width, 96); near(ornament.height, 24)
    eq(found.texture("emblem-alliance.tga", isMainLayer), nil)
    drive(w, 2.0)
    near(lastPoint(inspect(w).texts["Alliance Territory"])[5], -76 * LINE_HEIGHT / 2 - RULE_GAP * 76 * LINE_HEIGHT - 24 - 10 - 30 * LINE_HEIGHT / 2, "slot is 24 ru tall without the emblem")
    local arm = armTextures(inspect(w), "LEFT", isMainLayer)
    near(lastPoint(arm)[4], 48 + 10, "arms start 10 ru from the 96 ru ornament")
    w.announcer.Hide(true)
    w.ns.Set("showEmblem", true); w.ns.Set("showDecor", false)
    w.announcer.Show(payload())
    drive(w, 2.0)
    found = inspect(w)
    eq(#found.textures, 2, "only the danger glyph and its clone remain")
    eq(found.texture("divider-arm.tga", function() return true end), nil, "no divider")
    near(lastPoint(found.texts["Alliance Territory"])[5], -76 * LINE_HEIGHT / 2 - 0.12 * 76 * LINE_HEIGHT - 30 * LINE_HEIGHT / 2, "lines hang from the name bottom at 0.12 name heights")
    eq(lineCount(), 5)
  end)

  test("Show: minimal and subzone variants (DESIGN 5.2, 5.3)", function()
    local w = setup()
    w.announcer.Show(payload({ mode = "minimal" }))
    local found = inspect(w)
    eq(#found.lines, 2, "name and territory only")
    eq(found.texts["Elwynn Forest"].font.size, 44)
    eq(found.texts["Alliance Territory"].font.size, 24)
    eq(found.texts["Alliance Territory"].font.face, FONT_DIR .. "Cinzel-Regular.ttf")
    eq(found.texts["Welcome to"], nil)
    eq(found.texture("danger-mark.tga", isMainLayer), nil)
    local rule = found.texture("divider-centre.tga", isMainLayer)
    near(rule.width, 48); near(rule.height, 12)
    eq(found.texture("emblem-alliance.tga", isMainLayer), nil, "no emblem in minimal")
    drive(w, 1.0)
    local nameBox = 44 * LINE_HEIGHT
    near(lastPoint(inspect(w).texts["Alliance Territory"])[5], -nameBox / 2 - RULE_GAP * nameBox - 12 - 8 - 24 * LINE_HEIGHT / 2, "territory 8 ru below the rule")
    near(lastPoint(armTextures(inspect(w), "LEFT", isMainLayer))[4], 24 + 10)
    local minimalArm = armTextures(inspect(w), "LEFT", isMainLayer)
    local nameWidth = #"Elwynn Forest" * 44 * CHAR_WIDTH
    near(minimalArm.width, (math.max(240, math.min(560, nameWidth * 0.9)) - 48 - 20) / 2)
    eq(lastCall(minimalArm, "SetTexCoord"), { "SetTexCoord", 0, 1, 0, 1 }, "the rule is shown whole, not drawn out")

    w.ns.Set("showDecor", false)
    w.announcer.Show(payload({ mode = "minimal" }))
    drive(w, 1.0)
    near(lastPoint(inspect(w).texts["Alliance Territory"])[5], -nameBox / 2 - 8 - 24 * LINE_HEIGHT / 2, "no rule: 8 ru below the name")
    w.ns.Set("showDecor", true)

    local sub = setup()
    sub.announcer.Show(payload({ kind = "subzone", subzone = "Goldshire" }))
    local cinematicSub = inspect(sub)
    eq(#cinematicSub.lines, 1, "a subzone has only its name")
    eq(cinematicSub.texts["Goldshire"].font.size, 50)
    local ornament = cinematicSub.texture("divider-centre.tga", isMainLayer)
    near(ornament.width, 64); near(ornament.height, 16)
    eq(cinematicSub.texture("divider-arm.tga", function() return true end) ~= nil, true)
    eq(sub.stub.frames[1].shown, true)
    sub.announcer.Hide(true)
    sub.announcer.Show(payload({ kind = "subzone", subzone = "Goldshire", mode = "minimal" }))
    local minimalSub = inspect(sub)
    eq(minimalSub.texts["Goldshire"].font.size, 36)
    eq(#minimalSub.textures, 0, "minimal subzone has no ornament")
    near(lastCall(minimalSub.texts["Goldshire"], "SetShadowOffset")[2], 2.5)
  end)

  test("Show: a wrapped name is measured with GetWrappedWidth, an unwrapped one is not (A11)", function()
    local w = setup()
    local huge = string.rep("Alterac", 7)
    local function arm()
      local found = inspect(w)
      return found.texture("divider-arm.tga", isMainLayer).width
    end
    local function showHuge(wrappedWidth)
      w.world.wrappedWidth = wrappedWidth
      w.announcer.Hide(true)
      w.announcer.Show(payload({ zone = huge }))
      drive(w, 2.0)
      return arm()
    end
    local full = showHuge(nil)
    truthy(w.world.wrappedCalls and w.world.wrappedCalls > 0, "wrapped branch asks GetWrappedWidth")
    truthy(showHuge(1190.4 * 0.4) < full, "a narrower wrapped line gives a shorter divider")
    near(showHuge(false), full, "no usable wrapped width falls back to GetStringWidth")
    w.world.wrappedWidth, w.world.wrappedCalls = nil, 0
    w.announcer.Hide(true)
    w.announcer.Show(payload({ zone = "Elwynn Forest" }))
    eq(w.world.wrappedCalls, 0, "an unwrapped name never asks")
  end)

  test("Show: art and fonts come from the folder the add-on loaded from (A9)", function()
    local w = setup({ addon = "Zoner-main" })
    w.announcer.Show(payload())
    local media = "Interface\\AddOns\\Zoner-main\\Media\\"
    local found, textures = inspect(w), 0
    for _, child in ipairs(announcementFrame(w).children) do
      if child.kind == "texture" and child.texture then
        textures = textures + 1
        eq(child.texture:sub(1, #media), media, "texture path")
      end
    end
    truthy(textures > 0, "textures were drawn")
    local name = found.texts["Elwynn Forest"]
    eq(name.font.face, "Interface\\AddOns\\Zoner-main\\Fonts\\Cinzel-Bold.ttf")
  end)

  test("Show: long names shrink to the 0.60 floor, then wrap, and are never truncated", function()
    local w = setup()
    local thirty = string.rep("Wolf", 7) .. "Pa" -- 30 bytes: 1368 wide at 76, maxW 1190.4
    w.announcer.Show(payload({ zone = thirty }))
    local name = inspect(w).texts[thirty]
    near(name.font.size, 76 * 1190.4 / (30 * 76 * CHAR_WIDTH), "shrunk to fit")
    truthy(not name.wordWrap, "one line")
    truthy(#name.text == 30, "text untouched")

    local huge = string.rep("Alterac", 7) -- 49 bytes
    w.announcer.Hide(true)
    w.announcer.Show(payload({ zone = huge }))
    name = inspect(w).texts[huge]
    near(name.font.size, 76 * 0.6, "held at 0.60 of nominal")
    eq(name.wordWrap, true, "wrapped")
    near(name.width, 1190.4, "wrapped at maxW")
    near(name.spacing, -0.05 * 76 * 0.6, "line spacing 0.95")
    eq(name.text, huge, "never truncated")
    drive(w, 2.0)
    local found = inspect(w)
    local boxHeight = name:GetStringHeight()
    truthy(boxHeight > 76 * 0.6 * LINE_HEIGHT * 1.5, "two lines tall")
    -- the divider hangs below the taller box
    near(lastPoint(found.texture("emblem-alliance.tga", isMainLayer))[5], -boxHeight / 2 - RULE_GAP * boxHeight - 28)

    w.announcer.Hide(true)
    w.announcer.Show(payload({ zone = "Elwynn Forest" }))
    name = inspect(w).texts["Elwynn Forest"]
    near(name.font.size, 76, "a normal name goes back to full size")
    truthy(not name.wordWrap and name.width == 0, "and to one unbounded line")
    near(name.spacing, 0)

    local minimal = setup()
    minimal.announcer.Show(payload({ mode = "minimal", zone = string.rep("Dun Morogh ", 6) }))
    name = inspect(minimal).texts[string.rep("Dun Morogh ", 6)]
    near(name.font.size, 44 * 0.6, "the minimal name uses the same rule")
    near(name.width, 960, "with its own maxW")
  end)

  test("Show: SetFont refusing a face falls back to STANDARD_TEXT_FONT with the same size and flags", function()
    local w = setup()
    w.env.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    w.world.rejectFonts[FONT_DIR .. "Cinzel-Bold.ttf"] = true
    w.announcer.Show(payload())
    local found = inspect(w)
    eq(found.texts["Elwynn Forest"].font, { face = "Fonts\\FRIZQT__.TTF", size = 76, flags = "OUTLINE" })
    eq(found.texts["Welcome to"].font.face, FONT_DIR .. "IMFeENit28P.ttf", "other faces are unaffected")

    local localised = setup({ locale = "ruRU" })
    localised.env.STANDARD_TEXT_FONT = "Fonts\\FRIZQT___CYR.TTF"
    localised.announcer.Show(payload({ zone = "\208\173\208\187\209\140\208\178\208\184\208\189\208\189" }))
    for _, line in ipairs(inspect(localised).lines) do
      eq(line.font.face, "Fonts\\FRIZQT___CYR.TTF", "ruRU: every line uses the client font")
      eq(line.font.flags, "OUTLINE")
    end
    eq(inspect(localised).texts["Welcome to"].font.size, 34, "same sizes and layout")

    local mixed = setup()
    mixed.env.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    mixed.announcer.Show(payload({ zone = "Zone \226\130\172" }))
    local lines = inspect(mixed)
    eq(lines.texts["Zone \226\130\172"].font.face, "Fonts\\FRIZQT__.TTF", "only the odd line falls back")
    eq(lines.texts["Welcome to"].font.face, FONT_DIR .. "IMFeENit28P.ttf")
    eq(lines.texts["Alliance Territory"].font.face, FONT_DIR .. "Cinzel-Regular.ttf")
  end)

  test("Show: position, opacity and scale come from the settings", function()
    local w = setup()
    w.ns.Set("posX", 10); w.ns.Set("posY", -5); w.ns.Set("opacity", 0.5)
    w.announcer.Show(payload())
    local frame = announcementFrame(w)
    expectAnchor(w, frame, 192, -54)
    near(frame.alpha, 0.5, "frame alpha = opacity x animation alpha (t = 0 uses 1)")
    drive(w, 1.5)
    near(frame.alpha, 0.5)
    w.announcer.Hide(true)
    w.ns.Set("scale", 0.5); w.ns.Set("textSize", 1.5)
    w.announcer.Show(payload())
    local found = inspect(w)
    near(found.texts["Elwynn Forest"].font.size, 76 * 0.5 * 1.5)
    near(found.texture("emblem-alliance.tga", isMainLayer).width, 28, "emblem follows scale only")
  end)

  test("Show: layout is proportional at 1440p and at UI scale 0.64", function()
    local reference = setup()
    reference.announcer.Show(payload())
    drive(reference, 2.0)
    local base = inspect(reference)
    for _, case in ipairs({ { 2560, 1440, 1440 }, { 3000, 1687.5, 1080 } }) do
      local ru = case[2] / 1080
      local w = setup({ width = case[1], height = case[2], physicalH = case[3] })
      w.announcer.Show(payload())
      drive(w, 2.0)
      local found = inspect(w)
      for _, text in ipairs({ "Welcome to", "Elwynn Forest", "Alliance Territory", "Level 1" .. EN_DASH .. "10", "Dangerous for your level" }) do
        near(found.texts[text].font.size, base.texts[text].font.size * ru, text .. " size at ru " .. ru)
        near(lastPoint(found.texts[text])[5], lastPoint(base.texts[text])[5] * ru, text .. " y at ru " .. ru, 1e-6)
      end
      near(found.texture("emblem-alliance.tga", isMainLayer).width, 56 * ru)
      near(armTextures(found, "LEFT", isMainLayer).width, armTextures(base, "LEFT", isMainLayer).width * ru, "arm width", 1e-6)
    end
  end)

  -----------------------------------------------------------------------
  -- Driver and interruptions (DESIGN 7.3)
  -----------------------------------------------------------------------

  test("Driver: one OnUpdate, removed when the timeline ends", function()
    local w = setup()
    w.announcer.Show(payload())
    local frame = announcementFrame(w)
    truthy(frame.scripts.OnUpdate, "installed by Show")
    drive(w, 0.92, 0.01)
    near(inspect(w).texts["Elwynn Forest"].alpha, 1, "name fully visible at 0.92 s")
    near(inspect(w).texts["Welcome to"].alpha, 1)
    drive(w, 4.0, 0.05)
    truthy(frame.scripts.OnUpdate, "still running during the fade-out")
    near(frame.alpha, 1, "the frame alpha stays opacity x 1; parts carry the animation")
    drive(w, 5.0, 0.05)
    eq(frame.scripts.OnUpdate, nil, "removed after the fade-out")
    eq(frame.shown, false, "hidden")
    eq(w.announcer.IsShowing(), false)
    eq(#w.stub.frames, 1)
    w.announcer.Show(payload({ zone = "Duskwood" }))
    truthy(frame.scripts.OnUpdate and frame.shown, "the same frame is reused")
    eq(#w.stub.frames, 1)
  end)

  test("Driver: total run time is 5.62 s at the defaults, 3.34 s in minimal", function()
    local function runTime(mode, kind)
      local w = setup()
      w.announcer.Show(payload({ mode = mode, kind = kind }))
      local frame = announcementFrame(w)
      local elapsed = 0
      while frame.scripts.OnUpdate and elapsed < 20 do
        frame.scripts.OnUpdate(frame, 0.01)
        elapsed = elapsed + 0.01
      end
      return elapsed
    end
    near(runTime("cinematic", "zone"), 5.62, "cinematic zone", 0.02)
    near(runTime("minimal", "zone"), 3.34, "minimal zone", 0.02)
    near(runTime("cinematic", "subzone"), 5.62 * 0.75, "cinematic subzone", 0.02)
  end)

  test("Driver: a long frame cannot skip the fade-in", function()
    local w = setup()
    w.announcer.Show(payload())
    local frame = announcementFrame(w)
    frame.scripts.OnUpdate(frame, 30)
    truthy(frame.scripts.OnUpdate, "30 s in one frame does not end the show")
    truthy(inspect(w).texts["Elwynn Forest"].alpha < 1, "the fade-in still plays")
  end)

  test("Hide(true) is immediate; Hide(false) fades over 0.15 s", function()
    local w = setup()
    w.announcer.Hide(true)
    w.announcer.Hide(false)
    eq(#w.stub.frames, 0, "hiding before the first Show builds nothing")
    w.announcer.Show(payload())
    local frame = announcementFrame(w)
    drive(w, 1.5)
    w.announcer.Hide(true)
    eq(frame.scripts.OnUpdate, nil, "OnUpdate removed at once")
    eq(frame.shown, false)
    eq(w.announcer.IsShowing(), false)
    w.announcer.Show(payload())
    drive(w, 1.5)
    w.announcer.Hide(false)
    truthy(frame.scripts.OnUpdate and frame.shown, "fading, not gone")
    truthy(w.announcer.IsShowing())
    frame.scripts.OnUpdate(frame, 0.075)
    near(frame.alpha, 0.5, "half way through 0.15 s (inOutSine)")
    frame.scripts.OnUpdate(frame, 0.075)
    eq(frame.scripts.OnUpdate, nil, "removed when the fade ends")
    eq(frame.shown, false)
    eq(w.announcer.IsShowing(), false)
  end)

  test("A new Show dips the old one over 0.25 s and then plays; the last payload wins", function()
    local w = setup()
    w.announcer.Show(payload({ zone = "Elwynn Forest" }))
    local frame = announcementFrame(w)
    drive(w, 1.5)
    w.announcer.Show(payload({ zone = "Duskwood", territory = "horde", territoryLabel = "Horde Territory" }))
    w.announcer.Show(payload({ zone = "Westfall" }))
    w.announcer.Show(payload({ zone = "Redridge Mountains", territory = "contested", territoryLabel = "Contested Territory" }))
    eq(#w.stub.frames, 1, "no second frame")
    truthy(inspect(w).texts["Elwynn Forest"], "the old text stays during the dip: no stacked cross-fade")
    local nameObject = inspect(w).texts["Elwynn Forest"]
    eq(inspect(w).texts["Redridge Mountains"], nil)
    drive(w, 0.125, 0.025)
    near(frame.alpha, 0.5, "half way down the dip")
    truthy(inspect(w).texts["Elwynn Forest"] == nameObject)
    frame.scripts.OnUpdate(frame, 0.1)
    frame.scripts.OnUpdate(frame, 0.03)
    local found = inspect(w)
    truthy(found.texts["Redridge Mountains"], "the last payload plays")
    truthy(found.texts["Redridge Mountains"] == nameObject, "the same FontString objects are reused")
    eq(found.texts["Duskwood"], nil, "intermediate payloads never show")
    eq(found.texts["Westfall"], nil)
    near(found.texts["Redridge Mountains"].alpha, 0, "the new timeline restarts at t = 0")
    near(frame.alpha, 1)
    eq(inspect(w).texts["Contested Territory"].textColour[1], 0.949, "with its own theme")
    drive(w, 0.92, 0.01)
    near(inspect(w).texts["Redridge Mountains"].alpha, 1, "full 0.92 s after the restart")
  end)

  test("Hide cancels a pending replacement; Show during a hide-fade replays after it", function()
    local w = setup()
    w.announcer.Show(payload())
    local frame = announcementFrame(w)
    drive(w, 1.0)
    w.announcer.Show(payload({ zone = "Duskwood" }))
    w.announcer.Hide(false)
    drive(w, 0.15, 0.025)
    eq(frame.scripts.OnUpdate, nil, "Hide(false) dropped the pending payload and finished")
    eq(inspect(w).texts["Duskwood"], nil)

    w.announcer.Show(payload())
    drive(w, 1.0)
    w.announcer.Hide(false)
    w.announcer.Show(payload({ zone = "Duskwood" }))
    drive(w, 0.15, 0.025)
    truthy(inspect(w).texts["Duskwood"], "a Show during the fade replaces once it ends")
    w.announcer.Show(payload({ zone = "Ashenvale" }))
    w.announcer.Hide(true)
    eq(frame.scripts.OnUpdate, nil)
    w.announcer.Show(payload({ zone = "Barrens" }))
    eq(inspect(w).texts["Ashenvale"], nil, "Hide(true) cleared the pending payload")
    truthy(inspect(w).texts["Barrens"])
  end)

  test("Repeated Show never allocates frames, fontstrings or textures", function()
    local w = setup()
    w.announcer.Show(payload())
    local frame = announcementFrame(w)
    local children = #frame.children
    for index = 1, 30 do
      w.announcer.Show(payload({ zone = "Zone " .. index, mode = (index % 3 == 0) and "minimal" or "cinematic", kind = (index % 4 == 0) and "subzone" or "zone", subzone = "Sub " .. index }))
      drive(w, 0.3)
    end
    for index = 1, 10 do
      w.announcer.Hide(true)
      w.announcer.Show(payload({ territory = ({ "alliance", "horde", "ffa", "sanctuary", "contested" })[index % 5 + 1] }))
      drive(w, 6.0)
      w.announcer.Relayout()
    end
    eq(#w.stub.frames, 1, "one frame for ever")
    eq(#frame.children, children, "and the same number of parts")
    eq(w.announcer.Show(nil), false)
    eq(w.announcer.Show({}), false)
    eq(w.announcer.Show(payload({ zone = "" })), false, "no name, no announcement")
    eq(w.announcer.Show(payload({ kind = "subzone", subzone = "" })), false)
    eq(w.announcer.Show(payload({ kind = "subzone", subzone = NONE })), false)
  end)

  test("Relayout re-applies settings during a show without restarting it", function()
    local w = setup()
    w.announcer.Relayout()
    eq(#w.stub.frames, 0, "Relayout while idle builds nothing")
    w.announcer.Show(payload())
    local frame = announcementFrame(w)
    drive(w, 2.0)
    local name = inspect(w).texts["Elwynn Forest"]
    near(name.alpha, 1)
    w.ns.Set("posX", 10); w.ns.Set("opacity", 0.5); w.ns.Set("textSize", 1.2)
    w.announcer.Relayout()
    expectAnchor(w, frame, 192, 237.6)
    near(frame.alpha, 0.5)
    near(name.font.size, 76 * 1.2)
    near(name.alpha, 1, "the timeline did not restart: still fully visible")
    truthy(frame.scripts.OnUpdate, "still animating")
    drive(w, 2.0, 0.05)
    near(name.alpha, 1, "hold continues")
    drive(w, 5.0, 0.05)
    eq(frame.scripts.OnUpdate, nil, "and the show ends on the original schedule")

    -- a resolution change mid-show
    w.announcer.Show(payload())
    drive(w, 2.0)
    w.uiParent:SetSize(2560, 1440)
    w.stub.screen = { 2560, 1440 }
    w.announcer.Relayout()
    near(inspect(w).texts["Elwynn Forest"].font.size, 76 * 1.2 * 4 / 3, "ru recomputed from UIParent")
    near(lastPoint(frame)[4], 256)

    -- during the dip the frozen composition is re-laid out, not restarted
    w.announcer.Show(payload({ zone = "Duskwood" }))
    drive(w, 0.125, 0.025)
    w.announcer.Relayout()
    near(frame.alpha, 0.25, "opacity 0.5 x half way through the dip")
    truthy(inspect(w).texts["Elwynn Forest"], "still the old text")
  end)

  test("Preview payloads render in the last active mode, even while disabled", function()
    local w = setup()
    w.zone.zone = ""
    truthy(w.ns.Preview(), "Preview hands a payload to the Announcer")
    local found = inspect(w)
    truthy(found.texts["Sample Vale"], "the built-in sample name")
    truthy(found.texts["Contested Territory"], "sample territory label")
    truthy(found.texts["Level 20" .. EN_DASH .. "30"], "sample levels")
    truthy(found.texture("emblem-contested.tga", isMainLayer))
    eq(#found.lines, 4, "Welcome to, name, territory, level (the sample is not dangerous)")

    local real = setup()
    truthy(real.ns.Preview())
    local realLines = inspect(real)
    truthy(realLines.texts["Elwynn Forest"], "the real zone when there is one")
    truthy(realLines.texts["Alliance Territory"])
    truthy(realLines.texts["Level 1" .. EN_DASH .. "10"])

    local disabled = setup()
    disabled.ns.Set("mode", "minimal")
    disabled.ns.Set("mode", "disabled")
    truthy(disabled.ns.Preview())
    local disabledLines = inspect(disabled)
    eq(disabledLines.texts["Elwynn Forest"].font.size, 44, "renders in the last active mode (minimal)")
    eq(disabledLines.texts["Welcome to"], nil)
    local payloads = disabled.ns.MakePayload({ zone = "Elwynn Forest", subzone = "", territory = "alliance" }, "zone", true)
    eq(payloads.preview, true)
    eq(payloads.mode, "minimal")
  end)

  -----------------------------------------------------------------------
  -- Fix wave 2a: visual/UX review 1 (B1, M1, M2, m2, m3, n2, n3, n4)
  -----------------------------------------------------------------------

  test("Announcer.Timeline B1: minimal holds the name at full alpha until the fade-out", function()
    for _, t in ipairs({ 0.4, 0.5, 1.0, 1.5, 2.0, 2.5, 2.6 }) do
      near(at("minimal", 0.8, 3.5, 1.2, t).name.alpha, 1, "name at t = " .. t)
      near(at("minimal-subzone", 0.8, 3.5, 1.2, t).name.alpha, 1, "subzone name at t = " .. t)
    end
    near(at("minimal", 0.8, 3.5, 1.2, 1.5).name.alpha, 1.0, "alpha 1.0 at t = 1.5")
    near(at("minimal", 0.8, 3.5, 1.2, 2.5).name.alpha, 1.0, "alpha 1.0 at t = 2.5")
    near(at("minimal", 0.8, 3.5, 1.2, 0).holdStart, 2.62, "fade-out starts at 2.62 s")
    near(at("minimal", 0.8, 3.5, 1.2, 0).total, 3.34, "total stays 3.34 s")
    truthy(at("minimal", 0.8, 3.5, 1.2, 2.62 + 0.36).name.alpha < 1, "and the fade-out then runs")
    near(at("minimal", 0.8, 3.5, 1.2, 2.62 + 0.36).name.alpha, 0.5, "half way through the 0.72 s fade")
    truthy(at("minimal", 0.8, 3.5, 1.2, 3.34).finished)

    -- whole hold visible for slow, fast, short and long settings
    for _, fadeIn in ipairs({ 0.2, 0.8, 2.0 }) do
      for _, hold in ipairs({ 1.5, 3.5, 8 }) do
        for _, fadeOut in ipairs({ 0.3, 1.2, 3.0 }) do
          local first = at("minimal", fadeIn, hold, fadeOut, 0)
          local f = math.max(0.2, 0.5 * fadeIn)
          near(first.holdStart, 1.3 * f + 0.6 * hold, "hold start")
          near(first.total, first.holdStart + math.max(0.3, 0.6 * fadeOut), "total")
          local steps = 50
          for step = 0, steps do
            local t = 1.3 * f + (first.holdStart - 1.3 * f) * step / steps
            local frame = at("minimal", fadeIn, hold, fadeOut, t)
            near(frame.name.alpha, 1, string.format("F %.1f D %.1f O %.1f name at %.3f", fadeIn, hold, fadeOut, t))
            near(frame.territory.alpha, 1, "territory during the hold")
            near(frame.arms.alpha, 1, "rule during the hold")
          end
        end
      end
    end
  end)

  test("Driver B1: the minimal name is on screen at 1.5 s and 2.5 s, and the run is about 3.34 s", function()
    local w = setup()
    w.announcer.Show(payload({ mode = "minimal" }))
    drive(w, 1.5)
    near(inspect(w).texts["Elwynn Forest"].alpha, 1, "name at 1.5 s")
    drive(w, 1.0)
    near(inspect(w).texts["Elwynn Forest"].alpha, 1, "name at 2.5 s")
    near(inspect(w).texts["Alliance Territory"].alpha, 1, "territory at 2.5 s")
    drive(w, 1.0)
    eq(w.announcer.IsShowing(), false, "gone by 3.5 s")
  end)

  test("Announcer.Inspect: nil before the first Show, then the frame, parts and elements", function()
    local w = setup()
    eq(w.announcer.Inspect(), nil, "nothing is built before the first Show")
    w.announcer.Show(payload())
    local handles = w.announcer.Inspect()
    truthy(handles.frame == announcementFrame(w), "the announcement frame")
    eq(handles.parts.name.obj.text, "Elwynn Forest")
    eq(handles.parts.welcome.obj.text, "Welcome to")
    truthy(handles.parts.armLeft.obj.layer == "ARTWORK" and handles.parts.armLeftShadow.obj.layer == "BACKGROUND")
    local count = 0
    for _ in pairs(handles.parts) do
      count = count + 1
    end
    eq(count, #announcementFrame(w).children, "every child is a named part")
    eq(#handles.elements.arms.parts, 4)
    truthy(handles.elements.name.active)
  end)

  -----------------------------------------------------------------------
  -- Hierarchy (M1) and proportions (M2)
  -----------------------------------------------------------------------

  test("Show M1: the name stays at least 2.2 x \"Welcome to\" for long and wrapped names", function()
    local function ratio(zone, settings)
      local w = setup(settings and settings.world)
      for key, value in pairs(settings and settings.values or {}) do w.ns.Set(key, value) end
      w.announcer.Show(payload({ zone = zone }))
      local found = inspect(w)
      return found.texts[zone].font.size / found.texts["Welcome to"].font.size, found
    end
    local cases = {
      { "default Elwynn Forest", "Elwynn Forest" },
      { "26 characters", "Blackrock Mountain Foundry" },
      { "34 characters", string.rep("Wolf", 8) .. "Pa" },
      { "wrapped name", string.rep("Alterac", 7) },
    }
    for _, case in ipairs(cases) do
      local value, found = ratio(case[2])
      truthy(value >= 2.2, case[1] .. " ratio " .. value)
      near(value, 76 / 34, case[1] .. " keeps the reference ratio", 1e-6)
      if case[1] == "wrapped name" then
        eq(found.texts[case[2]].wordWrap, true, "the long case really wraps")
      end
    end
    eq(#cases[2][2], 26, "the 26 character fixture")
    eq(#cases[3][2], 34, "the 34 character fixture")

    local big = ratio("Elwynn Forest", { values = { scale = 2 } })
    truthy(big >= 2.2, "name capped at 128, Welcome follows: " .. big)
    local larger = ratio(string.rep("Wolf", 8) .. "Pa", { values = { textSize = 1.5 } })
    truthy(larger >= 2.2, "slider extreme with a long name: " .. larger)
    local uhd = ratio("Elwynn Forest", { world = { width = 3840, height = 2160, physicalH = 2160 } })
    truthy(uhd >= 2.2, "4K: " .. uhd)
  end)

  test("Show M1: the Welcome floor still holds when the name is at its own floor", function()
    local w = setup({ width = 1366, height = 768, physicalH = 768 })
    w.ns.Set("scale", 0.5); w.ns.Set("textSize", 0.7)
    w.announcer.Show(payload())
    local found = inspect(w)
    eq(found.texts["Elwynn Forest"].font.size, 24, "name at its floor")
    eq(found.texts["Welcome to"].font.size, 14, "Welcome at its floor")
  end)

  test("Show N1: every line under the name follows the fitted name, name : next-largest line >= 2.2, floors hold", function()
    local WELCOME_FLOOR, LINE_FLOOR = 14, 12
    -- Returns name : largest other line, and the sizes of every other line by text.
    local function measure(zone, values, world)
      local w = setup(world)
      for key, value in pairs(values or {}) do w.ns.Set(key, value) end
      w.announcer.Show(payload({ zone = zone }))
      local found = inspect(w)
      local nameSize, largest, others = found.texts[zone].font.size, 0, {}
      for _, line in ipairs(found.lines) do
        if line ~= found.texts[zone] then
          others[line.text] = line.font.size
          largest = math.max(largest, line.font.size)
        end
      end
      return nameSize / largest, others, found
    end
    local cases = {
      { "default", "Elwynn Forest" },
      { "26 characters", "Blackrock Mountain Foundry" },
      { "34 characters", string.rep("Wolf", 8) .. "Pa" },
      { "wrapped 62 characters", string.rep("Wolf", 15) .. "Pa" },
      { "settings minimum", "Elwynn Forest", { scale = 0.5, textSize = 0.7 } },
      { "settings maximum", "Elwynn Forest", { scale = 2, textSize = 1.5 } },
      { "settings maximum, 34 characters", string.rep("Wolf", 8) .. "Pa", { scale = 2, textSize = 1.5 } },
      { "settings minimum, wrapped", string.rep("Wolf", 15) .. "Pa", { scale = 0.5, textSize = 0.7 } },
    }
    eq(#cases[4][2], 62, "the wrapped fixture length")
    for _, case in ipairs(cases) do
      local value, others, found = measure(case[2], case[3], case[4])
      local nameSize = found.texts[case[2]].font.size
      if case[1]:find("settings minimum", 1, true) then
        -- the name is at its absolute floor and "Welcome to" at its own: the ratio
        -- is what the floors allow (spec 5.1), the largest line is that floor
        near(nameSize / value, WELCOME_FLOOR, case[1] .. ": the largest line is Welcome at its floor")
      else
        truthy(value >= 2.2 - 1e-9, case[1] .. ": name : next-largest line " .. value)
      end
      eq(next(others) ~= nil, true, case[1] .. ": the lines exist")
      for text, size in pairs(others) do
        truthy(size >= (text == "Welcome to" and WELCOME_FLOOR or LINE_FLOOR) - 1e-9, case[1] .. ": '" .. text .. "' at " .. size)
      end
      if case[1] == "wrapped 62 characters" then
        eq(found.texts[case[2]].wordWrap, true, "the long case really wraps")
      end
    end

    -- the shares themselves: 30/76, 26/76, 24/76 of the drawn name, as for Welcome
    local _, others, found = measure(string.rep("Wolf", 8) .. "Pa")
    local fitted = found.texts[string.rep("Wolf", 8) .. "Pa"].font.size
    near(others["Alliance Territory"], fitted * 30 / 76, "territory follows the fitted name", 1e-6)
    near(others["Welcome to"], fitted * 34 / 76, "welcome follows the fitted name", 1e-6)
    truthy(fitted < 76, "the 34 character name really shrinks")
  end)

  test("Design.LineHeight N1: the share, the floors and the cap, and 0 where the variant lacks the line", function()
    local compute = timelineWorld.ns.Announcer.ComputeMetrics
    local Design = timelineWorld.ns.Design
    local m = compute(1920, 1080, { scale = 1, textSize = 1 }, "cinematic", 1080)
    near(Design.LineHeight(m, 76, "territory"), 30)
    near(Design.LineHeight(m, 76, "level"), 26)
    near(Design.LineHeight(m, 76, "danger"), 24)
    near(Design.LineHeight(m, 45.6, "territory"), 18)
    near(Design.LineHeight(m, 45.6, "level"), 15.6)
    near(Design.LineHeight(m, 45.6, "danger"), 14.4)
    near(Design.LineHeight(m, 24, "danger"), 12, "floor of the line")
    near(Design.LineHeight(m, 24, "welcome"), 14, "floor of Welcome to")
    near(Design.LineHeight(m, 400, "territory"), 60, "cap at 1080p")
    local uhd = compute(3840, 2160, { scale = 1, textSize = 1 }, "cinematic", 2160)
    near(Design.LineHeight(uhd, 400, "territory"), 120, "cap grows with the screen")
    local minimal = compute(1920, 1080, { scale = 1, textSize = 1 }, "minimal", 1080)
    near(Design.LineHeight(minimal, 44, "territory"), 24)
    near(Design.LineHeight(minimal, 44, "danger"), 0, "minimal has no danger line")
    near(Design.LineHeight(minimal, 44, "welcome"), 0)
  end)

  test("Announcer.ComputeMetrics M2: the name is the same share of the screen at 720p, 1080p, 1440p, 4K and UI scale 0.64", function()
    local compute = timelineWorld.ns.Announcer.ComputeMetrics
    local settings = { scale = 1, textSize = 1 }
    local screens = {
      { "720p", 1280, 720, 720 }, { "1080p", 1920, 1080, 1080 }, { "1440p", 2560, 1440, 1440 },
      { "4K", 3840, 2160, 2160 }, { "1080p UI 0.64", 3000, 1687.5, 1080 }, { "4K UI 0.64", 6000, 3375, 2160 },
    }
    local reference = compute(1920, 1080, settings, "cinematic", 1080)
    for _, screen in ipairs(screens) do
      local m = compute(screen[2], screen[3], settings, "cinematic", screen[4])
      for _, key in ipairs({ "nameHeight", "welcomeHeight", "territoryHeight", "levelHeight", "dangerHeight" }) do
        local share = m[key] / screen[3]
        local expected = reference[key] / 1080
        truthy(math.abs(share / expected - 1) < 0.01, screen[1] .. " " .. key .. " share " .. share .. " vs " .. expected)
      end
    end
  end)

  test("Announcer.ComputeMetrics M2: floors stay absolute, caps follow ru only above 1080p", function()
    local compute = timelineWorld.ns.Announcer.ComputeMetrics
    local tiny = compute(640, 360, { scale = 1, textSize = 1 }, "cinematic", 360)
    near(tiny.nameHeight, 76 / 3, "ru 1/3: 25.3 is above the floor")
    local floor = compute(640, 360, { scale = 0.5, textSize = 1 }, "cinematic", 360)
    near(floor.nameHeight, 24, "the floor does not scale down")
    near(floor.welcomeHeight, 14)
    near(floor.territoryHeight, 12)
    local capped = compute(1920, 1080, { scale = 2, textSize = 1 }, "cinematic", 1080)
    near(capped.nameHeight, 128, "at ru 1 the cap is still 128")
    local capped4k = compute(3840, 2160, { scale = 2, textSize = 1 }, "cinematic", 2160)
    near(capped4k.nameHeight, 256, "at ru 2 the cap is 256")
    near(capped4k.welcomeMax, 128)
    near(compute(3840, 2160, { scale = 2, textSize = 1 }, "cinematic", 2160).territoryHeight, 120)
  end)

  -----------------------------------------------------------------------
  -- Gaps and divider (m1, m2)
  -----------------------------------------------------------------------

  test("Design m1: the rule gap is small in every variant that has a rule", function()
    local layouts = timelineWorld.ns.Design.LAYOUTS
    for _, variant in ipairs({ "cinematic", "cinematic-subzone", "minimal" }) do
      near(layouts[variant].ruleGap, 0.02, variant .. " ruleGap")
    end
  end)

  test("Show m2: the divider arms keep the 32:1 texture aspect for every name and variant", function()
    local names = { "Wolf", "Elwynn Forest", "Blackrock Mountain Foundry", string.rep("Wolf", 8) .. "Pa", string.rep("Alterac", 7) }
    local cases = {
      { mode = "cinematic", kind = "zone" }, { mode = "cinematic", kind = "subzone" },
      { mode = "minimal", kind = "zone" },
    }
    local seenHeights = {}
    for _, case in ipairs(cases) do
      for _, zone in ipairs(names) do
        local w = setup()
        w.announcer.Show(payload({ mode = case.mode, kind = case.kind, zone = zone, subzone = zone }))
        drive(w, 2.5)
        local found = inspect(w)
        for _, layer in ipairs({ isMainLayer, isShadowLayer }) do
          for _, side in ipairs({ "LEFT", "RIGHT" }) do
            local arm = armTextures(found, side, layer)
            local label = case.mode .. " " .. case.kind .. " " .. zone .. " " .. side
            local horizontal, vertical = arm.width / 512, arm.height / 16
            near(horizontal, vertical, label .. ": horizontal and vertical texture scale", 1e-9)
            truthy(arm.height <= 12 + 1e-9, label .. " height capped at the design 12 ru: " .. arm.height)
            truthy(arm.height >= 1 - 1e-9, label .. " at least one physical pixel: " .. arm.height)
            seenHeights[#seenHeights + 1] = arm.height
          end
        end
      end
    end
    table.sort(seenHeights)
    truthy(seenHeights[#seenHeights] - seenHeights[1] > 5, "the cases cover short and clamped arms")
  end)

  test("Show m2: an arm wider than 32 x its cap is clamped, never stretched", function()
    local w = setup()
    w.announcer.Show(payload({ zone = "Elwynn Forest wide name for the clamp", mode = "cinematic" }))
    drive(w, 2.5)
    local arm = armTextures(inspect(w), "LEFT", isMainLayer)
    near(arm.height, 12, "capped at 12 ru")
    near(arm.width, 12 * 32, "and the width follows: 384 ru, not 512")

    local one = setup({ width = 2560, height = 1440, physicalH = 1440 })
    one.announcer.Show(payload({ zone = "Elwynn Forest wide name for the clamp" }))
    drive(one, 2.5)
    local scaled = armTextures(inspect(one), "LEFT", isMainLayer)
    near(scaled.height, 12 * 1440 / 1080, "the cap scales with ru")
    near(scaled.width / scaled.height, 32, "same aspect at 1440p")
  end)

  test("Design.ArmSize: native aspect, cap and one-pixel hairline", function()
    local armSize = timelineWorld.ns.Design.ArmSize
    local width, height = armSize(288, 12, 1)
    near(width, 288); near(height, 9)
    width, height = armSize(512, 12, 1)
    near(width, 384, "clamped width"); near(height, 12)
    width, height = armSize(20, 12, 1)
    near(width, 20); near(height, 1, "hairline floor of one pixel")
    width, height = armSize(20, 12, 1.5625)
    near(height, 1.5625, "the floor is one physical pixel at UI scale 0.64")
    width, height = armSize(0, 12, 1)
    near(width, 0); near(height, 1)
  end)

  -----------------------------------------------------------------------
  -- Keeping the stack on screen (m3)
  -----------------------------------------------------------------------

  -- Extent of everything shown, in UIParent units around the screen centre.
  local function stackExtent(w)
    local found = inspect(w)
    local anchor = lastPoint(announcementFrame(w))
    local extent = { top = -math.huge, bottom = math.huge, left = math.huge, right = -math.huge }
    local function include(object, width, height)
      local point = lastPoint(object)
      local x, y = anchor[4] + point[4], anchor[5] + point[5]
      local left = x - width / 2
      if point[1] == "RIGHT" then left = x - width elseif point[1] == "LEFT" then left = x end
      extent.left, extent.right = math.min(extent.left, left), math.max(extent.right, left + width)
      extent.top, extent.bottom = math.max(extent.top, y + height / 2), math.min(extent.bottom, y - height / 2)
    end
    for _, line in ipairs(found.lines) do include(line, line:GetStringWidth(), line:GetStringHeight()) end
    for _, texture in ipairs(found.textures) do include(texture, texture.width, texture.height) end
    return extent
  end

  test("Show m3: the whole stack stays on screen at posY +45 and -45 with the danger line shown", function()
    for _, posY in ipairs({ 45, -45, 30, -30 }) do
      local w = setup()
      w.ns.Set("posY", posY)
      w.announcer.Show(payload())
      drive(w, 2.0)
      truthy(inspect(w).texts["Dangerous for your level"], "the danger line is shown")
      local extent = stackExtent(w)
      truthy(extent.top <= 540 - 4 + 1e-6, "posY " .. posY .. ": top " .. extent.top .. " inside the screen")
      truthy(extent.bottom >= -540 + 4 - 1e-6, "posY " .. posY .. ": bottom " .. extent.bottom .. " inside the screen")
    end
    local high = setup()
    high.ns.Set("posY", 45)
    high.announcer.Show(payload())
    drive(high, 2.0)
    near(stackExtent(high).top, 540 - 4, "pinned to the margin at +45")
    local low = setup()
    low.ns.Set("posY", -45)
    low.announcer.Show(payload())
    drive(low, 2.0)
    near(stackExtent(low).bottom, -540 + 4, "pinned to the margin at -45")
  end)

  test("Show m3: a position that already fits is left alone", function()
    local w = setup()
    w.ns.Set("posX", 10); w.ns.Set("posY", 0)
    w.announcer.Show(payload())
    expectAnchor(w, announcementFrame(w), 192, 0)
  end)

  test("Show m3: wide names stay inside the screen at posX extremes", function()
    for _, posX in ipairs({ 40, -40 }) do
      local w = setup()
      w.ns.Set("posX", posX)
      w.announcer.Show(payload({ zone = "Blackrock Mountain Foundry" }))
      drive(w, 2.0)
      local extent = stackExtent(w)
      truthy(extent.right <= 960 - 4 + 1e-6, "posX " .. posX .. ": right edge " .. extent.right)
      truthy(extent.left >= -960 + 4 - 1e-6, "posX " .. posX .. ": left edge " .. extent.left)
    end
  end)

  test("Show m3: a stack taller than the screen is centred", function()
    local w = setup({ width = 1920, height = 90, physicalH = 90 })
    w.ns.Set("posY", 45)
    w.announcer.Show(payload())
    drive(w, 2.0)
    local extent = stackExtent(w)
    truthy(extent.top - extent.bottom > 90 - 8, "the stack really is taller than the screen: " .. (extent.top - extent.bottom))
    near((extent.top + extent.bottom) / 2, 0, "centred on the screen", 1e-6)
  end)

  test("Relayout keeps the stack clamped after a settings change", function()
    local w = setup()
    w.announcer.Show(payload())
    drive(w, 2.0)
    w.ns.Set("posY", 45)
    w.announcer.Relayout()
    truthy(stackExtent(w).top <= 540 - 4 + 1e-6, "clamped after Relayout")
  end)

  -----------------------------------------------------------------------
  -- Danger glyph (n2) and the replace gap (n3)
  -----------------------------------------------------------------------

  test("Show n2: the danger glyph is centred on the text's cap height", function()
    local w = setup()
    w.announcer.Show(payload())
    drive(w, 2.0)
    local found = inspect(w)
    local glyph = found.texture("danger-mark.tga", isMainLayer)
    local text = found.texts["Dangerous for your level"]
    near(lastPoint(glyph)[5] - lastPoint(text)[5], 0.05 * 24, "1.2 ru above the line-box centre")
    local shadow = found.texture("danger-mark.tga", isShadowLayer)
    near(lastPoint(shadow)[5], lastPoint(glyph)[5] - 1.5, "its shadow keeps the offset")
  end)

  test("Driver n3: a replacing announcement returns with Welcome to and the name together after the dip", function()
    local w = setup()
    w.announcer.Show(payload())
    drive(w, 1.5)
    w.announcer.Show(payload({ zone = "Duskwood", territory = "contested" }))
    drive(w, 0.25)
    local found = inspect(w)
    truthy(found.texts["Duskwood"], "the new payload took over at the end of the dip")
    near(found.texts["Duskwood"].alpha, 0, "the name starts from nothing")
    drive(w, 0.05)
    found = inspect(w)
    truthy(found.texts["Duskwood"].alpha > 0, "the name appears on the very next frame")
    truthy(found.texts["Welcome to"].alpha > 0, "and so does Welcome to")
    drive(w, 0.05)
    truthy(inspect(w).texts["Duskwood"].alpha > found.texts["Duskwood"].alpha - 1e-12, "still rising")

    local direct = setup()
    direct.announcer.Show(payload())
    near(inspect(direct).texts["Elwynn Forest"].alpha, 0)
    drive(direct, 0.1)
    near(inspect(direct).texts["Elwynn Forest"].alpha, 0, "a first announcement still waits 0.15 F for the name")
  end)

  test("Driver n3: the replacing timeline start is per variant", function()
    local Design = timelineWorld.ns.Design
    near(Design.NameStart("cinematic", 0.8), 0.12)
    near(Design.NameStart("cinematic-subzone", 0.8), 0.09)
    near(Design.NameStart("minimal", 0.8), 0)
    near(Design.NameStart("minimal-subzone", 0.8), 0)
  end)

  test("Announcer and Design write no globals, load nothing at file scope and touch no Blizzard frame", function()
    local w = setup()
    eq(w.leaked, { "Zoner" }, "loading Locale, Core, Zone, Design and Announcer")
    w.announcer.Show(payload())
    drive(w, 6.0)
    w.announcer.Show(payload({ mode = "minimal", kind = "subzone" }))
    w.announcer.Relayout()
    w.announcer.Hide(false)
    drive(w, 1.0)
    local allowed = { Zoner = true, ZonerDB = true, ZonerCharDB = true }
    for key in pairs(w.env) do
      if not w.baseline[key] and not allowed[key] then
        error("unexpected global written at runtime: " .. tostring(key))
      end
    end
    eq(#w.stub.frames, 1, "the only frame created is the announcement's")
    eq(#w.hidden, 0)
    eq(w.env.ZoneTextFrame.hides, 0, "Blizzard's zone text frame is not touched")
    eq(w.env.SubZoneTextFrame.hides, 0)
    eq(announcementFrame(w).name, nil, "an anonymous frame: no global name")
  end)
end
