# In-game validation checklist for Zoner 1.0.0

> This document was written during development, for the project's internal release review. It refers to internal review records, task identifiers and checking tools that are not part of this repository, and to the project's own requirements and brief. The facts and their evidence labels (IN-GAME, AUTOMATED, STATIC, THEORETICAL, SIMULATED) are accurate; the references to unpublished material are not links you can follow.

For Craig. The project team cannot launch the game, so none of Zoner's behaviour in the real client has been observed. This list is what is needed to turn the open items from STATIC, AUTOMATED and THEORETICAL into IN-GAME evidence. Each check says what to do, what should happen, and what to report. If something differs from "expected", that is the useful result: report it, do not fix it on the spot.

Expect about an hour and a half for all of it (a little more with the three checks added after fix waves 5 and 6). Items marked (core) are the ones that decide whether the add-on can ship; do those first if time is short. Earlier revisions added checks 15, 17, 18, 20, 21, 22 and 24 after the first fix waves and the architecture and visual reviews. This revision follows fix waves 5 and 6 and adds checks 30, 31 and 32 (a quick back-and-forth over a zone border, the settings window following Horizontal position, and the live preview after the window closes or while Zoner is Disabled), tightens checks 4, 18 and 23, and moves the errors summary to 33; checks 1 to 29 keep their numbers, so other documents that cite them stay correct (33 checks in all). The product is a release candidate: this checklist is outstanding, and no result of it exists yet.

## 0. Setup

1. Back up your `WTF` folder (copy it somewhere). Zoner only adds two saved-variable files, but this makes a clean retest easy.
2. Exit the game. Extract the release ZIP into `World of Warcraft/_forever_/Interface/AddOns/` so that `.../AddOns/Zoner/Zoner.toc` exists. Keep the folder name `Zoner`; testing a renamed folder is not needed. (Steps: [INSTALL.md](INSTALL.md).)
3. Make sure an error catcher is installed and active: `!BugGrabber` and `BugSack` (both were present in the `_forever_` AddOns folder when this was written). Without them Lua errors can pass unnoticed.
4. For the first pass, disable other add-ons except `!BugGrabber` and `BugSack`. RESEARCH-API asks for this, then a second pass with them on (check 28).
5. Start the game. Clear BugSack's list before each check so you know which error belongs to which step.

Do not paste scripts from elsewhere. The `/run` lines below only read and print values, with one exception in check 21 that draws a made-up zone name through Zoner's own announcement code (it changes no setting and records no visit).

## 1. Results table

Copy this table into your report and fill in one row per check.

| # | Check | Result (PASS / FAIL / N/A) | What you saw | Lua errors (BugSack count) |
|---|---|---|---|---|
| 1 | Build and frames | | | |
| 2 | Loads, first run, login | | | |
| 3 | Help and unknown command | | | |
| 4 | Preview in every mode | | | |
| 5 | Zone crossing | | | |
| 6 | Territory types | | | |
| 7 | Zone and subzone text | | | |
| 8 | Level range and danger | | | |
| 9 | Territory wording | | | |
| 10 | First-visit modes and /reload | | | |
| 11 | Cooldown | | | |
| 12 | Subzones | | | |
| 13 | Suppression | | | |
| 14 | Native zone name banner: zone entry, option off, Disabled | | | |
| 15 | Native subzone line policy | | | |
| 16 | Event order | | | |
| 17 | Same-zone loading screen and flight path | | | |
| 18 | Announcement in flight across a loading screen | | | |
| 19 | UI scale, resolution and position extremes | | | |
| 20 | UIParent height at your resolution and UI scale | | | |
| 21 | Long wrapped zone name | | | |
| 22 | Name-to-divider gap | | | |
| 23 | Settings window | | | |
| 24 | Settings window background wash | | | |
| 25 | Input passes through | | | |
| 26 | Saved data | | | |
| 27 | Fonts | | | |
| 28 | Other add-ons | | | |
| 29 | Rapid transitions and performance | | | |
| 30 | Quick back-and-forth across a zone border | | | |
| 31 | Settings window follows Horizontal position | | | |
| 32 | Live preview after closing the window, and while Disabled | | | |
| 33 | Errors summary | | | |

N/A means the content was not reachable (for example no Horde character), which is not a pass. The table has 33 rows and the checklist below has 33 numbered checks.

## 2. What to paste back from `/zoner status`

Run `/zoner status` at each place where a check says "status". It prints two lines. Paste both, as printed:

    Zone: <zone> (<subzone>), territory: <type> (<label>), levels: <min>–<max>, danger: <yes|no|n/a>, last decision: <reason>
    Mode: <mode>, frequency: <frequency>, native zone text hook: <ok|unavailable>

The fields are: zone and subzone text, territory type and label, level range, danger, the reason for the last decision, display mode, frequency, and whether the native zone text hook installed. Add your character level and faction, and what the game's own world map shows for the level range. "Last decision" keeps the reason for the last zone entry: walking between subzones with Subzone announcements off does not change it.

## 3. Checks

### Load and identity

1 (core). Build and frames. Type:
`/run print(GetBuildInfo()); print(WOW_PROJECT_ID, WOW_PROJECT_CAMELOT, ZoneTextFrame, SubZoneTextFrame)`
Expected: the build is 1.60.1.71139 and the fourth value from `GetBuildInfo()` is 16001; `ZoneTextFrame` and `SubZoneTextFrame` print as frame objects, not `nil`. Report: the whole output.

2 (core). Loads cleanly, and a login announces. At the character screen open AddOns: Zoner is listed, enabled, not marked out of date. Log in. Expected: on a first run, the line "Welcome aboard. /zoner opens settings, /zoner preview shows what you will see." and no BugSack errors; the zone you log into is announced once (Cinematic) and the game's own zone name banner does not appear next to it. Report: any out-of-date mark, any errors, the exact welcome text, and what appeared on screen at login.

3. Help. `/zoner help`. Expected: exactly the eight lines in [USER-GUIDE.md](USER-GUIDE.md), aligned in columns. `/zoner nonsense` should print `I do not know "nonsense". /zoner help lists what is available.` Report: a screenshot or the text, and whether `/zn` works.

### Announcements

4 (core). Preview in every mode. `/zoner preview` in Cinematic, then `/zoner minimal` then `/zoner preview`, then `/zoner toggle` then `/zoner preview`. Expected: Cinematic shows "Welcome to", the zone name, divider, territory, level lines and lasts about 5.6 seconds; Minimal shows the name and optional territory only, lasts about 3.3 seconds and shows the name at full strength from about half a second to about 2.6 seconds; with announcements off you get the chat line "Announcements are off, so this is a preview only." and still see a preview in the last used mode. Then, with announcements still off, open `/zoner` and move a Look slider: no preview should play and nothing should print in chat, because the live preview does not run while Zoner is Disabled (the Preview button in the window still draws one and prints the line). Then switch the mode back to Cinematic and move the slider again: a preview should play about half a second after you stop, and this automatic preview must print nothing in chat. Report: screenshots of each, whether the lettering is the ornate font or the plain game font, whether text is blurred, clipped or overlaps the divider, the chat output of the slider change, and whether you can click through it (check 25).

5 (core). Zone crossing. Walk across a zone border outdoors. Expected: one announcement, for the new zone, after about a fifth of a second, with the right name, then `/zoner status` shows `last decision: ok`. Report: status output for three different zones.

6. Territory types. Visit every kind you can reach: Alliance, Horde, contested, sanctuary, free-for-all or combat zone, and a neutral city or an area with no territory. At each, run `/run print(C_PvP.GetZonePVPInfo()); print(UnitFactionGroup("player"))` and `/zoner status`. Expected: territory type and colours match the status line; a place with no territory shows muted green and gold and no territory line. Report: the two outputs per place, and which kinds you could not reach.

7. Zone and subzone text. In several places (including indoors and a place with no subzone) run `/run print("zone",GetZoneText(),"real",GetRealZoneText(),"sub",GetSubZoneText(),"mini",GetMinimapZoneText())`. Report: the output and whether Zoner announced the same name.

8 (core). Level range and danger. At a few zones run `/run local m=C_Map.GetBestMapForUnit("player"); print("map",m); if m then print(C_Map.GetMapLevels(m)) end` and `/zoner status`. Expected: levels in status equal the first two numbers (when they are real, non-zero, ordered); where the game gives nothing, no level line appears. Danger is `yes` only when the lowest level is at least 5 above your level. Report: outputs for zones, a city, a subzone and an instance, and whether the numbers agree with the world map.

9. Territory wording. Run `/run for _,k in ipairs({"SANCTUARY_TERRITORY","FACTION_CONTROLLED_TERRITORY","CONTESTED_TERRITORY","FREE_FOR_ALL_TERRITORY","COMBAT_ZONE"}) do print(k,_G[k]) end`. Report: the output. If any is `nil`, Zoner uses its English fallback; say what the announcement printed.

### Rules

10 (core). First-visit modes with `/reload`. Run `/zoner reset confirm` first, because Zoner records every announced zone in every frequency mode. Set Announcement frequency to "First visit each session". Cross into zone A (announced), leave, return (not announced, last decision `frequency-session`). `/reload`, then leave zone A and come back: expected announced again (session memory resets). Standing in a zone when you `/reload` should not announce it (silent), while a login does (check 2). Now run `/zoner reset confirm` again and set "First visit per character": enter zone B (announced), `/reload`, leave and return to B: expected not announced (`frequency-character`). Log out and in, and again try a different character: expected a new character starts fresh. Report: what happened at each step.

11. Cooldown. Frequency "Every visit", Cooldown 30 s. Step over a border and straight back repeatedly. Expected: the first entry is announced, the immediate returns are quiet (`cooldown`), and after 30 seconds it announces again. Set Cooldown to Off and repeat: every crossing announces. Then set 30 s again, cross and return quickly (quiet), run `/zoner reset confirm`, and cross again at once: expected announced, because resetting also clears the cooldown timers. Report: counts and any flicker.

12. Subzones. Turn on Subzone announcements and walk through a town. Expected: a small announcement of the subzone name only, no "Welcome to"; leaving and re-entering respects frequency and cooldown per subzone. Report: what appears, and any double announcement when entering a new zone.

### Suppression

13 (core). Suppression. With each switch on, expect nothing in: combat (start a fight; an announcement on screen disappears when combat starts), a raid instance, a battleground, an arena. Turn "In dungeons" on and test a dungeon; leave it off and expect an announcement. Where you can reach none of these, mark N/A. After leaving, nothing late should appear. Run `/run print(IsInInstance()); print(GetInstanceInfo()); print(C_PvP.IsBattleground(),C_PvP.IsArena(),InCombatLockdown(),UnitAffectingCombat("player"))` and `/run local a,b,c=C_PvP.GetZonePVPInfo(); print(issecretvalue(a),issecretvalue(b),issecretvalue(c),issecretvalue(UnitLevel("player")))` in each place. Do not look inside a secret value if one prints `true`. Report: per place, the announcement result, `/zoner status` reason, and the two outputs.

### The game's own zone text

The policy these two checks test: while "Hide the game's own zone text" is on and the mode is not Disabled, the game's zone name banner is always hidden; the game's subzone line is hidden only when Subzone announcements is on or the zone text has changed (a zone entry, a login or a reload); a same-zone subzone change with Subzone announcements off keeps the game's subzone line.

14 (core). Native zone name banner. Behaviour tab: "Hide the game's own zone text" on, Subzone announcements off, frequency "Every visit". Cross a zone border. Expected: only Zoner's announcement, not Blizzard's zone name banner and not Blizzard's subzone line, and `native zone text hook: ok` in status. Now set frequency to "First visit per character" and cross into a zone you have already announced (Zoner stays quiet, `frequency-character`): record what you see. By design the game's zone name banner stays hidden and the subzone line is hidden too, so you should see no zone text at all; that is the policy under test, report it either way. Turn the option off and cross again: Blizzard's banner (zone name, and subzone if any) appears, alongside Zoner's when it announces. Turn the option on, then switch to Disabled with `/zoner toggle`: Blizzard's banners appear and Zoner's does not. Turn Zoner on again and repeat the first step without `/reload`. Report: any flicker of the Blizzard banner, any "action blocked" or "forbidden" message in chat or BugSack (`ADDON_ACTION_BLOCKED`, `ADDON_ACTION_FORBIDDEN`), and whether the minimap's zone name still works.

15 (core). Native subzone line. Option on, mode Cinematic. First, Subzone announcements off: move between two subzones inside one zone (for example out of a town into the countryside). Expected: Blizzard's own subzone line appears, Zoner shows nothing, the zone name banner does not appear, and `last decision` in status is not overwritten. Then cross into a new zone that has a subzone: expected Zoner's zone card only; Blizzard's subzone line is hidden because this is a zone entry. Next, Subzone announcements on: move between subzones: expected Zoner's small subzone announcement and no Blizzard subzone line. Then option off: Blizzard's subzone line always appears. Then Disabled: Blizzard's subzone line appears and Zoner shows nothing. Finally stand in a subzone and `/reload`: record which banners, if any, appear (the hook treats a reload as a new zone text, so with the option on both Blizzard banners should stay hidden and Zoner is silent). Report: for each step what appeared, any flicker, and any "action blocked" message.

16. Event order. Optional but valuable. Open the game's built-in event trace (its debug command is named EVENTTRACE; it is usually typed `/eventtrace` or `/etrace`; if neither works, skip this check). Log the events PLAYER_ENTERING_WORLD, PLAYER_LEAVING_WORLD, ZONE_CHANGED, ZONE_CHANGED_INDOORS and ZONE_CHANGED_NEW_AREA at login, `/reload`, an indoor/outdoor border, a portal, a dungeon entrance and exit, and a flight path. Report: the order you see and whether Zoner announced once per final zone. Do not guess an order from memory. Also note whether any ZONE_CHANGED event arrives before Zoner's ADDON_LOADED at login, because the native-text hook is installed at ADDON_LOADED.

17. Same-zone loading screen and flight path. (a) Use a hearthstone or a portal that lands you in the zone you are already in. Expected: Zoner shows nothing and `/zoner status` keeps its old `last decision`; the game's zone name banner is hidden and at most the game's subzone line appears. If you die and release into the zone you died in, expect the same; skip this part if it does not happen naturally. (b) Take a flight path across at least three zones, with frequency "Every visit" and Cooldown Off. Expected: one announcement for each new zone crossed, each replacing the previous one with a short dip, no stacking, and no announcement while in combat. Report: what appeared in each case and the number of zones announced against crossed.

18. Announcement in flight across a loading screen. Run `/zoner preview` (or cross a border) and, within a second or two while the card is still on screen, start a loading screen: use a portal, a hearthstone, or an instance entrance. Expected: the card is gone by the time the loading screen starts and nothing frozen from the old card appears when the new world appears; if you arrived in a different zone, the new zone announces normally (subject to the rules), and if you arrived in the same zone nothing appears. Report: whether any part of the old card (name, divider, lines) is visible after the loading screen, even for a moment. Repeat once with two cards close together (cross two borders within about a second, then start the loading screen at once): neither the card on screen nor the one waiting behind it should survive the loading screen, and nothing from either should appear afterwards.

### Display

19. UI scale, resolution and position extremes. In Options > System change the UI scale to its smallest and largest, and the resolution or window size. Run a preview each time and while it is on screen. Expected: same proportions, still centred where the sliders say, no clipping, and the announcement follows the change. Also move Horizontal position to -40% and 40% and Vertical position to -45% and 45%, with Overall scale at 100% and at 200%, and use `/zoner preview` each time. Expected: the card stays fully on the screen with a small margin at every extreme (it is clamped, not pushed off), and at the largest scale it is centred if it is bigger than the screen. Report: screenshots at two scales and the extremes.

20 (core). UIParent height at your resolution and UI scale. Run `/run print(UIParent:GetHeight(), UIParent:GetEffectiveScale(), GetPhysicalScreenSize())` at your usual resolution and UI scale, and again after changing the UI scale once. Every size Zoner draws is a share of `UIParent:GetHeight() / 1080`, so this is the number the layout depends on. Expected, from reading the game's UI source (STATIC): the first value times the second is about 768, and the third and fourth are your physical width and height. At the default settings the zone name should then be about 7% of the screen height at every resolution and scale (measure the height of the capital letters in a screenshot at two settings: the ratio to the screen height should match). Report: the printed numbers at both settings and the measured ratios. If the product is far from 768, say so: it changes how to read every size in the previews.

21. Long wrapped zone name. Zoner cannot make the game produce a long name, so use the longest real zone name you can find, and also this line, which calls Zoner's own announcement code with a made-up name (it changes no setting and records no visit; `Zoner` is the add-on's debug handle):
`/run Zoner.Announcer.Show({kind="zone",mode="cinematic",zone="The Long Forgotten Marshes of the Hundred Sunken Bells",subzone="",territory="alliance",territoryLabel="Alliance Territory",minLevel=1,maxLevel=10,danger=true})`
Expected: the name shrinks and, if it is still too wide, wraps onto two lines; the territory, level and danger lines shrink with the name and stay clearly smaller than it. If it does not wrap, set Text size to 150% and make the game window narrower (windowed mode, 4:3 or narrower), then repeat. When it wraps, look at: (a) the divider: it should be about as wide as the widest wrapped line, not as wide as the whole name box (this is the `GetWrappedWidth` result; report both widths if you can measure them); (b) the line pitch: the two lines of capitals should sit like ordinary lines of text, not overlapping and not far apart (the simulated previews show about 1.3 times the letter size between the lines; Cinzel's real line height is what is being checked, known limitation 29); (c) no overlap between the second line and the divider. Report: screenshots at 100% and 150% text size, and your verdict on the line spacing.

22. Name-to-divider gap. With a normal short name (for example "Elwynn Forest" or the preview zone) in Cinematic mode with the divider on, look at the space between the zone name and the divider. The gap was tuned on a simulated text box. Expected: the gap under the name is the largest gap in the stack but looks deliberate (a break under the title), not detached; the gaps above the divider (name to rule) and below it (rule to territory line) feel balanced. Compare with the simulated preview `docs/previews/01-cinematic-alliance.jpg`. Report: a screenshot, and whether the gap looks too loose, too tight or right; if possible, the number of screen pixels between the bottom of the capitals and the top of the divider arms.

23. Settings window. `/zoner`: three tabs, tooltips after about a third of a second, drag the window, Esc closes it, mouse wheel scrolls tall tabs, changes on Look and Timing replay a preview about half a second later, cycle buttons move forward on left click and back on right click, "Emblem on the divider" greys out when Decorative elements is off, the two confirm buttons need a second click within four seconds. The footer should read "Changes apply straight away." (the placement rule has its own check, 31). Also open Options > AddOns, find Zoner, click "Open Zoner settings". Expected: the game's Options panel closes and Zoner's window opens in front of, not behind, it, and the game does not complain about unapplied changes (if you changed a game setting just before and left it unapplied, report what the game asked). Report: screenshot, anything that overlaps or is mis-sized, whether the window covers the live preview at your resolution, whether the version text shows v1.0.0.

24. Settings window background wash. Look at the settings window body from the top edge to the bottom. Expected: a very faint light-to-dark gradient (slightly lighter at the top, darker at the bottom), a thin gold line along the top edge with a one-pixel lighter line just under it, and no hard band or stripe. Take a screenshot and raise its contrast or brightness in an image editor to see the gradient; if you cannot tell any difference from a flat colour, say so. Report: whether the gradient is visible, whether the window looks flat dark grey instead, and any Lua error at the moment the window first opens (BugSack; the gradient call is protected, so a failure should only mean a flat tint).

25. Input. While an announcement is showing, click and right-click on the world, a unit, and an action button underneath it; hover a tooltip underneath. Expected: everything works as if nothing were there.

### Data, errors and others

26 (core). Saved data. Change several settings (including turning at least one default-on switch off) and visit two zones. `/reload`; log out to the character screen and back in; switch to a second character. Expected: settings are the same on both characters, and a switch you turned off stays off; the visit record is per character. Also confirm that settings are only written at logout or reload: change a setting, then force-quit the game process instead of logging out (only if you are happy to lose that change), start again and see that the change was lost. Report: results, and the date of `WTF/Account/<ACCOUNT>/SavedVariables/Zoner.lua` afterwards. After a test, `/zoner reset confirm`: expected "Forgot N zones this character had visited." Run it again: "Forgot 0 zones this character had visited." To see the singular wording, visit exactly one zone after a reset and run it once more: "Forgot 1 zone this character had visited."

27. Fonts. Look closely at the zone name and the "Welcome to" line. Expected: the ornate Cinzel and italic IM FELL faces, with an outline and shadow, and the correct apostrophes and accented letters in zone names such as those in other languages. Also look at the territory, level and danger lines against a busy backdrop (a lit city, dense forest): they depend on the outline and shadow to stay readable (known limitation 31). If you can switch the game language to Russian, Korean or Chinese and enter a zone, expected: the game's plain font and no empty boxes. Report: screenshots, any square boxes or missing characters, and whether the smaller lines read well on busy backgrounds.

28. Other add-ons. Re-enable your usual add-ons including Baggler. Repeat checks 4, 5, 14 and 15. Report: conflicts, double banners, errors, and whether Baggler is unaffected.

29. Rapid transitions and performance. Cross borders quickly, use a flight path, take a portal, and zone in and out of an instance. Expected: no stacked text; the last zone wins; no missing announcement at the final destination. Then run `/run UpdateAddOnMemoryUsage(); print(GetAddOnMemoryUsage("Zoner"))` idle and again after twenty announcements. Report: both memory numbers, whether the frame rate dips during an announcement, and any odd flashes.

### Behaviour added by fix waves 5 and 6

These three checks cover behaviour that only the offline mock client has shown so far (AUTOMATED). They follow the same rule as the others: report what you see, do not fix it on the spot.

30. Quick back-and-forth across a zone border. Behaviour tab: Subzone announcements off. Timing tab: frequency "Every visit", Cooldown Off (so that the cooldown is not the reason for anything you see). Stand beside a border between zone A and zone B and let A's announcement finish. Then cross into B and straight back into A about half a second later, and wait ten seconds. Expected: cards never overlap or stack; no card names the zone you are not standing in once things settle (a card that was waiting for a zone you have already left is dropped, which is intended); `/zoner status` names the zone you are in. A zone you only skimmed may be left without a card; this is known limitation 37. Repeat with frequency "First visit per character" after `/zoner reset confirm`: after a skimmed zone is left without a card, walk into it again calmly and note whether it is announced (it should be, because it was never recorded as visited). Also repeat with Cooldown 30 s. Report: for each attempt, which cards appeared and in what order, whether any card named the wrong zone, the `/zoner status` output at the end, and whether the skimmed zone was announced on the calm second visit.

31. Settings window follows Horizontal position. Set Horizontal position to 0 and open `/zoner`: the window should open on the left of the screen. With it open, move Horizontal position to -30%: the window should move to the right (it keeps away from the announcement), without replaying its fade-in. Move the slider to +30%: it should move back to the left. Now drag the window somewhere, then move the slider across zero again: the window should stay where you put it. Close it and reopen it with Horizontal position at -30%: it should open on the right. Finally, without dragging, press Restore defaults (twice, to confirm) with Horizontal position away from zero: the window should move back to the left as the slider returns to 0. Report: a screenshot at each position, whether the window ever covers the live preview at your resolution, and any jump, flicker or window that leaves the screen.

32. Live preview after closing the window, and while Disabled. Mode Cinematic. (a) Open `/zoner`, move a Look slider and close the window with Esc within half a second: no preview should appear after the window has closed. (b) Open it again, move a slider and wait: exactly one preview plays about half a second after you stop. (c) Move a slider and, within half a second, change Display mode to Disabled: the screen should clear and no preview should appear afterwards. (d) With the mode Disabled and the window open, move a Look slider: no preview and nothing in chat; then click the Preview button: a preview is drawn in the last used mode and the chat line "Announcements are off, so this is a preview only." appears. (e) Optional and hard to time: while a real announcement is playing, cross into another zone and press the Preview button within a quarter of a second; the new zone's real announcement should still appear (a preview must not replace it), and with frequency "First visit per character" that zone should then count as visited. Report: for each part what appeared, any late card after closing the window, and the chat output.

### Wrap-up

33. Errors summary. Open BugSack and copy every Zoner error with its stack. Include the add-on version, build, and other add-ons. If there are none, say so.

## 4. Sending the results back

Reply with the results table, the `/zoner status` outputs, screenshots (label real ones as in-game), and the BugSack text. Mark the screenshots you took as IN-GAME evidence; Zoner's previews in `docs/previews/` stay SIMULATED. Remember to restore your add-on list afterwards.
