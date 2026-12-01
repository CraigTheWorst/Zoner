# Installing Zoner

Zoner is for World of Warcraft Forever (version 1.60.1, interface 16001). It needs no other add-on and no extra libraries. This is a release candidate: it has had an informal play-through in the real game but not the full in-game checklist, so please read the [known limitations](KNOWN-LIMITATIONS.md) too. Download `Zoner-1.0.0.zip` from the [GitHub releases page](https://github.com/CraigTheWorst/Zoner/releases), not the automatic "Source code" archive.

## Install

1. Exit the game completely. Add-ons are only read when the game starts.
2. Find the game's Forever folder. It is the `_forever_` folder inside your World of Warcraft folder:
   - Windows, for example: `C:\Program Files (x86)\World of Warcraft\_forever_\`
   - macOS: the Forever client folder you play from, for example `/Applications/World of Warcraft/_forever_/` (if you run the Windows client through Wine or a similar wrapper, use the folder inside its `drive_c` instead)
   - Linux with Wine, Proton or Lutris: the same path inside your Wine prefix, for example `.../drive_c/Program Files (x86)/World of Warcraft/_forever_/` (a launcher may keep its prefix somewhere other than the default `~/.wine`)
3. Open `Interface/AddOns/` inside it. The full pattern is:
   `World of Warcraft/_forever_/Interface/AddOns/`
4. Extract the ZIP there. The ZIP contains a single top-level folder called `Zoner`.
5. Check the result. This file must exist:
   `World of Warcraft/_forever_/Interface/AddOns/Zoner/Zoner.toc`
   If you see `AddOns/Zoner/Zoner/Zoner.toc`, the folder is one level too deep: move the inner `Zoner` folder up.
6. Start the game. At the character screen, open the AddOns list and make sure Zoner is ticked. A newly added add-on may need a return to character selection or a client restart: `/reload` alone may not find it.

The `_classic_`, `_retail_` and other client folders are not supported. Zoner declares only interface 16001.

## First run

The first time a character logs in with Zoner installed, you see one chat line:

    Welcome aboard. /zoner opens settings, /zoner preview shows what you will see.

It appears once, when the saved settings file does not exist yet. Type `/zoner preview` to see what an announcement looks like. Walk into another zone and it appears for real.

## Upgrade

1. Exit the game.
2. Delete the old `Interface/AddOns/Zoner` folder, or extract the new ZIP over it and accept the overwrite.
3. Start the game. Your settings and visit history are kept: they live in the `WTF` folder, not in the add-on folder.

Unknown or damaged saved values are repaired or replaced with defaults at load, so an upgrade should not produce errors from old data.

## Uninstall

1. Exit the game.
2. Delete `Interface/AddOns/Zoner`.
3. Optional: delete the saved variables (see below).

## Reset saved variables

You can do most of this from inside the game:

- `/zoner reset` explains the command; `/zoner reset confirm` forgets the zones this character has visited (and the cooldown timers).
- The Behaviour tab has "Put every setting back to its default".

To remove everything by hand, exit the game and delete the files that hold `ZonerDB` (settings, shared by your whole account) and `ZonerCharDB` (visit history, one per character). The game names these files after the add-on, so on the installation checked while writing this guide they were:

- `WTF/Account/<ACCOUNT>/SavedVariables/Zoner.lua` holds `ZonerDB`.
- `WTF/Account/<ACCOUNT>/<realm>/<character>/SavedVariables/Zoner.lua` holds `ZonerCharDB` for that character.

A `Zoner.lua.bak` next to either file is the game's own backup copy. If you delete the files, the next login behaves like a first run.

## Troubleshooting

Zoner is not in the add-on list.
: The folder is in the wrong place. Check that `Interface/AddOns/Zoner/Zoner.toc` exists exactly (one `Zoner` folder, not two), that you used the `_forever_` folder and not another client's, and that the name of the folder is exactly `Zoner`. A folder renamed by a manual download (for example `Zoner-main`) should be renamed back: Zoner finds its own fonts and graphics through whatever the folder is called, but the game normally expects the folder name to match the `.toc` name, which has not been checked on Forever. If it is listed but marked out of date, your client is a different build from the one Zoner targets (interface 16001); see the [compatibility assessment](COMPATIBILITY.md).

The text looks plain rather than ornate.
: Zoner's decorative fonts cover Latin letters only. If your game language uses another alphabet (Russian, Korean, Chinese), or a zone name contains characters outside the supported set, Zoner uses the game's own font for the affected text. This is by design. Check also that the `Fonts` folder was extracted.

Nothing appears when I enter a zone.
: Type `/zoner status`. It prints two lines: what Zoner sees where you are, and why it did or did not announce (the "last decision"). Then check, in this order:
  1. Mode is not `disabled` (`/zoner toggle` turns it back on).
  2. Frequency: "first visit" modes do not announce a zone you have already seen. `/zoner reset confirm` forgets the history.
  3. Cooldown: the same zone is not repeated within the cooldown (30 seconds by default).
  4. Suppression: combat, raids, battlegrounds and arenas are quiet by default.
  5. After `/reload`, the zone you are standing in is not announced. A loading screen that leaves you in the same zone (a hearthstone or portal inside the zone, or a spirit-healer release into the zone you died in) is not announced either, because the zone name did not change.
  6. If you crossed a border and came straight back, the zone you only passed through may be skipped: an announcement still waiting behind the one on screen is dropped when you are no longer in that zone.
  The last-decision word tells you which: `disabled`, `combat`, `raid`, `dungeon`, `battleground`, `arena`, `frequency-session`, `frequency-character`, `cooldown` or `ok` (it was shown). It keeps the reason for the last zone entry, so walking through subzones with Subzone announcements off does not overwrite it. See the [user guide](USER-GUIDE.md).

I see no zone text at all.
: While "Hide the game's own zone text" is on, the game's zone name banner is hidden even when Zoner itself stays quiet (for example in combat, within the cooldown, for a zone you have already seen) and after `/reload`. Turn the option off on the Behaviour tab to get the game's banner back; no reload is needed. If you see only a small subzone line from the game, that is normal: it stays when you move between subzones of the same zone and Subzone announcements is off.

I see two zone names.
: The Behaviour tab has "Hide the game's own zone text". If it is on and the status line reports `native zone text hook: unavailable`, the game's banner could not be hidden on your client. Turn Zoner's option off or report it (see the [known limitations](KNOWN-LIMITATIONS.md)).

I get a Lua error.
: Install an error catcher such as BugSack with !BugGrabber, reproduce it, and report the text of the error together with the Zoner version (shown in the settings window title), your game build, the other add-ons you run, and what you were doing when it happened.
