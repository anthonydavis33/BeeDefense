# Bee Defense

A bee tower defense game in Godot 4.7 (GDScript). Hives built in trees defend a fixed path, and each hive becomes a honeycomb hex puzzle fed by nearby flowers. The design source of truth is [docs/design-foundation.md](docs/design-foundation.md). Read it before making design changes. [docs/attack-and-creature-catalog.md](docs/attack-and-creature-catalog.md) is an undecided ideas list of attack types and creatures to pick from.

## Current stage

Greybox, build plan steps 1–4 done: one map, five enemies (plus two hatchlings), and waves from data (every 5th wave is a spike, followed by a breather). A headless simulator runs the same rules. Flowers, foraging workers, pollen and the 7-cell honeycomb are in. The center cell's honey sets the attack (red burn, purple slow, green poison). The size of the center's same-color cluster sets the tier: 3 cells gives 1.25x, and 5 cells unlocks the tier-3 effect.

Essence (wasps drop Fang; beetles, cicadas and brood mantises Shell; moths Wing; one per kill, none from hatchlings) infuses any same-color cluster of 3+ cells into one of nine specials (`data/specials.json`). Each infusion of an essence costs more than the last (`infuse_cost` × `infuse_cost_growth`^n); escalating costs are how essence is balanced, not random drops. Essence sets the shape: Fang = stronger stings, Shell = pools on the path, Wing = reach and air. Color sets the element. Traits: Armored (armor cuts stings; burn and poison ignore it; Rot strips it), Flying (ignores pools and honey effects; only stings and Wing specials reach it) and Stealth (some wasps from wave 12; hives can't aim at it unless revealed, but area damage still hits it). A Scout sees stealth and reveals it near its tree (`reveal_radius`), and Toxic Pool reveals whatever walks through it (`reveal_seconds`). Enemies with `hatches` in `enemies.json` leave others behind on death: Cicada (1 fast Nymph, from wave 9) and Brood Mantis (8 Mantlings, from wave 13). Hatchlings cost no wave budget, so the parent's `cost` must cover them. Border combos (`data/combos.json`): purple touching red gives Snare (roots ground enemies in a small area), and purple touching green gives Ground (pulls flyers down so pools and honey reach them). More shared edges mean a shorter cooldown. Crowd control barely helps on its own, because hives are limited by stings per second, but it pays off with Shell pools. Trees: map saplings become usable at set waves (`map.json` `saplings`), and players can plant saplings with Shell essence anywhere valid; they grow for `planting.grow_waves` waves. Hive castes (`data/castes.json`) are picked when building: Sting (the default), Bomb (heavy, slow, splashes up to `splash_max` ground enemies, can't hit flyers), Scout (one heavy sting anywhere on the map, slow reload, targets strongest), Mortar (shells an aim point you set with `set_aim`; shells fly `flight_seconds` and hit ground enemies in the blast; defaults to the bend in reach with the most path) and Swarm (many weak stings; armor blocks most of each, so it's a honey amplifier). Honey and essence work on top of every caste; Bomb splash applies honey but not specials. Splash must stay capped, because waves grow by adding enemies and uncapped splash wins forever. Burrowing, Regrowing, other border combos, fusion and Bee Gods are not built yet. Next is step 5, playtesting: the help screen, playtest log and Windows build are ready, and [docs/playtest-guide.md](docs/playtest-guide.md) covers running a session. The help screen deliberately doesn't say which colors combo, because the playtest checks whether people work it out. There is no art yet; everything is drawn with `_draw()`.

Balance target for the 20-wave stage (simulator bot, growth 1.18, budget 60): plain stings fall around wave 15, honey without specials around 18–23, honey with specials around 23–28, and specials plus planting around 30. Castes: plain Bomb about 17, honey plus Bomb about 23, plain Scout about 19, plain Mortar about 19, honey plus Mortar about 24, plain Swarm about 15 (no gain), honey plus Swarm about 23, and everything combined 28–30. Every bot strategy except `plain` builds a Scout when stealth is coming, unless it has two Toxic Pools. Keep this ladder when tuning. The simulator's notes column reports combo triggers, trees planted, specials bought and hidden leaks (stealth enemies that got through unrevealed).

## Layout

- `game/`: the Godot project (open `game/project.godot`).
  - `data/*.json`: **every balance number lives here**: `balance.json` (including `honeycomb` and `forage`), `enemies.json`, `map.json` (path, trees, saplings, flowers), `honey.json` (effects per color), `specials.json` (the nine specials), `combos.json` (border combos), `castes.json` (hive types) and `traits.json`. Balance also holds `planting`. Never hard-code a tuning value in a script.
  - `scripts/core/`: pure rules as `RefCounted` scripts with no nodes. `battle.gd` is the whole battle state with commands (`build_hive`, `upgrade`, `sell`, `paint`, `infuse`, `start_wave`) and `step(dt)`, which covers foraging, auras, pools and clouds, movement and stings. `effects.gd` holds per-enemy status rules (armor, burn, poison, Rot, slow, Hex, and Flying immunity through the `air` flag). `honeycomb.gd` holds hex adjacency and cluster analysis. `wave_builder.gd` turns the budget into spawn lists, and `path_curve.gd` handles path geometry. `bot.gd` is the simulator's buyer. Its strategies are a honey layout (plain, dominant, red, purple, green, mixed, split), optionally followed by `+Fang`, `+Shell`, `+Wing` or `+auto` to infuse, `+plant` to plant saplings, and `+bomb` (every second hive), `+scout` (every third hive, on the worst tree), `+mortar` (every third hive, the 2nd, 5th...) or `+swarm` (every second hive) to build castes, e.g. `split+auto+plant+bomb+scout`.
  - `scripts/game/main.gd`: renders the battle and maps input to battle commands. No rules here. Small enemies are drawn to the sides of the path (`_lane_offset`) so crowds stay readable; in the rules every enemy is on the center line.
  - `tools/simulate.gd`: headless balance simulator. `tools/smoke_test.gd` plays the real scene for 5 waves (`-- --waves=99` for the whole stage). `tools/screenshot.gd` saves a mid-wave PNG (needs a window; `--plant` shows plant mode, `--caste=bomb` selects a hive of that caste, `--stealth` waits for a hidden enemy, `--enemy=mantis` for that type). `tools/stealth_test.gd` checks each stealth counter, and `tools/hatch_test.gd` checks hatching. The window is 1600×800: the map on the left, and the honeycomb panel in its own column on the right.
  - `scripts/game/help_screen.gd` builds the help overlay, mostly from the data files. `scripts/game/playtest_log.gd` writes each player action and wave result as JSON lines (next to the .exe in playtest builds, `user://playtest_logs` from the project). Log new player actions with `_log` in `main.gd`. Tools that drive the scene set `main.tool_run = true` before adding it, which turns off the help screen and the log.
- `tools/playtest/`: `build.py` makes the tester zip in `build/` (git-ignored), and `summary.py` reports on collected logs. The build renames a copy of the Godot program to run the .pck, because the Windows export templates aren't installed. Bump `config/version` in `project.godot` for each build you hand out.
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
godot --headless --path game --script res://tools/stealth_test.gd  # must print STEALTH OK
godot --headless --path game --script res://tools/hatch_test.gd    # must print HATCH OK
godot --headless --path game --script res://tools/ui_test.gd       # clicks through the real scene; must print UI OK
python tools/playtest/build.py                                     # tester zip in build/
python tools/playtest/summary.py path/to/playtest_logs
python tools/pixellab/pixellab.py balance
python tools/pixellab/pixellab.py manifest art/assets.json         # add --go to generate
```

Run the smoke test and a simulator sweep after any change to `scripts/core` or `data/`.
