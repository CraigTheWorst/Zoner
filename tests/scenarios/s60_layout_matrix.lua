-- Scenario: resolution x UI scale layout matrix. AUTOMATED layout math under two
-- stated models of UIParent size (the real mapping is NEEDS-INGAME, so both are run):
--   units768: UIParent height = 768 / uiScale        (Blizzard's reference height)
--   pixel:    UIParent height = physicalHeight / uiScale
-- Run: luajit tests/scenarios/s60_layout_matrix.lua
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")

local RESOLUTIONS = { { 1280, 720 }, { 1920, 1080 }, { 2560, 1440 }, { 3840, 2160 }, { 3440, 1440 } }
local SCALES = { 0.64, 1.0, 1.2 }
local MODELS = { "units768", "pixel" }
local LONG_NAME = "The Eastern Plaguelands: Light's Hope Chapel Approach and Beyond"

-- Horizontal and vertical extent of one child relative to the frame centre.
local function extent(child)
  local point, _, _, x, y = child:GetPoint(1)
  local width, height = child.width, child.height
  if child.kind == "FontString" then
    width = child:GetStringWidth()
    if child.wordWrap and child.width > 0 then width = math.min(width, child.width) end
    height = child:GetStringHeight()
  end
  local left, right = x - width / 2, x + width / 2
  if point == "RIGHT" then left, right = x - width, x elseif point == "LEFT" then left, right = x, x + width end
  return left, right, y - height / 2, y + height / 2
end

local function layout(opts, zone, settings)
  local h = P.world(T, opts)
  h.ns.Set("cooldown", 0)
  for key, value in pairs(settings or {}) do h.ns.Set(key, value) end
  if zone then h:advance(10); h:visit(zone) end
  h:advance(3.5)
  return h
end

local function nameSize(h)
  local largest
  for _, child in ipairs(P.announcerFrame(h).children) do
    if child.kind == "FontString" and child:IsVisible() and (not largest or child.fontSize > largest) then
      largest = child.fontSize
    end
  end
  return largest
end

local function nameString(h, zone)
  for _, child in ipairs(P.announcerFrame(h).children) do
    if child.kind == "FontString" and child.text == zone then return child end
  end
end

for _, model in ipairs(MODELS) do
  for _, res in ipairs(RESOLUTIONS) do
    for _, scale in ipairs(SCALES) do
      local label = ("%s %dx%d ui%.2f"):format(model, res[1], res[2], scale)
      local opts = { width = res[1], height = res[2], uiScale = scale, uiModel = model }

      T.test("layout fits the screen and is anchored by percent: " .. label, function()
        for _, zone in ipairs({ false, LONG_NAME }) do
          local h = layout(opts, zone or nil)
          local ui = h.env.UIParent
          local frame = P.announcerFrame(h)
          local _, _, _, ox, oy = frame:GetPoint(1)
          T.near(ox, 0, 1e-6, "posX 0 is centred")
          T.near(oy, 0.22 * ui.height, 1e-6, "posY 22 percent of UIParent height")
          for _, child in ipairs(frame.children) do
            if child:IsVisible() and (child.kind == "Texture" or child.text ~= "") then
              local left, right, bottom, top = extent(child)
              T.truthy(ox + left >= -ui.width / 2 - 1e-6 and ox + right <= ui.width / 2 + 1e-6,
                ("child %s outside horizontally [%g, %g] of %g"):format(tostring(child.text or child.texture), ox + left, ox + right, ui.width))
              T.truthy(oy + bottom >= -ui.height / 2 - 1e-6 and oy + top <= ui.height / 2 + 1e-6,
                ("child %s outside vertically"):format(tostring(child.text or child.texture)))
            end
          end
        end
      end)

      T.test("text stays legible in physical pixels: " .. label, function()
        local h = layout(opts)
        local ui = h.env.UIParent
        local pixelsPerUnit = res[2] / ui.height
        local name = nameSize(h)
        T.truthy(name, "name text found")
        T.truthy(name * pixelsPerUnit >= 20, ("name %.1f px"):format(name * pixelsPerUnit))
        for _, child in ipairs(P.announcerFrame(h).children) do
          if child.kind == "FontString" and child.text ~= "" and child:IsVisible() then
            T.truthy(child.fontSize * pixelsPerUnit >= 11, ("%s is %.1f px"):format(child.text, child.fontSize * pixelsPerUnit))
          end
        end
      end)
    end
  end
end

T.test("proportional sizing: name height relative to the screen is constant wherever no clamp applies", function()
  local checked, clamped = 0, 0
  for _, model in ipairs(MODELS) do
    for _, scale in ipairs(SCALES) do
      local ratios = {}
      for _, res in ipairs(RESOLUTIONS) do
        -- a short name, so the fit-to-width shrink never applies
        local h = layout({ width = res[1], height = res[2], uiScale = scale, uiModel = model }, "Elk")
        local size = nameSize(h)
        if size <= 24.0001 or size >= 127.9999 then
          clamped = clamped + 1
        else
          ratios[#ratios + 1] = size / h.env.UIParent.height
        end
      end
      for index = 2, #ratios do T.near(ratios[index], ratios[1], 1e-6, model .. " ui" .. scale); checked = checked + 1 end
    end
  end
  T.truthy(checked >= 8, "enough unclamped combinations compared: " .. checked .. " (clamped " .. clamped .. ")")
end)

T.test("units768 model: layout in UI units is identical across resolutions of one aspect ratio", function()
  local a = layout({ width = 1920, height = 1080, uiScale = 1.0 })
  local b = layout({ width = 3840, height = 2160, uiScale = 1.0 })
  local childrenA, childrenB = P.announcerFrame(a).children, P.announcerFrame(b).children
  T.eq(#childrenA, #childrenB)
  for index, child in ipairs(childrenA) do
    T.near(childrenB[index].fontSize, child.fontSize, 1e-6, "font size " .. index)
    T.near(childrenB[index].width, child.width, 1e-6, "width " .. index)
  end
end)

T.test("overall scale and text size settings scale the composition proportionally", function()
  local base = nameSize(layout({}, nil, { scale = 1.0, textSize = 1.0 }))
  T.near(nameSize(layout({}, nil, { scale = 1.5 })) / base, 1.5, 0.01, "scale 1.5")
  T.near(nameSize(layout({}, nil, { textSize = 1.2 })) / base, 1.2, 0.01, "textSize 1.2")
  T.near(nameSize(layout({}, nil, { scale = 0.5 })) / base, 0.5, 0.01, "scale 0.5 (above the 24-unit floor?)")
end)

-- MOD reconciliation (fix wave 2, finding m3): the stack is now kept on screen, so the anchor equals the
-- requested percentage UNLESS the stack would leave the screen, in which case it is pulled back by the
-- smallest amount. The zero and moderate cases still map exactly; the extremes may only move TOWARDS the
-- centre, never away, and never beyond what is needed (< one stack extent).
T.test("screen position percent maps to UIParent fractions; extremes are only clamped towards the centre", function()
  for _, case in ipairs({ { 40, 45 }, { -40, -45 }, { 0, 0 }, { 17, -9 } }) do
    local h = layout({ width = 3440, height = 1440 }, nil, { posX = case[1], posY = case[2] })
    local ui = h.env.UIParent
    local _, _, _, x, y = P.announcerFrame(h):GetPoint(1)
    local wantX, wantY = case[1] / 100 * ui.width, case[2] / 100 * ui.height
    if case[1] == 0 and case[2] == 0 then
      T.near(x, wantX, 1e-6, "x"); T.near(y, wantY, 1e-6, "y")
    end
    -- clamping may only pull towards the centre (same sign or zero, never larger in magnitude)
    T.truthy(math.abs(x) <= math.abs(wantX) + 1e-6, "x is not pushed outwards")
    T.truthy(math.abs(y) <= math.abs(wantY) + 1e-6, "y is not pushed outwards")
    T.truthy(x == 0 or wantX == 0 or (x > 0) == (wantX > 0), "x keeps its side")
    T.truthy(math.abs(x) >= math.abs(wantX) - 0.5 * ui.width, "x is not pulled by more than half the screen")
  end
  -- a moderate request with a short name is honoured exactly (nothing to clamp)
  local h = layout({ width = 1920, height = 1080 }, nil, { posX = 10, posY = 10 })
  local ui = h.env.UIParent
  local _, _, _, x, y = P.announcerFrame(h):GetPoint(1)
  T.near(x, 0.10 * ui.width, 1e-6, "moderate x exact"); T.near(y, 0.10 * ui.height, 1e-6, "moderate y exact")
end)

T.test("changing resolution and UI scale mid-session relayouts to the same result as a fresh start", function()
  local live = P.world(T, { width = 1920, height = 1080, uiScale = 1.0 })
  live.ns.Set("cooldown", 0); live:advance(10)
  live:setScreen(3440, 1440, 0.64)
  live:emit("DISPLAY_SIZE_CHANGED"); live:emit("UI_SCALE_CHANGED")
  live:visit("Westfall"); live:advance(3.5)
  local fresh = layout({ width = 3440, height = 1440, uiScale = 0.64 }, "Westfall")
  T.near(nameSize(live), nameSize(fresh), 1e-6)
  local _, _, _, lx, ly = P.announcerFrame(live):GetPoint(1)
  local _, _, _, fx, fy = P.announcerFrame(fresh):GetPoint(1)
  T.near(ly, fy, 1e-6); T.near(lx, fx, 1e-6)
end)

T.test("relayout during an announcement picks up a new screen immediately", function()
  local h = P.world(T)
  h:advance(1.5)
  local before = nameSize(h)
  h:setScreen(1920, 1080, 0.64)
  h:emit("UI_SCALE_CHANGED"); h:advance(0.05)
  T.truthy(nameSize(h) > before, ("name %.1f -> %.1f after UI scale 1.0 -> 0.64"):format(before, nameSize(h)))
  h:advance(20); h:idle()
end)

T.test("a very long name shrinks or wraps instead of overflowing, at every resolution", function()
  for _, res in ipairs(RESOLUTIONS) do
    local h = layout({ width = res[1], height = res[2] }, LONG_NAME)
    local fontString = nameString(h, LONG_NAME)
    T.truthy(fontString, "long name drawn at " .. res[1])
    local width = fontString:GetStringWidth()
    if fontString.wordWrap then width = math.min(width, fontString.width) end
    T.truthy(width <= h.env.UIParent.width, "name wider than the screen at " .. res[1])
  end
end)

T.finish("s60 layout matrix")
