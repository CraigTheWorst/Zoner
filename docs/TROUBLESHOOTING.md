# Troubleshooting

[Back to the README](../README.md) · [Install](INSTALL.md) · [User guide](USER-GUIDE.md) · [Known limitations](KNOWN-LIMITATIONS.md)

The most common problems (the add-on is not listed, nothing appears, two zone names, a Lua error) have step-by-step answers in the Troubleshooting section of the [install guide](INSTALL.md#troubleshooting). This page is about finding out what Zoner is doing and reporting a problem.

## Ask Zoner what it is doing

Type `/zoner status`. It prints two chat lines:

1. What Zoner sees where you stand and what it last decided: the zone (and subzone), the territory the game reports, the level range, whether the zone counts as dangerous for you, and the reason for its last decision. The reason is one word: `ok` (it was shown), `disabled`, `combat`, `raid`, `dungeon`, `battleground`, `arena`, `frequency-session`, `frequency-character` or `cooldown`.
2. Your display mode and announcement frequency, and whether the game's own zone banner could be hidden (`native zone text hook: ok` or `unavailable`).

Run it straight after the announcement you expected did not appear, before you walk anywhere else.

## Reporting a problem

Open an issue on [GitHub](https://github.com/CraigTheWorst/Zoner/issues/new/choose) and include:

- What happened and what you expected.
- The output of `/zoner status`, copied as text.
- The Zoner version (shown in the settings window title) and your game build.
- Other add-ons you run (optional).
- Error text, if any. Install [BugSack](https://www.curseforge.com/wow/addons/bugsack) with BugGrabber to catch Lua errors.

### Keep reports private

Please do not attach full logs, `WTF` or SavedVariables files, or screenshots that show character, guild or account names, personal folder paths, or chat and mail text. A short copied excerpt is enough. Zoner's own saved variables hold only its settings and the names of zones a character has visited, but the folders around them do carry your account and character names.

## Checking Zoner against the game yourself

The [in-game checklist](IN-GAME-VALIDATION.md) lists the checks that nobody has been able to run automatically (hiding the game's own banner, loading screens, fonts, performance). If you run any of them, the results are very welcome in an issue.
