# Zoner · 1.0.0

With AI assistance during development, **Zoner** was created as a cinematic zone-entry announcement for **WoW Forever**. When you cross into a new zone it shows a short title card over the game world: "Welcome to", the zone name, a decorative divider, the territory you have entered and the recommended level range. There is no window or panel around it, only text and ornaments, and it never takes mouse or keyboard input. It is a sibling of [Baggler](https://github.com/CraigTheWorst/Baggler) and shares its look, but the two add-ons are independent and neither needs the other.

**Version 1.0.0, a release candidate.** Download **`Zoner-1.0.0.zip`** from [Releases](https://github.com/CraigTheWorst/Zoner/releases/tag/v1.0.0) (not GitHub's automatic "Source code" archive).

- **Game:** WoW Forever, client 1.60.1 (build 1.60.1.71139, interface 16001).
- **Free and informational:** no telemetry, no network connections, no automation, no advantage in play.

Status, stated plainly: Zoner has been checked against the game's own interface source and with an offline mock of the game client (several hundred automated checks), and reviewed by independent AI reviewers who did not write it. It has also been played in the real game: the screenshots below are real. The formal in-game checklist ([docs/IN-GAME-VALIDATION.md](docs/IN-GAME-VALIDATION.md)) has not been completed, and a review by a second AI vendor is still outstanding. See [Known issues](#known-issues) and the [known limitations](docs/KNOWN-LIMITATIONS.md).

## Screenshots

![Zoner announcing Stormwind City in Cinematic mode: Welcome to, the zone name, a divider with an Alliance emblem and the territory line](docs/screenshots/stormwind-welcome.png)

![Zoner announcing Redridge Mountains in the real game](docs/screenshots/redridge-welcome.png)

In-game screenshots, cropped to the announcement. More, including simulated previews of every mode: [gallery](docs/GALLERY.md).

## Start here

- [Install, update and uninstall](docs/INSTALL.md)
- [Settings and commands](docs/USER-GUIDE.md)
- [Troubleshooting](docs/TROUBLESHOOTING.md)
- [Feedback and the in-game checklist](docs/IN-GAME-VALIDATION.md)
- [Release notes](CHANGELOG.md)
- [Known limitations](docs/KNOWN-LIMITATIONS.md)
- [Development and tests](docs/DEVELOPMENT.md)
- [Compatibility](docs/COMPATIBILITY.md) and [compliance](docs/COMPLIANCE.md) assessments
- [Credits and rights](docs/PROVENANCE.md)

## What it does

- Announces the zone you enter, in one of two display modes: Cinematic (the full title card, about 5.6 seconds at the default timings) or Minimal (zone name and, optionally, a territory line, about 3.3 seconds, with the name visible for the whole hold). A third setting, Disabled, switches announcements off without removing the add-on.
- Shows the territory the game reports (Alliance, Horde, Contested, Sanctuary, Free-For-All, Combat Zone) with its own colours and emblem. When the game reports nothing, the territory line is left out. Nothing is invented.
- Shows the recommended level range when the game provides one, and leaves it out when it does not.
- Marks zones whose lowest level is at least 5 above yours with a separate "Dangerous for your level" line. This is a warning, not a territory type.
- Lets you choose how often: every visit, first visit each session, or first visit per character. A cooldown stops repeats when you hop back and forth over a border.
- Can also announce subzones such as towns and landmarks (off by default).
- Stays quiet in combat, raids, battlegrounds and arenas by default, and in dungeons if you ask. Missed announcements are dropped, never shown late.
- Announces when you log in and when a loading screen takes you into a different zone. A flight path announces each new zone it crosses, subject to the cooldown and frequency settings. It stays silent after `/reload`, and after a loading screen that leaves you in the same zone (a hearthstone or portal inside one zone, or releasing from the spirit healer into the zone you died in), because the zone name has not changed. An announcement still on screen when a loading screen starts is removed at once.
- Hides the game's own zone name banner while it is running, so you do not see two (you can turn this off on the Behaviour tab, with no reload). The game's subzone line is hidden only when Zoner announces subzones or you enter a new zone. Moving between subzones of the same zone with Subzone announcements off keeps the game's own subzone line. The trade-off: while this option is on, the game's banner stays hidden even when Zoner itself stays quiet (in combat, within the cooldown, for a zone you have already seen) and after `/reload`, so you may then see no zone text at all. Turn the option off if you would rather keep the game's banner in those cases.
- Keeps long zone names readable: they shrink, then wrap onto a second line, and the lines below them shrink with the name. The card is held on the screen even with the position sliders at their extremes.
- Has a settings window (Look, Timing and Behaviour tabs) with a live preview, plus a small set of slash commands. Changes apply straight away. The live preview plays half a second after you stop adjusting; it never replaces a real announcement that is waiting to start, does not play while Zoner is Disabled and does not appear after you close the window. The window opens on the side away from the announcement and follows Horizontal position until you drag it. The game writes saved settings to disk at logout or reload, so a crash loses the changes made in that session.

## Install in 30 seconds

1. Download `Zoner-1.0.0.zip` from [Releases](https://github.com/CraigTheWorst/Zoner/releases) and exit World of Warcraft.
2. Extract it into `World of Warcraft/_forever_/Interface/AddOns/` so that this file exists:
   `.../Interface/AddOns/Zoner/Zoner.toc`
3. Start the game, and tick Zoner in the add-on list at character selection. A newly added add-on may need a return to character selection or a client restart: `/reload` alone may not find it.

Windows, macOS and Linux (Wine) paths, upgrade, uninstall and reset: [docs/INSTALL.md](docs/INSTALL.md).

## Quick start

- `/zoner` opens the settings window.
- `/zoner preview` shows a sample announcement straight away, even when announcements are turned off (it then says so in chat).
- `/zoner toggle` turns announcements off and on.
- `/zoner help` lists every command. `/zn` works too, unless another add-on already uses it.

Everything is described in the [user guide](docs/USER-GUIDE.md).

## Known issues

- **A first entry once showed nothing.** On one flight into Redridge Mountains no announcement appeared; the cause was not found, and later flights through Elwynn Forest, Duskwood, Westfall and Redridge all worked. If it happens to you, type `/zoner status` straight away and report the output ([how](docs/TROUBLESHOOTING.md#reporting-a-problem)).
- **Level range not yet seen in game.** The line is shown only when the game reports a range for the zone, and it has not yet been seen in the real client (a city such as Stormwind has none). When the game reports nothing, the line is left out.
- **The game's own zone banner is hidden** while Zoner runs (a setting, on by default), so when Zoner itself stays quiet you may see no zone text. The Behaviour tab turns this off.

More in [Known limitations](docs/KNOWN-LIMITATIONS.md).

## Compatibility

World of Warcraft Forever, version 1.60.1 (build 1.60.1.71139), interface number 16001. No other client or version is claimed. See [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md) and [docs/KNOWN-LIMITATIONS.md](docs/KNOWN-LIMITATIONS.md).

## Licence

Copyright (c) 2026 Craig. **All Rights Reserved**, with free personal installation and use: see the [licence file](LICENSE). The source being public does not make it open source. The two fonts (Cinzel and IM FELL English Italic) are under the SIL Open Font License 1.1, shipped unmodified; credits and third-party terms are in [Credits and rights](docs/PROVENANCE.md).
