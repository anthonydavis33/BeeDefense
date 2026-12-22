# Making maps and mods

## Maps

Open the map editor from the map screen ("Map editor"). Paint tiles, right-click a hex to set what it does, and press Playtest. The check under the tools lists what to fix; the balance report plays the game's bots on your map and shows how far each gets.

To share a map, press **Share code**. The code is copied to the clipboard: paste it anywhere. Whoever gets it pastes it into the code box and presses **Use code**. Codes start with `BEE1-` and hold the whole map, so no server is needed. Records for a map are kept by its contents, so a changed map starts its records over.

Saved maps are in `user://maps` (on Windows, `%APPDATA%\Godot\app_userdata\Bee Defense\maps`). The file format is described at the top of `game/scripts/core/hex_map.gd`.

## Data mods

A data mod is a folder in `user://mods` with a `mod.json`. It changes the game's numbers and data, never its code, so it can't do harm. `game/tools/mods/example` is a small one to copy.

```json
{
  "name": "Big wasps",
  "version": "1.0",
  "game": "0.10",
  "desc": "Wasps are twice as tough.",
  "set": {"balance.rules.max_hives": 6},
  "mult": {"enemies.wasp.health": 2.0}
}
```

- `set` and `mult` take dotted paths into the game's data, like `challenges.json`: the first part is the file (`balance`, `enemies`, `honey`, `castes`...), then the keys inside it.
- A file named like one of the game's data files (`enemies.json`, `traits.json`, `honey.json`, `centers.json`, `specials.json`, `combos.json`, `gods.json`, `castes.json`, `masteries.json`, `gifts.json`, `champions.json`, `weather.json`, `abilities.json`, `colony.json`, `challenges.json`) adds its entries to that file, or replaces an entry with the same key.
- Maps in a `maps/` folder show up as extra map buttons while the mod is on.
- `game` is the version the mod was made for. Another version only warns.

Turn mods on at the bottom of the map screen. A mod with problems can't be turned on; its checkbox tooltip says what's wrong, for example an insect in a wave mix that doesn't exist, a value it changes that isn't there, or a honey color without a job (`job`, `stat`, `per_cell`), a center behavior (`any` in `centers.json`), its three specials, a god and a combo with every other color. Games with mods keep their own records and don't count toward goals.

New insects need `name`, `health`, `speed`, `cost`, `wax`, `lives`, `color` and `radius`. To put one in the waves, replace `balance.waves.mix` with `set`, or give a map its own `waves.mix`. New behavior (a new trait or honey effect) needs code, which mods can't add yet.

To test a mod's balance:

```
godot --headless --path game --script res://tools/simulate.gd -- --strategy=split --mods=user://mods/big_wasps
```
