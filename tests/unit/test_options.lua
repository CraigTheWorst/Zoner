-- Options.lua tests, loaded by run_unit.lua (which passes in its helpers).
-- AUTOMATED evidence only: the widgets are the mock in stub_frames.lua, so this
-- proves logic (rows, settings writes, timers, confirm states), not rendering.
--
-- Row labels, tooltips, kinds, setting keys and slider ranges are NOT copied
-- here: they are parsed from the tables in docs/DESIGN.md 8.1-8.3 at run time,
-- so the window is compared with the binding spec itself.

return function(h)
  local test, eq, truthy, boot = h.test, h.eq, h.truthy, h.boot
  local Stub = dofile("tests/unit/stub_frames.lua")

  local FILES = { "Locale", "Core", "Rules", "Design", "Options" }
  local WINDOW_NAME = "ZonerSettingsFrame"
  local ACCENT = { 0.941, 0.788, 0.400 }
  local DANGER = { 0.702, 0.149, 0.118 }

  -----------------------------------------------------------------------
  -- Fixtures
  -----------------------------------------------------------------------

  local function setup(extraGlobals, addonName)
    local stub = Stub.new()
    local preset = {}
    for key, value in pairs(stub.globals) do preset[key] = value end
    for key, value in pairs(extraGlobals or {}) do preset[key] = value end
    local w = boot(FILES, preset, addonName)
    w.stub = stub
    w.ns.InitSavedVariables()
    w.previews = 0
    w.ns.Preview = function(silent) w.previews = w.previews + 1; w.previewSilent = silent end
    w.options = w.ns.Options
    w.sets = {}
    local realSet = w.ns.Set
    w.ns.Set = function(key, value)
      w.sets[#w.sets + 1] = { key, value }
      return realSet(key, value)
    end
    return w
  end

  local function opened(extraGlobals)
    local w = setup(extraGlobals)
    w.options.Open()
    w.parts = w.options.Inspect()
    return w
  end

  local function rowFor(w, key)
    for _, record in ipairs(w.parts.rows) do
      if record.key == key then return record end
    end
    error("no row for " .. key)
  end

  local function click(record)
    record.frame.scripts.OnClick(record.frame)
  end

  local function slide(record, position)
    record.control.scripts.OnValueChanged(record.control, position)
  end

  local function timersOf(w, seconds)
    local count = 0
    for _, timer in ipairs(w.timers) do
      if timer.seconds == seconds then count = count + 1 end
    end
    return count
  end

  -- Runs the tween driver until it has removed its own OnUpdate.
  local function settle(w)
    for _ = 1, 20 do
      local running
      for _, frame in ipairs(w.stub.frames) do
        if frame.scripts.OnUpdate then running = frame end
      end
      if not running then return end
      running.scripts.OnUpdate(running, 1)
    end
    error("a tween never finished")
  end

  local function anyOnUpdate(w)
    for _, frame in ipairs(w.stub.frames) do
      if frame.scripts.OnUpdate then return true end
    end
    return false
  end

  local function buttonText(button) return button.text.text end
  local function borderColour(button) return button.panel.edges[1].colour end

  local function near(actual, expected, label)
    if math.abs(actual - expected) > 1e-9 then
      error((label or "number") .. ": expected " .. expected .. ", got " .. actual, 2)
    end
  end

  local function sameColour(actual, expected, label)
    truthy(actual, label)
    for channel = 1, 3 do near(actual[channel], expected[channel], label) end
  end

  -----------------------------------------------------------------------
  -- DESIGN.md 8.1-8.3, parsed
  -----------------------------------------------------------------------

  local function trim(text) return text:match("^%s*(.-)%s*$") end

  local function parseDesign()
    local tabs = { look = {}, timing = {}, behaviour = {} }
    local sections = { ["8.1"] = "look", ["8.2"] = "timing", ["8.3"] = "behaviour" }
    local current
    for line in io.lines("docs/DESIGN.md") do
      local heading = line:match("^### (8%.%d) ")
      if heading then
        current = sections[heading]
      elseif line:match("^## ") then
        current = nil
      elseif current and line:sub(1, 1) == "|" and not line:find("^|%-%-%-") then
        local cells = {}
        for cell in line:sub(2):gmatch("([^|]*)|") do cells[#cells + 1] = trim(cell) end
        if cells[1] ~= "Caption / label" then
          local control, setting, tip = cells[2], cells[3], cells[4]
          local row = { tip = tip:match('^"(.*)"$') }
          if control == "" then
            row.kind, row.label = "caption", cells[1]
          else
            row.kind = control:match("^(%a+)"):lower()
            row.label = cells[1]:match('^%(button%) "(.*)"$') or cells[1]
            if row.kind == "cycle" then
              row.key = setting:match("^(%w+)")
              local quoted = {}
              for name in control:gmatch('"([^"]*)"') do quoted[#quoted + 1] = name end
              if #quoted == 0 then
                for name in control:match("^Cycle: ([^(]*)"):gmatch("[^,]+") do quoted[#quoted + 1] = trim(name) end
              end
              row.names = quoted
            elseif row.kind == "slider" or row.kind == "toggle" then
              row.key = setting:match("^(%w+)")
            end
            if row.kind == "slider" then
              local min, max, step = setting:match("%([^;]*; (%-?[%d%.]+)%-(%-?[%d%.]+), step ([%d%.]+)%)")
              row.min, row.max, row.step = tonumber(min), tonumber(max), tonumber(step)
            end
          end
          local rows = tabs[current]
          rows[#rows + 1] = row
        end
      end
    end
    return tabs
  end

  local TAB_IDS = { "look", "timing", "behaviour" }

  local function rowsOfTab(w, id)
    local list = {}
    for _, record in ipairs(w.parts.rows) do
      if record.tab == id then list[#list + 1] = record end
    end
    return list
  end

  -----------------------------------------------------------------------
  -- Build, lazily, from the schema
  -----------------------------------------------------------------------

  test("Options: nothing is built at load time (memory)", function()
    local w = setup()
    eq(#w.stub.frames, 0, "frames created at load")
    eq(w.stub.fonts, {}, "fonts created at load")
    eq(w.options.Inspect(), nil)
    eq(w.options.IsOpen(), false)
    w.options.Close() -- harmless before the first Open
    eq(#w.stub.frames, 0, "Close must not build the window")
    eq(#w.stub.globals.UISpecialFrames, 0)
  end)

  test("Options: first Open builds the window once", function()
    local w = setup()
    w.options.Open()
    local built = #w.stub.frames
    truthy(built > 0, "no frames after Open")
    w.options.Close()
    w.options.Open()
    eq(#w.stub.frames, built, "re-opening must reuse the frames")
  end)

  test("Options: rows, kinds, labels, tooltips and slider ranges match DESIGN 8.1-8.3", function()
    local w = opened()
    local design = parseDesign()
    for _, id in ipairs(TAB_IDS) do
      local expected, built = design[id], rowsOfTab(w, id)
      truthy(#expected > 0, "nothing parsed for " .. id)
      eq(#built, #expected, id .. " row count")
      for index, spec in ipairs(expected) do
        local record, where = built[index], id .. " row " .. index .. " (" .. spec.label .. ")"
        eq(record.kind, spec.kind, where .. " kind")
        if spec.kind == "caption" then
          eq(record.text.text, spec.label, where .. " caption text (upper-cased)")
        else
          eq(record.label, spec.label, where .. " label")
          eq(record.tip, spec.tip, where .. " tooltip")
          if spec.key then eq(record.key, spec.key, where .. " setting key") end
        end
        if spec.kind == "slider" then
          local slider = record.control
          eq({ slider.minValue, slider.maxValue, slider.step }, { spec.min, spec.max, spec.step }, where .. " range")
        end
      end
    end
  end)

  test("Options: every row maps to a schema key and every schema key has a row", function()
    local w = opened()
    local seen = {}
    for _, record in ipairs(w.parts.rows) do
      if record.key then
        truthy(w.ns.schema[record.key], "row for unknown key " .. record.key)
        truthy(not seen[record.key], "two rows for " .. record.key)
        seen[record.key] = true
        local expectedKind = ({ enum = "cycle", number = "slider", bool = "toggle" })[w.ns.schema[record.key].type]
        eq(record.kind, expectedKind, record.key .. " control type follows the schema type")
      end
    end
    for _, key in ipairs(w.ns.settingKeys) do
      if key ~= "lastActiveMode" then truthy(seen[key], "no row for " .. key) end
    end
    truthy(not seen.lastActiveMode, "lastActiveMode is internal")
  end)

  test("Options: window chrome and geometry follow DESIGN 8", function()
    local w = opened()
    local window, parts = w.parts.window, w.parts
    truthy(w.stub.named[WINDOW_NAME] == window, "window registered under its global name")
    eq({ window.width, window.height }, { 520, 540 })
    eq(window.strata, "DIALOG")
    truthy(w.stub.globals.UISpecialFrames[1] == WINDOW_NAME and #w.stub.globals.UISpecialFrames == 1, "ESC closes via UISpecialFrames")
    local called = {}
    for _, call in ipairs(window.calls) do called[call[1]] = true end
    for _, method in ipairs({ "SetMovable", "SetClampedToScreen", "RegisterForDrag", "EnableMouse", "Raise" }) do
      truthy(called[method], method .. " not called")
    end
    eq(parts.title.text, "Zoner settings")
    eq(parts.version.text, "v1.0.0", "fallback version")
    eq(parts.close.width, 22)
    eq({ parts.preview.width, parts.preview.height }, { 96, 22 })
    eq({ parts.restore.width, parts.restore.height }, { 130, 22 })
    eq(parts.hint.text, "Changes apply straight away.")
    sameColour(parts.preview.borderNow, ACCENT, "Preview border is always accent")
    eq(#parts.tabs, 3)
    for index, label in ipairs({ "Look", "Timing", "Behaviour" }) do
      local tab = parts.tabs[index]
      eq({ tab.width, tab.height, tab.text.text }, { 92, 26, label })
      eq(tab.points[1], { "TOPLEFT", 14 + 96 * (index - 1), -44 })
    end
    local mark, line, black = nil, nil, {}
    local function walk(object)
      for _, child in ipairs(object.children) do
        if child.kind == "texture" then
          if child.texture == "Interface\\AddOns\\Zoner\\Media\\zoner-header.tga" then mark = child end
          if child.height == 2 and child.colour and child.colour[1] == ACCENT[1] then line = child end
          if child.colour and child.colour[1] == 0 and child.colour[4] < 0.5 and child.colour[4] ~= 0.025 then
            black[#black + 1] = child.colour[4]
          end
        end
        walk(child)
      end
    end
    walk(window)
    truthy(mark and mark.width == 24 and mark.height == 24, "24 px header mark")
    truthy(line, "2 px accent line")
    table.sort(black, function(a, b) return a > b end)
    eq(#black, 24, "six rings of four strips")
    local expectedAlphas = {}
    for _, alpha in ipairs({ 0.34, 0.22, 0.13, 0.07, 0.035, 0.015 }) do
      for _ = 1, 4 do expectedAlphas[#expectedAlphas + 1] = alpha end
    end
    eq(black, expectedAlphas, "shadow ring alphas")
  end)

  test("Options: the version comes from the toc, with a guard", function()
    local asked
    local w = opened({ C_AddOns = { GetAddOnMetadata = function(name, field) asked = { name, field }; return "2.3.4" end } })
    eq(w.parts.version.text, "v2.3.4")
    eq(asked, { "Zoner", "Version" })
    eq(opened({ C_AddOns = { GetAddOnMetadata = function() error("boom") end } }).parts.version.text, "v1.0.0")
    eq(opened({ C_AddOns = { GetAddOnMetadata = function() return "" end } }).parts.version.text, "v1.0.0")
  end)

  test("Options: own font objects, never below 10 and never Blizzard's", function()
    local w = opened()
    local names = {}
    for name, font in pairs(w.stub.fonts) do
      names[#names + 1] = name
      truthy(name:match("^ZonerFont"), name .. " must be prefixed ZonerFont")
      truthy(font.font.size >= 10, name .. " below 10")
      eq(font.font.face, "Fonts\\FRIZQT__.TTF", name .. " face")
    end
    table.sort(names)
    eq(names, { "ZonerFontBody", "ZonerFontMuted", "ZonerFontSmall", "ZonerFontTitle" })
    local fonts = w.stub.fonts
    eq({ fonts.ZonerFontBody.font.size, fonts.ZonerFontMuted.font.size, fonts.ZonerFontSmall.font.size, fonts.ZonerFontTitle.font.size }, { 12, 11, 10, 15 })
  end)

  test("Options: the fonts come from Design.StandardFont, including its fallback (A10)", function()
    for _, case in ipairs({ { nil, "Fonts\\FRIZQT__.TTF" }, { "", "Fonts\\FRIZQT__.TTF" }, { 5, "Fonts\\FRIZQT__.TTF" },
        { "Fonts\\ARIALN.TTF", "Fonts\\ARIALN.TTF" } }) do
      local w = setup()
      w.env.STANDARD_TEXT_FONT = case[1]
      w.options.Open()
      eq(w.stub.fonts.ZonerFontBody.font.face, case[2], "face for " .. tostring(case[1]))
      eq(w.stub.fonts.ZonerFontTitle.font.face, case[2])
    end
  end)

  test("Options: the header mark is drawn from the folder the add-on loaded from (A9)", function()
    local w = setup(nil, "Zoner-main")
    w.options.Open()
    local wanted, found = "Interface\\AddOns\\Zoner-main\\Media\\zoner-header.tga", false
    local function walk(object)
      for _, child in ipairs(object.children) do
        if child.kind == "texture" and child.texture == wanted then found = true end
        walk(child)
      end
    end
    walk(w.options.Inspect().window)
    truthy(found, "header mark uses the renamed folder")
  end)

  test("Options: hairlines are snapped to whole physical pixels", function()
    local w = opened()
    near(w.parts.preview.panel.edges[1].height, 768 / 1080, "1 px at scale 1")
    w.options.Close()
    w.stub.effectiveScale = 0.5
    w.options.Open()
    near(w.parts.preview.panel.edges[1].height, 768 / 1080 / 0.5, "1 px at scale 0.5")
    w.stub.screen[2] = 1440
    w.options.Close()
    w.options.Open()
    near(w.parts.preview.panel.edges[1].height, 768 / 1440 / 0.5, "1 px at 1440p")
  end)

  -- Placement (review m5). The announcement's name is centred on posX; its
  -- width is not known to Options, so the live preview is modelled with the
  -- widths the visual review measured in the simulator
  -- (an internal review record m5): "Elwynn Forest" is 0.5704 screen
  -- heights wide, and a 26-character name fills maxW = min(0.62 W, 1.15 H).
  local WINDOW_WIDTH = 520
  local function nameWidth(length, screenW, screenH)
    if length <= 13 then return 0.5704 * screenH end
    return math.min(0.62 * screenW, 1.15 * screenH)
  end

  local function openedAt(screenW, screenH, posX)
    local w = setup()
    w.stub.screen[1], w.stub.screen[2] = screenW, screenH
    w.stub.globals.UIParent:SetSize(screenW, screenH)
    if posX then w.ns.Set("posX", posX) end
    w.options.Open()
    w.parts = w.options.Inspect()
    return w
  end

  local function offsetOf(w) return w.parts.window.points[1][4] end

  -- Positive when the window covers that much of the name.
  local function overlap(w, length, screenW, screenH)
    local left, right = offsetOf(w) - WINDOW_WIDTH / 2, offsetOf(w) + WINDOW_WIDTH / 2
    local centre = w.ns.Get("posX") / 100 * screenW
    local half = nameWidth(length, screenW, screenH) / 2
    return math.min(right, centre + half) - math.max(left, centre - half)
  end

  test("Options: Open places the window at -0.30 W, left of centre, for the default position", function()
    local w = opened()
    local point = w.parts.window.points[1]
    eq({ point[1], point[3] }, { "CENTER", "CENTER" })
    truthy(point[2] == w.stub.globals.UIParent, "anchored to UIParent")
    near(point[4], -0.30 * 1920, "x offset")
    eq(point[5], 0)
  end)

  test("Options: the window does not cover a typical name at 1920x1080 for any horizontal position", function()
    for _, posX in ipairs({ -40, -10, -1, 0, 1, 10, 40 }) do
      local w = openedAt(1920, 1080, posX)
      truthy(overlap(w, 13, 1920, 1080) <= 0, "posX " .. posX .. " overlap " .. overlap(w, 13, 1920, 1080))
    end
  end)

  test("Options: the window opens on the side away from the announcement", function()
    truthy(offsetOf(openedAt(1920, 1080, -25)) > 0, "announcement left, window right")
    truthy(offsetOf(openedAt(1920, 1080, 25)) < 0, "announcement right, window left")
    truthy(offsetOf(openedAt(1920, 1080, 0)) < 0, "centred announcement, window left")
  end)

  test("Options: the window stays fully on the screen at small and large resolutions", function()
    for _, size in ipairs({ { 1280, 720 }, { 1024, 768 }, { 1920, 1080 }, { 2560, 1440 }, { 3440, 1440 } }) do
      for _, posX in ipairs({ -40, 0, 40 }) do
        local w = openedAt(size[1], size[2], posX)
        local centre = offsetOf(w)
        truthy(centre - WINDOW_WIDTH / 2 >= -size[1] / 2 and centre + WINDOW_WIDTH / 2 <= size[1] / 2,
          size[1] .. "x" .. size[2] .. " posX " .. posX .. " leaves the screen")
      end
    end
  end)

  test("Options: on a small screen the window sits flush with the edge, the least it can cover", function()
    local w = openedAt(1280, 720)
    near(offsetOf(w) - WINDOW_WIDTH / 2, -640, "left edge of the window is the left edge of the screen")
    -- Nothing static clears a 411-unit name on a 1280 screen: this is the honest limit.
    local covered = overlap(w, 13, 1280, 720)
    truthy(covered > 0 and covered < 132, "1280x720 overlap " .. covered .. " is below the 132 the old placement had")
  end)

  test("Options: a long name is covered less than before (356 at 1080p)", function()
    local w = openedAt(1920, 1080)
    truthy(overlap(w, 26, 1920, 1080) < 356, "26-character name overlap " .. overlap(w, 26, 1920, 1080))
  end)

  test("Options: placement is recomputed on every Open from the current position", function()
    local w = openedAt(1920, 1080, 0)
    local first = offsetOf(w)
    w.options.Close()
    w.ns.Set("posX", -30)
    w.options.Open()
    eq(offsetOf(w), -first, "mirrored after the announcement moved left")
  end)

  -- Review N2: the window follows Horizontal position while it is open.
  local function drag(w)
    local window = w.parts.window
    window.scripts.OnDragStart(window)
    window.scripts.OnDragStop(window)
  end

  test("Options: the open window changes side when Horizontal position crosses the middle", function()
    local w = openedAt(1920, 1080, 0)
    truthy(offsetOf(w) < 0, "opens left at posX 0")
    w.ns.Set("posX", -30)
    truthy(offsetOf(w) > 0, "flips right at posX -30")
    eq(overlap(w, 13, 1920, 1080) <= 0, true, "no overlap at -30: " .. overlap(w, 13, 1920, 1080))
    w.ns.Set("posX", 30)
    truthy(offsetOf(w) < 0, "flips left at posX +30")
    eq(overlap(w, 13, 1920, 1080) <= 0, true, "no overlap at +30: " .. overlap(w, 13, 1920, 1080))
  end)

  test("Options: following keeps the window on the screen and does not replay the arrival", function()
    local w = openedAt(1280, 720, 0)
    settle(w)
    eq(w.parts.window.alpha, 1)
    w.ns.Set("posX", -30)
    eq(anyOnUpdate(w), false, "a reposition starts no tween")
    eq(w.parts.window.alpha, 1, "alpha stays at 1")
    local centre = offsetOf(w)
    truthy(centre - WINDOW_WIDTH / 2 >= -640 and centre + WINDOW_WIDTH / 2 <= 640, "stays on the screen")
  end)

  test("Options: other settings do not move the window", function()
    local w = openedAt(1920, 1080, 0)
    local before = offsetOf(w)
    w.ns.Set("scale", 120)
    w.ns.Set("posY", 10)
    eq(offsetOf(w), before)
    eq(#w.parts.window.points, 1, "one anchor")
  end)

  test("Options: Restore defaults moves the open window back to the side for posX 0", function()
    local w = openedAt(1920, 1080, -30)
    truthy(offsetOf(w) > 0, "right while the announcement is left")
    w.ns.RestoreDefaults()
    truthy(offsetOf(w) < 0, "left again at the default position")
  end)

  test("Options: after a manual drag the window no longer follows Horizontal position", function()
    local w = openedAt(1920, 1080, 0)
    local before = offsetOf(w)
    drag(w)
    w.ns.Set("posX", -30)
    eq(offsetOf(w), before, "window stays where the player left it")
    w.ns.Set("posX", 30)
    eq(offsetOf(w), before)
  end)

  test("Options: hiding clears the drag, so the next Open places the window again and it follows again", function()
    local w = openedAt(1920, 1080, 0)
    drag(w)
    w.parts.window:Hide()
    w.ns.Set("posX", -30)
    w.options.Open()
    truthy(offsetOf(w) > 0, "placed on the right at posX -30")
    w.ns.Set("posX", 30)
    truthy(offsetOf(w) < 0, "follows again after the reopen")
  end)

  test("Options: a closed window is not moved by posX changes and nothing is left on OnUpdate", function()
    local w = openedAt(1920, 1080, 0)
    settle(w)
    local before = offsetOf(w)
    w.options.Close()
    w.ns.Set("posX", -30)
    eq(offsetOf(w), before, "hidden window keeps its anchor until the next Open")
    w.options.Open()
    w.ns.Set("posX", 30)
    settle(w)
    drag(w)
    w.options.Close()
    eq(anyOnUpdate(w), false, "no OnUpdate installed")
  end)

  test("Options: posX changes before the window was ever built do nothing", function()
    local w = setup()
    w.ns.Set("posX", -30)
    eq(w.options.Inspect(), nil)
  end)

  -----------------------------------------------------------------------
  -- Chrome fidelity (review m6): wash, highlight, title bar, tab hover,
  -- sliding underline, muted slider values, protected button text
  -----------------------------------------------------------------------

  local function texturesOf(frame, test)
    local found = {}
    for _, child in ipairs(frame.children) do
      if child.kind == "texture" and test(child) then found[#found + 1] = child end
    end
    return found
  end

  local function calledWith(object, method)
    for _, call in ipairs(object.calls) do
      if call[1] == method then return call end
    end
  end

  test("Options: the window has a white 0.035 to black 0.16 vertical wash inside the border", function()
    local w = opened()
    local washes = texturesOf(w.parts.window, function(t) return calledWith(t, "SetGradient") end)
    eq(#washes, 1, "one wash")
    local call = calledWith(washes[1], "SetGradient")
    eq(call[2], "VERTICAL")
    eq(call[3], { r = 0, g = 0, b = 0, a = 0.16 }, "bottom colour")
    eq(call[4], { r = 1, g = 1, b = 1, a = 0.035 }, "top colour")
    eq(washes[1].points, { { "TOPLEFT", 1, -1 }, { "BOTTOMRIGHT", -1, 1 } })
  end)

  test("Options: the gradient colours come from CreateColor when the client has it", function()
    local stub = Stub.new()
    local preset = {}
    for key, value in pairs(stub.globals) do preset[key] = value end
    preset.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a, made = true } end
    local w = boot(FILES, preset)
    w.stub = stub
    w.ns.InitSavedVariables()
    w.ns.Options.Open()
    local washes = texturesOf(w.ns.Options.Inspect().window, function(t) return calledWith(t, "SetGradient") end)
    eq(#washes, 1)
    local call = calledWith(washes[1], "SetGradient")
    eq(call[3], { r = 0, g = 0, b = 0, a = 0.16, made = true })
    eq(call[4], { r = 1, g = 1, b = 1, a = 0.035, made = true })
  end)

  test("Options: a gradient the client refuses falls back to the solid average", function()
    local stub = Stub.new()
    stub.rejectGradient = true
    local preset = {}
    for key, value in pairs(stub.globals) do preset[key] = value end
    local w = boot(FILES, preset)
    w.stub = stub
    w.ns.InitSavedVariables()
    w.options = w.ns.Options
    w.options.Open()
    local solid = texturesOf(w.options.Inspect().window, function(t) return t.colour and t.colour[1] == 0.5 end)
    eq(#solid, 1)
    near(solid[1].colour[4], 0.0975, "average alpha")
  end)

  test("Options: a 1 px white 0.08 highlight sits just under the gold top line", function()
    local w = opened()
    local lights = texturesOf(w.parts.window, function(t) return t.colour and t.colour[1] == 1 and t.colour[4] == 0.08 end)
    eq(#lights, 1)
    eq(lights[1].points, { { "TOPLEFT", 1, -3 }, { "TOPRIGHT", -1, -3 } })
    near(lights[1].height, 768 / 1080, "one physical pixel")
  end)

  test("Options: the title bar starts 2 px below the top, ending 40 px down", function()
    local w = opened()
    local bars = texturesOf(w.parts.window, function(t) return t.colour and t.colour[1] == 1 and t.colour[4] == 0.025 end)
    eq(#bars, 1)
    eq(bars[1].points, { { "TOPLEFT", 1, -2 }, { "TOPRIGHT", -1, -2 } })
    eq(bars[1].height + 2, 40)
  end)

  test("Options: a hovered tab turns white and goes back to muted on leave", function()
    local w = opened()
    settle(w) -- the window's own arrival tween
    local tabs = w.parts.tabs
    local MUTED = { 0.60, 0.60, 0.65 }
    tabs[2]:Fire("OnEnter")
    eq(tabs[2].text.textColour, { 1, 1, 1 }, "hover")
    tabs[2]:Fire("OnLeave")
    eq(tabs[2].text.textColour, MUTED, "left")
    tabs[1]:Fire("OnEnter"); tabs[1]:Fire("OnLeave")
    eq(tabs[1].text.textColour, { 1, 1, 1 }, "the active tab stays white")
    eq(anyOnUpdate(w), false, "hover installs no OnUpdate")
  end)

  test("Options: a hover left over a closing window does not stick", function()
    local w = opened()
    w.parts.tabs[3]:Fire("OnEnter")
    w.options.Close()
    eq(w.parts.tabs[3].text.textColour, { 0.60, 0.60, 0.65 })
  end)

  local function underlineLeft(w) return w.parts.underline.points[1][4] end

  test("Options: one accent underline slides to the chosen tab and drops its OnUpdate", function()
    local w = opened()
    local underline = w.parts.underline
    sameColour(underline.colour, ACCENT, "accent")
    eq({ underline.width, underline.height }, { 76, 2 })
    local anchor = underline.points[1]
    truthy(anchor[2] == w.parts.window, "anchored to the window")
    eq({ anchor[1], anchor[3], anchor[4], anchor[5] }, { "BOTTOMLEFT", "TOPLEFT", 22, -70 }, "under the first tab")
    settle(w) -- the window's own arrival tween
    w.parts.tabs[3].scripts.OnClick(w.parts.tabs[3])
    near(underlineLeft(w), 22, "starts where it was")
    local driver
    for _, frame in ipairs(w.stub.frames) do if frame.scripts.OnUpdate then driver = frame end end
    truthy(driver, "tween driver installed while sliding")
    driver.scripts.OnUpdate(driver, 0.09)
    near(underlineLeft(w), 118, "half way to 14 + 192 + 8")
    driver.scripts.OnUpdate(driver, 0.2)
    near(underlineLeft(w), 214, "arrived")
    eq(anyOnUpdate(w), false, "OnUpdate removed when the slide ends")
  end)

  test("Options: choosing another tab mid-slide continues from where the underline is", function()
    local w = opened()
    settle(w)
    w.parts.tabs[3].scripts.OnClick(w.parts.tabs[3])
    local driver
    for _, frame in ipairs(w.stub.frames) do if frame.scripts.OnUpdate then driver = frame end end
    driver.scripts.OnUpdate(driver, 0.09)
    w.parts.tabs[1].scripts.OnClick(w.parts.tabs[1])
    near(underlineLeft(w), 118, "no jump")
    settle(w)
    near(underlineLeft(w), 22, "ends under the first tab")
  end)

  test("Options: closing mid-slide leaves the underline under the active tab and no OnUpdate", function()
    local w = opened()
    settle(w)
    w.parts.tabs[2].scripts.OnClick(w.parts.tabs[2])
    w.options.Close()
    near(underlineLeft(w), 14 + 96 + 8, "snapped under the active tab")
    settle(w)
    eq(anyOnUpdate(w), false)
  end)

  test("Options: slider values use the muted 11 px font and keep the muted colour", function()
    local w = opened()
    local record = rowFor(w, "scale")
    truthy(record.valueText.fontObject == w.stub.fonts.ZonerFontMuted, "value font")
    eq(w.stub.fonts.ZonerFontMuted.font.size, 11)
    eq(record.valueText.textColour, { 0.60, 0.60, 0.65 })
  end)

  test("Options: button text is one line that cannot wrap", function()
    local w = opened()
    for _, button in ipairs({ rowFor(w, "mode").control, rowFor(w, "frequency").control, w.parts.preview, w.parts.restore, w.parts.close }) do
      eq(calledWith(button.text, "SetWordWrap"), { "SetWordWrap", false })
      eq(calledWith(button.text, "SetMaxLines"), { "SetMaxLines", 1 })
    end
  end)

  test("Options: nothing leaves an OnUpdate installed when the window is idle", function()
    local w = opened()
    settle(w)
    eq(anyOnUpdate(w), false, "after Open")
    for _, tab in ipairs(w.parts.tabs) do
      tab:Fire("OnEnter"); tab.scripts.OnClick(tab); tab:Fire("OnLeave")
    end
    settle(w)
    eq(anyOnUpdate(w), false, "after tab changes")
    w.options.Close()
    settle(w)
    eq(anyOnUpdate(w), false, "after Close")
  end)

  -----------------------------------------------------------------------
  -- Open / Close / Toggle / arrival tween
  -----------------------------------------------------------------------

  test("Options: Open, Close and Toggle are idempotent", function()
    local w = setup()
    w.options.Open(); w.options.Open()
    eq(w.options.IsOpen(), true)
    w.options.Close(); w.options.Close()
    eq(w.options.IsOpen(), false)
    w.options.Toggle()
    eq(w.options.IsOpen(), true)
    w.options.Toggle()
    eq(w.options.IsOpen(), false)
    eq(#w.stub.globals.UISpecialFrames, 1, "registered with ESC once")
    local window = w.options.Inspect().window
    window.scripts.OnHide(window) -- what ESC does ends in Hide; a repeat must be harmless
  end)

  test("Options: ESC (Hide on the frame) closes it", function()
    local w = opened()
    w.parts.window:Hide()
    eq(w.options.IsOpen(), false)
  end)

  test("Options: arrival is a 0.14 s alpha tween that removes its OnUpdate", function()
    local w = setup()
    eq(anyOnUpdate(w), false, "no OnUpdate before anything moves")
    w.options.Open()
    local window = w.options.Inspect().window
    eq(window.alpha, 0)
    local driver
    for _, frame in ipairs(w.stub.frames) do if frame.scripts.OnUpdate then driver = frame end end
    truthy(driver, "tween driver")
    driver.scripts.OnUpdate(driver, 0.07)
    near(window.alpha, 0.5, "half way")
    w.options.Open() -- already open: must not restart the arrival
    near(window.alpha, 0.5, "re-Open keeps the alpha")
    driver.scripts.OnUpdate(driver, 0.1)
    eq(window.alpha, 1)
    eq(anyOnUpdate(w), false, "OnUpdate removed when the tween ends")
    w.options.Close()
    eq(window.alpha, 1, "a hidden window is left at full alpha")
  end)

  -----------------------------------------------------------------------
  -- Controls write through ns.Set
  -----------------------------------------------------------------------

  test("Options: toggles write booleans and show the stored value", function()
    local w = opened()
    local record = rowFor(w, "suppressDungeon")
    eq(record.fill.shown, false)
    click(record)
    eq(w.sets, { { "suppressDungeon", true } })
    eq(w.ns.Get("suppressDungeon"), true)
    eq(record.fill.shown, true)
    click(record)
    eq(w.ns.Get("suppressDungeon"), false)
    eq(record.fill.shown, false)
  end)

  test("Options: sliders snap to the schema step, clamp, and format", function()
    local w = opened()
    local textSize = rowFor(w, "textSize")
    eq(textSize.valueText.text, "100%")
    eq(textSize.control.value, 100)
    slide(textSize, 104.7)
    eq(w.sets[#w.sets], { "textSize", 1.05 })
    truthy(w.sets[#w.sets][2] == 1.05, "exactly 1.05, no float noise")
    eq(textSize.valueText.text, "105%")
    slide(textSize, 400) -- beyond the range: ns.Set clamps
    eq(w.ns.Get("textSize"), 1.5)
    eq(textSize.valueText.text, "150%")
    eq(textSize.control.value, 150)

    local fadeIn = rowFor(w, "fadeIn")
    eq(fadeIn.valueText.text, "0.8 s")
    slide(fadeIn, 0.3)
    truthy(w.sets[#w.sets][2] == 0.3, "0.3 exactly")
    eq(fadeIn.valueText.text, "0.3 s")
    slide(rowFor(w, "duration"), 3.3)
    truthy(w.sets[#w.sets][2] == 3.5, "snaps to the 0.5 step")
    eq(rowFor(w, "duration").valueText.text, "3.5 s")

    slide(rowFor(w, "posX"), -12.4)
    eq(w.sets[#w.sets], { "posX", -12 })
    eq(rowFor(w, "posX").valueText.text, "-12%")
    eq(rowFor(w, "posY").valueText.text, "22%")
    eq(rowFor(w, "scale").valueText.text, "100%")
    eq(rowFor(w, "opacity").valueText.text, "100%")
    slide(rowFor(w, "opacity"), 5)
    eq(w.ns.Get("opacity"), 0.2, "opacity floor")
    eq(rowFor(w, "opacity").valueText.text, "20%")

    local cooldown = rowFor(w, "cooldown")
    eq(cooldown.valueText.text, "30 s")
    slide(cooldown, 0)
    eq(cooldown.valueText.text, "Off")
    slide(cooldown, 125)
    eq({ w.ns.Get("cooldown"), cooldown.valueText.text }, { 120, "120 s" })
  end)

  test("Options: a slider refresh does not write back", function()
    local w = opened()
    w.sets = {}
    w.ns.Set("textSize", 1.2) -- external change refreshes the control through SetValue
    eq(#w.sets, 1, "only the external Set, no echo from the control")
  end)

  test("Options: cycles move forward on left click, backward on right click, and wrap", function()
    local w = opened()
    local design = parseDesign()
    local record = rowFor(w, "mode")
    local button = record.control
    local names = nil
    for _, spec in ipairs(design.look) do if spec.key == "mode" then names = spec.names end end
    eq(names, { "Cinematic", "Minimal", "Disabled" })
    eq(buttonText(button), "Cinematic")
    local seen = {}
    for _ = 1, 3 do
      button.scripts.OnClick(button, "LeftButton")
      seen[#seen + 1] = buttonText(button)
    end
    eq(seen, { "Minimal", "Disabled", "Cinematic" })
    button.scripts.OnClick(button, "RightButton")
    eq({ w.ns.Get("mode"), buttonText(button) }, { "disabled", "Disabled" })
    click(record) -- a click on the row itself also moves forward
    eq({ w.ns.Get("mode"), buttonText(button) }, { "cinematic", "Cinematic" })

    local frequency = rowFor(w, "frequency")
    local expected
    for _, spec in ipairs(design.timing) do if spec.key == "frequency" then expected = spec.names end end
    eq(#expected, 3)
    local sequence = { buttonText(frequency.control) }
    for _ = 1, 2 do
      frequency.control.scripts.OnClick(frequency.control, "LeftButton")
      sequence[#sequence + 1] = buttonText(frequency.control)
    end
    eq(sequence, expected, "frequency names follow DESIGN 8.2 in order")
    eq(w.ns.Get("frequency"), "character")
  end)

  test("Options: Emblem is greyed while Decorative elements is off", function()
    local w = opened()
    local emblem, decor = rowFor(w, "showEmblem"), rowFor(w, "showDecor")
    eq({ emblem.disabled, emblem.control.alpha }, { false, 1 })
    click(decor)
    eq(w.ns.Get("showDecor"), false)
    eq({ emblem.disabled, emblem.control.alpha }, { true, 0.4 })
    truthy(emblem.labelText.textColour[1] < 0.6, "label dimmed")
    click(emblem)
    eq(w.ns.Get("showEmblem"), true, "a greyed toggle ignores clicks")
    emblem.frame:Fire("OnEnter")
    w.flush()
    eq(w.stub.tooltip.lines[2].text, "Shows a small emblem in the middle of the divider. Needs Decorative elements.", "tooltip still shown while greyed")
    click(decor) -- back on
    eq({ emblem.disabled, emblem.control.alpha }, { false, 1 })
    click(emblem)
    eq(w.ns.Get("showEmblem"), false)
  end)

  -----------------------------------------------------------------------
  -- Live preview
  -----------------------------------------------------------------------

  test("Options: three rapid Look changes replay the preview once, 0.5 s after the last", function()
    local w = opened()
    local record = rowFor(w, "showTerritory")
    click(record); click(record); click(record)
    eq(timersOf(w, 0.5), 3)
    eq(w.previews, 0, "nothing before the debounce")
    w.flush()
    eq(w.previews, 1)
  end)

  test("Options: a later change keeps postponing; only the newest timer fires", function()
    local w = opened()
    click(rowFor(w, "showTerritory"))
    w.flush()
    eq(w.previews, 1)
    click(rowFor(w, "showLevels"))
    local first = w.timers[1].fn
    click(rowFor(w, "showDanger"))
    first() -- the older timer fires first and must do nothing
    eq(w.previews, 1)
    w.timers[2].fn()
    eq(w.previews, 2)
  end)

  test("Options: Timing changes preview, Behaviour changes do not, nor do no-op changes", function()
    local w = opened()
    slide(rowFor(w, "cooldown"), 60)
    eq(timersOf(w, 0.5), 1, "Timing slider")
    w.flush()
    w.previews = 0
    click(rowFor(w, "suppressRaid"))
    click(rowFor(w, "hideNativeZoneText"))
    eq(timersOf(w, 0.5), 0, "Behaviour toggles")
    slide(rowFor(w, "cooldown"), 60) -- same value again
    eq(timersOf(w, 0.5), 0, "unchanged value")
    w.flush()
    eq(w.previews, 0)
  end)

  test("Options: switching to Disabled does not preview; other mode changes do", function()
    local w = opened()
    local mode = rowFor(w, "mode").control
    mode.scripts.OnClick(mode, "RightButton") -- cinematic -> disabled
    eq(w.ns.Get("mode"), "disabled")
    eq(timersOf(w, 0.5), 0)
    mode.scripts.OnClick(mode, "LeftButton") -- disabled -> cinematic
    eq(timersOf(w, 0.5), 1)
  end)

  test("Options: the debounced live preview is silent, the Preview button is not", function()
    local w = opened()
    click(rowFor(w, "showLevels"))
    w.flush()
    eq(w.previewSilent, true, "live preview asks Preview to stay quiet")
    w.parts.preview.scripts.OnClick(w.parts.preview)
    eq(w.previewSilent, nil, "the button is an explicit preview")
  end)

  test("Options: the Preview button replays at once and cancels a pending replay", function()
    local w = opened()
    click(rowFor(w, "showLevels"))
    w.parts.preview.scripts.OnClick(w.parts.preview)
    eq(w.previews, 1, "instant")
    w.flush()
    eq(w.previews, 1, "the debounced replay was superseded")
  end)

  test("Options: Preview works from every tab (it is a footer button, not a row)", function()
    local w = opened()
    for index = 1, 3 do
      w.parts.tabs[index].scripts.OnClick(w.parts.tabs[index])
      w.parts.preview.scripts.OnClick(w.parts.preview)
    end
    eq(w.previews, 3)
  end)

  -----------------------------------------------------------------------
  -- Confirm pattern
  -----------------------------------------------------------------------

  local function buttonRows(w)
    local rows = {}
    for _, record in ipairs(w.parts.rows) do
      if record.kind == "button" then rows[record.tab] = record end
    end
    return rows
  end

  test("Options: Restore defaults needs a second click inside 4 s", function()
    local w = opened()
    local restore = w.parts.restore
    w.ns.Set("scale", 1.5)
    w.printed = {}
    restore.scripts.OnClick(restore)
    eq(buttonText(restore), "Click again to confirm")
    eq(restore.forcedBorder, DANGER)
    settle(w)
    sameColour(borderColour(restore), DANGER, "red border after the tween")
    eq(timersOf(w, 4), 1)
    eq(w.ns.Get("scale"), 1.5, "the first click changes nothing")
    restore.scripts.OnClick(restore)
    eq(w.ns.Get("scale"), 1.0)
    eq(w.lines(), { "Settings are back to their defaults." }, "exactly one confirmation, printed by ns.RestoreDefaults")
    eq(buttonText(restore), "Restore defaults")
    eq(restore.forcedBorder, nil)
    settle(w)
    sameColour(borderColour(restore), { 0.18, 0.18, 0.21 }, "border back to rest")
  end)

  test("Options: an unconfirmed Restore defaults reverts after 4 s and changes nothing", function()
    local w = opened()
    local restore = w.parts.restore
    w.ns.Set("scale", 1.5)
    restore.scripts.OnClick(restore)
    w.flush()
    eq(buttonText(restore), "Restore defaults")
    eq(restore.forcedBorder, nil)
    eq(w.ns.Get("scale"), 1.5)
    restore.scripts.OnClick(restore) -- after expiry the next click arms again, it does not perform
    eq(buttonText(restore), "Click again to confirm")
    eq(w.ns.Get("scale"), 1.5)
  end)

  test("Options: a stale timer cannot revert a newer confirm state", function()
    local w = opened()
    local restore = w.parts.restore
    restore.scripts.OnClick(restore)          -- arm; timer A
    local timerA = w.timers[#w.timers].fn
    restore.scripts.OnClick(restore)          -- perform
    restore.scripts.OnClick(restore)          -- arm again; timer B
    local timerB = w.timers[#w.timers].fn
    timerA()
    eq(buttonText(restore), "Click again to confirm", "timer A is stale")
    timerB()
    eq(buttonText(restore), "Restore defaults", "timer B is current")
    timerB() -- a repeat is harmless
    eq(buttonText(restore), "Restore defaults")
  end)

  test("Options: the footer and the Reset row are one action with one confirm state", function()
    local w = opened()
    local rows = buttonRows(w)
    local reset, restore = rows.behaviour.control, w.parts.restore
    eq(buttonText(reset), "Put every setting back to its default")
    w.ns.Set("opacity", 0.5)
    restore.scripts.OnClick(restore)
    eq(buttonText(reset), "Click again to confirm", "both buttons show the armed state")
    reset.scripts.OnClick(reset)
    eq(w.ns.Get("opacity"), 1.0, "second click on the other button performs")
    eq({ buttonText(reset), buttonText(restore) }, { "Put every setting back to its default", "Restore defaults" })
  end)

  test("Options: Reset zone history confirms, forgets, and is independent of Restore defaults", function()
    local w = opened()
    local forget = buttonRows(w).timing.control
    w.ns.state.charVisited["n:A"] = true
    w.ns.state.charVisited["n:B"] = true
    w.ns.Set("scale", 1.5)
    w.printed = {}
    forget.scripts.OnClick(forget)
    eq(buttonText(forget), "Click again to confirm")
    eq(buttonText(w.parts.restore), "Restore defaults", "the other action is not armed")
    eq(next(w.ns.state.charVisited) ~= nil, true, "nothing forgotten yet")
    forget.scripts.OnClick(forget)
    eq(next(w.ns.state.charVisited), nil)
    eq(w.lines(), { "Forgot 2 zones this character had visited." })
    eq(w.ns.Get("scale"), 1.5, "settings untouched")
    eq(buttonText(forget), "Forget the zones this character has visited")
  end)

  test("Options: closing the window disarms a pending confirmation", function()
    local w = opened()
    local restore = w.parts.restore
    restore.scripts.OnClick(restore)
    w.options.Close()
    eq(buttonText(restore), "Restore defaults")
    w.options.Open()
    w.ns.Set("scale", 1.5)
    restore.scripts.OnClick(restore)
    eq(w.ns.Get("scale"), 1.5, "after reopening the first click only arms")
  end)

  test("Options: a button border tweens to the accent on hover and back", function()
    local w = opened()
    local restore = w.parts.restore
    restore:Fire("OnEnter")
    settle(w)
    sameColour(borderColour(restore), ACCENT, "hover")
    restore:Fire("OnLeave")
    settle(w)
    sameColour(borderColour(restore), { 0.18, 0.18, 0.21 }, "rest")
    eq(anyOnUpdate(w), false)
  end)

  -----------------------------------------------------------------------
  -- Refresh from outside
  -----------------------------------------------------------------------

  test("Options: an open window follows external setting changes", function()
    local w = opened()
    w.ns.SetMode("minimal") -- what /zoner minimal does
    eq(buttonText(rowFor(w, "mode").control), "Minimal")
    w.ns.Set("textSize", 1.2)
    eq(rowFor(w, "textSize").valueText.text, "120%")
    w.ns.Set("suppressDungeon", true)
    eq(rowFor(w, "suppressDungeon").fill.shown, true)
    w.ns.RestoreDefaults()
    eq(buttonText(rowFor(w, "mode").control), "Cinematic")
    eq(rowFor(w, "textSize").valueText.text, "100%")
    eq(rowFor(w, "suppressDungeon").fill.shown, false)
  end)

  test("Options: a window reopened after changes while closed shows current values", function()
    local w = opened()
    w.options.Close()
    w.ns.Set("opacity", 0.5)
    w.ns.Set("subzones", true)
    w.options.Open()
    eq(rowFor(w, "opacity").valueText.text, "50%")
    eq(rowFor(w, "subzones").fill.shown, true)
  end)

  -----------------------------------------------------------------------
  -- Tooltips and hover
  -----------------------------------------------------------------------

  test("Options: tooltip appears after 0.3 s on ANCHOR_RIGHT with a white title and muted wrapped body", function()
    local w = opened()
    local record = rowFor(w, "opacity")
    record.frame:Fire("OnEnter")
    eq(record.frame.tint.shown, true, "row hover tint")
    eq(timersOf(w, 0.3), 1)
    eq(w.stub.tooltip.shown, false, "not before the delay")
    w.flush()
    local tooltip = w.stub.tooltip
    eq(tooltip.shown, true)
    eq(tooltip.anchor, "ANCHOR_RIGHT")
    truthy(tooltip.owner == record.frame, "owner")
    eq(tooltip.lines[1], { text = "Opacity", colour = { 1, 1, 1 }, title = true })
    eq(tooltip.lines[2].text, "How solid the announcement is. Lower it to make it more subtle.")
    eq(tooltip.lines[2].wrap, true)
    truthy(tooltip.lines[2].colour[1] < 0.7, "muted body")
    record.frame:Fire("OnLeave")
    eq(tooltip.shown, false)
    eq(record.frame.tint.shown, false)
  end)

  test("Options: leaving before 0.3 s shows nothing, and a stale hover cannot show an old row", function()
    local w = opened()
    local a, b = rowFor(w, "scale"), rowFor(w, "posX")
    a.frame:Fire("OnEnter")
    a.frame:Fire("OnLeave")
    b.frame:Fire("OnEnter")
    w.flush()
    truthy(w.stub.tooltip.owner == b.frame, "only the current row shows")
    eq(w.stub.tooltip.lines[1].text, "Horizontal position")
    b.frame:Fire("OnLeave")
    w.flush()
    eq(w.stub.tooltip.shown, false)
  end)

  test("Options: a control inside a row reports the hover to its row", function()
    local w = opened()
    local record = rowFor(w, "cooldown")
    record.control:Fire("OnEnter")
    eq(record.frame.tint.shown, true)
    w.flush()
    eq(w.stub.tooltip.lines[1].text, "Cooldown")
    record.control:Fire("OnLeave")
    eq(w.stub.tooltip.shown, false)
  end)

  test("Options: closing the window removes its tooltip", function()
    local w = opened()
    local record = rowFor(w, "mode")
    record.frame:Fire("OnEnter")
    w.flush()
    eq(w.stub.tooltip.shown, true)
    w.options.Close()
    eq(w.stub.tooltip.shown, false)
    eq(record.frame.tint.shown, false)
  end)

  test("Options: a tooltip that is not ours is left alone", function()
    local w = opened()
    local record = rowFor(w, "mode")
    record.frame:Fire("OnEnter")
    w.flush()
    w.stub.tooltip:SetOwner(w.stub.globals.UIParent, "ANCHOR_CURSOR") -- another add-on took it
    w.stub.tooltip.shown = true
    record.frame:Fire("OnLeave")
    eq(w.stub.tooltip.shown, true)
  end)

  -----------------------------------------------------------------------
  -- Tabs and scrolling
  -----------------------------------------------------------------------

  test("Options: tabs show one page at a time with an accent underline", function()
    local w = opened()
    local parts = w.parts
    eq({ parts.pages[1].scroll.shown, parts.pages[2].scroll.shown, parts.pages[3].scroll.shown }, { true, false, false })
    parts.tabs[3].scripts.OnClick(parts.tabs[3])
    eq({ parts.pages[1].scroll.shown, parts.pages[2].scroll.shown, parts.pages[3].scroll.shown }, { false, false, true })
    eq(parts.tabs[3].text.textColour, { 1, 1, 1 })
    eq(parts.tabs[1].text.textColour, { 0.60, 0.60, 0.65 })
    eq({ parts.pages[3].scroll.points[1][2], parts.pages[3].scroll.points[1][3] }, { 14, -80 })
    eq({ parts.pages[3].scroll.points[2][2], parts.pages[3].scroll.points[2][3] }, { -22, 40 })
  end)

  test("Options: rows are 30 px apart and every page fits or scrolls inside its clamp", function()
    local w = opened()
    for _, record in ipairs(w.parts.rows) do
      eq(record.frame.height, 30, "row height")
    end
    local look = rowsOfTab(w, "look")
    eq(look[2].frame.points[1], { "TOPLEFT", 0, -30 })
    local page = w.parts.pages[1]
    eq(page.range, 0, "14 rows exactly fill the 420 px viewport")
    eq(page.bar.shown, false, "no scroll bar when nothing overflows")
    page.range = 60 -- as if a row had been added
    page.scroll.scripts.OnMouseWheel(page.scroll, -1)
    eq({ page.offset, page.scroll.verticalScroll, page.bar.shown }, { 30, 30, true })
    page.scroll.scripts.OnMouseWheel(page.scroll, -5)
    eq(page.offset, 60, "clamped at the end")
    page.scroll.scripts.OnMouseWheel(page.scroll, 9)
    eq(page.offset, 0, "clamped at the start")
  end)

  -----------------------------------------------------------------------
  -- Hygiene
  -----------------------------------------------------------------------

  test("Options: loading and using the window creates no globals", function()
    local w = opened()
    eq(w.leaked, { "Zoner" })
    local allowed = { Zoner = true, ZonerDB = true, ZonerCharDB = true }
    local record = rowFor(w, "showLevels")
    click(record)
    w.parts.restore.scripts.OnClick(w.parts.restore)
    w.flush()
    w.options.Toggle(); w.options.Toggle()
    for key in pairs(w.env) do
      if not w.baseline[key] and not allowed[key] then error("unexpected global: " .. tostring(key)) end
    end
  end)

  test("Options: Events launcher calls an Options.Open that exists", function()
    local w = setup()
    eq(type(w.options.Open), "function")
    eq({ type(w.options.Close), type(w.options.Toggle), type(w.options.IsOpen) }, { "function", "function", "function" })
  end)
end
