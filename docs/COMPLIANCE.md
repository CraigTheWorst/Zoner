# Zoner compliance assessment

> This document was written during development, for the project's internal release review. It refers to internal review records, task identifiers and checking tools that are not part of this repository, and to the project's own requirements and brief. The facts and their evidence labels (IN-GAME, AUTOMATED, STATIC, THEORETICAL, SIMULATED) are accurate; the references to unpublished material are not links you can follow.

Status: release candidate, Zoner 1.0.0, refreshed after fix wave 6. Reviewed once by release-gate audit 1 (Claude, requirements analyst, a non-author employee, 2026-11-30, an internal review record), whose corrections K1 to K9 are applied here. This is independent review by Claude non-author employees; the cross-vendor (Codex) security and compliance review is OUTSTANDING and has not happened. Nothing here is IN-GAME evidence: nobody has run Zoner in the game client.

This is an assessment by the project team, checked once by a Claude non-author reviewer. It is not a legal opinion and not an approval by Blizzard or CurseForge. Evidence words are those of the project requirements: STATIC (reading and grepping source), AUTOMATED (mock tests), THEORETICAL, IN-GAME (none exists). Commands that produced the results below can be re-run:

- `sh tools/compliance_grep.sh` (counts forbidden or sensitive tokens in `addon/Zoner/*.lua` and the TOC)
- `python3 tools/protected_methods.py` (lists called methods that the game's API documentation annotates as protected, secret or forbidden)

Both were re-run on the working tree after fix wave 6 when this document was refreshed. The counts below are what they printed at the time of writing. They move with every code change, so re-run the commands rather than trust the numbers; places in the code are named by function, not by line number, for the same reason. `python3 tools/verify_docs.py` compares the quoted counts with the commands' current output. The file hashes of the tree used for the refresh are in the project's documentation checks (unpublished).

## 1. the project brief section 8, line by line

| # | Requirement (the project brief section 8) | Assessment | Evidence |
|---|---|---|---|
| 1 | Zoner must be entirely free and informational | Met by design. No paid tier, no key, no donation or advertising text anywhere in the add-on. Its only output is a text announcement and chat lines. | STATIC: no such strings in `Locale.lua`, which holds every user-visible string; MIT licence in `addon/Zoner/LICENSE.txt` |
| 2 | Respect applicable Blizzard and Forever add-on policies | Assessed in section 4. Not independently confirmed by Blizzard. Forever-specific add-on rules were not found as a separate document; the general UI Add-On Development Policy is used. | WEB (RESEARCH-API section 12); UNVERIFIED for any Forever-only rules |
| 3 | Do not automate gameplay | The add-on reads zone, combat and level state and prints text. It issues no spell, target, movement, action-bar, macro or binding calls. | STATIC: grep category "gameplay actions and input" returned 0 matches |
| 4 | Do not simulate player input | No synthetic clicks or key presses. The only `Click` in the source is the settings window's own Lua object method (`confirm:Click`, `Options.lua`), which is not the game's `Button:Click`. The announcement frame has `EnableMouse(false)` and no key handling, so input passes through. | STATIC: grep for `:Click(` shows only `confirm:Click`; `Announcer.lua` `frame:EnableMouse(false)` |
| 5 | Do not access external game memory | A Lua add-on has no access to process memory. No `ffi`, `bit`, `os`, `io`, `package`, `require`, `loadstring`, `RunScript`, `setfenv` or `debug` use. | STATIC: grep categories "memory or native access", "os, io, package, file loading", "dynamic code" all 0 |
| 6 | Do not modify protected gameplay functions | Zoner does not replace or wrap any Blizzard function and does not use `hooksecurefunc`. It installs two post-hooks with `HookScript("OnShow")` on `ZoneTextFrame` and `SubZoneTextFrame` (Blizzard frames that show a banner and carry no gameplay function) and calls `Hide()` on those two frames from three call sites, all under `pcall`: the zone banner hook, the subzone banner hook, and `hideNativeSubzoneBanner`, which reads `IsShown()` first inside the same `pcall`. It also calls `SettingsPanel:Close()` (under `pcall`, out of combat) and writes into two documented extension tables (section 3). There is no `UnregisterEvent`, no `SetAttribute` and no assignment to a Blizzard global. Whether the client accepts `Hide()` on those frames from add-on code is UNVERIFIED (section 3, "Frames Zoner does not own"; in-game checks 14 and 15). | STATIC: grep category "event unregistering, secure hooks, attributes" 0; the `HookScript` list in the script output (two hooks on Blizzard frames, two on Zoner's own settings controls); `pcall(frame.Hide, frame)` twice and one `pcall(function() ... subzoneFrame:Hide() ... end)` in `Events.lua` |
| 7 | Do not provide unfair competitive advantages | Everything shown is already visible to the player in the game's own zone banner and world map: zone name, territory type, recommended level range. The "dangerous" line compares the zone's lowest level with the player's own level using the same client data. Nothing about other players, enemies, loot, cooldowns or hidden state is read. | STATIC: `Zone.lua` is the only file that reads zone, map and PvP data; `C_Map.GetMapLevels` is the call the world map label uses (RESEARCH-API section 4) |
| 8 | No telemetry or external network communication | No URL, socket, add-on message, chat-channel or Battle.net send call exists. The only output channels are local `print` and the game's saved-variable files. | STATIC: grep categories "network: urls and sockets" 0 and "chat or network sending" 0 |
| 9 | Do not modify the game client | Zoner ships only Lua, a TOC, fonts, TGA images, licence texts and five Markdown guides: nothing that replaces or patches client files. It was never installed into the game folder by the project team: release is a ZIP only. Its saved variables are written by the game itself. | STATIC: shipped add-on file types are 9 `.lua`, 1 `.toc`, 3 `.ttf`, 10 `.tga`, 4 `.txt`, plus 5 `.md` in the install ZIP |
| 10 | Do not modify Baggler or any other existing project | Baggler was read, not written. No regular file under `~/Documents/WoW Addons/Baggler` has a modification time later than the assignment file. One directory entry does: the `.git` folder itself, last changed at 13:06:13 on 2026-11-30 (the assignment file is 12:53:12). Nothing inside `.git` is newer than the assignment file (its index was last written on 2026-11-13), which is consistent with a git read command creating and removing a temporary lock file in that folder, but the cause has not been established, so this is reported rather than explained away. The audit re-ran the file check and found the same. Zoner has no dependency on Baggler. | STATIC: `find "<Baggler>" -newer docs/the project brief -type f` returned nothing; without `-type f` it returned only the `.git` directory entry |
| 11 | Document uncertainty rather than make unsupported claims | See section 6. | this document |

(The assignment writes "Bagler" in section 8; the project is Baggler.)

## 2. Grep results

Run on `addon/Zoner/*.lua` and `Zoner.toc` (9 Lua files, 3,535 lines at the time of writing: `wc -l addon/Zoner/*.lua`) with `sh tools/compliance_grep.sh`, on the working tree after fix wave 6:

| Category | Tokens searched | Matches |
|---|---|---|
| Network | `http:`, `https:`, `ftp:`, `socket`, `LibCurl` | 0 |
| os, io, package, file loading | `os.`, `io.`, `package.`, `require`, `dofile`, `loadfile` | 0 |
| Dynamic code | `loadstring`, `load(`, `RunScript`, `setfenv`, `getfenv`, `RunMacro`, `debug.` | 0 |
| Sending | `SendChatMessage`, `SendAddonMessage`, `C_ChatInfo`, `C_Club`, `BNSend` | 0 |
| Gameplay actions and input | `CastSpellByName`, `UseAction`, `TargetUnit`, `AttackTarget`, `JumpOrAscendStart`, `MoveForward`, `SetBinding`, `SaveBindings`, `RunBinding`, `PickupAction`, `SecureActionButton`, `SecureHandler`, `SetOverrideBinding`, `securecall`, `AddSecureCmd`, `ChatEdit_SendText` | 0 |
| Event unregistering, secure hooks, attributes | `UnregisterEvent`, `UnregisterAllEvents`, `hooksecurefunc`, `SetAttribute` | 0 |
| Memory or native access | `ReadProcess`, `ffi`, `bit.` | 0 |
| Writes to Blizzard zone text frames | assignments to or `Set*` calls on `ZoneTextFrame`, `SubZoneTextFrame` | 0 |
| Non-ASCII bytes in Lua files | any byte above 127 | 0 |

The script's category "Writes to Blizzard zone text frames" looks for assignments and `Set*` calls only. It does not look for `Hide` or `HookScript`, which Zoner does use on those frames; the next table and section 3 cover them.

My own additional greps and checks on the same tree (STATIC). Places are named by function:

| Check | Result |
|---|---|
| Global names written by the add-on files, from `luac5.1 -l -p addon/Zoner/*.lua` (`SETGLOBAL`) | 2: `SLASH_ZONER1` and `SLASH_ZONERZN1` (`Slash.lua`). The others are assigned through `_G.` or into tables: `_G.Zoner` (the add-on's whole namespace table, `Core.lua`), `ZonerDB` and `ZonerCharDB` (`Core.lua`), `SlashCmdList["ZONER"]` and `["ZONERZN"]` (`Slash.lua`), the fonts `ZonerFont*` and the frame name `ZonerSettingsFrame` |
| `HookScript` calls (`grep -n HookScript addon/Zoner/*.lua`) | 4: `OnShow` on `ZoneTextFrame` and `SubZoneTextFrame` (`installNativeHook`, `Events.lua`), `OnEnter` and `OnLeave` on Zoner's own settings controls (`Options.lua`) |
| `SetScript("OnUpdate", ...)` sites | 4, as two set/clear pairs: the announcement (`start` sets it and `finish` clears it, `Announcer.lua`) and the settings window's tween driver (`animate` sets it and `advance` clears it, `Options.lua`). Each is removed when its work ends. Nothing in `Events.lua` uses `OnUpdate` |
| Timers | `C_Timer.After` only, no ticker: the 0.2 s evaluation debounce and its single retry (`Events.lua`), and short UI delays (`Options.lua`) |
| `print(` | 1: `ns.Print` in `Core.lua`, the chat output |
| `:Click(` | 2 lines, both the settings window's own `confirm` object (`Options.lua`), not a call on a Blizzard object |
| `EnableMouse` / `SetFrameStrata` calls | 4: the announcement frame (`LOW`, mouse off, `Announcer.lua`); the settings window (`DIALOG`, mouse on, `Options.lua`) |
| `InCombatLockdown` | read only, never changed: the combat flag in `gatherEnv` and the guard before `SettingsPanel:Close()` (`Events.lua`) |
| Reads by computed name | `Locale.lua` reads a Blizzard GlobalString by a constant name from a fixed list (`_G[globalName]`); `Slash.lua` scans `_G` once at load for an existing `/zn` registration. No code is built or run from strings |
| File types shipped in `addon/Zoner` | 9 `.lua`, 1 `.toc`, 3 `.ttf`, 10 `.tga`, 4 `.txt`; the install ZIP adds 5 `.md` files at its root (README, CHANGELOG, INSTALL, USER-GUIDE, KNOWN-LIMITATIONS) |

Global names the add-on creates are listed in [COMPATIBILITY.md](COMPATIBILITY.md) section 5. Declared saved variables: `ZonerDB` and `ZonerCharDB` only (`Zoner.toc`, the two `SavedVariables` lines).

## 3. Protected, secret and forbidden annotations

The game's API documentation marks many frame methods `IsProtectedFunction`. That flag means the method is restricted when applied to a protected frame (for example during combat lockdown). It does not mean the method may not be used on ordinary frames. `python3 tools/protected_methods.py` reports 302 distinct functions and methods called by the add-on, of which 24 carry some annotation in the API export (counts at the time of writing). The ones that matter, grouped:

Methods on Zoner's own frames, which are plain frames created by `CreateFrame("Frame", ...)` or `CreateFrame("Button"/"Slider"/"ScrollFrame", ...)` with no secure template, parented to `UIParent`, not anchored to any protected frame:
`SetFrameStrata`, `EnableMouse`, `SetFrameLevel`, `SetToplevel`, `SetClampedToScreen`, `Raise`, `Show`, `Hide`, `SetShown`, `SetPoint`, `ClearAllPoints`, `SetAllPoints`, `SetSize`, `SetWidth`, `SetHeight`, `RegisterForClicks`, `EnableMouseWheel`, `SetScrollChild`, `SetVerticalScroll`, `StopMovingOrSizing`. (`GetEffectiveScale`, `GetFrameLevel` and `IsShown` carry a secret-return annotation, and `SetText` a conditional-secret one; those only mean a caller must not trust the result blindly, which the code does by rejecting secret values.)

The script lists `Hide` at several places in `Events.lua` and `Announcer.lua`. In `Events.lua` most are `Announcer.Hide`, Zoner's own function; the only `frame:Hide()` calls on Zoner's own frames are on the announcement frame (`Announcer.lua`). The three call sites on Blizzard's frames are `pcall(frame.Hide, frame)` twice (in `installNativeHook`) and `subzoneFrame:Hide()` inside a `pcall(function() ... end)` (in `hideNativeSubzoneBanner`). The script's pattern does not see the first two; they were found with `grep -n 'frame.Hide' addon/Zoner/Events.lua`.

- The announcement frame (`Announcer.lua`): `SetFrameStrata("LOW")` and `EnableMouse(false)` at creation. RESEARCH-API section 10 says exactly this: configure only owned, unprotected frames.
- The settings window (`Options.lua`): `SetFrameStrata("DIALOG")`, `EnableMouse(true)`, drag and clamp calls on its own window only.
- The Options > AddOns launcher canvas (`Events.lua`): a plain frame and button that Zoner creates and hands to the game's public `Settings` API. It uses `Settings.RegisterCanvasLayoutCategory` and `Settings.RegisterAddOnCategory` (under `pcall`), the public functions RESEARCH-API section 9 recommends, and does not write into `SettingsPanel` internals.
- Blizzard-owned tables: Zoner adds its settings window name to the global table `UISpecialFrames` (so Esc closes the window; `Options.lua`) and registers its slash handlers in `SlashCmdList` (`Slash.lua`). Both are the documented extension points. `/zn` is registered only if no other `SLASH_*` global already holds it. `_G.Zoner` is the add-on's entire namespace table (every function, including `Set` and `ResetVisits`); any other add-on can read it and call into it, and nothing in Zoner depends on that.

Frames Zoner does not own:

- `ZoneTextFrame` and `SubZoneTextFrame` (`Events.lua`). This is the one place where a policy or taint question exists. Zoner touches these frames in three ways, all under `pcall`:
  1. `installNativeHook` runs from the ADDON_LOADED handler (Blizzard's frames are created by the base UI before that, STATIC) and calls `HookScript("OnShow", ...)` on each frame, inside one `pcall`. The two hooks are installed as a pair or not at all: `ns.nativeHook` is set to `ok` or `unavailable` only after both calls have run, and `nativeHidingOn()` is false unless it is `ok`, so a half-installed pair stays inert and `/zoner status` describes what is real. The install is not retried.
  2. Each hook calls `pcall(frame.Hide, frame)` when the option "Hide the game's own zone text" is on and the mode is not Disabled: always for the zone name frame, and for the subzone frame only when Subzone announcements is on or the zone text has changed.
  3. `hideNativeSubzoneBanner`, outside any hook, reads `IsShown()` and then calls `Hide()` on `SubZoneTextFrame`, inside `pcall`. It runs from the zone banner hook on a zone entry and from `present` when a zone card is about to be shown, because Blizzard's `Show()` on a frame that is already visible raises no `OnShow`, so the hook alone cannot clear a subzone line left on screen by an earlier same-zone step. `IsShown` is annotated as possibly returning a secret value; a conditional on a secret would raise, but the whole body is inside the `pcall`, so the error is swallowed and the banner stays.

  `Hide` is annotated `IsProtectedFunction`. These frames are plain XML frames in the game's UI source (RESEARCH-API section 1) with no secure template, so the restriction should not apply to them. But RESEARCH-API says the absence of a secure template is not proof that changes are untainting, so this is UNVERIFIED until someone watches for `ADDON_ACTION_BLOCKED` or `ADDON_ACTION_FORBIDDEN` in the game (checks 14 and 15 in [IN-GAME-VALIDATION.md](IN-GAME-VALIDATION.md)). Worst cases, none of which is expected:
  - The client refuses the call. The effect would be a visible Blizzard banner next to Zoner's (cosmetic). Open question: whether a refused call under `pcall` still prints an `ADDON_ACTION_BLOCKED` message.
  - Taint. A post-hook runs after Blizzard's original `OnShow` and does not replace it (THEORETICAL, standard secure-hook behaviour; STATIC: architecture review 1, section 3, read against `FadingFrame_Show` in the UI export). The worst realistic leftover is tainted state on the zone-text frame's own fade fields, which no protected or gameplay path reads.
  - Another add-on hooks or hides the same frames: the order and interaction are unknown.
  - The player sees no zone text at all when Zoner stays quiet or after `/reload` (known limitations 27 and 28; the policy question in section 6, item 9).

  Mitigations: every `Hide` is under `pcall`, so a failure cannot raise a Lua error; no events are unregistered; no Blizzard function is replaced; the option can be turned off and the banners return at once, with no reload; Disabled mode restores them too. Evidence: AUTOMATED, in the offline harness, where Blizzard's own `ZoneText.lua` and `FadingFrame.lua` run (`tests/fuzz/fuzz_native.lua`, a differential fuzz that was not mutation-validated at the time of writing; see `tests/reports/QA-REPORT.md`). IN-GAME: none.
- `SettingsPanel`: `SettingsPanel:Close()` is called as `pcall(panel.Close, panel)` and only when `InCombatLockdown()` is false (`openSettings`, `Events.lua`), so the launcher button can close the game's Options through Blizzard's own close path (the one that asks about unapplied changes) before opening Zoner's window. `HideUIPanel` is not used. What this does to game settings that were changed but not yet applied is UNVERIFIED.
- `GameTooltip`: used as add-ons normally do, with `SetOwner`, `SetText`, `AddLine`, `Show`, and `Hide` only if the tooltip's owner is still Zoner's own row.

Secret values: `issecretvalue` is used to reject secret values before any comparison, arithmetic, formatting or storing. This covers zone text, PvP type and faction name, level numbers, map ID, instance type, and the effective scale (RESEARCH-API section 10). Whether this client ever returns secret values for these calls is UNVERIFIED.

Not used: `SecureActionButtonTemplate`, secure handlers, restricted environment, `AddSecureCmd`. The slash commands use the ordinary insecure registration, as the game's source shows for add-ons.

## 4. Blizzard and CurseForge policy points

Sources are those recorded in RESEARCH-API section 12 (WEB evidence: pages were read; nothing was submitted or accepted).

Blizzard UI Add-On Development Policy: https://us.forums.blizzard.com/en/wow/t/ui-add-on-development-policy/24534

| Policy point | How Zoner meets it | Evidence |
|---|---|---|
| Add-ons must be free | Free to install and use (All Rights Reserved with free personal use, like Baggler), no paid tier, no gated feature | STATIC |
| Code must be visible and not obfuscated | Plain Lua source; no minifier, no encoded strings; non-ASCII bytes in Lua files: 0 | STATIC |
| No detrimental performance | Event-driven; a 0.2 s debounce timer; one `OnUpdate` only while an announcement or a settings-window animation is running, removed when it ends. The cost has not been measured in the real client. | STATIC, AUTOMATED (mock client, harness-only numbers); IN-GAME not done |
| No in-game advertising or donation requests | None. The only unsolicited chat line is a one-time welcome message on first run | STATIC |
| No objectionable content | None | STATIC |
| Comply with the Terms of Use and EULA | Informational only; see section 1 | THEORETICAL |
| Blizzard may disable functionality | Accepted. Nothing in Zoner attempts to circumvent restrictions: where something is unavailable it is skipped | STATIC |

CurseForge moderation policies: https://support.curseforge.com/support/solutions/articles/9000197279-moderation-policies

| Policy point | How Zoner meets it | Evidence |
|---|---|---|
| Follow game EULA/ToS | See above | THEORETICAL |
| Licensed or authorised assets, credited | Fonts under the SIL OFL 1.1 with notices shipped; graphics are original and MIT licensed (section 5) | STATIC |
| Clear English description and summary, accurate categories | Prepared in the project's distribution notes (unpublished); not submitted | n/a |
| No external download links | The shipped README links only to project files; `CHANGELOG.md` names two reference sites (keepachangelog.com and semver.org) as plain links, and nothing is downloaded from either; no download links | STATIC |
| Changelogs | [CHANGELOG.md](../CHANGELOG.md), also shipped inside the install ZIP | STATIC |
| Visual samples, with a disclaimer for AI-modified or misleading showcases | All previews are labelled simulated, not in-game screenshots | STATIC |

CurseForge submission guide: https://support.curseforge.com/en/support/solutions/articles/9000197241-project-submission-guide-and-tips (choose a licence and supported versions, upload the ZIP; not done). Whether CurseForge offers a Forever game version tag, and whether moderators would accept the project, is UNVERIFIED.

## 5. Fonts and assets

Full detail, hashes and sources: [ASSET-LICENSES.md](ASSET-LICENSES.md).

- Cinzel Bold and Cinzel Regular: SIL Open Font License 1.1, copyright 2020 The Cinzel Project Authors. IM FELL English Italic: SIL OFL 1.1, copyright Igino Marini. All three are shipped unmodified, whole, under their own file names, with `OFL-Cinzel.txt`, `OFL-IMFellEnglish.txt` and `FONTLOG-Cinzel.txt` in `Fonts/`. The OFL does not extend to Zoner's code or art.
- Reserved font names: `OFL-Cinzel.txt` reserves "Cinzel Decorative" (not used); the IM FELL file reserves its own name. Because the fonts are not modified or renamed, the reservation is not breached.
- Graphics (divider, emblems, danger mark, icon, header mark): generated from scratch by `assets-src/make_media.py`; no third-party artwork and no Blizzard art or logos. Copyright 2026 Craig, All Rights Reserved with free personal use, in `addon/Zoner/LICENSE.txt` (the owner chose this licence, matching Baggler, on 2026-11-30).
- No Blizzard fonts are shipped; other alphabets use the game's own font at run time. No sound. No libraries.

## 6. Uncertainty

Things this assessment cannot settle:

1. Whether calling `Hide()` on `ZoneTextFrame` and `SubZoneTextFrame` (from the two `OnShow` hooks installed at ADDON_LOADED, and from `hideNativeSubzoneBanner`; every `Hide` under `pcall`) is accepted by the client without blocking, taint, flicker or a visible side effect, and whether a blocked call would still print an `ADDON_ACTION_BLOCKED` message. Needs the in-game test (checks 14 and 15). Also whether `SettingsPanel:Close()` from the launcher button behaves as Blizzard's own close path does.
2. Whether Forever has add-on rules beyond the general UI Add-On Development Policy. None was found.
3. Whether any text shown by Zoner could be a "competitive advantage" in a sense Blizzard would object to. The data shown is the data already shown by the game's UI, and the danger line is a plain level comparison, but this is a judgement, not a ruling.
4. Whether CurseForge will accept a Forever project, and with which version tag.
5. Performance and memory in the real client (not measured IN-GAME).
6. The author name "Craig" in the TOC and licence file was taken from Baggler's TOC; the licence itself was chosen by the owner.
7. The grep checks look for known names. They cannot prove the absence of an unknown technique; they support, and do not replace, an independent code review.
8. Review status. This document was written by the project team that built the add-on. It was checked once by a Claude employee who wrote none of the code (release-gate audit 1), and the add-on was reviewed or probed by two other non-author Claude employees (architecture review 1, adversarial probing 1). All of that is independent review by Claude non-author employees. The cross-vendor Codex review (security, compatibility, independent code review) is OUTSTANDING because the Codex usage allowance ran out. In-game validation is also OUTSTANDING. The product is a verified release candidate, not an approved release.
9. Owner policy question (audit recommendation N8). With the default setting the game's own zone name banner is hidden even when Zoner itself stays quiet (combat, a stay-quiet switch, frequency, cooldown) and after `/reload`, so the player then sees no zone text at all (known limitations 27 and 28). This trade-off was resolved in favour of never showing two banners at once. If in-game checks 14 and 15 show that hiding the banner is unreliable or objectionable, the owner may prefer the option to default to off. A player can turn it off at any time on the Behaviour tab ("Hide the game's own zone text"); no reload is needed, and Zoner restores the game's banners as soon as the option or Zoner is switched off.
