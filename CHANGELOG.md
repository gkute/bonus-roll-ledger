# Bonus Roll Ledger

## 1.0.1

- Fixed raid bosses missing from the loot browser on a character that had not opened the Adventure Guide yet.
- Fixed a Mythic+ dungeon showing the loot of a raid boss. Loot lists saved by 1.0.0 are read again once.
- Tier tokens are now in the loot tables. The curio of the last boss, which a bonus roll does not give, is no longer listed.
- Changing your loot specialization while the bonus roll window is up is handled better:
  - The loot lists of all your specializations are read when the window appears, so the panel switches at once.
  - An open confirmation summary is rewritten for the new loot specialization instead of closing.
  - Once Roll is pressed, the panel stays on the loot specialization the roll was made with.
  - The comparison with the game's list waits longer when the game still seems to show the previous specialization's list.
- "Reload loot tables" now also reads the list of dungeons and raid bosses again.

## 1.0.0

First release.

- Records every bonus roll (Nebulous Voidcore): the item, the loot specialization, the raid boss and its difficulty or the Mythic+ dungeon and its key level.
- A panel next to the bonus roll window lists what your current loot specialization can still receive. It can sit to the left, right, above or below the window and follows your loot specialization when you change it.
- A loot browser for every dungeon and raid boss of the season, per difficulty and loot specialization. Click items there to add rolls made before the addon was installed.
- When a loot specialization finishes its list, the list starts over (for every loot specialization, or only that one: your choice in the settings).
- Compares its record with the list the game shows on the bonus roll window and can correct itself.
- Item tooltips show the item as the bonus roll awards it: Hero 1/6 on Normal, Myth 1/6 on Heroic, Myth 6/6 on Mythic item level 344 ("9/6") on the last two Mythic bosses, and Myth 1/6 for Mythic+ keys of level 10 and above.
- Roll history per character.
- Every character has its own ledger; a menu in the title bar and a Characters tab switch between them. The tab shows how many bonus rolls each character can pay for.
- Optional confirmation before a bonus roll is used.
- A minimap button (can be hidden), and its own icon in the addon list under the minimap.
- Available in English, German, French, Spanish, Italian, Portuguese (Brazil), Russian, Korean, Simplified Chinese and Traditional Chinese.
