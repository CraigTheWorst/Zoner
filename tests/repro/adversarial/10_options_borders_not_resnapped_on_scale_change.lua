-- FIXED in wave 6 (T24): regression test in tests/scenarios/s97_wave6.lua; this script now exits 0.
-- F-10 (minor, cosmetic): Options.lua snaps its hairline borders to whole physical pixels (snapPanels) only in the
-- window's OnShow. UI_SCALE_CHANGED / DISPLAY_SIZE_CHANGED are never handled there, so changing the UI scale (or
-- the resolution) while the window is open leaves every border at the old size in UI units: at scale 0.6 a "1 px"
-- border is 0.6 physical px. Options.lua:972-1031 (OnShow does the snap, nothing else calls snapPanels).
-- Run: luajit tests/repro/adversarial/10_options_borders_not_resnapped_on_scale_change.lua   (exit 1 = defect present)
local T = dofile("tests/harness/check.lua")
local P = dofile("tests/harness/probe.lua")

T.test("an open settings window keeps one-pixel borders after the UI scale changes", function()
  local h = P.world(T)
  h:advance(30)
  h.ns.Options.Open()
  h:advance(1)
  local window = h.ns.Options.Inspect().window
  local function borderWidth()
    for _, object in ipairs(h.objects) do
      if object.kind == "Texture" and object.parent == window and object.width and object.width > 0 and object.width < 3 then
        return object.width
      end
    end
  end
  h:setScreen(1920, 1080, 0.6)
  h:emit("UI_SCALE_CHANGED")
  h:advance(0.1)
  local onePixel = (768 / 1080) / window:GetEffectiveScale()
  print(string.format("border %.4f UI units, one physical pixel is %.4f", borderWidth(), onePixel))
  T.near(borderWidth(), onePixel, 1e-6, "border width after the scale change")
end)
T.finish("adversarial 10")
