# Zoner previews — SIMULATED

**Every image in this folder is a SIMULATED PREVIEW, not an in-game screenshot.** Each one carries the caption
"SIMULATED PREVIEW — not an in-game screenshot" in the bottom-left corner. Nothing here was rendered by the WoW Forever
client. The backdrops are procedural illustrations (layered gradients, noise, silhouettes) and are obviously not game art.

## How they are produced

```
/usr/bin/python3 tools/render_preview.py        # from the project root; needs luajit and Pillow; takes about 20 s
/usr/bin/python3 tools/check_design_copy.py     # optional: labels, tooltips, strings and palette against DESIGN 4, 8, 9
```

* **Layout comes from the real add-on code.** `tools/dump_layout.lua` loads `Locale, Core, Zone, Design, Announcer`
  (and `Rules, Options` for the settings window) into a fake client exactly like `tests/unit/run_unit.lua`
  (`loadfile` + `setfenv`, `tests/unit/stub_frames.lua`), calls the real `Announcer.Show`, drives the real `OnUpdate`, and
  dumps what the code decided: font face and height, wrapped lines, colours, shadow colour and offset, anchors, texture
  sizes, texture coordinates, alpha. Timeline, FitName, ComputeMetrics, ChooseFont and the palette are the code's own.
* **Text is measured with the shipped TTFs.** luajit cannot read a TTF, so `GetStringWidth/Height` ask Python over a
  pipe (`tools/preview_bridge.py`); Pillow answers from `addon/Zoner/Fonts/*.ttf` (Cinzel Bold, Cinzel Regular, IM Fell
  English Italic) at a 1000 px em. Line height is the font's ascent + descent.
* **Rasterising** is Pillow (`tools/preview_compose.py`): the real TTFs, the real `Media/*.tga` tinted with the code's
  vertex colours, an `OUTLINE` stand-in of 1 px at 1080p (scaled with the screen), the shadow offset and colour from the
  code, texture crops from the code's `SetTexCoord` values. Text is drawn at 4x and averaged down.
* **Settings window** (`tools/preview_settings.py`): `Options.Open()` builds the real window on stub frames, a small anchor
  solver places every widget (1 UI unit = 1 px at 1080p), colours, sizes, strings and slider values come from the code.
  The tab click and its 0.18 s underline slide are run to their end before the dump, so the underline rests under the
  selected tab. The window position is the code's own (`windowOffset`); `measurements.json` -> `settings-vs-live-preview`
  lists how far the window covers the name for three screen sizes and two names, and for the case where Horizontal
  position is changed after the window opened (review 2, N2).
  Text is **DejaVu Sans as a stand-in for `STANDARD_TEXT_FONT`** (Friz Quadrata in the client); widths will differ in game.
* Numbers cited in reviews are in `measurements.json` (written by the same run).

## What simulation cannot show

Real client rendering: blur and clipping of the 76 ru name, the real OUTLINE thickness, how the client wraps and spaces
text (`GetStringWidth` of a wrapped string, negative `SetSpacing`), real line heights, the GameTooltip skin, the effect of
the user's UI scale on `UIParent:GetHeight()`. Those remain the in-game checklist in `docs/IN-GAME-VALIDATION.md`.

## Files

| File | What it shows |
|---|---|
| `01-cinematic-alliance.jpg` | Cinematic, alliance theme (blue text, gold ornaments, shield emblem), dark forest. Level 1–10. |
| `02-cinematic-horde.jpg` | Horde theme (crimson text, bronze ornaments, blade crest), desert. |
| `03-cinematic-contested.jpg` | Contested (amber and gold, split diamond), sky. |
| `04-cinematic-sanctuary.jpg` | Sanctuary (silver and white, haven star), busy city. No level line (no data). |
| `05-cinematic-neutral.jpg` | Neutral (muted green and gold, leaf). No territory line: nothing is invented. |
| `06-cinematic-ffa.jpg` | FFA (danger red, contested emblem tinted red), forest. |
| `07-cinematic-alliance-danger.jpg` | Alliance with the orange danger line and triangle glyph, snow. |
| `07b-cinematic-horde-danger.jpg` | Danger line under a warm (horde) theme: orange versus bronze, forest. |
| `08-minimal.jpg` | Minimal mode: name, reduced rule, territory. Shown at 1.5 s, the middle of the hold (name fully visible from 0.52 s to 2.62 s). |
| `09-subzone-cinematic.jpg`, `10-subzone-minimal.jpg` | Subzone, cinematic (name and small ornament) and minimal (name only, shown at 1.5 s). |
| `11-long-name-26-chars.jpg` | 26-character name: shrinks to fit 62% of the width, one line; "Welcome to" shrinks with it (31.6 u, name 70.6 u, ratio 2.235); the divider stops at its native-aspect arm length. |
| `12-long-name-shrink.jpg` | 34-character name: shrunk further (58.4 u, "Welcome to" 26.1 u). The territory line (30 u) is now the next-largest line, ratio 1.95 (review 2, N1). |
| `13-long-name-wrap.jpg` | 62-character name: hits the 0.60 floor and wraps to two lines (45.6 u, "Welcome to" 20.4 u); name : territory is 1.52 (review 2, N1). |
| `14-resolution-scale-proof.jpg` | Same announcement at 1280x720, 1920x1080, 2560x1440, 3840x2160 and UI scale 0.64 (UIParent 3000x1687.5 on a 1080p panel), plus measured name-height ratios (also for 4K and 1440p at 0.64 and 8K, measured only). Every row is 7.04% of the screen height, 100% of the reference, name : "Welcome to" 2.24. |
| `15-legibility-backdrops.jpg` | The announcement with the danger line on snow, forest, sky, desert, city; horde and sanctuary on snow; contested on sky. |
| `16-filmstrip-cinematic.jpg` | Cinematic timeline at t = 0.2, 0.5, 0.9, 1.5, 4.4, 5.0, 5.6 s plus the alpha curves (real `Announcer.Timeline`). |
| `17-filmstrip-minimal.jpg` | Minimal timeline at t = 0.1, 0.3, 0.52, 1.0, 1.5, 2.62, 3.0 s with the DESIGN 7.2 expectation drawn in red; the code's curves now lie on the red dashes (fade-out 2.62 s, gone 3.34 s). |
| `18-settings-look.jpg`, `19-settings-timing.jpg`, `20-settings-behaviour.jpg` | Settings window, one tab each, over the live preview, with the real tooltip lines of one hovered row. The window opens left of the announcement (0.30 W away from the centre) and the accent underline rests under the selected tab. |
| `21-emblems.jpg` | The five emblem TGAs at 56 ru and 4x, on forest and snow, tinted by the code's accent. |
| `22-replace-dip.jpg` | A second `Show` while one is held: visible name alpha over 1 s (the dip). |
| `INDEX.jpg` | Contact sheet of everything above, for the GitHub / CurseForge listing draft. |
| `measurements.json` | All numbers behind the images and the reviews (an internal review record for the first render, an internal review record for this one). |

## For the listing

Use `INDEX.jpg` as a draft only, and label any image taken from this folder as a simulated preview. Replace with real
in-game screenshots once the in-game checklist has been run.
