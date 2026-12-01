# Zoner user guide

This guide covers every setting, every command and the rules behind them. Zoner 1.0.0, World of Warcraft Forever 1.60.1.

## How an announcement happens

When you change zone, Zoner waits a fifth of a second for the game's zone text to settle, then decides whether to show anything. If you cross several borders quickly, only the zone you end up in is considered; nothing stacks up. A new announcement replaces one that is still on screen.

The decision checks these things, in this order, and stops at the first that says no:

1. Mode is Disabled.
2. The game gave no zone information.
3. It is a subzone and Subzone announcements is off.
4. Suppression: combat, raid, dungeon, battleground, arena.
5. Frequency: first visit each session, or first visit per character.
6. Cooldown.

If all pass, the announcement is shown. A suppressed announcement is dropped, not queued, so nothing appears late when you leave combat or an instance. A dropped announcement does not count as a visit.

A new announcement does not cut the old one off: the one on screen fades down quickly (about a quarter of a second) and the new one takes its place, so two never overlap. A zone counts as visited, and its cooldown starts, when its announcement actually starts on screen. If you cross a border and then cross back while the new zone's announcement is still waiting for that fade-down, the waiting one is dropped, because you are no longer in that zone; that zone then counts as unvisited. A quick back-and-forth over a border within about a second can therefore leave you with no announcement for the zone you only passed through.

Zoner follows the zone name text, not the type of event that fired. In practice:

- A login is announced.
- `/reload` is silent: the zone you are standing in is recorded but not announced.
- A loading screen into a different zone is announced.
- A loading screen that leaves you in the same zone is not announced, because the zone text did not change: a hearthstone or portal that lands inside the zone you are in, or releasing from the spirit healer into the zone you died in. The same goes for any zone event that leaves the zone name unchanged, such as moving between floors of a building that keeps the zone name.
- A flight path announces each new zone it crosses, one after another, each subject to the cooldown and frequency settings described below. A new announcement replaces one still on screen.
- An announcement still on screen when a loading screen begins is removed at once, so no half-faded card from the old zone appears in the new one.

## The settings window

Open it with `/zoner`, or from the game's Options > AddOns list, where Zoner has an entry with an "Open Zoner settings" button.

- Three tabs: Look, Timing and Behaviour.
- Changes apply straight away. There is no Apply button. The footer says "Changes apply straight away." The game saves settings to disk at logout or reload (see Saved data), so a crash loses the session's changes.
- On Look and Timing, any change plays a preview half a second after you stop adjusting. The Preview button plays one straight away. The preview is a sample of the look and never replaces a real announcement that is waiting to start (the real one plays and the zone is recorded as visited as usual). While the mode is Disabled, changing a setting plays no automatic preview at all; the Preview button and `/zoner preview` still work and print "Announcements are off, so this is a preview only." A preview still waiting out its half-second delay is cancelled when you close the window or switch to Disabled, so nothing appears after the window is closed.
- Click a cycle button (Display mode, Announcement frequency) to go to the next value; right-click to go back.
- "Forget the zones this character has visited" and "Restore defaults" need a second click within four seconds. The first click changes the button to "Click again to confirm".
- Hover over a row for about a third of a second to see a tooltip.
- Drag the window with the left mouse button. Esc closes it. The window opens on the side of the screen away from the announcement (on the left while Horizontal position is 0 or positive, on the right while it is negative) so the live preview stays uncovered. While it is open it follows Horizontal position, moving to the other side if you move the slider across zero (or press Restore defaults), until you drag it yourself; after a drag it stays where you put it until you close it. Closing and reopening places it away from the announcement again. Its position is not saved, and on a small screen or with a very long zone name it can still cover part of the preview.
- The window does not scale with the Overall scale setting.

## Settings

Defaults and ranges are the ones in the add-on's code. Sliders move in the step shown.

### Look tab

| Setting | Default | Range | What it does |
|---|---|---|---|
| Display mode | Cinematic | Cinematic, Minimal, Disabled | Cinematic shows the full title card. Minimal shows just the zone name, quietly. Disabled turns announcements off without removing the add-on. |
| Text size | 100% | 70% to 150%, step 5 | Makes the lettering larger or smaller. Ornaments keep their size. |
| Overall scale | 100% | 50% to 200%, step 5 | Scales the whole announcement: text, divider and emblem. Does not change this window. |
| Horizontal position | 0% | -40% to 40%, step 1 | Moves the announcement sideways. 0 is the middle of the screen, negative is left. The value is a percentage of screen width. |
| Vertical position | 22% | -45% to 45%, step 1 | Moves the zone name up or down. 0 is the middle of the screen, higher is up. The value is a percentage of screen height. |
| Opacity | 100% | 20% to 100%, step 5 | How solid the announcement is. Lower it to make it more subtle. The floor of 20% stops it vanishing by accident. |
| Territory line | On | On or off | Shows the kind of territory, for example Alliance Territory or Sanctuary, when the game reports it. |
| Level range | On | On or off | Shows the recommended level range when the game provides one. Nothing is shown when it does not. |
| Danger indicator | On | On or off | Adds a warning line when the zone's levels are well above yours. It is not a territory type. |
| Decorative elements | On | On or off | Shows the ornamental divider. |
| Emblem on the divider | On | On or off | Shows a small emblem in the middle of the divider. Needs Decorative elements. It is greyed out while that is off. |

Minimal mode shows only the zone name, the reduced rule (if Decorative elements is on) and the territory line (if Territory line is on). It has no "Welcome to", emblem, level line or danger line.

Subzone announcements are plainer still: just the subzone name. In Cinematic mode they get a small ornament under the name (if Decorative elements is on); in Minimal mode, the name alone. They never show "Welcome to", territory, levels, danger or an emblem, but they use the colours of the zone you are in.

How long an announcement lasts: in Cinematic mode, about 1.15 times Fade in, then Duration, then Fade out. At the defaults that is about 5.6 seconds (5.62). Minimal mode uses shorter, fade-only timings derived from the same three settings and does not move text: it fades the name in over about half of Fade in, holds it fully visible for about 0.6 times Duration, then fades out over about 0.6 times Fade out. At the defaults that is about 3.3 seconds in all (3.34), and the zone name stays fully visible for the whole hold. A subzone announcement in Cinematic mode runs at three quarters of the Cinematic timings.

Long zone names and extreme positions:

- A name too wide for its allowed width first shrinks, down to 60% of its normal size, and then wraps (normally onto two lines). The "Welcome to", territory, level and danger lines shrink with the name, so the name stays the dominant line, but each keeps a minimum readable size.
- The whole announcement is kept a small margin inside the screen. With Horizontal or Vertical position at an extreme, or with a large Overall scale, it stops at the screen edge instead of running off it. If it is bigger than the screen it is centred.

### Timing tab

| Setting | Default | Range | What it does |
|---|---|---|---|
| Announcement frequency | Every visit | Every visit, First visit each session, First visit per character | Every visit: whenever you enter a different zone. First visit each session: once per zone until you log out or reload. First visit per character: once per zone, ever, for this character. |
| Subzone announcements | Off | On or off | Also announces smaller areas inside a zone, such as towns and landmarks. |
| Cooldown | 30 s | Off (0) to 120 s, step 5 | The same zone will not be announced again within this many seconds. Stops repeats when you hop back and forth over a border. |
| Duration | 3.5 s | 1.5 s to 8.0 s, step 0.5 | How long the zone name stays fully visible, not counting the fades. |
| Fade in | 0.8 s | 0.2 s to 2.0 s, step 0.1 | How long the announcement takes to appear. |
| Fade out | 1.2 s | 0.3 s to 3.0 s, step 0.1 | How long the announcement takes to disappear. |
| Forget the zones this character has visited (button) | n/a | n/a | Clears the first-visit record and the cooldown timers for this character and this session. Settings are not changed. |

Frequency and cooldown work together. Frequency asks "have I announced this zone before?" and cooldown asks "did I announce it a moment ago?". With Every visit and a 30-second cooldown, crossing a border and coming straight back is quiet, but returning a minute later announces again. With a first-visit mode, the cooldown matters little, because the zone is already remembered. Set the cooldown to Off to use frequency alone.

The cooldown and the history are kept per zone, and each subzone has its own entry, so a subzone announcement never uses up the zone's cooldown.

### Behaviour tab

| Setting | Default | What it does |
|---|---|---|
| In combat | On | No announcements while you are in combat. Missed ones are dropped, not shown later. An announcement already on screen is hidden when combat starts. |
| In raids | On | No announcements inside raid instances. |
| In dungeons | Off | No announcements inside dungeon instances. |
| In battlegrounds | On | No announcements inside battlegrounds. |
| In arenas | On | No announcements inside arenas. |
| Hide the game's own zone text | On | Hides Blizzard's zone name banner while Zoner is on, so you do not see two. The subzone line is hidden too when Zoner announces subzones or you enter a new zone. Everything comes back when Zoner is disabled. |
| Put every setting back to its default (button) | n/a | Restores all settings on every tab. Zone history is not touched. |

Each suppression switch is independent. Instance types Zoner does not recognise are not suppressed. The footer also has a Preview button and a Restore defaults button, which does the same as the Reset row.

## Slash commands

`/zn` is an alias for `/zoner`. It is only registered if no other add-on already uses it. Commands are not case sensitive.

`/zoner help` prints exactly this:

    /zoner               open settings
    /zoner toggle        turn announcements on or off
    /zoner preview       show a sample announcement
    /zoner minimal       switch to minimal mode
    /zoner cinematic     switch to cinematic mode
    /zoner status        what Zoner sees here, and why it did or did not announce
    /zoner reset         forget visited zones (asks you to confirm)
    /zoner help          this list

Details:

- `toggle`: switches between Disabled and the last mode you used (Cinematic or Minimal). It prints "Announcements on (cinematic mode)." or "Announcements off. /zoner toggle turns them back on." Switching off clears any announcement on screen at once.
- `preview`: shows a sample announcement for the zone you are in now, or for the made-up zone "Sample Vale" if the game gives no zone text yet. It ignores frequency, cooldown and suppression, and it is not recorded as a visit. If announcements are off, it says "Announcements are off, so this is a preview only." and draws in the last mode you used. (The Preview button in the settings window says the same. The automatic preview that follows a slider change does not print anything, and does not play at all while announcements are off.) A preview never replaces a real announcement that is waiting to start.
- `minimal` and `cinematic`: set the display mode and print "Minimal mode." or "Cinematic mode.". They also turn announcements back on if they were disabled.
- `status`: prints two chat lines, for example `Zone: Elwynn Forest (Goldshire), territory: alliance (Alliance Territory), levels: 1–10, danger: no, last decision: ok` and `Mode: cinematic, frequency: always, native zone text hook: ok`. Values the game did not provide show as `n/a`. "Last decision" is the reason from the last time Zoner decided: `ok` (shown), or `disabled`, `no-info`, `combat`, `raid`, `dungeon`, `battleground`, `arena`, `frequency-session`, `frequency-character`, `cooldown`. Moving between subzones while Subzone announcements is off is not recorded, so the line keeps the reason for the last zone entry. Before the first decision it is `n/a`. The hook value is `ok` or `unavailable`. The example numbers are illustrative; your values come from the game.
- `reset`: prints "This forgets every zone this character has visited. Type /zoner reset confirm to go ahead." Only `/zoner reset confirm` does it, then prints "Forgot N zones this character had visited." ("Forgot 1 zone this character had visited." when N is 1)
- Anything else: `I do not know "word". /zoner help lists what is available.`
- Before the game has loaded Zoner's saved settings (which a player cannot normally reach), every command except `help` prints "Zoner is not ready yet." and changes nothing.

## Territory colours

The territory line and the colour of the whole announcement follow what the game reports for the zone. The colours come from Zoner's design specification, which is part of the source release.

| Territory | Colours | Label |
|---|---|---|
| Alliance | Blue and gold | "Alliance Territory" (the game's own wording) |
| Horde | Crimson and bronze | "Horde Territory" |
| Contested | Amber and gold | Contested Territory |
| Sanctuary | Silver and white | Sanctuary |
| Free-for-all | Red | Free-For-All Territory |
| Combat zone | Red | Combat Zone |
| Anything else | Muted green and gold | No territory line |

The faction comes from the owner the game names for the zone, not from your own faction. A zone the game calls friendly or hostile without naming an owner gets the muted green and gold colours and no territory line. If it names an owner other than Alliance or Horde, you get the muted colours but the game's own territory wording is kept. Zoner never guesses the owner. "Free-for-all" here means a free-for-all territory type, not an arena match.

Colour is never the only clue: the territory is also written out, and the emblems differ in shape (free-for-all and combat zones share one emblem, drawn in red).

## Territory and the danger indicator

These are two different things.

- Territory is what the game says about who controls or polices the zone. It sets the colours and emblem.
- The danger indicator is Zoner's own warning about levels. A zone is flagged when its lowest recommended level is at least 5 levels above yours. It appears as a separate orange line with a triangle mark and never changes the territory colours.

The levels come only from what the game reports for the zone's map (the player level range, not pet levels). If the game reports no range for a place, or an unusable one, no level line is shown and no danger is flagged. Your own level must also be known. Zoner contains no list of zones or levels. The "5 levels" margin is a Zoner decision, not a game rule.

## First visits and history

- Each character has its own record in `ZonerCharDB`. Another character on the same account starts fresh.
- A zone is remembered by its name as the game displays it. Subzones are remembered as "zone and subzone". Changing the game's language therefore starts a new history.
- A zone is recorded only when an announcement is actually shown. A zone you entered while in combat, or one that was quiet because of a suppression switch, is not marked as visited.
- Zoner records visits even when Frequency is Every visit, so switching to a first-visit mode later knows what you have already seen.
- "Forget the zones this character has visited" and `/zoner reset confirm` clear this character's record, this session's memory and all cooldown timers. They do not touch your settings.
- The record holds at most 2000 entries. Past that, entries are dropped in no particular order (there are no timestamps to say which is oldest), and a dropped zone simply counts as not visited again.

## Saved data

- `ZonerDB`: your settings, shared by every character on the account.
- `ZonerCharDB`: the zones each character has visited.

Both are written by the game when you log out, reload the interface or exit normally, not each time you change a setting. Settings still take effect straight away, but a crash or forced close loses every change and every visit recorded since the last logout or reload. When loading, Zoner repairs what it can: unknown entries are dropped and bad or out-of-range values are replaced by defaults or limited to their range. See [INSTALL.md](INSTALL.md) for where the files are and how to reset them.

## Language

Zoner's own text is English only in 1.0.0. Zone names, territory words and level words come from the game, so they appear in your game language. By design, in the Russian, Korean and Chinese versions of the game the decorative fonts are not used and the game's own font is used instead, because the decorative fonts contain Latin letters only. The same applies to any single line that contains a character the decorative fonts lack. This has not been seen in a real client yet (see [KNOWN-LIMITATIONS.md](KNOWN-LIMITATIONS.md)).

## Other things worth knowing

- Native zone text: Zoner does not remove or alter the game's zone text. While the option is on and Zoner is not Disabled, it hides the game's zone name banner each time it appears, whether or not Zoner itself announces that zone. It hides the game's subzone line only when Subzone announcements is on, or when the zone text has changed (a zone entry, a login or a reload), where the subzone line would sit next to the Zoner card. If Subzone announcements is off and you only move between subzones of the same zone, the game's own subzone line stays, so you do not lose it. The same goes for a loading screen that leaves you in the same zone: Zoner shows nothing, the game's zone name banner is still hidden, and only the game's subzone line can appear. Because the zone name banner is hidden even when Zoner stays quiet (in combat, inside a raid, within the cooldown, for a zone you have already visited), and also after `/reload`, you may see no zone text at all in those cases; this is a deliberate trade-off so that you never see two banners at once. Turn the option off on the Behaviour tab if you want the game's banner back in those cases. Zoner stops hiding anything as soon as you turn the option or Zoner off. No reload is needed. If the game's banners cannot be hooked when the game starts, `/zoner status` says `native zone text hook: unavailable`, nothing is hidden and you see both banners.
- The announcement never takes mouse or keyboard input; clicks go through to the game.
- Zoner does nothing in the background while idle. It reacts to zone, combat, world-entry and screen-size events and a short timer.
- Folder name: fonts and graphics are found through the add-on's folder name, so they still load if the folder is renamed. Keep the folder called `Zoner` anyway (see [INSTALL.md](INSTALL.md)).
