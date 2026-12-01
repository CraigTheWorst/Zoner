# Development and tests

[Back to the README](../README.md) · [Design](DESIGN.md) · [Architecture contract](CONTRACT.md) · [Provenance](PROVENANCE.md)

Zoner is plain Lua 5.1 with no libraries. The files are listed in `addon/Zoner/Zoner.toc` and load in this order: `Locale`, `Core`, `Design`, `Zone`, `Rules`, `Announcer`, `Options`, `Events`, `Slash`. [CONTRACT.md](CONTRACT.md) describes what each one is allowed to do, the saved-variable schema and the module interfaces; [DESIGN.md](DESIGN.md) is the visual specification. Zoner shares nothing with Baggler and needs no other add-on.

## Layout

| Path | What it holds |
|---|---|
| `addon/Zoner/` | The add-on exactly as it is installed |
| `assets-src/` | The script that generates every texture, the master icon and the font sources |
| `docs/` | User and developer documentation, screenshots, simulated previews |
| `tests/` | Unit tests, the strict mock client and its scenarios, the fuzzers |
| `tools/` | Packaging, release checks, documentation checks, preview rendering |
| `release-assets/` | Artwork for listing sites (not part of the install ZIP) |

## Running the tests

Needs `luajit`, `lua5.1` (for `luac5.1`) and `python3`.

    bash tests/run_all.sh

Without anything else installed this runs the syntax check on every Lua file and the author unit tests, and reports the rest as SKIPPED with the reason. The strict mock client and its scenarios, the fuzzers and the static API audit need two things that are not in the repository, because they come from Blizzard's own files:

1. A local checkout of Blizzard's UI source for the Forever client (the `forever` branch of the community mirror at [Gethe/wow-ui-source](https://github.com/Gethe/wow-ui-source)), placed at `reference/wow-ui-source/`:

        git clone --branch forever --depth 1 https://github.com/Gethe/wow-ui-source reference/wow-ui-source

2. The generated inventory of the game's documented widget methods, which the mock client uses to refuse any call the game does not document:

        python3 tools/gen_widget_api.py

With both in place `bash tests/run_all.sh` runs everything, including scenarios that run Blizzard's real `ZoneText.lua` beside Zoner. A passing run proves behaviour against a mock of the game, not against the game; every result is labelled AUTOMATED, STATIC, THEORETICAL, SIMULATED or IN-GAME in [the QA report](../tests/reports/QA-REPORT.md), and only the last means it was seen in the real client.

`WF_ADDON=/path/to/copy bash tests/run_all.sh --scenarios` runs the scenarios against another copy of the add-on folder (used for mutation checks on a copy, never on the real tree).

## Building the install ZIP

    python3 tools/package_release.py

writes `release/Zoner-<version>.zip` (single `Zoner/` folder, exact-case asset paths, the install and user guides inside) and a source ZIP, plus `SHA256SUMS`. The version comes from the TOC. The builder refuses to include private paths or credential patterns. `tools/render_preview.py` redraws the simulated previews (needs Pillow). `assets-src/make_media.py` regenerates the textures.

## Style

Lua 5.1 syntax only, two-space indentation, every file starts with `local ADDON, ns = ...`, no globals except the documented ones (listed in CONTRACT.md and checked by a test). Zoner makes no network calls, does not touch protected functions and does not automate anything.

## Contributing

Bug reports and in-game test results are very welcome as [issues](https://github.com/CraigTheWorst/Zoner/issues/new/choose). The project is All Rights Reserved (see [LICENSE](../LICENSE)), so code contributions are not accepted without agreeing terms first; please open an issue to discuss.
