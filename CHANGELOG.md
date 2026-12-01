# Changelog

All notable changes to Zoner are recorded here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [semantic versioning](https://semver.org/).

## [1.0.0] - not yet released

First version, a release candidate. Built for World of Warcraft Forever 1.60.1 (build 1.60.1.71139, interface 16001). Not published anywhere yet. Played informally in the real game by the owner under its earlier working name Wayfarer (worked in five zones; one first entry into Redridge Mountains showed nothing and is unexplained); the formal in-game checklist is not done, and the cross-vendor (Codex) review has not happened; the independent reviews so far were by Claude employees who did not write the code. See Known limitations.

### Name

The add-on was developed under the working name Wayfarer, which turned out to be taken. It is released as **Zoner** (folder `Zoner`, command `/zoner`, short alias `/zn`, saved variables `ZonerDB` and `ZonerCharDB`). Settings saved under the old name are not carried over.

### Added

- Floating zone-entry announcement with no panel behind it: "Welcome to", the zone name, a decorative divider with an optional emblem, a territory line, a level-range line and an optional "Dangerous for your level" line.
- Two display modes, Cinematic and Minimal, and a Disabled setting that silences Zoner without removing it. At the default timings Cinematic lasts about 5.6 seconds and Minimal about 3.3 seconds; in Minimal the zone name stays fully visible for the whole hold.
- Territory colours and emblems for Alliance, Horde, Contested, Sanctuary, Free-For-All and Combat Zone territory, with a muted green and gold fallback when the game reports no territory. Territory and level information come only from the game; nothing is looked up from a built-in table.
- Danger indicator for zones whose lowest recommended level is at least 5 above the player's, kept separate from territory.
- Announcement frequency: every visit, first visit each session, first visit per character (remembered between sessions).
- Cooldown from off to 120 seconds, and optional subzone announcements (off by default).
- Independent "stay quiet" switches for combat, raids, dungeons, battlegrounds and arenas. Suppressed announcements are dropped, not shown later.
- Zone-change behaviour that follows the zone text, not the event: a login is announced, a `/reload` is silent, a loading screen into a different zone is announced, and a loading screen that leaves you in the same zone (hearthstone or portal inside the zone, spirit-healer release into the same zone) is not. A flight path announces each new zone it crosses, subject to the cooldown and frequency settings. An announcement still on screen when a loading screen starts is removed at once.
- A zone is recorded as visited, and its cooldown starts, when its announcement starts on screen. An announcement waiting behind the one on screen is dropped if you have since left that zone (a quick back-and-forth over a border), if you disable Zoner, enter combat or hit a loading screen. Switching Zoner off and on again within a fifth of a second still announces the zone you are in. A waiting announcement is drawn in the display mode in force when it starts.
- Option to hide the game's own zone name banner while Zoner is on (on by default, reversible without a reload). The game's subzone line is hidden only when Zoner announces subzones or on a zone entry; moving between subzones of the same zone with Subzone announcements off keeps the game's own subzone line. With Zoner set to Disabled, both of the game's banners come back. With the option on, the game's banner stays hidden even when Zoner stays quiet and after `/reload`, so you may see no zone text then; turn the option off to keep the game's banner. The two banner hooks are installed as a pair: if either fails, nothing is hidden and `/zoner status` reports the hook as unavailable.
- Long zone names shrink, then wrap onto a second line, and the territory, level and danger lines shrink with the name so the zone name stays the dominant line. The announcement is held on the screen at extreme Horizontal and Vertical position settings.
- Settings window with Look, Timing and Behaviour tabs, live preview, Restore defaults, forget-visited-zones button and tooltips; also reachable from Options > AddOns, which closes the game's Options panel the way the game itself does. The window opens on the side of the screen away from the announcement and follows Horizontal position until you drag it (Restore defaults moves it too). Its hairline borders follow a change of UI scale or resolution. Its footer reads "Changes apply straight away."
- Live preview: it plays half a second after you stop adjusting a Look or Timing setting. It never replaces a real announcement that is waiting to start, is silent in chat, does not play while the mode is Disabled, and is cancelled when you close the window. The Preview button and `/zoner preview` still work while Disabled and say in chat that it is a preview only.
- Slash commands: `/zoner`, `toggle`, `preview`, `minimal`, `cinematic`, `status`, `reset` and `help`, with `/zn` as an alias when it is free. `/zoner status` keeps the reason for the last zone entry; moving between subzones with Subzone announcements off does not overwrite it. Every command except `help` answers "Zoner is not ready yet." if used before the saved settings exist.
- Forgetting the visited zones also clears the cooldown timers, and says "Forgot 1 zone" for a single zone.
- Settings stored account-wide in `ZonerDB`; visit history stored per character in `ZonerCharDB`, limited to 2000 entries. Damaged or out-of-range saved values are repaired on load, and a setting you turned off stays off after a reload. The game writes both files at logout or reload, so a crash loses that session's changes.
- Fonts and graphics are found through the add-on's own folder name, not a fixed `Zoner` path.
- Decorative fonts Cinzel and IM FELL English Italic (SIL Open Font License 1.1), shipped unmodified, with the game's own font used for non-Latin game languages and for characters the decorative fonts lack.
- Original graphics generated from the project's own script (All Rights Reserved with free personal use; the fonts keep their own OFL licence).

### Known limitations

See [docs/KNOWN-LIMITATIONS.md](docs/KNOWN-LIMITATIONS.md). The main ones: the formal in-game checklist has not been completed (only an informal owner play-through) and the cross-vendor review is outstanding, the previews are simulated, the interface text is English only, with the default setting the game's own zone banner is hidden even when Zoner stays quiet, and several visual details (wrapped-line spacing, secondary-line legibility on busy backdrops, the native-banner policy) are unverified in the real client.
