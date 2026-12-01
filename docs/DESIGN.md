# Zoner — Design Specification v1.0.0 (BINDING)

> This document was written during development, for the project's internal release review. It refers to internal review records, task identifiers and checking tools that are not part of this repository, and to the project's own requirements and brief. The facts and their evidence labels (IN-GAME, AUTOMATED, STATIC, THEORETICAL, SIMULATED) are accurate; the references to unpublished material are not links you can follow.

Author: UX/UI designer (Employee 04). Status: final for implementation. Engineers implement it, reviewers judge against §10.
Defaults and ranges are `docs/CONTRACT.md` verbatim (read 2026-11-30); this file adds meaning, never different numbers.
Evidence classes: STATIC = read in Baggler/Blizzard source (file:line cited); SIMULATED = renders made from the shipped fonts and from the real add-on layout code (`docs/previews/`); nothing here was seen in the real game client.
Amended 2026-11-30 after visual review 1 (an internal review record) and fix wave 2, against the code at commit 7460cfa plus the Options.lua chrome work (`Design.lua`, `Announcer.lua`, `Options.lua`). Where spec and code differed, the spec was changed to the code; the places where the code still misses a checklist item are listed in an internal review record. §13 lists every amendment.

## 1. Baggler study (read-only; `~/Documents/WoW Addons/Baggler/addons/Baggler/`)

| Aspect | What Baggler actually does | Evidence |
|---|---|---|
| Ink and panel | Near-black cool neutrals: window `0.055,0.055,0.065` (#0E0E10) at 0.98 alpha, panel/inputs `0.09,0.09,0.105`, row tile `0.125,0.125,0.145`, border `0.18,0.18,0.21`; high-contrast variant border `0.50,0.50,0.56` | Widgets.lua:96-101; Options.lua:813; Core.lua:250-254 |
| Text colours | text `0.91,0.91,0.93`, soft `0.77,0.77,0.80`, muted `0.60,0.60,0.65`, dim `0.49,0.49,0.54`, gold `1,0.82,0.29`, warn `1,0.72,0.25`, ok `0.35,0.85,0.55`, danger `1,0.5,0.5` | Core.lua:230-248 |
| Brand / accent | Brand cyan `#5ec8ff` (`HEX.brand`, TOC title, chat prefix); the live accent defaults to the player's CLASS colour (`accent = "class"`), fallback "ice" `0.37,0.78,1.0` (= #5EC7FF); 30 named presets incl. `gold 0.94,0.79,0.40`, `amber 1,0.72,0.25` | Core.lua:28,245,263-318,349-361; Baggler.toc:2 |
| Type | Everything is a font object (`BagglerFont*`), face = `STANDARD_TEXT_FONT` (game font; ARIALN/FRIZQT optional). Roles: body 12, small 10 OUTLINE, count 12 OUTLINE + shadow (1,-1), header/caption 10 muted, muted 11, title 15, big 18, number 13; never below 10; one "Text size" multiplier 0.9-1.2 | Widgets.lua:8-52 |
| Window chrome | Flat: 1-physical-pixel edge (`WHITE8X8` backdrop, pixel-snapped), subtle vertical wash + 1px top highlight, 40px lighter title bar, 2px ACCENT line across the top, six-ring soft black drop shadow (alpha .34,.22,.13,.07,.035,.015), strata DIALOG, draggable, clamped, ESC closes, 0.14 s alpha-only "arrive" | Widgets.lua:112-123,285-296,315-335,1192-1203,1369-1378; Options.lua:801-870 |
| Settings window | 520x540, title "Baggler settings" in accent + dim version, 22px cross close; tab strip (92x26 flat buttons, active = white text + accent underline) at y-44; scroll page y-80..40; footer hint bar; rows 30px high with 1px divider (white @3.5%) ; hover row = warm tint | Options.lua:10-11,184-195,801-870 + Baggler-4-settings.png |
| Controls | Caption = 2x10 accent tick + UPPERCASE 10px muted label. Toggle = 18x18 inset box, accent fill (3px inset) with 0.14 s scale/alpha pop. Cycle = 150x22 flat button, left click next / right click previous. Slider = 150x14 track on panel colour, 8x14 accent thumb, right-aligned 44px value text. Button = flat panel + border, border tweens (0.12 s) to accent on hover | Options.lua:198-330; Widgets.lua:772-790,1345-1356 |
| Copy tone | Plain, warm, terse sentence-case labels ("Lock window position and size", "Reduce motion (fades only)", "High contrast (brighter edges and text)"); British spellings in UI ("Behaviour", "Organise", "colour"); chat lines aligned like `/baggler            settings`; a friendly one-time welcome line | Options.lua:59-126; Core.lua:463,632-643,932 |
| Grouping | Few tabs, each a scroll list of captions + rows; per-tab "Reset" caption with one wide button. Accessibility options are first-class (reduce motion, high contrast) | Options.lua:59-126,150-170 |
| Icon | One painted hero object on a transparent background: a brown stitched leather pouch with an iron "B" clasp, a faceted cyan gem, amber glowing eyes, blue-white smoke rising. Pipeline: 1024 master -> trim -> 128 icon / 64 header (shown at 24px in the title), uncompressed 32-bit TGA | Assets/baggler-master.png, Assets/README.md |
| Polish level | High: pixel-snapped hairlines, tweened borders, tested contrast comments ("about 4.8:1"), pad/controller support. Zoner must match the chrome precision, not the feature count | Widgets.lua:96-123; Core.lua:226 |

## 2. Identity: same studio, different product

| Shared with Baggler (settings window and all UI text) | Zoner's own (the in-world announcement) |
|---|---|
| Flat dark chrome, 1px pixel-snapped edge, top accent line, drop-shadow rings, tab strip, 30px rows, caption ticks, toggle/cycle/slider/button geometry, hover/focus border tween, 0.14 s arrive | NO panel, NO window: floating text only |
| UI text face `STANDARD_TEXT_FONT` at Baggler's size roles (12/10/15) in the settings window and chat | Inscriptional display type: Cinzel Bold zone name, IM FELL Italic "Welcome to", Cinzel small caps lines |
| Copy tone: sentence case, plain, British spelling in our own strings, aligned slash help | Territory heraldry: tinted dividers, five original emblems, territory palettes |
| Accent logic: one accent colour drives ticks, thumbs, fills, underline, focus border. Zoner's fixed accent is Baggler's own preset `gold` `#F0C966` (0.94,0.79,0.40), so the two windows are siblings, not twins | Slow, restrained cinematic motion (fade + a few px of drift, divider draws outward) |
| Icon family: one hero object, dark leather/iron/bronze body, faceted cyan gem (the #5EC8FF of Baggler's brand), thin blue-white wisps, transparent background, same 128/64 TGA pipeline | Icon subject = a travel-worn compass medallion on a leather strap (§6.9) |

Decisions: no accent-colour setting and no font setting (avoid feature creep); settings-window "text size" does not exist (the Text size slider affects the announcement only). Chat prefix and TOC `## Title`: the word Zoner wrapped in the colour code for #F0C966 (alpha byte ff, then F0C966, closed with the reset code).

## 3. Typography (all SIL OFL 1.1; files, hashes, copyright in `docs/ASSET-LICENSES.md`)

| Role | Face (file in `Fonts/`) | Flags | Why |
|---|---|---|---|
| Zone name | Cinzel Bold (`Cinzel-Bold.ttf`) | `OUTLINE` + shadow | First-century Roman inscription proportions = medieval/cinematic; lower case renders as true small caps so "Tirisfal Glades" stays one elegant caps line; bold weight survives outline over snow; numerals lining |
| "Welcome to" | IM FELL English Italic (`IMFeENit28P.ttf`) | `OUTLINE` + shadow | The ONLY true lower-case/italic voice: satisfies "normal capitalization"; period printing flavour; contrast in texture with the Roman name |
| Territory, level, danger lines | Cinzel Regular (`Cinzel-Regular.ttf`) | `OUTLINE` + shadow | Same family as the name, lighter, small caps, legible at 24-30 ru |
| Settings window, chat | `STANDARD_TEXT_FONT` via Baggler-style font objects: `ZonerFontBody` 12, `ZonerFontSmall` 10, `ZonerFontMuted` 11, `ZonerFontTitle` 15 (`Options.lua:211-214`) | per Baggler roles; slider value text uses Muted (11, muted colour), captions and footer hint use Small | Studio consistency; every locale safe |

Rejected after a SIMULATED side-by-side (Marcellus, Cinzel Decorative, IM FELL Roman): Marcellus lacks the inscriptional weight; Cinzel Decorative's swash capitals hurt readability of all-caps names.

Rules for the engineers (binding):
1. Paths: `Interface\AddOns\Zoner\Fonts\Cinzel-Bold.ttf` etc. `FontString:SetFont(path, height, flags)` returns a success boolean (SimpleFontStringAPIDocumentation.lua:500-514); if it returns false, immediately `SetFont(STANDARD_TEXT_FONT, height, flags)`.
2. Flags: `"OUTLINE"` on every announcement line (never `THICKOUTLINE`: Cinzel's hairline serifs fill in; never none: bright snow/sky fails). Shadow: `SetShadowColor(theme shadow rgb, 0.85)`, `SetShadowOffset(x,-x)` with x = 2.5 ru (name), 1.5 ru (all other lines), but never less than one physical pixel (use Baggler's `768 / GetPhysicalScreenSize()` snap idea, Widgets.lua:112-123; no dependency on Baggler).
3. No letter-spacing API exists for FontStrings (only line `SetSpacing`, :654); "tracking" is NOT used anywhere. Spacing comes from the face.
4. Effective size limits (UI units after all multipliers): zone name 24-128, "Welcome to" 14-64, other lines 12-60. The FLOORS (24, 14, 12) are absolute: they protect legibility on any screen. The CAPS (128, 64, 60) are the 1080p limits and scale with the screen: cap x `max(1, ru)` (`Design.lua:167-177`), so on a screen taller than 1080 UI units the proportions stay identical (name 7.04% of the screen height from 720p to 8K and at UI scale 0.64, `docs/previews/14-resolution-scale-proof.jpg`), and below 1080 the caps stay at the 1080p numbers because the nominal sizes are already below them. The 128 cap is a design choice (Blizzard's own zone text is 32 ru, GameFonts.xml:173-175); high sizes were not rendered in a client: in-game checkpoint §11 item 14. Re-size with `SetFontHeight` where only the height changes.
5. Non-Latin locales: if `GetLocale()` is `ruRU`, `koKR`, `zhCN` or `zhTW`, use `STANDARD_TEXT_FONT` for ALL announcement lines with the same flags, sizes and layout. Cinzel and IM FELL have no Cyrillic, Hangul or CJK.
6. Latin locales and odd names: the custom faces are used only if every character of the string is in the verified whitelist U+0020-007E, U+00A0-00FF, U+0152-0153, U+0160-0161, U+0178, U+017D-017E, U+2013-2014, U+2018-2019, U+201C-201D (`python3 tools/font_coverage.py assets-src/fonts/*.ttf` proves all three faces contain it). Any other code point in a line => that line uses `STANDARD_TEXT_FONT`.
7. Never subset, rename or modify the TTFs (OFL Reserved Font Name; ASSET-LICENSES.md §1).

## 4. Palette
Per territory theme. Primary = zone name; Secondary = "Welcome to", territory line, level line; Accent = divider arms, centre ornament, emblem tint; Shadow = `SetShadowColor`, one alpha for every line: 0.85. Floats are hex/255 rounded to 3 places; code must use the floats.

| Theme (Zone.Get `territory`) | Primary hex / RGB 0-1 | Secondary | Accent | Shadow |
|---|---|---|---|---|
| alliance (blue + gold) | #C9DDFF 0.788,0.867,1.000 | #9CC0F5 0.612,0.753,0.961 | #E6BE55 0.902,0.745,0.333 | #040A1A 0.016,0.039,0.102 |
| horde (crimson + bronze) | #F08A78 0.941,0.541,0.471 | #E0A468 0.878,0.643,0.408 | #CF8A4A 0.812,0.541,0.290 | #1A0604 0.102,0.024,0.016 |
| contested (amber + gold) | #FFC247 1.000,0.761,0.278 | #F2DFA4 0.949,0.875,0.643 | #E6B94A 0.902,0.725,0.290 | #1A1004 0.102,0.063,0.016 |
| sanctuary (silver + white) | #F4F7FA 0.957,0.969,0.980 | #BCC8D4 0.737,0.784,0.831 | #D8E0E9 0.847,0.878,0.914 | #070B12 0.027,0.043,0.071 |
| neutral (muted green + gold) | #B4D8A0 0.706,0.847,0.627 | #D6C687 0.839,0.776,0.529 | #C9B05F 0.788,0.690,0.373 | #06100A 0.024,0.063,0.039 |
| ffa and combat (danger red) | #FF4A3D 1.000,0.290,0.239 | #F2B5AE 0.949,0.710,0.682 | #D9382E 0.851,0.220,0.180 | #1C0403 0.110,0.016,0.012 |
| DANGER overlay (flag, any theme) | #FF9A3C 1.000,0.604,0.235 (text + glyph) | n/a | #B3261E 0.702,0.149,0.118 (glyph inner edge) | #6B120C 0.420,0.071,0.047 (dark red) |
| Settings accent (UI only) | #F0C966 0.941,0.788,0.400 | Baggler text `0.91,0.91,0.93`, muted `0.60,0.60,0.65` | = accent | n/a |

Danger overlay is NOT a territory: it paints only the danger line (text #FF9A3C, glyph tinted #FF9A3C with a #6B120C shadow) and never recolours the theme, the divider or the emblem. ffa/combat red is a territory colour (Blizzard also reds these: ZoneText.lua:21-24,47-49); orange is the danger flag; they differ in hue, shape (emblem vs triangle glyph) and words.

Contrast check (WCAG ratios computed with stdlib, `python3 tools/palette_contrast.py`; every text is outlined black):
- Text vs black outline: primaries 6.3:1 (ffa) to 19.5:1 (sanctuary); secondaries 9.7-15.9:1; danger text 9.9:1. All pass 4.5:1, so the glyph edge is always defined.
- Dark forest #14231A: every primary/secondary 4.9-15.2:1 on the scene itself (passes). Bright snow #EEF3F8 and sky #6FA6DC: text-on-scene is 1.0-3.0:1 by design (pale text) and is carried by the black outline (outline vs snow 18:1, vs sky 8:1) plus the 0.85-alpha shadow. This is the same mechanism as Blizzard's cream #FFEDC2 zone text (GameFontStyles.xml:123-125).
- Mid-tone desert #D9B97C: outline 11:1. No theme relies on colour alone: the territory is also spelled out (§9), the emblem differs in SHAPE, danger has its own glyph and words.
- Accent ornaments need only 3:1 non-text contrast: lowest is ffa #D9382E on forest 3.5:1, passes. Every ornament texture also gets a black 0.6-alpha clone offset (1.5, -1.5) ru underneath.
- Simulation of the alliance stack on snow/forest/sky: `assets-src/preview-stack-alliance-SIMULATED.png` (SIMULATED; stroke exaggerated 2x versus the client, so lines look heavier than in game).

## 5. Layout (proportional; no hard-coded screen pixels)
Reference: 1080p, UI scale 1.0, Overall scale 1.0, Text size 1.0. Definitions:
- `ru = UIParent:GetHeight() / 1080` (a "reference unit"). UIParent height already contains the user's UI scale, so ru stays correct at any resolution and UI scale. Recompute on `UI_SCALE_CHANGED`, `DISPLAY_SIZE_CHANGED` and every Show.
- `S` = setting `scale`; `T` = setting `textSize`; `W,H` = UIParent width/height.
- Text height = `ref * ru * S * T`; ornament sizes and fixed gaps = `ref * ru * S` (text size must not grow the emblem; the lines' own boxes already grow).
- Anchor: the zone name's CENTER sits at `x = posX/100 * W`, `y = posY/100 * H` from UIParent CENTER (posY positive = up). The name is the stable anchor, so optional lines appearing or not never move it. Default posY 22 puts the name at 72% of screen height. Exception, on-screen clamp: the whole stack (the line boxes of every visible part, including the ornaments, the arms and the danger row) is kept 4 ru inside every screen edge (`Announcer.lua:28,244-253,338-342`). If the requested centre would push any part out, the frame centre moves just far enough (so at posY +45 the "Welcome to" box ends 4 ru below the top edge, at -45 the last line ends 4 ru above the bottom). A stack larger than the screen is centred instead of pinned to one edge. It is recomputed on every layout, so `Relayout` after a settings change applies it too. Measured at 1920x1080 (`measurements.json` -> `23-edge-cases`): at posY +45 the top ink is 11.3 u inside the top edge, at -45 the bottom ink is 12.6 u inside the bottom edge (before the clamp: 22.8 u above and 186.8 u below the edges).
- Frame: one parent `Frame`, strata `LOW` (same as Blizzard's ZoneTextFrame, ZoneText.xml:4; below panels, bars and tooltips), `EnableMouse(false)`, no scripts except the animation driver. Frame alpha = `opacity` x animation alpha.

### 5.1 Cinematic zone announcement (stack, top to bottom; "ref" in ru)
| # | Element | Face / size ref | Colour | Anchor / spacing |
|---|---|---|---|---|
| 1 | "Welcome to" | IM FELL It, 34 nominal; SIZED FROM THE FITTED NAME (below) | secondary | BOTTOM to name TOP, y offset = -0.10 x name height |
| 2 | ZONE NAME (centerpiece) | Cinzel Bold, 76 | primary | CENTER at the anchor; width = maxW; centre-justified |
| 3 | Divider slot (arms + centre) | arms 512x16 tex at its native 32:1 aspect (see below); emblem 56x56 or centre ornament 96x24 | accent | TOP to name BOTTOM, y = -0.02 x name height (the line box already holds the font's descent); slot height = 56 (emblem) / 24 (no emblem) |
| 4 | Territory line | Cinzel Reg, 30 | secondary | TOP to slot BOTTOM, y = -10 |
| 5 | Level line | Cinzel Reg, 26 | secondary | TOP to territory BOTTOM, y = -4 |
| 6 | Danger line (glyph 22 + text) | Cinzel Reg, 24 | danger overlay | TOP to the last visible line, y = -8; glyph left of text with 8 gap, whole row centred; the glyph is centred on the capitals, 0.05 x text height above the line-box centre (`Announcer.lua:26,235`) |

- Max width `maxW = min(0.62 x W, 1.15 x H)` (1190 px at 1080p 16:9; the H term keeps ultrawide screens sane). Long names: set the font, measure `GetStringWidth()`; if wider than maxW, shrink height by `maxW/width` down to a floor of 0.60 x nominal; if still wider, keep 0.60, `SetWidth(maxW)`, word-wrap to at most 2 lines with line spacing 0.95. Never truncate, never overflow.
- "Welcome to" follows the name as drawn (`Design.WelcomeHeight`, `Design.lua:216-222`; applied after the fit at `Announcer.lua:294`): `welcome = clamp(fittedNameHeight x 34/76, 14, 64 x max(1, ru))`. The ratio name : "Welcome to" is therefore 76/34 = 2.235 at every resolution, UI scale, text size and for every long name (CODE-RUN: 2.235 at 26 characters, 34 characters and wrapped; `measurements.json` -> `11`, `12`, `13`, `14`), except where the 14-unit floor binds: below a fitted name of 31.3 units the ratio falls (1.90 at Text size 70% and Overall scale 50% at 1080p, 1.71 at the name floor of 24). The territory, level and danger lines follow the fitted name the same way (`Design.LineHeight`: fitted x 30/76, 26/76, 24/76, each within its own floor of 12 units and its cap of 60 x max(1, ru)), so name : next-largest line stays 2.235 for every fit, except where a 12-14 unit floor binds on a very small name (review 2, finding N1, fixed in fix wave 3a).
- Divider: `L = clamp(nameWidth x 1.10, 560 x ru x S, 1100 x ru x S)`; two arms of `(L - slotWidth - 2 x 10 ru x S) / 2`, each starting 10 ru x S from the centre slot. Left arm = same texture with `SetTexCoord(1,0,0,1)`. Arms keep the texture's native aspect (`Design.ArmSize`, `Design.lua:224-231`): height = armWidth / 32, at most 12 ru x S and at least one physical pixel; when the wanted width is larger than 32 x height allows, the arm stops at 32 x 12 = 384 ru x S. Consequence: the beads are never squashed or stretched (measured aspect 1.0 in every preview), and the divider stops lengthening at 2 x 384 + 56 + 20 = 844 ru x S with an emblem (884 with the 96-wide ornament), reached by names about 770 units wide; a longer name is wider than its divider (`11-long-name-26-chars.jpg`). The minimal rule is a 104-unit-wide arm at 3.2 units high at 1080p; it is small by design (the beads are visible as diamonds, `08-minimal.jpg`).
- Emblem slot: 56x56 ru emblem when `showDecor` and `showEmblem`; when `showEmblem` is off the 96x24 centre ornament; when `showDecor` is off there is no divider and no emblem and lines 4-6 anchor to the name BOTTOM at y = -0.12 x name height.
- Territory/level/danger lines exist only if their setting is on AND data exists (Zone.Get fields non-nil; danger only when `info.danger`). Missing data = the line is omitted and the stack closes up. Nothing is ever replaced by a placeholder.
- Text justify: all centre. Word wrap off except the name rule above.

### 5.2 Minimal
Name Cinzel Bold 44 ru (maxW = `min(0.50 x W, 0.90 x H)`, same shrink rule), centre anchor identical. Reduced ornament if `showDecor`: one rule under the name, arms `L = clamp(nameWidth x 0.9, 240, 560) ru` (native aspect as §5.1, so about 104 ru wide arms for a 12-character name), centre = ornament shown 48x12 ru, gap name-to-rule 0.02 x name height (box-relative, as §5.1 row 3). Territory line (if `showTerritory`) Cinzel Reg 24, TOP to rule BOTTOM y = -8 (to the name BOTTOM y = -8 without a rule). No "Welcome to", no emblem, no level line, no danger line.

### 5.3 Subzone
Never has "Welcome to", territory, level, danger or emblem. Cinematic mode: name Cinzel Bold 50 ru (maxW as minimal), centre ornament 64x16 with arms `L = clamp(nameWidth x 0.9, 300, 700) ru` when `showDecor`, gap name-to-rule 0.02 x name height. Minimal mode: name 36 ru, no ornament. Same anchor, colours from the current zone's theme.

### 5.4 Defaults (= CONTRACT.md)
mode cinematic · frequency always · cooldown 30 s · duration 3.5 s · fadeIn 0.8 s · fadeOut 1.2 s · scale 1.0 · textSize 1.0 · posX 0 · posY 22 · opacity 1.0 · showTerritory/showLevels/showDecor/showEmblem/showDanger on · subzones off · suppressCombat/Raid/Battleground/Arena on, suppressDungeon off · hideNativeZoneText on.

## 6. Assets (frontend engineer generates them from this text; do NOT hand-draw)
General: output `Media/<name>.tga`, uncompressed 32-bit BGRA TGA, power-of-two size, straight (non-premultiplied) alpha, transparent background, no black matte (`magick ... -alpha on -type TrueColorAlpha -depth 8 -compress None`, as Baggler's Assets/README.md; verify with `file`: "Targa image data ... 32 x 8-bit alpha"). Draw at 8x supersample (or vector via SVG + `rsvg-convert`; Pillow is NOT installed in the system Python, `magick` and `rsvg-convert` are in /usr/sbin) and box-filter down. Drawn in white/greys only, because code multiplies with `SetVertexColor(accent)`: white 255 = main mass, grey 200 = secondary plane, grey 140 = recessed/shade, alpha 0 = cut-out. Coordinates below are on the FINAL pixel grid, origin top-left, y down. Keep 3% empty margin. Generator script goes to `assets-src/make_media.py` or `.sh`, committed.

| File | Size | Tint (SetVertexColor) | Use |
|---|---|---|---|
| `divider-arm.tga` | 512x16 | theme accent | right arm; left arm = flipped texcoord |
| `divider-centre.tga` | 128x32 | theme accent | centre ornament when emblem off, minimal/subzone rule |
| `emblem-alliance.tga` | 128x128 | accent | alliance territory |
| `emblem-horde.tga` | 128x128 | accent | horde territory |
| `emblem-contested.tga` | 128x128 | accent | contested; ALSO ffa and combat (tinted ffa red) |
| `emblem-sanctuary.tga` | 128x128 | accent | sanctuary |
| `emblem-neutral.tga` | 128x128 | accent | neutral |
| `danger-mark.tga` | 64x64 | #FF9A3C; clone #6B120C | danger line glyph, shown 22 ru |
| `zoner-icon.tga` | 128x128 | none (full colour) | `## IconTexture` |
| `zoner-header.tga` | 64x64 | none | settings title mark shown 24 px |
No soft shadow underlay, scrim or vignette texture exists or may be added (assignment §1: no background panel).

6.1 `divider-arm` 512x16. Inner end at x=0 (touches the centre slot), outer tip at x=511, centre line y=8. Main stroke: a polygon with half-thickness 2.0 px at x=0 narrowing linearly to 0.5 px at x=511 (a needle taper); alpha 1.0 for x 0-256, linear fade to 0 at x=511. Bead 1: diamond (rotated square) centre (96,8), half-diagonal 4.5, white, alpha 1. Bead 2: diamond centre (224,8), half-diagonal 3, white, alpha 0.9. Hairline: 1 px line at y=13 from x=40 to x=360, alpha 0.45 fading linearly to 0 at 360. Everything white (255); no grey. The code reveals it by cropping: right arm `SetTexCoord(0, p, 0, 1)` with width `p x armWidth`, so it draws outward from the centre without stretching (p = progress 0-1, §7).
6.2 `divider-centre` 128x32. Centre (64,16). Main diamond half-diagonal 10 (white) with an inner diamond half-diagonal 4 cut out (alpha 0). Two side diamonds half-diagonal 4 at x=64±24 (white). Two bars: x from 64±14 to 64±20 and 64±28 to 64±46, half-thickness 1.2, white, the outer bar alpha fading to 0 at its far end. Two hooks: from (64±46,16) a cubic Bezier with control points (64±54,16), (64±58,8), (64±52,5) ending (64±50,9), stroke 1.6 px, white, alpha 0.8 (mirror for the left).
6.3 Emblems 128x128, centre (64,64), 8x supersampled. All are ORIGINAL abstract heraldry; do NOT use lions, wolf/orc heads, spiked-circle or tusk-pair motifs, or any shape that resembles Blizzard's faction logos.
- `emblem-alliance` ("Ward"): heater shield path `M64,10 L104,22 L104,62 C104,88 86,108 64,118 C42,108 24,88 24,62 L24,22 Z` fill white; inset shield = same path scaled 0.78 around (64,64) fill grey 140; vertical band x 58-70, y 24-104 clipped to the inset, grey 200; four-point star centre (64,46), outer radius 17, inner radius 5.5, white; 2 px alpha-0 gap ring (stroke) between outer shield and inset.
- `emblem-horde` ("Blade crest"): boss circle centre (64,88) r 14 white, ring r 22 stroke 3 grey 140; three blades from (64,88) at angles -90, -128, -52 degrees: each a kite polygon base width 14 at radius 14, tip at radius 74 (centre blade) / 62 (side blades), edges bowed 4 px outward via quadratic curves, white, midrib line stroke 1.5 grey 140 over the first 80% of the length; base bar a flattened hexagon x 34-94, y 106-114, grey 200.
- `emblem-contested` ("Split diamond"): diamond (64,8) (118,64) (64,120) (10,64). Left of the zigzag white, right of it grey 140. Zigzag polyline x = 64 +8, 64-8, 64+8, 64-8, 64+8, 64-8 at y = 8, 28, 48, 68, 88, 108, then (64,120); cut it out with a 3 px alpha-0 stroke. Inner hairline diamond inset 14 px, stroke 2 px alpha 0.
- `emblem-sanctuary` ("Haven star"): ring centre (64,64) r 52 stroke 6 white; second ring r 40 stroke 2 grey 200; eight-point star (16 vertices alternating): long points radius 34 at 0/90/180/270 degrees, short points radius 22 at 45 degrees offsets, inner radius 8, fill white; right half of every point grey 200 (faceted); centre dot r 5 cut out.
- `emblem-neutral` ("Waymark leaf"): ring r 52 stroke 5 white; leaf `M64,100 C30,84 30,40 64,22 C98,40 98,84 64,100 Z` white; stem line (64,100)-(64,112) stroke 4 white; midrib (64,100)-(64,34) stroke 3 cut out; three side-vein pairs from (64,80), (64,66), (64,52) at 38 degrees up-outward, length 18, stroke 2.5 cut out.
6.7 `danger-mark` 64x64: triangle (32,6) (60,54) (4,54), corner radius 4, white; exclamation cut out: rounded bar x 29-35, y 20-40; dot circle (32,47) r 3.5.
6.8 Header mark `zoner-header` 64x64: the medallion of 6.9 without strap or wisps, centred, 2 px padding, same pipeline (trim, scale to 60, extent 64).
6.9 `zoner-icon` 128x128 (master 1024, then trim, resize 120, extent 128 as in Baggler's README). Full colour, transparent background. Subject: a travel-worn compass medallion on a leather strap, lit from the top-left, rim-lit cyan on the right, same dark leather/iron/cyan-gem family as Baggler's pouch. Layers bottom-up (1024 canvas): (1) strap: two leather bands #6B4023 to #3E2412 vertical gradient from (512,40) fanning to (400,330) and (624,330), stitching dashes #C99A62 2 px; (2) iron ring centre (512,610) outer r 360, inner r 318, linear gradient #7C7F8C (top-left) to #3A3C44 (bottom-right), 6 px #0B0B0D outline at 90%; (3) bronze inner ring r 318-296 #B07A3C to #6E4520; (4) face disc r 296 radial gradient #262A33 centre to #101216 edge; (5) compass rose: 4 long points (N/E/S/W) to radius 250 and 4 short to 160, inner radius 46, fill #D9A441 with the lit half of each point #F0C966 and the shadow half #8A5F24; (6) cyan gem: hexagon radius 78 at centre, fill #5EC8FF with facets #BFEBFF (top-left), #2C8FD0 (bottom-right), 4 px #0B3C5C edge; (7) three blue-white wisps rising from the top of the ring (cubic Beziers, 14-24 px strokes, #CFE9FF alpha 0.55, gaussian blur 6 px, never above y=40); (8) 10 px soft dark contact shadow under the ring (alpha 0.35). No text, no letters.

## 7. Animation (one driver; no glow, no flash, no bounce, no scale pulse)
Let `F` = fadeIn, `D` = duration, `O` = fadeOut (settings). Driver: ONE `OnUpdate` on the announcement frame, installed in `Show` and removed (`SetScript("OnUpdate", nil)`) the moment the fade-out ends or `Hide` runs (contract: no permanent OnUpdate). All values are pure functions of elapsed time `t`, so the layout math is testable.
Easings: `outCubic(p)=1-(1-p)^3` for entries, `inOutSine(p)=0.5-0.5cos(pi p)` for exits, `inCubic(p)=p^3`. `clamp01` everywhere.

### 7.1 Cinematic zone (default timeline at F 0.8, D 3.5, O 1.2)
| Element | Starts | Duration | Alpha | Motion |
|---|---|---|---|---|
| "Welcome to" | 0 | F (0.80) | outCubic 0-1 | rises 6 ru x S into place (starts 6 ru lower) |
| ZONE NAME | 0.15 F (0.12) | F | outCubic | rises 10 ru x S |
| Divider arms | 0.45 F (0.36) | F | alpha outCubic 0-1 over the first 0.5 F | draw outward: crop p = outCubic over F |
| Emblem / centre ornament | 0.45 F | 0.6 F | outCubic | none (appears while the arms start) |
| Territory line | 0.80 F (0.64) | 0.8 F | outCubic | rises 6 ru x S |
| Level line | 0.95 F (0.76) | 0.8 F | outCubic | rises 6 ru x S |
| Danger line | 1.10 F (0.88) | 0.8 F | outCubic | none (it must not draw the eye with motion) |
Hold: fade-out begins at `1.15 F + D` (4.42 s) so that the name is fully visible for exactly D seconds; all staggered parts finish by 1.90 F (1.52 s). Fade-out (all parts together, no drift): alpha = 1 - inOutSine(p) over O; arms retract to 0 over the first 0.7 O with inCubic. Total = 1.15 F + D + O = 5.62 s at defaults. At the end: `Hide`, remove OnUpdate, release nothing else (frames persist).

### 7.2 Minimal and subzone
Minimal (zone or subzone): `F' = max(0.2, 0.5 F)`, `D' = 0.6 D`, `O' = max(0.3, 0.6 O)`; ALPHA ONLY, no drift, the rule just fades (no draw-out); name starts 0, rule 0.2 F', territory 0.3 F' (each fades over F'). The fade-out starts at `1.3 F' + D'` (`Design.lua:297`), so the name is fully visible for D' and the announcement ends at `1.3 F' + D' + O'`. Defaults: F' 0.4, D' 2.1, O' 0.72: name fully visible from 0.52 s to 2.62 s, fade-out 2.62 to 3.34 s, total 3.34 s (CODE-RUN, `17-filmstrip-minimal.jpg`: name alpha 1.0 at 0.52, 1.0, 1.5 and 2.62 s, 0.456 at 3.0 s; `finished` at 3.34 s). The fix-wave amendment is the word "plus D'": the first reading ("hold starts at 1.3 F'") ended the name at 1.24 s. This is also the reduced-motion path (Baggler has a "Reduce motion" toggle, Options.lua:124; Zoner's equivalent is Minimal mode). Cinematic subzone: same as 7.1 with every duration x 0.75, no territory/level/danger rows, drift 6 ru.

### 7.3 Interruptions and rapid changes (Events already debounces to the settled zone)
- New `Show` while one is in flight: REPLACE with a dip, never a stacked cross-fade (two overlapping stacks of text are unreadable): the current composition fades from its present alpha to 0 over `0.25 s` (inOutSine), then the new text is laid out and its timeline starts where the name begins to appear (`Design.NameStart`, `Design.lua:235-242`: 0.15 F = 0.12 s for cinematic, 0.15 x 0.75 F for cinematic subzone, 0 for minimal), so "Welcome to" and the name return together and the empty gap on screen is the dip alone, 0.25 s (CODE-RUN, `22-replace-dip.jpg`: old name alpha 0.0955 at 0.20 s, new text and name alpha 0 at 0.25 s, 0.176 at 0.30 s). A third `Show` during the dip simply replaces the pending payload (only the last one plays).
- Same zone name + same kind announced again (e.g. repeated Preview): restart as above.
- `Hide(instant)`: alpha 0 at once (disable toggle, entering suppression); non-instant `Hide`: 0.15 s fade.
- Settings that change while showing (opacity, scale, position, size): `Relayout` applies immediately without restarting the timeline.

## 8. Settings window (Baggler look; `Options.lua` builds it from `ns.schema`)
Frame: 520x540 (Baggler's size), `UIParent` CENTER offset `x = side x min(0.30 x W, (W - 520) / 2)`, `y = 0`. Placement rule (`Options.lua:26-28,849-863`): the window opens on the side AWAY from the announcement so the in-world live preview is not under it: `side = +1` (right of centre) when `posX < 0`, otherwise `-1` (left, the default since posX is 0); the offset is limited so the whole window stays on screen; it is recomputed from the current posX on every `Open` and again whenever posX changes or Restore defaults runs while the window is open, until the player drags the window (the drag flag is cleared when the window hides), so moving the announcement sideways never leaves it under the window (finding N2, fixed in fix wave 3b), and the position is not persisted in v1.0.0 (the contract has no key). Limits no static placement can remove (CODE-RUN, `measurements.json` -> `settings-vs-live-preview`): "Elwynn Forest" is fully clear at 1920x1080 (overlap 0.0 u) and 2560x1440 (0.0 u) but 85.2 u of it is covered at 1280x720; a 26-character name is covered by 279 u at 1080p, 277 u at 720p and 286 u at 1440p. Strata `DIALOG`, scale 1.0, movable, clamped, ESC closes. Chrome exactly as §1: bg #0E0E10 @0.98, 1-px snapped border, six-ring shadow, 0.14 s alpha arrive, plus (`Options.lua:48-55,865-951`):
- Wash: a vertical gradient over the window body (1 px inside the border), white alpha 0.035 at the top to black alpha 0.16 at the bottom (`SetGradient("VERTICAL", ...)` with colour mixins from `CreateColor`, plain colorRGBA tables where `CreateColor` does not exist; if the client rejects the call the texture falls back to the flat average colour).
- Gold line 2 px at y -1 (inside the border); directly under it a 1-physical-pixel white highlight, alpha 0.08, at y -3.
- Title bar 38 px high starting at y -2, so its lower edge stays at -40; white alpha 0.025.
- Tabs: the active and the hovered tab write white, the others muted; ONE accent underline (76 x 2 px, 8 px inset from the tab's edges) for the whole row glides to the selected tab in 0.18 s on the existing tween driver, which removes its `OnUpdate` when idle.
- Slider value text uses `ZonerFontMuted` (11 px, muted colour), right-aligned in 44 px.
- Button labels are one line: `SetWordWrap(false)`, `SetMaxLines(1)`, 4 px inset each side; a label too long for its button is cut at the edge, never wrapped (`Options.lua:379-381`). The two long labels ("Forget the zones this character has visited", "Put every setting back to its default") fit their 300-px-wide buttons at DejaVu Sans widths in `19-settings-timing.jpg` and `20-settings-behaviour.jpg`.
Title (accent gold, body font): "Zoner settings   " + dim "v1.0.0"; header mark `zoner-header` 24 px left of the title; 22-px cross close at top-right. Tabs (92x26, y -44, x 14 + 96 n): Look · Timing · Behaviour. Scroll page TOPLEFT (14,-80), BOTTOMRIGHT (-22,40). Rows 30 px; captions = tick + UPPERCASE 10 px muted; toggles, cycles, sliders as §1 with value text right-aligned. Footer (y 12): `Preview` button 96x22 (accent border always), `Restore defaults` 130x22, then right-aligned dim hint "Changes apply straight away." Confirm pattern (Restore defaults, Reset zone history): first click turns the button label to "Click again to confirm", border #B3261E, for 4 s; second click inside 4 s performs it; otherwise it reverts. No modal popups.
Live preview: any change on Look or Timing replays `ns.Preview()` 0.5 s after the last change (debounced, one timer); the `Preview` button replays at once. Tooltip: `GameTooltip` ANCHOR_RIGHT on row hover after 0.3 s, title white, body muted wrapped.

```
+-----------------------------------------------------------+
| [W] Zoner settings   v1.0.0                        [x] |  <- gold text, 40px bar
|=== gold 2px ==============================================|
|   Look        Timing       Behaviour                      |
|    ‾‾‾‾  (accent underline on the active tab)             |
|  | ANNOUNCEMENT                                      |^|  |
|  Display mode                       [ Cinematic      ]|#|  |
|  | SIZE AND POSITION                                  | |  |
|  Text size                  ----[#]------     100%    | |  |
|  Overall scale              ----[#]------     100%    | |  |
|  Horizontal position        ------[#]------      0%   | |  |
|  Vertical position          ------[#]----       22%   | |  |
|  Opacity                    ---------[#]      100%    | |  |
|  | CONTENT                                            | |  |
|  Territory line                                  [x]  | |  |
|  Level range                                     [x]  | |  |
|  Danger indicator                                [x]  | |  |
|  Decorative elements                             [x]  | |  |
|  Emblem on the divider                           [x]  |v|  |
|  [ Preview ]  [ Restore defaults ]   Changes apply straight away. |
+-----------------------------------------------------------+
```

### 8.1 Look tab
| Caption / label | Control | Setting (default; min-max, step) | Tooltip |
|---|---|---|---|
| ANNOUNCEMENT | | | |
| Display mode | Cycle: Cinematic, Minimal, Disabled (left click next, right click previous) | mode (Cinematic) | "Cinematic shows the full title card. Minimal shows just the zone name, quietly. Disabled turns announcements off without removing the add-on." |
| SIZE AND POSITION | | | |
| Text size | Slider, `%d%%` | textSize x100 (100%; 70-150, step 5) | "Makes the lettering larger or smaller. Ornaments keep their size." |
| Overall scale | Slider, `%d%%` | scale x100 (100%; 50-200, step 5) | "Scales the whole announcement: text, divider and emblem. Does not change this window." |
| Horizontal position | Slider, `%d%%` | posX (0; -40-40, step 1) | "Moves the announcement sideways. 0 is the middle of the screen, negative is left." |
| Vertical position | Slider, `%d%%` | posY (22; -45-45, step 1) | "Moves the zone name up or down. 0 is the middle of the screen, higher is up." |
| Opacity | Slider, `%d%%` | opacity x100 (100%; 20-100, step 5) | "How solid the announcement is. Lower it to make it more subtle." |
| CONTENT | | | |
| Territory line | Toggle | showTerritory (on) | "Shows the kind of territory, for example Alliance Territory or Sanctuary, when the game reports it." |
| Level range | Toggle | showLevels (on) | "Shows the recommended level range when the game provides one. Nothing is shown when it does not." |
| Danger indicator | Toggle | showDanger (on) | "Adds a warning line when the zone's levels are well above yours. It is not a territory type." |
| Decorative elements | Toggle | showDecor (on) | "Shows the ornamental divider." |
| Emblem on the divider | Toggle (greyed, with the tooltip, while Decorative elements is off) | showEmblem (on) | "Shows a small emblem in the middle of the divider. Needs Decorative elements." |

### 8.2 Timing tab
| Caption / label | Control | Setting (default; range, step) | Tooltip |
|---|---|---|---|
| WHEN TO ANNOUNCE | | | |
| Announcement frequency | Cycle: "Every visit", "First visit each session", "First visit per character" | frequency (always) | "Every visit: whenever you enter a different zone. First visit each session: once per zone until you log out or reload. First visit per character: once per zone, ever, for this character." |
| Subzone announcements | Toggle | subzones (off) | "Also announces smaller areas inside a zone, such as towns and landmarks." |
| Cooldown | Slider, `%d s`, shows "Off" at 0 | cooldown (30; 0-120, step 5) | "The same zone will not be announced again within this many seconds. Stops repeats when you hop back and forth over a border." |
| TIMING | | | |
| Duration | Slider, `%.1f s` | duration (3.5; 1.5-8, step 0.5) | "How long the zone name stays fully visible, not counting the fades." |
| Fade in | Slider, `%.1f s` | fadeIn (0.8; 0.2-2.0, step 0.1) | "How long the announcement takes to appear." |
| Fade out | Slider, `%.1f s` | fadeOut (1.2; 0.3-3.0, step 0.1) | "How long the announcement takes to disappear." |
| HISTORY | | | |
| (button) "Forget the zones this character has visited" | Button, confirm pattern | `ns.ResetVisits()` | "Clears the first-visit record and the cooldown timers for this character and this session. Settings are not changed." |

### 8.3 Behaviour tab
| Caption / label | Control | Setting (default) | Tooltip |
|---|---|---|---|
| STAY QUIET | | | |
| In combat | Toggle | suppressCombat (on) | "No announcements while you are in combat. Missed ones are dropped, not shown later." |
| In raids | Toggle | suppressRaid (on) | "No announcements inside raid instances." |
| In dungeons | Toggle | suppressDungeon (off) | "No announcements inside dungeon instances." |
| In battlegrounds | Toggle | suppressBattleground (on) | "No announcements inside battlegrounds." |
| In arenas | Toggle | suppressArena (on) | "No announcements inside arenas." |
| THE GAME'S OWN ZONE TEXT | | | |
| Hide the game's own zone text | Toggle | hideNativeZoneText (on) | "Hides Blizzard's zone name banner while Zoner is on, so you do not see two. The subzone line is hidden too when Zoner announces subzones or you enter a new zone. Everything comes back when Zoner is disabled." |
| RESET | | | |
| (button) "Put every setting back to its default" | Button, confirm pattern | `ns.RestoreDefaults()` | "Restores all settings on every tab. Zone history is not touched." |

The footer `Restore defaults` button is the same action as the Reset row (one handler). The Preview button works in every mode, including Disabled (contract: it says so in chat).

## 9. Strings (enUS; all go through `ns.L`; British spellings in our own strings, Blizzard GlobalStrings as supplied)
| Key / use | Text |
|---|---|
| Welcome line | `Welcome to` (exact capitalization, never upper-cased in code) |
| Level range | `LEVEL` GlobalString + " %d–%d" with U+2013 EN DASH, e.g. "Level 1–10"; one value: `UNIT_LEVEL_TEMPLATE` ("Level %d"). If a GlobalString is nil, fall back to the literal "Level" |
| Territory: sanctuary | `SANCTUARY_TERRITORY` (used by ZoneText.lua:17) |
| Territory: alliance/horde | `FACTION_CONTROLLED_TERRITORY:format(factionName)` (ZoneText.lua:28,35) -> "Alliance Territory" / "Horde Territory" |
| Territory: contested | `CONTESTED_TERRITORY` (ZoneText.lua:41) |
| Territory: ffa | `FREE_FOR_ALL_TERRITORY` (ZoneText.lua:22) |
| Territory: combat zone | `COMBAT_ZONE` (ZoneText.lua:47) |
| Territory: neutral | none. Neutral is a VISUAL fallback only (missing or unrecognised `pvpType`, neutral cities; RESEARCH-API.md §3 rows 54-55): muted green/gold theme, no territory line, no invented "Neutral Territory" text |
| Danger line | `Dangerous for your level` |
| Window title | `Zoner settings` |
| Chat prefix | the word Zoner in colour #F0C966 (see §2) |
| First run (once, when ZonerDB is created) | `Welcome aboard. /zoner opens settings, /zoner preview shows what you will see.` |
| Toggle on | `Announcements on (%s mode).` |
| Toggle off | `Announcements off. /zoner toggle turns them back on.` |
| Mode set | `Cinematic mode.` · `Minimal mode.` |
| Before saved variables exist (every command except help) | `Zoner is not ready yet.` |
| Preview while disabled | `Announcements are off, so this is a preview only.` |
| Restore done | `Settings are back to their defaults.` |
| Visits cleared | `Forgot %d zones this character had visited.` (`Forgot 1 zone this character had visited.` when exactly one) |
| `/zoner reset` | `This forgets every zone this character has visited. Type /zoner reset confirm to go ahead.` |
| Reset confirm button | `Click again to confirm` |
| Unknown command | `I do not know "%s". /zoner help lists what is available.` |
| Status line | `Zone: %s%s, territory: %s, levels: %s, danger: %s, last decision: %s` (subzone in brackets after the zone; "n/a" for nil values) |
| Settings AddOns-list blurb (`## Notes`) | `A cinematic zone-entry announcement for World of Warcraft Forever.` |

Slash help, Baggler-aligned (one `ns.Print` per line, command column padded to 20):
```
/zoner               open settings
/zoner toggle        turn announcements on or off
/zoner preview       show a sample announcement
/zoner minimal       switch to minimal mode
/zoner cinematic     switch to cinematic mode
/zoner status        what Zoner sees here, and why it did or did not announce
/zoner reset         forget visited zones (asks you to confirm)
/zoner help          this list
```

## 10. Accessibility and legibility
1. Minimum effective text: 12 UI units for any announcement line, 24 for the zone name, 14 for "Welcome to" (floors in §3.4, absolute); with all sliders at minimum the composition stays readable rather than shrinking below that. Settings window text: 10 px (`ZonerFontSmall`, captions and footer hint), 11 px (`ZonerFontMuted`, slider values), 12 px body; none below Baggler's 10 px floor.
2. Every line has outline + shadow; no line may be drawn without them; the opacity slider floor is 20% so the text cannot vanish by accident.
3. Colour is never the only signal: territory is spelled in text, emblems differ in silhouette, danger has its own glyph and words.
4. Reduced motion = Minimal mode (alpha-only, no drift, no draw-out), on screen for 3.34 s at defaults with the name fully visible for 2.1 s (§7.2); fade-in floor 0.2 s keeps near-instant appearance available; nothing flashes, pulses, glows or loops; the maximum alpha change rate is one fade, so no element crosses a 3 Hz flash threshold.
5. Never interactive: no mouse, keyboard or tooltip capture (contract F19), strata below panels and tooltips.
6. Settings window: all controls reachable with the mouse; labels are real words, not icons; accent ratios 12.2:1 (gold) and 15.9:1 (text) on #0E0E10, muted 6.9:1.
7. Locale-safe: non-Latin locales use `STANDARD_TEXT_FONT` (§3.5); the layout never assumes Latin glyph widths (everything is measured with `GetStringWidth`).

## 11. Design acceptance checklist (pass/fail, judged on SIMULATED previews unless the item says in-game)
1. The announcement has no panel, border, backdrop or scrim; only text and ornaments.
2. "Welcome to" is written with a capital W and lower-case "to", set in the italic face, never upper-cased.
3. The zone name is the largest element, in cinematic mode at least 2.2x the next-largest line, centred. Measure: `fontRatio` and `nextLine` in `docs/previews/measurements.json`.
4. Stack order top to bottom: Welcome to, zone name, divider (emblem in the centre), territory, level, then danger line; missing data closes the gap with no placeholder.
5. Each of the six territory themes uses its §4 colours; alliance shows blue text with gold ornaments, horde crimson text with bronze ornaments, contested amber/gold, sanctuary silver/white, neutral muted green/gold with no territory line (nothing is invented), ffa red.
6. Danger is orange with a triangle glyph on its own line and does not recolour the divider/emblem/territory; a safe zone shows no orange anywhere.
7. All lines are legible over snow, dark forest and sky renders (outline visible, no line dissolves).
8. Five emblems are original, silhouette-distinct at 56 ru, contain no lion/orc/wolf/tusk/spiked-ring motif and no Blizzard mark.
9. Divider arms taper to a point at both ends, are symmetric, and draw outward from the centre in the cinematic animation; no stretching of the beads.
10. A 24-character zone name shrinks or wraps within 62% of the screen width, never clipped, never overlapping the divider.
11. Timeline matches §7.1 numbers at defaults (name fully visible at 0.92 s, fade-out starts at 4.42 s, gone at 5.62 s); no motion exceeds 10 ru; nothing flashes, glows or bounces.
12. A second announcement replaces the first with a 0.25 s dip, never two overlapping stacks.
13. Minimal mode shows name + optional territory + reduced rule only, alpha-only animation, 3.34 s total with the name fully visible from 0.52 s to 2.62 s (§7.2).
14. Layout is identical in proportion at 1080p, 1440p, 4K and at UI scale 0.64 / 1.0 (all sizes derive from `UIParent:GetHeight()/1080`; the caps scale with `max(1, ru)`, the floors stay absolute, §3.4); no pixel literals in layout code. Measure: name height / screen height = 7.04% in every row of `14-resolution-scale-proof.jpg`. IN-GAME (human): custom TTFs load, the 76-ru name renders without blur/clipping at the user's resolution, the 1-px outline looks as in the simulation.
15. The settings window matches Baggler's chrome (flat 1-px edge, wash and 1-px highlight, gold 2-px top line, tabs with hover and one sliding underline, 30-px rows, toggle/cycle/slider geometry), uses the gold accent only, every setting in §8 has the exact label and tooltip given, Restore defaults and Reset history need a second click, and Preview works from every tab. Placement per §8 (clear of the live preview for a normal name at 1080p and 1440p; the stated limits otherwise).

## 12. Open items handed to others (not design decisions)
- Research must confirm `LEVEL`, `UNIT_LEVEL_TEMPLATE`, `SANCTUARY_TERRITORY` etc. exist in this client (GlobalStrings are not in `reference/wow-ui-source`; only their use is: ZoneText.lua:17-47, UNIT_LEVEL_TEMPLATE in Blizzard_StableUI/Camelot).
- Frontend engineer: Pillow is not installed; use SVG + `rsvg-convert` + `magick`, or stdlib-only TGA writing; keep the generator in `assets-src/`.
- Owner decision (not mine): Zoner's own licence text for ASSET-LICENSES.md §3.

## 13. Amendments after visual review 1 (2026-11-30)
Each line: section, before -> after, why. Code references are to the tree reviewed in an internal review record.

| § | Before | After | Reason (review 1 finding) |
|---|---|---|---|
| 7.2, 10.4, 11.13 | hold starts at 1.3 F', "about 3.3 s" | fade-out starts at 1.3 F' + D' = 2.62 s; total 3.34 s at defaults; name fully visible 0.52-2.62 s | B1: the name was gone at 1.24 s |
| 5.1, 11.3 | "Welcome to" fixed at 34 ru | sized from the fitted name, `clamp(fitted x 34/76, 14, 64 x max(1, ru))`; ratio 2.235 held for every fit; ratio held for the territory, level and danger lines too (finding N1, fixed); only the 12/14-unit floors can lower it | M1 |
| 3.4, 11.14 | caps 128 / 64 / 60 in absolute units | caps x `max(1, ru)`; floors 24 / 14 / 12 absolute | M2 |
| 5.1 row 3, 5.2, 5.3 | name-to-rule gap 0.12 (cinematic), 0.10 (minimal), x name height | 0.02 (all three variants); 0.12 only remains for the divider-less case | m1: the box already contains the font descent |
| 5.1 row 3 | arm 512x16 drawn 12 ru high at any width | native 32:1 aspect, height = width / 32, at most 12 ru x S, at least one physical pixel; the divider stops at 844 ru x S | m2 |
| 5 (anchor) | the name centre is the anchor | same, except that the whole stack is kept 4 ru inside every screen edge | m3 |
| 5.1 row 6 | glyph centred on the line box | glyph lifted 0.05 x text height to the capitals | n2 |
| 7.3 | replacing text starts at t = 0 | starts at the name's start time, so the gap is the dip alone | n3 |
| 8 frame | window at x = -0.26 W | 0.30 W, side away from the announcement, clamped, recomputed on each Open; limits stated | m5 |
| 8 chrome, 3 fonts, 10.1 | no wash, no highlight, title bar y -3, no tab hover or underline slide, slider values 12 px, labels could wrap | wash, 1-px highlight, title bar y -2 height 38, white hover and one sliding underline (0.18 s), `ZonerFontMuted` 11 px for slider values, one-line button labels | m6 a-d |
| 8.2 reset-history tooltip | "Clears the first-visit record for this character and this session. Settings are not changed." | "Clears the first-visit record and the cooldown timers for this character and this session. Settings are not changed." (the button also forgets the cooldown timers) | fix wave 1; code `Options.lua:121`, `Locale.lua:101` |
| 9 visits cleared | `Forgot %d zones this character had visited.` for every count | the same, and `Forgot 1 zone this character had visited.` when exactly one | fix wave 1; code `Core.lua:344-347`, `Locale.lua:118-119` |

`tools/check_design_copy.py` parses §8 and §9 of this file and compares them with the window built from `Options.lua`: 69 of 69 items match after these amendments.

## 13. Note on the 'attached visual reference' (release-gate audit N5)
the project brief section 1 says 'Use the attached visual reference as inspiration'. No reference image or file accompanied the two assignment documents that were received (the project log records the documents only), so the design used the text example in the assignment and the owner's Baggler add-on as its references. If a reference exists, the owner should supply it for a later revision.
