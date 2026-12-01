# Credits and rights

[Back to the README](../README.md) · [Asset and font licences](ASSET-LICENSES.md)

Zoner is published at [CraigTheWorst/Zoner](https://github.com/CraigTheWorst/Zoner).

## Rights

Zoner is my own work. It is All Rights Reserved; see [LICENSE](../LICENSE) (the same text ships as `Zoner/LICENSE.txt` in the install ZIP). You may install and use it free of charge for personal play. Public visibility on GitHub is not an open-source license.

Zoner is built on Blizzard's game UI and API. Those materials, and the World of Warcraft name, belong to Blizzard Entertainment.

## How it was made

With AI assistance during development. The add-on, its tests and its documentation were produced by AI coding agents (Claude and Codex models) working under my direction, and reviewed by independent AI reviewers who did not write the code. Nobody has audited the result line by line as a human. The release has had an informal play-through in the real game, not a full manual test pass; see [Known limitations](KNOWN-LIMITATIONS.md).

## Fonts

Two typefaces, both under the SIL Open Font License 1.1, shipped unmodified under their original file names with their licence texts in the add-on's `Fonts/` folder:

- **Cinzel** (Bold and Regular), Copyright 2020 The Cinzel Project Authors.
- **IM FELL English Italic**, Copyright 2007 Igino Marini.

Sources, checksums and the reasoning are in [ASSET-LICENSES.md](ASSET-LICENSES.md).

## Artwork

The divider, the five territory emblems, the danger mark, the icon and the header mark were drawn from scratch by a script (`assets-src/make_media.py`) from geometric shapes and generated gradients. No third-party artwork and no Blizzard art or logos are used. The icon is in the same visual family as Baggler's but copies none of its pixels. The preview images are simulated and labelled as such.

## What this repository leaves out

- Blizzard's UI source code and API documentation. The development tools can read a local checkout of it for checking the add-on against the game's own code, but it is not copied here (see [Development](DEVELOPMENT.md)). The test harness's generated inventory of documented widget methods, which is derived from it, is also not published.
- Internal working records of the project and any local game paths or saved account data. The install ZIP is built from an explicit file list and checked for private paths and credentials.
