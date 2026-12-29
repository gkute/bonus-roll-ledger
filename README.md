# Bonus Roll Ledger

A World of Warcraft (Retail, Midnight) addon that keeps a ledger of your bonus rolls (Nebulous Voidcores) and shows what is still left to roll.

## What it does

- **Records every bonus roll**: the item, the loot specialization you rolled with, and where it came from: the raid boss and difficulty, or the Mythic+ dungeon and key level.
- **Loot panel on the bonus roll window**: lists the items your current loot specialization can still receive from this boss or dungeon. Put it to the left, right, above or below the window. Change your loot specialization (the panel has buttons for it) and the list changes with it.
- **Loot browser**: every Mythic+ dungeon and raid boss of the season, per difficulty and loot specialization.
- **Add past rolls**: in the loot browser, click the items you already bonus rolled before installing the addon.
- **Reward level in tooltips**: hovering an item shows it as the bonus roll would award it, for example Myth 6/6 on a Mythic boss, Myth 9/6 on the last bosses and Myth 1/6 for Mythic+ keys of level 10 and above.
- **History**: every roll of the character, newest first.
- **All your characters**: each character that logs in gets its own ledger. Pick any of them from the menu in the title bar to see (and edit) its loot tables and history; the Characters tab lists them all, with how many bonus rolls each one can pay for right now (read when that character logs in).
- **Confirmation before a bonus roll** (optional): the Roll button has to be pressed twice. The first press shows what the roll costs, your loot specialization and what is left on the list.
- **Minimap button**: left-click opens the window, right-click the settings, drag to move it. It can be switched off in the settings or with `/brl minimap`.
- **Translated** into German, French, Spanish, Italian, Portuguese (Brazil), Russian, Korean and Chinese (Simplified and Traditional).

## How the game's rules are modelled

- Rolled items are tracked **per loot specialization** and **per difficulty**. Mythic+ dungeons have two lists: key level 10 and above, and below 10.
- When a loot specialization has rolled its whole list, the list **starts over**. Blizzard support describes this as starting over for every loot specialization; some players report that only the finished one starts over. The setting "When a loot specialization finishes its list" picks which one the ledger follows.
- The chest on the bonus roll window lists what your current loot specialization can still receive. The addon compares that with its own record and can show the differences or correct itself (setting "Check the ledger against the game").

## Commands

| Command | What it does |
| --- | --- |
| `/brl` | Open or close the window |
| `/brl test` | Preview the loot panel without spending a bonus roll |
| `/brl history` | Open the roll history |
| `/brl config` | Open the settings |
| `/brl refresh` | Read the loot tables again from the Adventure Guide |
| `/brl undo` | Take back the last time a list started over |
| `/brl debug` | Show what the addon knows about the bonus roll on screen |

The window is also in the addon list under the minimap (the addon compartment).

## Files

| File | Purpose |
| --- | --- |
| `Core.lua` | Events, saved data, settings, slash commands |
| `Journal.lua` | Reads loot lists from the Adventure Guide and the Voidcache tooltip |
| `Reward.lua` | The item level a bonus roll gives per difficulty (season data, update each season) |
| `Data.lua` | The ledger: history, marks, starting a list over |
| `GameCheck.lua` | Compares the ledger with the game's own list |
| `Detect.lua` | Watches the bonus roll window and records rolls |
| `UI/` | Widgets, the roll panel, the roll confirmation and the main window |
| `Locales/` | One file per language |
| `Media/` | The addon icon |

No libraries are used.

## Translations

Every text the addon shows is an English string used as a key (`L["Rolled"]`). Each file in `Locales/` gives the same keys in one language; a text without a translation is shown in English.

To add or fix a language, edit its file in `Locales/` (or copy one, change the locale code on the second line, and add the file to `BonusRollLedger.toc`). Keep the `%s` and `%d` placeholders in the same order as in the key. The script in `tests/` reports missing texts and placeholder mistakes.

## Releasing

Releases are built by the [BigWigs packager](https://github.com/BigWigsMods/packager) through `.github/workflows/release.yml`:

1. Put the CurseForge project ID after `## X-Curse-Project-ID:` in `BonusRollLedger.toc`.
2. Add the `CF_API_KEY` secret to the GitHub repository.
3. Describe the release at the top of `CHANGELOG.md`.
4. Push a tag such as `v1.0.0`. The packager fills in `@project-version@`, builds the zip and uploads it.

## License

MIT. See [LICENSE](LICENSE).
