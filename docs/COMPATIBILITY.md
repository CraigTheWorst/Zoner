# Zoner compatibility assessment

> This document was written during development, for the project's internal release review. It refers to internal review records, task identifiers and checking tools that are not part of this repository, and to the project's own requirements and brief. The facts and their evidence labels (IN-GAME, AUTOMATED, STATIC, THEORETICAL, SIMULATED) are accurate; the references to unpublished material are not links you can follow.

Status: release candidate, Zoner 1.0.0, refreshed after fix wave 6 against the add-on source in the working tree; the API tables below were rebuilt from `grep` over `addon/Zoner/*.lua` and the build 1.60.1.71139 UI export. Reviewed once by release-gate audit 1 (Claude, requirements analyst, a non-author employee, 2026-11-30, an internal review record), whose corrections K1 to K9 are applied here. This is independent review by Claude non-author employees; the cross-vendor (Codex) compatibility and code reviews are OUTSTANDING and have not happened. In-game validation is OUTSTANDING too: the add-on has never run in the game client.

Evidence words: IN-GAME, AUTOMATED, STATIC, THEORETICAL, SIMULATED, as in the project requirements. Nothing in this document is IN-GAME. Status words VERIFIED, PARTIAL and UNVERIFIED are the ones used in [RESEARCH-API.md](RESEARCH-API.md) (called "RA" below, with its section number). VERIFIED there means the cited source states the contract, not that Zoner has run in the game.

## 1. Target

| Item | Value | Evidence |
|---|---|---|
| Game | World of Warcraft Forever (Wine/Proton install on the development machine) | REQUIREMENTS.md "Verified client facts" |
| Client build | 1.60.1.71139 (product `wowf`) | STATIC: `reference/wow-ui-source/version.txt`, matches the installed client per REQUIREMENTS.md |
| TOC `## Interface` | `16001` | STATIC: `addon/Zoner/Zoner.toc` line 1 |
| UI family | Mainline UI code with Camelot overrides. Not treated as old Vanilla Lua | RA section 1 and 11, PARTIAL |
| Lua | 5.1-style syntax only; checked with `luac5.1 -p` and LuaJIT | AUTOMATED (project quality bar in CONTRACT.md) |

## 2. TOC interface decision

Zoner declares only `## Interface: 16001`.

- 16001 is the interface number recorded for the installed Forever 1.60.1 client (REQUIREMENTS.md). The game's UI source does not state it: the only explicit interface line found in the exported Blizzard TOCs was `0`, so those files do not prove 16001 (RA section 7, PARTIAL). In the game, the fourth value returned by `GetBuildInfo()` can confirm it (check 1 in [IN-GAME-VALIDATION.md](IN-GAME-VALIDATION.md)).
- Baggler's TOC also lists `120105` and `120107`. Those are retail-flavour numbers. Zoner was developed and tested against Forever only, so listing them would make an untested client look supported. A list of several numbers also does not change which APIs the add-on calls (RA section 7).
- No other client is claimed: not retail, not Classic Era, not another Classic version.

## 3. Client APIs the add-on uses

Pulled from the source with `grep` (commands and results in the project's documentation checks (unpublished)), not from memory. "Status" is the RA status for that API. Rows marked "not in RA" were not covered by the research sheet; for those the entry says what was found by reading the UI export (STATIC) and is for the reviewers to confirm. Evidence classes: STATIC means read against the UI export in `reference/wow-ui-source` (build 1.60.1.71139); AUTOMATED means exercised in the offline mock client, which is not the game. Nothing is IN-GAME.

Every client read in `Zone.lua` and the environment reads in `Events.lua` are guarded (`type(fn) == "function"`, `pcall`), so a missing or failing function means "unknown" rather than an error. A few calls are made directly because every client has them: `GetTime`, `GetLocale`, `CreateFrame`, `C_Timer.After`, `UIParent` and the widget methods. That guarding is AUTOMATED-tested in the mock client only. The mock client is generated from the same API documentation, so it checks that a method exists on the widget type, not that the real client behaves as documented.

### Events registered (`Events.lua`)

| Event | Use | RA | Status |
|---|---|---|---|
| ADDON_LOADED | initialise saved variables for Zoner only, then install the native-text hook (Blizzard's frames already exist: they are created when the base UI loads, STATIC) | 2, 7 | VERIFIED (exists); whether a zone event can reach the banner before this is UNVERIFIED |
| PLAYER_LOGIN | register the Settings entry, first-run message | 2 | VERIFIED (exists); ordering UNVERIFIED |
| PLAYER_ENTERING_WORLD (isInitialLogin, isReloadingUi) | schedule an evaluation; the reload flag makes the first settled evaluation silent, a login is announced | 2 | VERIFIED payload; order against zone events UNVERIFIED |
| PLAYER_LEAVING_WORLD | cancel pending evaluations and hide a card on screen at once (OnUpdate does not run during a loading screen) | 2 | VERIFIED |
| ZONE_CHANGED_NEW_AREA, ZONE_CHANGED, ZONE_CHANGED_INDOORS | schedule an evaluation; the event name never decides, only the settled zone text | 2 | VERIFIED exist; exact semantics PARTIAL |
| PLAYER_REGEN_DISABLED | hide an announcement on screen when combat starts | 5 | PARTIAL (no payload; relation to other events undocumented) |
| UI_SCALE_CHANGED, DISPLAY_SIZE_CHANGED | re-lay out the announcement and re-snap the settings window's hairline borders to the new pixel size | 8 | VERIFIED; whether the handler sees the already-updated UIParent size is UNVERIFIED (the layout is also recomputed on every Show) |

Ten events in all; the unit and scenario tests check that the registered set equals this list (AUTOMATED).

### Functions and tables

| API | Used in | RA | Status | Notes |
|---|---|---|---|---|
| GetZoneText(), GetSubZoneText() | Zone, Events (zone text read inside the subzone-banner hook) | 2 | PARTIAL | Return non-nil strings, may be empty or stale; Zoner ignores empty/blank and retries once after 0.2 s |
| C_PvP.GetZonePVPInfo() | Zone | 3 | VERIFIED | May return nothing; type strings are not a closed list; unknown means neutral look, no label |
| C_Map.GetBestMapForUnit("player") | Zone | 4 | VERIFIED | Used only to look up levels |
| C_Map.GetMapLevels(mapID) | Zone | 4 | VERIFIED contract; coverage UNVERIFIED | Only the player pair is used; absent, zero or reversed values are discarded |
| UnitLevel("player") | Zone | 6 | VERIFIED | Needed only for the danger flag |
| IsInInstance() | Events | 5 | VERIFIED | "raid" and "party" drive suppression; "pvp" and "arena" back up the activity flags |
| C_PvP.IsBattleground(), C_PvP.IsArena() | Events | 5 | VERIFIED | |
| InCombatLockdown(), UnitAffectingCombat("player") | Events | 5 | VERIFIED | Either one counts as in combat |
| C_Timer.After(seconds, fn) | Events, Options | 2 | VERIFIED | Called directly (documented in `UITimerDocumentation.lua`). No cancel handle, so stale callbacks are ignored by a generation counter |
| issecretvalue(value) | Core | 10 | VERIFIED | Looked up lazily; values it flags are not compared or stored |
| GetTime() | Events | not in RA | STATIC: documented as returning a number (`SystemTimeDocumentation.lua`, `GetTime`), used throughout the UI export | Used for cooldown timing |
| GetLocale() | Announcer | 8 | PARTIAL (RA does not claim a complete locale list) | Picks the font; ruRU, koKR, zhCN, zhTW use the game's font |
| UIParent:GetWidth(), UIParent:GetHeight() | Announcer, Options | not in RA | STATIC: `PixelUtil.lua` lines 3-14 give the pixel arithmetic | Every size in the announcement is a share of `UIParent:GetHeight() / 1080`. The real value at a given resolution and UI scale is UNVERIFIED (check 20 in [IN-GAME-VALIDATION.md](IN-GAME-VALIDATION.md)) |
| GetPhysicalScreenSize() | Announcer, Options | 8 | VERIFIED | One-pixel snapping only; optional |
| frame:GetEffectiveScale() | Options | 8 | VERIFIED | May be a secret value for some frames; the code rejects secret or non-positive values |
| STANDARD_TEXT_FONT | Design | 8 | PARTIAL | Fallback font path, used only if it is a non-empty string; otherwise a built-in path. The settings window reads it through `Design.StandardFont` |
| CreateFont(name) | Options | 8 | PARTIAL | Own uniquely named font objects (`ZonerFontBody`, `ZonerFontSmall`, `ZonerFontMuted`, `ZonerFontTitle`); Blizzard's are never changed |
| FontString:SetFont(path, height, flags) | Announcer, Options | 8 | PARTIAL | Returns a success boolean; on false the game's font is used. Does not prove the bundled TTFs render |
| FontString:SetWordWrap, SetSpacing, GetStringWidth, GetStringHeight, GetWrappedWidth | Announcer | not in RA | STATIC: all documented in `SimpleFontStringAPIDocumentation.lua` (`GetWrappedWidth` line 428, `SetSpacing` line 654, `SetWordWrap` line 720). AUTOMATED in the mock. Real wrapped width and line height UNVERIFIED | `GetWrappedWidth` gives the widest wrapped line and falls back to `GetStringWidth` when the client returns nothing usable. A negative `SetSpacing` is accepted by type; its look is UNVERIFIED (known limitation 29) |
| FontString:SetMaxLines(1), SetWordWrap(false) | Options (buttons) | not in RA | STATIC: `SetMaxLines` is documented in `SimpleFontStringAPIDocumentation.lua` line 580 | Keeps a long button label on one line |
| Texture:SetGradient("VERTICAL", minColor, maxColor) with CreateColor(r, g, b, a) | Options | not in RA | STATIC: signature `(orientation, minColor, maxColor)` with colour mixins (`SimpleTextureBaseAPIDocumentation.lua` line 439); `CreateColor` is in `Blizzard_SharedXMLBase/Color.lua`. The call is inside `pcall`; a plain colour table is the fallback where `CreateColor` is missing, and a flat averaged tint where the call errors | Draws the window's background wash. Whether it renders visibly is UNVERIFIED (IN-GAME-VALIDATION check 24). Colours are passed bottom first, which matches the architecture review's reading of the API |
| Texture/FontString setters (SetTexture, SetTexCoord, SetVertexColor, SetShadowColor, SetShadowOffset, SetJustifyH, SetTextColor, SetColorTexture) | Announcer, Options | 8 | VERIFIED | SetTexCoord is used with the argument order of the documentation; orientation of the mirrored divider arm is not checked in a client. The plain widget methods (`SetAlpha`, `SetShown`, `Show`, `Hide`, `SetPoint`, `SetSize` and the like) are documented in the `Simple*APIDocumentation.lua` files (STATIC) |
| Settings.RegisterCanvasLayoutCategory, Settings.RegisterAddOnCategory | Events | 9 | VERIFIED | Optional, wrapped in `pcall`; failure only means no Options > AddOns entry |
| SettingsPanel:Close() | Events | not in RA | STATIC: Blizzard's own close call (`Blizzard_SettingsPanel.lua` line 256 defines it and line 42 calls it; `MainMenuBarMicroButtons.lua` line 2046 calls it too) | Called with `pcall(panel.Close, panel)` and only when `InCombatLockdown()` is false, before the settings window opens. Replaced `HideUIPanel`, which skips Blizzard's unapplied-changes prompt. Effect on unapplied game settings changed in the same visit is UNVERIFIED |
| SlashCmdList / SLASH_ZONER1 | Slash | 9 | VERIFIED | Insecure path, as the research recommends. `/zn` (key `SLASH_ZONERZN1`, list key `ZONERZN`) is claimed only if no other `SLASH_*` global already holds `/zn` |
| ZoneTextFrame, SubZoneTextFrame, `frame:HookScript("OnShow", fn)` | Events (`installNativeHook`, run from the ADDON_LOADED handler) | 1 | PARTIAL | See section 5. `HookScript` is documented (`SimpleScriptRegionAPIDocumentation.lua`, `HookScript`, line 365). The two frames come from `ZoneText.xml` in the base UI (STATIC). The two hooks are installed inside one `pcall` and count as installed only as a pair: `ns.nativeHook` is `ok` only when both succeeded, and nothing is hidden unless it is `ok`. Each hook function calls `Hide` through `pcall` and only while the option is on and the mode is not Disabled. Behaviour in the client UNVERIFIED |
| `SubZoneTextFrame:IsShown()` then `SubZoneTextFrame:Hide()`, outside any hook | Events (`hideNativeSubzoneBanner`, called from the zone banner hook and from `present`) | 1 | PARTIAL | Third call site that hides a Blizzard frame. Blizzard's `Show()` on a frame that is already visible raises no `OnShow`, so a subzone line left on screen by an earlier same-zone step can only be cleared by an explicit call when a new zone is entered. `IsShown` is annotated as possibly returning a secret value (`SimpleFrameAPIDocumentation.lua`, `SimpleScriptRegionAPIDocumentation.lua`); a conditional on a secret would raise, and that is why the whole body sits inside `pcall`. The call was checked against Blizzard's real `ZoneText.lua` in the offline harness (AUTOMATED). Behaviour in the client UNVERIFIED |
| frame:HookScript("OnEnter" / "OnLeave", fn) | Options | not in RA | STATIC: same documented method, on Zoner's own settings controls | Forwards a row's hover to its tooltip |
| C_AddOns.GetAddOnMetadata(name, "Version") | Options | not in RA | STATIC: documented in `AddOnsDocumentation.lua`, namespace `C_AddOns` | Only for the version text in the window title; `pcall`'d; falls back to "1.0.0" |
| UISpecialFrames | Options | not in RA | STATIC: a global table in the UI export (`UIParentPanelManager.lua` line 21) | Lets Esc close the settings window |
| GameTooltip (SetOwner, GetOwner, SetText, AddLine, Show, Hide) | Options | not in RA | STATIC: used widely in the UI export. The API documentation lists `Show` and `Hide` as frame methods but omits `SetOwner`, `GetOwner`, `SetText` and `AddLine`, so the mock client allows those four by name | `Hide` only when the tooltip's owner is still Zoner's own row |
| geterrorhandler() | Core | not in RA | STATIC: used in the UI export | Reports errors from a failing listener to the game's handler |
| Slider and ScrollFrame calls (SetMinMaxValues, SetValueStep, SetObeyStepOnDrag, SetOrientation, SetThumbTexture, GetThumbTexture, SetValue, SetScrollChild, SetVerticalScroll, EnableMouseWheel) | Options | not in RA | STATIC: documented in `SimpleSliderAPIDocumentation.lua` and `SimpleScrollFrameAPIDocumentation.lua` | `SetObeyStepOnDrag` is only called when the slider has it |
| Frame methods on Zoner's own frames: CreateFrame, SetFrameStrata, EnableMouse, SetMovable, SetClampedToScreen, SetToplevel, RegisterForDrag, StartMoving, StopMovingOrSizing, Raise, SetScript, SetPoint, SetSize, plus the Slider and ScrollFrame calls above | Announcer, Options | 8, 10 | Mixed; see COMPLIANCE.md section 3 | `EnableMouse` and `SetFrameStrata` are documented as protected functions (RA section 10); they are called only on Zoner's own frames |

Not used: `hooksecurefunc`, `UnregisterEvent`, `UnregisterAllEvents`, AnimationGroups (the announcement uses one `OnUpdate` that exists only while an announcement is on screen, as the design specifies), `GetInstanceInfo`, `GetMaxPlayerLevel`, `UnitFactionGroup`, `PLAYER_LEVEL_UP`, `GetCVar`. The player's own faction is never read.

## 4. What the add-on does with unreliable data

| Situation | Behaviour | Evidence |
|---|---|---|
| Zone text empty | Retry once after 0.2 s, then give up silently | AUTOMATED (mock) |
| Territory missing or unknown | Muted green and gold look, no territory line | AUTOMATED (mock) |
| Level range missing, zero, reversed or above 1000 | Level line omitted, no danger flag | AUTOMATED (mock) |
| Player level unknown | No danger flag | AUTOMATED (mock) |
| Secret value returned | Treated as unknown; never compared or stored | AUTOMATED (mock) for the guard; whether the real client returns secret values here is UNVERIFIED |
| Saved variables missing or corrupt | Rebuilt field by field, no error | AUTOMATED (mock) |

## 5. Conflicts and coexistence

- Baggler: independent. No dependency on it, no shared saved variables (Zoner uses `ZonerDB` and `ZonerCharDB`), different slash command, and its folder was only read. The two add-ons share a visual style in the settings window only. Running both at once has not been tested (RA "Open uncertainties" asks for it).
- Blizzard ZoneTextFrame and SubZoneTextFrame (option "Hide the game's own zone text", on by default): Zoner adds an `OnShow` hook to each frame, installed once in its ADDON_LOADED handler (the frames come from the base UI's `ZoneText.xml`, STATIC). The zone name hook hides the frame again whenever the option is on and Zoner is not Disabled. The subzone hook hides it only when Subzone announcements is on or the zone text now differs from the last settled zone (a zone entry, a login or a reload); a same-zone subzone change with Subzone announcements off keeps the game's subzone line. There is a third, direct call site outside the hooks: `hideNativeSubzoneBanner` reads `IsShown()` on `SubZoneTextFrame` and calls `Hide()` when a zone entry is shown, because `Show()` on an already visible frame raises no `OnShow`. All three call sites sit inside `pcall`, so a failing `Hide` (or a secret value from `IsShown`) cannot raise a Lua error. The add-on does not unregister events, replace Blizzard functions or rely on transparency, because the research found those unsafe or unreliable (RA section 1). The hooks have not been run in the game (THEORETICAL / STATIC; AUTOMATED against Blizzard's real `ZoneText.lua` in the offline harness only). The two hooks are installed all or nothing: if either `HookScript` call fails, `/zoner status` shows `native zone text hook: unavailable`, nothing is hidden (the half that did install stays inert) and both banners appear; the install is not retried. Behaviour next to other add-ons that also hide or restyle these frames is unknown. The full list of places where Zoner touches a Blizzard frame or table is in [COMPLIANCE.md](COMPLIANCE.md) section 3.
- Other zone-text or "title card" add-ons: not tested. Two add-ons both announcing the zone would show two announcements; there is no detection or coordination.
- The minimap's own zone text is untouched. Zoner never unregisters anyone's events.
- Other add-ons using the `/zoner` slash command: not checked. `/zn` is skipped if taken.
- Globals Zoner creates: `ZonerDB`, `ZonerCharDB`, `SLASH_ZONER1`, `SLASH_ZONERZN1` (conditionally), `SlashCmdList["ZONER"]` and `["ZONERZN"]`, `Zoner` (the add-on's whole namespace table, so every function in it, including `Set` and `ResetVisits`, can be read and called by any other add-on; nothing in Zoner depends on that), and the named objects `ZonerSettingsFrame`, `ZonerFontBody`, `ZonerFontSmall`, `ZonerFontMuted`, `ZonerFontTitle`. The unit tests check that Locale, Core, Zone, Rules, Events, Slash, Options, Announcer and Design create no other globals (AUTOMATED; mock client).

## 6. What is not verified

- Everything IN-GAME except one informal owner play-through (see KNOWN-LIMITATIONS item 1): the formal checklist has not been run. The checklist for that is [IN-GAME-VALIDATION.md](IN-GAME-VALIDATION.md).
- The interface number 16001 as seen by the game's add-on loader.
- Event order and count at login, `/reload`, portals, instances and flight paths (RA section 2).
- Whether C_Map level data exists for the zones, cities and subzones of Forever (RA section 4).
- Whether the territory words and "Level" words exist as global strings in this client and what their wording is (RA section 3).
- Native zone-text hook behaviour, including taint or "action blocked" messages (also for a `Hide` that is refused inside `pcall`), flicker, whether a zone event can reach the banner before the hook is installed, and what `SettingsPanel:Close()` does to unapplied game settings (RA sections 1, 2 and 10).
- What the player sees when Zoner is silent: the zone name banner stays hidden and the subzone line is hidden on a zone entry, so nothing is shown; the same after `/reload` (known limitation 27, and 28 for the reload case; an owner policy question, see COMPLIANCE.md section 6, item 9).
- Same-zone loading screens (no announcement) and flight paths (an announcement per zone crossed): both are AUTOMATED in the mock only.
- Rendering of the bundled TTF and TGA files, and fallback fonts in other languages (RA section 8).
- Wrapped-name width (`GetWrappedWidth`) and line pitch (negative `SetSpacing`), the settings window's `SetGradient` wash, and the real `UIParent:GetHeight()` at the player's resolution and UI scale.
- Saved-variable timing and file layout beyond what was seen on one installation (RA section 7).
- UI scale and resolution behaviour (layout maths is AUTOMATED only).
- Behaviour next to other add-ons, including Baggler.

This assessment does not say Zoner is compatible with Forever 1.60.1 in play. It says the add-on's API use is consistent with the game's own UI source and that the remaining checks need a person with the game. Review status: independent review by Claude non-author employees (architecture review 1, adversarial probing 1, release-gate audit 1); the cross-vendor Codex review is OUTSTANDING.
