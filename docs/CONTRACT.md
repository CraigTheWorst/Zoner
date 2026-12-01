# Zoner — Architecture & Contract (binding for all engineers and the QA harness)

> This document was written during development, for the project's internal release review. It refers to internal review records, task identifiers and checking tools that are not part of this repository, and to the project's own requirements and brief. The facts and their evidence labels (IN-GAME, AUTOMATED, STATIC, THEORETICAL, SIMULATED) are accurate; the references to unpublished material are not links you can follow.

Owner: MOD. If research (docs/RESEARCH-API.md) or design (docs/DESIGN.md) proves something here wrong, the engineer fixes the contract in this file in the same change and tells the MOD in the task summary. Keep it small. No libraries (no Ace3, no LibStub).

## Files (source tree = `addon/Zoner/`, shipped verbatim in the ZIP under `Zoner/`)
```
Zoner.toc            Interface 16001 (see research), SavedVariables: ZonerDB, SavedVariablesPerCharacter: ZonerCharDB, Category: Map (the value installed add-ons use for map/zone tools)
Locale.lua              ns.L (enUS strings; metatable falls back to the key; fonts rule for non-Latin locales lives in Announcer)
Core.lua                namespace, defaults, schema, validation, saved-variable init/migration, Get/Set, callbacks, Print
Design.lua              (added with Announcer) pure DESIGN numbers as code: font choice/glyph whitelist, palette, layout metrics, name fitting, animation Timeline; exposed as ns.Design and re-exported on ns.Announcer; loads right after Core.lua
Zone.lua                ns.Zone.Get(): reads the client, returns the info table (below). Only file that talks to zone/map/pvp APIs
Rules.lua               PURE decision logic (no frames, no globals reads): Decide / Commit / ResetSession
Announcer.lua           the floating text frame, animations, layout, fonts; Show / Hide / Relayout
Events.lua              event frame + debounce + orchestration (Zone -> Rules -> Announcer) + native-zone-text control
Options.lua             Baggler-styled settings window built from ns.schema; launcher entry in the game's AddOns settings if the API exists
Slash.lua               /zoner and /zn (if no other add-on claims it) command handling
Fonts/  Media/          licensed TTFs and generated TGAs; LICENSE.txt, OFL texts
```
Do not add modules without a reason written here. Every file starts with `local ADDON, ns = ...`. No globals except: `ZonerDB`, `ZonerCharDB`, the slash globals (`SLASH_ZONER1`, and `SLASH_ZONERZN1` only when no other add-on already claims `/zn`), and ONE optional debug handle `_G.Zoner = ns` (read-only convenience; nothing may depend on it), and the names the Options window creates because the client API requires a global name for them: `ZonerFontTitle`, `ZonerFontBody`, `ZonerFontSmall` and `ZonerFontMuted` (the font objects made with `CreateFont(name)`) and `ZonerSettingsFrame` (the settings window, named so it can be listed in `UISpecialFrames` and close with Escape). Everything else local. Lua 5.1 syntax only. Media and font paths are built from `ns.PATH` (`Interface\AddOns\<folder>\`, with the folder name taken from the first vararg `ADDON`), so a manually renamed folder such as `Zoner-main` still draws its fonts and art; only the TOC `IconTexture` stays literal.

## Saved variables
```
ZonerDB     = { schema = 1, settings = { <all keys below> } }      -- account-wide
ZonerCharDB = { schema = 1, visited = { [zoneKey] = true } }        -- per character
```
Missing/corrupt/old data never errors: unknown keys dropped, wrong types/out-of-range values replaced by default (clamped numbers), `visited` rebuilt if not a table. `visited` keeps only `string -> true` entries and is bounded to `ns.MAX_VISITED = 2000` keys (the set has no timestamps, so entries past the cap are dropped arbitrarily on load and by `ns.TrimVisited(keepKey)` after each Commit; a dropped zone simply counts as unvisited again). Saved variables are initialised only by `ns.InitSavedVariables()`, called from Events on Zoner's own ADDON_LOADED, never at file load. A future migration must read `db.schema` BEFORE `cleanSettings` runs and stamp the new version only after migrating. Until then a downgrade (a file written by a newer version) loses its unknown keys and is relabelled schema 1.

## Settings schema (single source for defaults, validation, Options UI, slash, tests). `ns.schema[key] = {type=..., default=..., min=, max=, step=, values=}`
| key | type | default | range / values |
|---|---|---|---|
| mode | enum | "cinematic" | cinematic, minimal, disabled |
| lastActiveMode | enum | "cinematic" | cinematic, minimal (internal; what `toggle` restores) |
| frequency | enum | "always" | always, session, character |
| cooldown | number s | 30 | 0–120 step 5 (same zone key is not re-announced within N s; 0 = off) |
| duration | number s | 3.5 | 1.5–8 step 0.5 (hold time at full opacity, cinematic) |
| fadeIn | number s | 0.8 | 0.2–2.0 step 0.1 |
| fadeOut | number s | 1.2 | 0.3–3.0 step 0.1 |
| scale | number | 1.0 | 0.5–2.0 step 0.05 (whole composition) |
| textSize | number | 1.0 | 0.7–1.5 step 0.05 (text only, relative) |
| posX | number % | 0 | -40–40 step 1 (percent of screen width from centre) |
| posY | number % | 22 | -45–45 step 1 (percent of screen height from centre, positive = up) |
| opacity | number | 1.0 | 0.2–1.0 step 0.05 |
| showTerritory | bool | true | territory line |
| showLevels | bool | true | level range line |
| showDecor | bool | true | divider + ornaments |
| showEmblem | bool | true | centre emblem on the divider |
| showDanger | bool | true | danger marker (only when level data is reliable) |
| subzones | bool | false | announce subzone changes |
| suppressCombat | bool | true | |
| suppressRaid | bool | true | |
| suppressDungeon | bool | false | |
| suppressBattleground | bool | true | |
| suppressArena | bool | true | |
| hideNativeZoneText | bool | true | hides Blizzard's own zone text while Zoner is not disabled (see Events) |

DESIGN.md may refine ranges/defaults; if it does it wins and this table is updated by the engineer who notices.

Implementation notes (Core.lua): `spec.type` is `"enum"|"number"|"bool"`; enum specs also carry `values` (ordered array, for cycle controls) and `valueSet`. `ns.settingKeys` is the stable key order for UIs (`pairs(ns.schema)` is unordered); `ns.defaults` is the default table. `ns.Validate(key, value) -> ok, cleaned`: `ok=false` means unusable (unknown key, wrong type, NaN, secret value) and `cleaned` is the default; numbers outside the range are clamped and `ok=true`. Values are not snapped to `step` (the UI controls own stepping).

## ns.Zone.Get() -> info | nil
```
info = {
  zone = "Elwynn Forest",            -- GetZoneText(); nil/"" => return nil (nothing to announce)
  subzone = "Goldshire" | "",        -- GetSubZoneText()
  key = "n:Elwynn Forest",           -- visit key = "n:" .. zone text (identity is the settled zone TEXT, like Blizzard's own banner; dungeon floors / map-id changes under the same zone name must NOT re-announce)
  mapID = 37 | nil,                  -- C_Map.GetBestMapForUnit("player"); used ONLY to look up levels
  territory = "alliance"|"horde"|"contested"|"sanctuary"|"neutral"|"ffa"|"combat",   -- from C_PvP.GetZonePVPInfo only
  territoryLabel = "Alliance Territory" | nil,   -- built from Blizzard GlobalStrings; nil if not derivable
  minLevel = 1 | nil, maxLevel = 10 | nil,       -- from the client only; nil when missing/zero/restricted
  danger = false,                                 -- true only if minLevel known and minLevel - UnitLevel("player") >= 5 (constant DANGER_GAP, documented)
}
```
Territory mapping (RESEARCH-API.md §3, binding): `local pvpType, isSubZonePvP, factionName = C_PvP.GetZonePVPInfo()` (may return nothing).
sanctuary -> "sanctuary" (label SANCTUARY_TERRITORY) · contested -> "contested" (CONTESTED_TERRITORY) · arena -> "ffa" (FREE_FOR_ALL_TERRITORY; this is a TERRITORY type, not the arena activity) · combat -> "combat" (COMBAT_ZONE) ·
friendly/hostile with non-empty factionName -> label = FACTION_CONTROLLED_TERRITORY:format(factionName) exactly as Blizzard does; territory = "alliance"/"horde" when factionName equals the localized FACTION_ALLIANCE / FACTION_HORDE global (nil-guarded), otherwise "neutral" visuals but keep the returned label ·
anything else (nil, "", unknown, friendly/hostile without a faction name) -> territory "neutral", territoryLabel nil (neutral is a VISUAL fallback only: never print "Neutral Territory"). Never infer the owner from UnitFactionGroup. If a Blizzard GlobalString is nil, fall back to the English literal from Locale.lua.
Levels (RESEARCH-API §4): `C_Map.GetMapLevels(mapID)` returns playerMin, playerMax, petMin, petMax; accept the player pair only if both are numbers (not issecretvalue), both are integers in 1..1000 (`MAX_PLAUSIBLE_LEVEL`, a data-sanity bound, not a game rule), min <= max; never use pet levels, never inherit a parent map's levels. Danger needs a valid minLevel and a valid `UnitLevel("player")` (`-1`/0/non-integer = unknown = not dangerous). A subzone text identical to the zone text is reported as `subzone = ""` (as Blizzard's own banner does). Pure helpers exposed for tests and UIs: `ns.Zone.Classify(pvpType, factionName) -> territory, label|nil`, `ns.Zone.ValidLevels(min, max) -> min, max | nil`, `ns.Zone.IsDanger(minLevel, playerLevel)`, constants `ns.Zone.DANGER_GAP = 5`, `ns.Zone.MAX_PLAUSIBLE_LEVEL`. English fallbacks for the GlobalStrings live in Locale.lua (`L.GlobalOr(name, fallback)`).
Never a hard-coded zone/level table. Every API call is guarded (`if C_Map and C_Map.GetMapLevels`) and pcall'd where the research says it may error. Returns nil rather than a half-built table when the zone name is unavailable.

## ns.Rules (pure)
```
state = { now = <seconds>, session = {[key]=true}, lastShown = {[key]=time}, charVisited = ZonerCharDB.visited }
env   = { inCombat=bool, instanceType = "none"|"party"|"raid"|"pvp"|"arena"|"scenario"|nil, isBattleground=bool, isArena=bool }
ns.Rules.Decide(settings, info, kind, state, env) -> show:boolean, reason:string   -- kind = "zone"|"subzone"
ns.Rules.Commit(settings, info, kind, state)                                        -- marks session/char/lastShown AFTER a show; Events calls it from payload.onStart (see Events)
ns.Rules.ResetSession(state)
```
Reasons (strings, for tests and `/zoner status`): "disabled", "no-info", "subzones-off", "combat", "raid", "dungeon", "battleground", "arena", "frequency-session", "frequency-character", "cooldown", "ok" — evaluated in exactly this order; the first that applies is returned. A subzone announcement with an empty subzone is "no-info". `env.instanceType == "pvp"` also counts as battleground and `"arena"` as arena (conservative backup for the activity flags); other instance types, including unknown ones, are not suppressed. Cooldown is `now - lastShown[key] < cooldown` (strict; a negative elapsed time never blocks). Suppressed announcements are DROPPED, never queued (no backlog). Visit tracking is committed only when an announcement is actually shown (suppressed entries do not burn a "first visit"). `Commit` writes `session[key]`, `charVisited[key]` and `lastShown[key] = state.now` regardless of the current frequency, so switching frequency later sees an honest history. `ResetSession(state)` clears `session` and `lastShown` (not `charVisited`). `ns.Rules.Key(info, kind)` returns the visit key.
Subzone key = zone key .. "/" .. subzone.

## ns.Announcer
```
payload = { kind="zone"|"subzone", mode="cinematic"|"minimal", zone, subzone, territory, territoryLabel, minLevel, maxLevel, danger, preview=bool, onStart=function|nil }
ns.Announcer.Show(payload)    -- applies payload.mode + current settings; replaces any announcement in flight (cross-fade per DESIGN)
-- payload.onStart (optional, added by Events only): called once, pcall-guarded, when the announcement actually STARTS, i.e. immediately inside Show when the Announcer is idle, or after the replacement dip when one was in flight. A payload that is replaced, hidden, or dropped (Hide, disable, leaving the world, combat) before it starts never calls it.
ns.Announcer.Hide(instant)    -- stops animation, hides, removes OnUpdate
ns.Announcer.IsShowing() -> bool
ns.Announcer.Relayout()       -- re-applies scale/position/fonts (settings change, UI_SCALE_CHANGED, DISPLAY_SIZE_CHANGED)
ns.Announcer.DropQueued(zoneName)  -- forgets the payload waiting behind the dip unless its zone is zoneName; the card on screen is untouched (Events calls it for every newly settled zone or subzone)
```
A payload is copied by Show (shallow, every field): the Announcer keeps its own copy, so changing the caller's table afterwards has no effect. A `payload.preview` Show is ignored (returns false) while a non-preview payload is queued; a preview over a card that is playing dips it like any other. Test and tooling seams, not for other add-ons: `ns.Announcer.IsShowing`, `ns.Announcer.Inspect`, `ns.Options.Toggle`, `ns.Options.IsOpen`, `ns.Options.Inspect`. `ns.Options.Resnap()` re-snaps the window's borders and is called by Events on UI_SCALE_CHANGED / DISPLAY_SIZE_CHANGED.
Frame is non-interactive: EnableMouse(false), no keyboard, no clicks, correct strata (research). No permanent OnUpdate: use AnimationGroups or an OnUpdate that is set only while animating and cleared in the same code path that ends the animation.
Implementation notes (Announcer.lua / Design.lua): `Show` returns true when the payload has a name to draw (zone for kind "zone", subzone for kind "subzone"), false otherwise (nothing happens). `payload.mode` picks the layout (anything but "minimal" renders as cinematic). Territory line text is `payload.territoryLabel` only; level text is `ns.L.LevelRange` after `ns.Zone.ValidLevels`; the danger line needs `payload.danger == true`. Pure helpers for tests, also on `ns.Announcer`: `ChooseFont(locale, text, role)` (role welcome|name|line; returns path, isCustom), `Timeline(variant, F, D, O, t)` (variant cinematic|cinematic-subzone|minimal; returns ONE reused table of per-element {alpha, yOffset in ru, progress} plus total/holdStart/finished), `ComputeMetrics(screenW, screenH, settings, variant, physicalH)` (variants also minimal-subzone), `FitName(width, maxW, nominalHeight, minHeight)` -> height, wrap, `GetTheme(territory)`. Effective text sizes are clamped to DESIGN 3.4 (name 24-128, Welcome 14-64, other lines 12-60 UI units), so above ru = 1.68 the name stops growing with the screen. `ru` is `UIParent:GetHeight() / 1080`; UIParent's height in UI units is 768 / UIParent's effective scale whatever the resolution, so ru depends on the UI scale, not on the pixel count (a 4K screen at UI scale 1.0 gives ru of about 0.71). It is still the right normaliser, being 1/1080 of the screen height at any resolution and scale. The legibility floors (24, 14, 12) are in UI units, so their size in pixels varies with the UI scale.

## ns core API (Core.lua)
```
ns.Get(key) / ns.Set(key, value) -> ok, err      -- validates against schema, clamps, saves, fires callbacks; err = "unknown setting"|"invalid value"|"not ready"; Get works (returns defaults) before init
ns.RegisterCallback(event, fn) / ns:Fire(event, ...)   -- events: "SETTING_CHANGED"(key,value) (only when the value changed), "RESET"(scope: "settings"|"visits"); a failing listener is reported to geterrorhandler() and does not stop the others
ns.SetMode(mode)           -- keeps lastActiveMode (Set("mode", x) does too)
ns.ToggleEnabled() -> newMode   -- disabled <-> lastActiveMode
ns.RestoreDefaults()       -- settings only (not visit history); prints "Settings are back to their defaults." itself (callers must not print again)
ns.ResetVisits() -> count  -- character history + session + cooldowns; prints "Forgot %d zones ..." (singular "Forgot 1 zone ...") itself
ns.Print(fmt, ...)         -- chat line with Zoner prefix, color per DESIGN; formats only when extra args are given
ns.MakePayload(info, kind, preview) -> payload   -- Announcer payload; payload.mode is never "disabled" (last active mode is used); payload.followMode = true tells the Announcer to resolve the mode again with ns.EffectiveMode() when the card starts
ns.EffectiveMode() -> "cinematic"|"minimal"   -- the mode, or lastActiveMode while disabled
ns.Preview(silent) -> shown   -- shows a sample announcement bypassing Rules (uses the current real zone if available, else the built-in sample name "Sample Vale"), respects mode except "disabled" (preview works even when disabled and renders in lastActiveMode). While disabled it prints "Announcements are off, so this is a preview only." for an explicit preview (/zoner preview, the Preview button); `silent` = true (the debounced live preview after a slider change) prints nothing.
ns.GetSettings()           -- live settings table (read-only by convention); ns.state = { now, session, lastShown, charVisited } passed to Rules
ns.IsSecret(value)         -- issecretvalue wrapper, false when the function does not exist
ns.L                       -- Locale.lua: keyed by the ENGLISH TEXT itself (missing key returns the key); helpers L.Fmt(key, ...) (never throws), L.GlobalOr(globalName, fallback), L.LevelSpan(min, max) ("1–10"), L.LevelRange(min, max) ("Level 1–10" / "Level 12")
```

## Events.lua behaviour (reference; tests assert this)
- Registers ADDON_LOADED (own name only: init/migrate saved variables BEFORE anything else, then install the native hook; Events must not act before that), PLAYER_LOGIN, PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi), PLAYER_LEAVING_WORLD, ZONE_CHANGED_NEW_AREA, ZONE_CHANGED, ZONE_CHANGED_INDOORS, PLAYER_REGEN_DISABLED, UI_SCALE_CHANGED, DISPLAY_SIZE_CHANGED. No event-order assumptions (RESEARCH-API §2: ordering is UNVERIFIED). `ns.Events.OnEvent(event, ...)` is the dispatcher the frame script calls (tests drive it directly).
- Each zone event/PEW schedules ONE trailing-edge evaluation: generation counter + `C_Timer.After(0.2, cb)`; a callback whose generation is stale does nothing. PLAYER_LEAVING_WORLD bumps the generation (cancels pending) and calls `ns.Announcer.Hide(true)` (nil-guarded), so a card never freezes across a loading screen and resumes stale. Switching to disabled only calls `Hide(true)`: the pending evaluation still runs (Rules answers "disabled") so the settled zone stays honest. Every newly settled zone or subzone first calls `Announcer.DropQueued(zone)`, shown or not, so a card still waiting behind the dip for a zone the player has left never plays. If the settled zone text is empty, retry ONCE after another 0.2 s, then give up silently (no polling).
- Settled-identity dedupe: remember the last settled zone text and last subzone; evaluation classifies the change as "zone" (zone text differs, or the event was ZONE_CHANGED_NEW_AREA/PEW arrival into a different zone), "subzone" (same zone, different non-empty subzone) or nothing. Event NAME alone never decides.
- `PLAYER_ENTERING_WORLD` with `isReloadingUi == true`: do NOT announce (just record the current settled zone: the first settled evaluation after the reload is silent). Initial login, instance/portal loading screens: treat as a zone entry for the settled zone.
- Env is gathered inside the callback at display time (combat = InCombatLockdown() or UnitAffectingCombat("player"); instanceType from IsInInstance(); battleground = C_PvP.IsBattleground() or instanceType=="pvp"; arena = C_PvP.IsArena() or instanceType=="arena"; raid = "raid"; dungeon = "party"). Unknown instance types (scenario/interior/...) are NOT suppressed. Every API nil-guarded and pcall'd.
- Suppressed announcements are dropped; entering suppression (PLAYER_REGEN_DISABLED when suppressCombat is on) hides any announcement in flight with Announcer.Hide(false).
- `hideNativeZoneText` (RESEARCH-API §1, recommendations): NEVER UnregisterEvent/UnregisterAllEvents/replace Blizzard functions (forbidden-aspect and taint risk, UNVERIFIED) and never rely on SetAlpha(0) (FadingFrame_OnUpdate rewrites alpha). Method: once, at the add-on's own ADDON_LOADED right after `InitSavedVariables` (Blizzard's frames already exist then), `pcall(function() ZoneTextFrame:HookScript("OnShow", ...) SubZoneTextFrame:HookScript("OnShow", ...) end)`. The hooks only read plain flags; no registration changes, fully reversible without reload. Frames are nil-guarded; failure is silent and leaves Blizzard's text visible; record `ns.nativeHook = "ok" | "unavailable"` for `/zoner status`. Policy (what is hidden):
  - The ZONE NAME banner (ZoneTextFrame) is hidden whenever `ns.Get("hideNativeZoneText") and ns.Get("mode") ~= "disabled"`.
  - The SUBZONE banner (SubZoneTextFrame) is hidden only while that holds AND `ns.Events.ShouldHideSubzoneBanner()` is true: (a) `subzones` is on (Zoner announces subzones itself), or (b) the event is a zone entry, i.e. at OnShow time `GetZoneText()` (pcall-guarded; a missing, empty, secret or non-string value counts as "do not hide") differs from the last settled zone text, so the native subzone line would sit beside Zoner's card. With `subzones` off and a move between subzones of the SAME zone Blizzard's subzone banner stays visible, because nothing of Zoner's replaces it.
  - Option off or mode disabled: neither frame is touched.
  - A subzone banner that is ALREADY visible (kept visible by an earlier same-zone step with `subzones` off) would receive Blizzard's next `FadingFrame_Show` without an OnShow (Show() on a visible frame fires none). Two measures: (1) the ZoneTextFrame OnShow hook (a zone entry always shows ZoneTextFrame first, ZoneText.lua ZoneText_OnEvent) also hides a visible SubZoneTextFrame when `ShouldHideSubzoneBanner()` is true (pcall-guarded), so Blizzard's following Show is a hidden-to-shown transition and the subzone hook runs; (2) when a ZONE entry is approved by Rules, `present` hides a still-visible SubZoneTextFrame if hiding is on (pcall-guarded). A same-zone subzone step with `subzones` off still leaves Blizzard's subzone banner alone.
- Visit commit: `present` gives the payload an `onStart` callback; the Announcer calls it when the announcement actually starts, and the callback does `state.now = GetTime()`, `Rules.Commit` and `ns.TrimVisited`. With the Announcer idle that is immediate, inside Show. A payload queued behind a replacement dip and then dropped before it starts (disable, Hide, PLAYER_LEAVING_WORLD, combat start, replaced by a later payload) commits nothing, so the zone is not marked visited, no cooldown starts, and returning later still announces it. The cooldown clock starts when the card starts.
- Options live preview: switching `mode` to "disabled" (window cycle click, `/zoner toggle`, anything firing SETTING_CHANGED) cancels the pending debounced preview, and a preview timer that fires while the mode is disabled does nothing. The explicit Preview button and `/zoner preview` still work when disabled.
- `openSettings` (the launcher button in the game's Options): out of combat it closes the game's panel with `pcall(SettingsPanel.Close, SettingsPanel)` (Blizzard's own path, which asks before discarding unapplied game settings), then opens Zoner's window. It does not call `HideUIPanel`.
- `ns.Events.GetLastDecision()` (what `/zoner status` reports) keeps the last meaningful decision: a "subzones-off" decision is never recorded, so walking through subzones with `subzones` off does not replace the reason the last zone entry was shown or dropped.
- No polling. No OnUpdate in this file.
- First-run: when ZonerDB is created fresh (missing or not a table), the welcome line is printed once at PLAYER_LOGIN (chat is not reliably ready at ADDON_LOADED).
- `ns.Events.GetLastDecision() -> { kind, reason, show, zone } | nil` (a copy; set on every Rules decision except "subzones-off", not on deduplicated no-change evaluations). Settings listeners in Events: switching `mode` to "disabled" calls `Announcer.Hide(true)` (it no longer bumps the generation); changes to scale/textSize/posX/posY/opacity call `Announcer.Relayout()`. The Settings-panel launcher button closes the game's SettingsPanel (pcall'd, out of combat) before calling `ns.Options.Open()`.

## Slash commands
`/zoner` open settings · `toggle` · `preview` · `minimal` · `cinematic` · `status` (two chat lines: zone info the addon sees incl. territory/levels/danger and the last decision reason per DESIGN §9; then mode, frequency and `ns.nativeHook`) · `reset` (prints the instruction; `reset confirm` performs `ns.ResetVisits()`) · `help` (rows are `%-20s %s`, i.e. the description starts in column 22, matching the DESIGN §9 block). `/zn` alias only when no `SLASH_*` global already holds the value `/zn` (any key, any case; scanned once at load); it uses the key `ZONERZN` (`SLASH_ZONERZN1`, `SlashCmdList["ZONERZN"]`) so it cannot collide with another add-on's own key. Unknown arg => the "I do not know ..." line. Nothing else. `ns.Slash.Parse(msg) -> command, argument, typedCommand` and `ns.Slash.Handle(msg)` are exposed for tests.

## Quality bars every engineer must meet before marking a task done
1. `luac5.1 -p <file>` clean for every file (`luac` on this box is 5.5; the client is Lua 5.1/LuaJIT-like — write 5.1 syntax: no goto, no integer division, no bit ops operators, no `//`). Tools available: luajit, lua5.1, luac5.1, magick, rsvg-convert, and `/usr/bin/python3` WITH Pillow 13 and pytest (fontTools is NOT installed).
2. No accidental globals (check with the harness's global-leak test once it exists).
3. Run the tests that exist; paste the real output.
4. Comment WHY, not what; no dead code, no debug prints, no TODOs in shipped files.
