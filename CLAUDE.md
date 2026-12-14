# Bee Defense

A bee tower defense game in Godot 4.7 (GDScript). Hives built in trees defend a fixed path, and each hive becomes a honeycomb hex puzzle fed by nearby flowers. The design source of truth is [docs/design-foundation.md](docs/design-foundation.md). Read it before making design changes.

## Current stage

Greybox, build plan steps 1–3 done: one map, three enemies, and waves from data (every 5th wave is a spike, followed by a breather). A headless simulator runs the same rules. Flowers, foraging workers, pollen and the 7-cell honeycomb are in. The center cell's honey sets the attack (red burn, purple slow, green poison). The size of the center's same-color cluster sets the tier: 3 cells gives 1.25x, and 5 cells unlocks the special. Border combos between colors are not built yet. Next is step 4, essence and the nine specials. There is no art yet; everything is drawn with `_draw()`.

## Layout

- `game/`: the Godot project (open `game/project.godot`).
  - `data/*.json`: **every balance number lives here**: `balance.json` (including `honeycomb` and `forage`), `enemies.json`, `map.json` (path, trees, flowers) and `honey.json` (effects per color). Never hard-code a tuning value in a script.
  - `scripts/core/`: pure rules as `RefCounted` scripts with no nodes. `battle.gd` is the whole battle state with commands (`build_hive`, `upgrade`, `sell`, `paint`, `start_wave`) and `step(dt)`, which covers foraging, status effects, movement and stings. `honeycomb.gd` holds hex adjacency and cluster analysis. `wave_builder.gd` turns the budget into spawn lists, and `path_curve.gd` handles path geometry. `bot.gd` is the simulator's buyer and has honey strategies (plain, dominant, red, purple, green, mixed).
  - `scripts/game/main.gd`: renders the battle and maps input to battle commands. No rules here.
  - `tools/simulate.gd`: headless balance simulator. `tools/smoke_test.gd` plays the real scene for 5 waves. `tools/screenshot.gd` saves a mid-wave PNG (needs a window).
- `tools/pixellab/`: PixelLab API client (`pixellab.py`) and the saved OpenAPI spec. Notes are in [docs/pixellab-api.md](docs/pixellab-api.md).
- `art/assets.json`: manifest of sprites to generate.

## Rules

- The game and the simulator must share one rule set: add new mechanics (honey effects, traits, essence specials) to `scripts/core`, then render them in `scripts/game`. Battle steps with a fixed dt of 0.05, so the game and the simulator give identical results.
- Scripts reference each other with `preload` constants, not `class_name`, so `--script` runs work without an editor import.
- Every enemy trait needs at least two counters (see the design doc).
- PixelLab calls cost generations from a limited plan. Dry-run first, and only pass `--go` when the user wants art made.

## Commands

Godot console binary: `C:/Users/antho/Documents/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe` (shortened to `godot` below).

```
godot --path game                                                   # play
godot --headless --path game --script res://tools/simulate.gd -- --sweep=1.10,1.12,1.15
godot --headless --path game --script res://tools/simulate.gd -- --strategy=all
godot --headless --path game --script res://tools/simulate.gd -- --verbose --set=hive.damage=10 --set=honey.purple.slow=0.2
godot --headless --path game --script res://tools/smoke_test.gd    # must print SMOKE OK
python tools/pixellab/pixellab.py balance
python tools/pixellab/pixellab.py manifest art/assets.json         # add --go to generate
```

Run the smoke test and a simulator sweep after any change to `scripts/core` or `data/`.
