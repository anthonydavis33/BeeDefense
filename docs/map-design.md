# Maps: hex tiles, dynamic maps, an editor and mods

Status: the build order is done (hex format and hex drawing; any number of trails; events, obstacles, switches and burrows; the Thicket, a map that uses them; the map editor; share codes and data mods; every map converted, and seasons on the Garden). Steam Workshop waits until the game is on Steam. How to make maps and mods is in [modding.md](modding.md). It covers three things that depend on each other:

1. Maps drawn on hex tiles instead of a path of points.
2. Maps that change during a game: several starts, teleports, switchable routes, obstacles you pay to clear, areas that open later.
3. Tools for us, content creators and modders: a text format, an in-game editor with a balance check, share codes and data mods.

## What other tower defense games do

| Idea | Where it shows up | What it does for play |
| --- | --- | --- |
| Several entrances | Kingdom Rush (most maps in the later games), BTD6 Flooded Valley (top and bottom at once) | Splits the player's coverage. The interesting question is where the routes meet. |
| Starts that change during a game | Sanctum 2, a student thesis project | Keeps players adapting instead of building one fixed answer. |
| Pay to remove an obstacle | BTD6 "removables": a set price per map, not scaled by difficulty, and a challenge rule can change or ban it | Turns spare money into space. On Heirophant's Forest, removing a blocked spring floods a lakebed and makes the bloons walk a longer path. |
| Route switches | BTD6 Workshop gizmos change which track is active, plus a conveyor that speeds bloons up 50% | Lets the player route enemies past their best defense. |
| Moving parts | BTD6 Geared (rotating ring carrying towers) and Sanctuary | Spectacle more than strategy, and costly to build. |
| Map changes over time | Kingdom Rush 6 maps change during the stage. Another TD has earthquakes that widen the play area each wave. | Gives the map a story arc across a game. |
| Path that grows | Rogue Tower, Rogue Castle | The route gets longer as the game goes, so placement keeps mattering. |
| Hex tiles that build the path | Hexguardian: killed enemies drop hex tiles that extend routes, improve build spots, or close a loop to stop a portal spawning | Map making becomes part of play. |
| Clickable map events | Kingdom Rush: small things on the map you can click, pre-placed towers, background events | Small, cheap moments of delight. |
| Portals | Portal Sentinels is built around enemy portals and mazes. Kingdom Rush Origins teleports enemies back as a tower power. | Breaks the "one line" reading of the map. |
| Sharing | BTD6 Challenge Editor and Map Editor: test it, then share a 7-letter code through the Content Browser. Infinitode 2 has a map editor. | Gives content creators something to make and post. |

What I take from this:

- **Every change should be visible before it happens.** Sanctum and Kingdom Rush change maps to keep players thinking, not to punish them. We already forecast weather and champions a wave ahead; map events should work the same way.
- **Paying to clear things works best when it buys space, not power.** BTD6 removables open room for towers or lengthen the route. That suits us: a cleared bramble frees a tree or a flower.
- **Moving parts are the least value for the effort.** I'd skip them.
- **Mazing (players blocking the path to make enemies walk farther) is a different genre.** Our hives live in trees beside a fixed path, so I'd keep the path in the map maker's hands and let the player change it only through switches and clearing.

## 1. Hex tile maps

### The grid

- Pointy-top hexes in axial coordinates (q, r), as in the Red Blob Games hex guide. Distance, neighbors and lines are short formulas there.
- One hex is one map unit across, so ranges in the data files keep their meaning. Today's maps are 28 × 13 units, so about 28 × 15 hexes.
- Use the same hex orientation as the honeycomb panel, so the game has one visual language.

### Tiles

| Tile | Meaning |
| --- | --- |
| grass | Empty. Saplings can be planted here. |
| path | Enemies walk along the centers of connected path tiles. |
| nest | Where a lane starts (enemies enter). |
| queen | Where every lane ends. |
| tree | A hive spot. |
| sapling | A tree that becomes usable at a set wave (as now). |
| flower:red ... flower:amber | A flower patch. |
| water | Blocks planting (the Pond's circles become tiles). |
| tunnel | A path tile where nothing reaches enemies (the Garden). |
| rock, bramble, log | Obstacles: block planting, may hide a tree or a flower, and some can be cleared. |
| bridge | A path tile that crosses another path tile, so a route can cross itself. |

### Compiling to what we have

The key design decision: **a hex map compiles into the map data the rules already use.** The loader walks the path tiles from each nest to the queen and turns the hex centers into the point lists that `path_curve.gd` reads. Trees, saplings, flowers and water become today's coordinates.

So the battle rules, the simulator, saving and the bot keep working unchanged. Hexes are the authoring and drawing layer. The first step is converting the Meadow to hex and checking that the simulator's ladder lands within a wave of where it is now.

Where a path forks or crosses, walking the tiles is ambiguous. A map can then list the route explicitly as a sequence of hexes. The editor always writes it, so this only matters for hand-written files.

### Text format

Maps stay single JSON files. The tiles go in as rows of characters, so a modder can draw a map in a text editor and git diffs stay readable. Odd rows are shifted half a hex, as on the screen.

```json
{
  "format": 2,
  "name": "Thicket",
  "author": "you",
  "legend": {".": "grass", "#": "path", "N": "nest", "Q": "queen", "T": "tree",
             "r": "flower:red", "b": "flower:blue", "~": "water", "x": "bramble"},
  "tiles": [
    "N####......T.....",
    " ...#..r..T....b.",
    "....###########..",
    " ..T.....x....#..",
    "......~~......#Q."
  ],
  "saplings": [{"at": [9, 3], "from_wave": 6}],
  "events": [],
  "waves": {"growth": 1.2}
}
```

## 2. Dynamic maps

### One idea underneath: lanes

The Pond already has two lanes, and the rules measure every enemy's `dist` so that a bigger number is always closer to the queen on any lane. That one idea carries almost everything:

| Feature | As lanes |
| --- | --- |
| Several starts | One lane per nest. |
| A route switch | Two lanes from the same nest. The switch picks which lane new enemies use; enemies already walking keep theirs. |
| A teleport | A lane whose points jump from the entry tile to the exit tile. `dist` jumps forward by the length of path skipped, so "bigger is closer" still holds. |
| A cleared shortcut or a blocked one | A lane that opens or closes. |
| A path that grows | A new nest farther back, opening at a set wave. |

The change to `path_curve.gd` is to generalize from "the first lane and an optional second lane" to any number of lanes, each measured backwards from the queen. Today's rule that `path2` must be shorter and end with the same points becomes the general rule that lanes share their tail into the queen. `path.shared()` already exists for comparing two enemies.

### Events

Everything that changes is an event in the map file: a trigger plus actions, run by the rules in `scripts/core`, so the simulator and saved games see the same thing.

```json
"events": [
  {"id": "east_nest", "when": {"wave": 8}, "do": [{"open_lane": "east"}],
   "warn": "Insects will come from the east from wave 8"},
  {"id": "old_log", "when": {"pay": {"wax": 400}}, "at": [12, 6],
   "do": [{"clear": [12, 6]}, {"open_tree": [12, 6]}]},
  {"id": "sluice", "when": {"switch": true}, "at": [18, 4],
   "lanes": ["north", "south"], "cooldown_waves": 1}
]
```

Triggers:

- `wave`: at the start of a wave. These are shown a wave early, like the weather forecast.
- `pay`: the player clicks the tile and pays wax or essence. Each clearing can cost more than the last, like infusions do.
- `switch`: the player flips it between waves, or during a wave with a cooldown.
- `kills`, `boss_killed`: after a goal in this game.
- `random`: picked from the game's seed, like weather and champions, so the forecast and loaded games agree.

Actions: `open_lane`, `close_lane`, `set_lane` (for switches), `clear` (remove an obstacle tile), `open_tree`, `add_flower`, `set_tile` (for example water rising over grass), and `message`.

### The features, with a rule for each

**Several starts (nests).** Each nest has a lane, a wave it opens from, and optionally its own share of the wave. Draw the lanes so they meet: a tree at a junction is worth more than one on a branch, which gives the map a clear point of interest.

**Teleports (burrows).** In a bee game these can be holes: an insect drops into one and comes out of another. Rules:
- Teleports only carry walkers; flyers stay on the path. This gives Flying another meaning.
- A teleport should skip less path than the hives near its exit can cover, so it shifts where the fighting happens rather than deleting the map.
- Inside the hole is a tunnel (nothing reaches them), and pools placed at the exit catch them as they come out.
- The player could pay to plug a burrow (a `pay` event), which closes the shortcut lane.

**Route switches (sluices, gates).** A switch that the player flips is a strong tool, because the player can always send enemies down the longer route. Options for keeping it a choice:
- The two routes pass different trees and flowers, so the "short" one may be where your hives already are.
- Flipping costs a little wax or has a cooldown measured in waves.
- Or the switch flips on a schedule shown in the forecast, and the player just plans for it.

My recommendation is the first option for most maps, with the cooldown as a backstop.

**Obstacles you pay to clear.** Brambles, logs and stones that hide a tree spot, a flower patch, a sapling site or a shortcut. Clearing buys room, not raw power. Prices go up with each clearing, so it is a late use for wax like the colony upgrades. A challenge can change or ban them, as BTD6 does.

**Areas that open later.** A meadow corner overgrown until wave 10, a tree spot behind water until the water drops at wave 15. These generalize today's saplings: the map gets bigger as the game goes on, giving the player new decisions in the late game.

**Changes the player doesn't control.** Water rising over part of the map (Pond), a fallen branch that blocks one route at wave 12 (forcing the other), a nest that opens farther back so the path grows (Rogue Tower's idea). All are announced a wave ahead.

**Seasons (a bee idea of our own).** Flowers bloom and fade by wave: spring flowers early, late bloomers from wave 12. This would push players to repaint honeycombs mid-game. It touches the pollen economy heavily, so I'd try it on one map first rather than make it general.

### What the rules need to keep

- **Visible ahead of time:** every `wave` and `random` event appears in the "Next wave" line one wave before.
- **Saved:** event state (cleared tiles, switch positions, open lanes) goes in `SAVED`, and `_test_save` covers a map with events.
- **The bot:** the simulator bot needs to clear obstacles when it has spare wax, and to set switches toward its strongest hives, or the balance ladder can't measure dynamic maps.
- **Counters:** a feature that only helps enemies (a teleport, a new nest) needs at least two things the player can do about it, as traits do.
- **Caps:** nothing on a map deals damage without the usual caps.

## 3. Tools

### For us and content creators: an in-game editor

A new screen (`scripts/game/map_editor.gd`) with:

- A hex brush for each tile, plus erase, fill and a mirror tool.
- Route tools: click hexes in order to set a lane, drag a nest, link two burrows.
- An events list: add, edit and preview each event, and a slider to view the map at any wave.
- **Check:** the queen is reachable from every nest, every lane ends at the queen, there are enough trees, each honey color has flowers, no tree sits on the path, and teleports don't skip too much.
- **Playtest:** play the map straight from the editor.
- **Balance report:** runs the simulator bot on the map in the background (plain, red, split and split+auto) and shows the wave each one loses on, next to the targets. As far as I've found, no other tower defense editor tells the creator how hard the map is. It would also give us a quick way to tune our own maps.

### Sharing

- Maps save to `user://maps/<name>.json`.
- **Share codes:** the map compressed and encoded as text, to paste anywhere (BTD6 does this with 7-letter codes, but those need a server; ours would be longer and need none).
- Records key on a hash of the map's contents, so changing a map starts its records over.
- Steam Workshop can come later if the game goes on Steam. The file format above works with it unchanged.

### For modders: data mods first

Every balance number already lives in `game/data`, and challenges already change data by path with `set` and `mult`. That's most of a mod system:

- `user://mods/<mod name>/mod.json` holds a name, version, game version, and the same `set` and `mult` as challenges.
- A mod can also add whole files: new maps, enemies, specials and gifts.
- The Colony panel lists mods with a checkbox each. Records and goals are kept apart for modded games.
- A validator gives clear errors (unknown enemy in a wave mix, a trait with no counter, a missing color).

**Script mods (new code) can wait.** Godot can load extra code from `.pck` files, but its own docs warn that a downloaded mod can contain malicious code, and GDScript has no sandbox. Data mods can't do harm, and they cover maps, numbers and new combinations of existing mechanics. New mechanics stay with us for now.

## Build order

1. **Hex format and converter.** Load hex maps by compiling them into today's map data. Convert the Meadow and check that the simulator ladder lands within a wave of now. Draw hex tiles in `main.gd`.
2. **Lanes for any number of routes.** Generalize `path_curve.gd`, then move the Pond's `path2` and the Garden's tunnels onto it.
3. **Events.** Triggers, actions, forecasting, saving and the bot. First: extra nests, paid clearing, switches and burrows.
4. **A new map built to show this off,** with its balance ladder tuned.
5. **The editor,** with the check, playtest and balance report.
6. **Share codes and data mods.**
7. Later: convert the other three maps, try seasons on one map, and add Steam Workshop if the game goes on Steam.

## Step 1 results

The Meadow is now a hex map (`game/data/map.json`), converted with `tools/maps/to_hex.py`. The path's corners snapped to hex centers, so it runs about half a unit lower in places and is 39.4 units long instead of 40. Trees and flowers moved by up to a hex. The converter picks each tree's hex to keep its path coverage and nearest flower colors close to before, and weighs staying in place heavily (moving trees to match coverage exactly changed their flowers and did worse).

Simulator, wave lost on, old Meadow against hex Meadow (seed 1 unless noted):

| Build | Old | Hex | Target |
| --- | --- | --- | --- |
| plain | 15 | 15 | 15 |
| red, amber | 20, 20 | 20, 20 | 20 |
| purple, blue | 18, 19 | 15, 20 | 18–19 |
| split (seeds 1, 2, 3) | 24, 24, 24 | 20, 24, 24 | 20–24 |
| split, no gifts | 20 | 20 | 20 |
| split + auto essence (seeds 1, 2, 3) | 29, 29, 29 | 27, 27, 25 | 28 |
| split + auto + plant | 28 | 29 | 28–30 |
| plain + abilities | 18 | 20 | 17 |
| strongest (split + auto + plant + master1 + colony) | 34 | over 35 (no leaks through 35) | 34–35 |
| castes, colony, masteries, easy, hard | | within a wave of their targets | |

The one clear drop is auto essence, two to four waves. Purple alone is very sensitive to which flowers sit nearest a tree and swung between 15 and 20 across conversions.

Drawing: the hex tiles are drawn on their own layer and only redrawn when the map changes. Sending them every frame cost about a fifth of the frame rate.

## Step 2 results

Maps now list `trails`, each with the wave it opens on, and a hex map makes one trail per nest. `path_curve.gd` measures every trail back from the queen and works out where each pair joins (`joins[a][b]`), so any number of trails can merge in any order. Insects take turns between the open trails. Tunnels can belong to any trail. The Orchard, Pond and Garden files moved to `trails`, and the simulator gives exactly the same output on all four maps as before, wave by wave. A test builds a hex map with three nests opening on waves 0, 3 and 5.

## Step 3 results

A hex map can now change during a game. What a map file can hold (details at the top of `hex_map.gd`):

- **Obstacles:** `x` bramble, `o` rock and `l` log block planting. `under`, keyed `"col,row"`, says what clearing one reveals: grass, a tree (ready to hold a hive) or a flower (nearby trees forage from it at once).
- **Switches:** an `S` lever and gate hexes (`G`). `switches` keyed by the lever's hex gives two lists of gates, and the position picks which list is open. The player clicks the lever. Between waves it's free; during a wave it then rests for `map_events.switch_cooldown` (20) seconds of wave time.
- **Burrows:** two `O` holes, `burrows` keyed by the entry with `to` for the exit, optionally `plugged`. Walkers go underground (a tunnel, so nothing reaches them) and come out at the exit; flyers stay on the path. A burrow must cut a corner: one along a straight stretch saves nothing, and the map check reports it.
- **Events:** `{id, name, when, at, do, warn}`. `when` is `{"wave": n}` or `{"pay": {"wax": n}}` (or essence); paid events need an `at` hex to click. Actions: `clear`, `set_tile` (to grass, water, a tree, a flower or an obstacle), `plug`, `unplug`, `set_switch` and `message`. Paths never change, and trees never go. Each paid event costs `map_events.pay_growth` (1.25) times more than the last; `pay_mult` lets a challenge change prices.

How it works:

- Switches and burrows are toggles (at most six). When the map loads, the compiler works out a route from every nest for every setting of them, once for walkers and once for flyers, and keeps each different route as a trail (`routes[nest][setting]`). An insect picks its trail when it comes out, so flipping a switch never moves insects already walking.
- Two trails from the same nest share their first stretch, up to where they part. `path_curve.gd` now knows this (`parts`), and `dist_on` converts a distance between two trails, so pools, traps, guards, lures and slime reach insects on either trail along a shared stretch. Shared stretches in the middle of two routes (after parting and before joining again) still count as separate; keep one switch per stretch.
- Tree coverage, range dots, mortar aim and the bot use only the trails in use with the toggles as they are.
- Wave events show in the "Next wave" line a wave early (`map_news`). Switch positions, cooldowns, events that happened, the paid count, changed tiles, flowers and revealed trees are saved.
- The bot points each switch at the route its hives cover best, weighted by their damage, and pays for an event that plugs a burrow or reveals a tree or a flower when it costs no more than the cheapest hive level.
- In the game, hover over a lever or an obstacle to see what it is and its price. Click a lever to flip it, and click an obstacle twice to pay.

All four maps give exactly the same simulator output as before. A test map with a switch, a burrow, two obstacles and two wave events covers routing, the shared start, the cooldown, prices, reveals, forecasting, the bot and saving. Not built yet: the `kills`, `boss_killed` and `random` triggers.

## Step 4 results

The Thicket (`game/data/map_thicket.json`) is a map built to show what maps can do now:

- **Two nests.** The west nest is open from the start. The northeast nest opens on wave 8 and its trail always takes the middle route, so trees by the middle route matter more from then on. Bosses always come from the west nest (`boss_nest`).
- **A switch** by the fork, past the first corner. At the start, insects from the west go round the long south loop (38 units, like the Meadow). Flipping it sends them along the short middle route (28 units), where they meet the north insects. The choice is between spreading insects over more path and bringing them all to the trees you've built up.
- **A burrow** cuts the first corner for walkers, and plugging it costs 150 wax. It skips little path, but hides walkers from the corner's trees for about five units.
- **Hidden spots:** a bramble inside the loop hides a tree that covers both routes (300 wax), a log by the fork hides another (250), and a stone in the east hides an amber flower (200).
- **Wave events:** amber flowers bloom by the north trail on wave 10, and the stream floods a green flower in the south on wave 14. Both show in the forecast a wave early.

Tuning notes:

- The first prices (120 to 200 wax) made the bot buy reveals before its first upgrades, which cost weak builds two waves. Higher prices make clearing a mid-game choice.
- The bot ranked trees by coverage of every trail, including the north trail before it opens, so its second hive went on a tree with nothing to sting for seven waves (hard plain lost on wave 2). The bot now ranks trees by the trails insects take next wave (`bot.tree_values`). This leaves the Meadow, Orchard and Garden identical and the Pond's results the same. Looking three waves ahead did worse.
- Moving the north nest's opening from wave 8 to 6 or 10 made things worse: 6 is too early for the bot to cover it, and 10 lands on the first boss.
- Its waves use the default growth (1.18). Growth 1.19 and 1.195 cut red more than split.
- On hard, the Honey Badger took the new north trail on wave 10 and got through with a third of its health, which alone ends a hard game. A map can now name the nest bosses come from (`boss_nest`, a "col,row" key); without it they take turns as before. The Thicket sends them from the west, and a tree by the north nest covers the start of its trail.

Simulator, wave lost on (seed 1 unless noted):

| Build | Thicket | Meadow target |
| --- | --- | --- |
| plain | 13 | 15 |
| red | 20 | 20 |
| split (seeds 1, 2) | 25, 23 | 20–24 |
| split, no gifts | 23 | 20 |
| split + auto essence | 30 | 28 |
| split + auto + plant | 30 | 28–30 |
| split + mortar | 25 | 24 |
| plain + abilities | 20 | 17 |
| easy plain, split | 15, 27 | 17, 25 |
| hard plain, split | 10, 19 | 12, 20 |

Weak builds lose a wave or two to the second nest, which needs hives ready before it opens. Builds that mix colors gain a wave or two: the busiest trees cover more path than on the Meadow (13 units at the loop tree), and almost every tree can forage three colors. A full smoke run wins the stage.

## Step 5 results

The map editor (`scripts/game/map_editor.gd`) opens from the "Map editor" button in the Colony panel, before the first wave. It edits a map file's contents directly, so what it saves is the same format as the built-in maps.

- **Brushes:** one per tile, with Paint (click or drag), Fill (the joined hexes of one tile) and Mirror (the matching hex on the other half). There is only one queen: painting a new one turns the old one into path.
- **Select** (or right-click with any tool) shows what a hex does: the wave a nest opens on and whether bosses come from it, the wave a sapling grows, what an obstacle hides and what clearing it costs, which hole a burrow joins and what plugging it costs, which gates a switch opens in each position, and changes on a wave ("on wave 14 this hex becomes water", with forecast text). Two burrow holes painted one after the other join up by themselves.
- **Show the map at wave n** draws the map as it is on that wave: nests and saplings not open yet are dark, and wave changes are applied.
- **Trails:** the routes the game works out are drawn over the tiles as you edit, with the switches and burrows as they start.
- **Check** (`scripts/core/map_check.gd`) runs after every change. Errors (no queen, a nest that can't reach it, a burrow with one hole, an event on a hex that can't change) stop a playtest. Warnings are advice: fewer than 6 trees, a missing flower color, a route under 25 units, a burrow that skips more than 7 units, a tree that covers under 2.5 units or reaches one color, and trees that touch. The limits are in `balance.json` `editor`.
- **Playtest** plays the map from wave 1. Records and saved games are left alone, and an "Editor" button goes back to it. The editor keeps its work while it's closed, and keys that close other screens don't close it.
- **Balance report** plays plain, red, split and split + auto essence on the map, one after another on a thread, and shows the wave each loses on next to its target on the Meadow. A full run of the four takes about a minute.
- **Save** writes `user://maps/<name>.json`, and **Open** lists saved maps and the built-in hex maps (opened as copies).
- The simulator plays a saved map with `--map-file=`, and `GameData.load_all` takes a map's contents as its fourth argument.

`tools/editor_test.gd` checks that the Meadow and the Thicket come out of the editor exactly as they went in, along with painting, fill, mirror, burrows, gates, prices, wave changes, the preview, saving, opening, the check and the report. The UI test plays a map from the editor and goes back.

Not built yet: map size is fixed by the map you start from (the starter is 28 by 16), there's no undo, and wave events can only change a hex (messages and switch flips in a map file are kept but can't be added in the editor).

## Step 6 results

**Share codes** (`scripts/core/share.gd`): a map file without its notes, deflated and base64'd, as `BEE1-<size>-<data>`. The Thicket is 870 letters. The editor's **Share code** button copies one, and **Use code** opens the map in the code box or on the clipboard. Codes that aren't one, or that are cut short, are refused.

**Records by contents:** an editor map's records are keyed `custom:<hash>`, a hash of the map without its notes, so changing a map starts its records over. Editor maps now keep records and saved games like the built-in maps (the save holds the map).

**Data mods** (`scripts/core/mods.gd`, guide in [modding.md](modding.md)): a folder in `user://mods` with a `mod.json` holding a name, version, game version, description, and `set` and `mult` as challenges have. Files named like the game's data files add or replace entries (`GameData.MOD_FILES`), and maps in `maps/` become map buttons keyed `<mod>/<file>`. `GameData.load_all` takes the mods as its fifth argument: files first, then `set` and `mult`, then the challenge. The Colony panel lists mods with a checkbox each, kept in the settings. Modded games keep records apart (`+mods:<id>@<version>`) and don't count toward goals, and a save that used a mod that's gone isn't offered.

**The mod check** says in words what's wrong: a mod.json that isn't JSON, a file mods can't change, a value a mod changes that isn't there or isn't a number, an insect without the fields the rules read, an insect a wave mix, boss, hatch or drop names that doesn't exist, a trait that doesn't exist, and a honey color without its three specials, a god or a combo with every other color. A mod with any of these can't be turned on. A mod for another version only warns. Traits don't list their counters in the data, so "every trait needs two counters" stays a design rule the check can't see.

The simulator takes `--mods=` (a comma list of mod folders). `tools/mods/example` is a small mod to copy, and `tools/mod_test.gd` writes sample mods, good and broken, and checks loading, merging, a mod's map, the check's messages, the Colony panel, records and saves, and share codes.

Not built yet: script mods (new code), Steam Workshop, and listing saved and shared maps in the map picker (they open from the editor).

## Step 7 results

**All five maps are hex maps.** `tools/maps/to_hex.py` now converts maps with several trails (the Pond's north nest opens on wave 6 through `nests`), and draws crossings and tunnels.

**Crossings and tunnels as tiles.** The Garden's path crosses itself, but a hex trail is the shortest walk over path hexes, which would turn at the crossing and skip the loop. A crossing hex (`+`) is walked straight through, and the hexes around one connect only through it, so the loop stays. In hexes, straight through means in and out on opposite sides, so the converter straightens the second pass (it comes down at 60 degrees instead of 90). Tunnel hexes (`=`) become tunnels on the trail, from the edge of the first one to the edge of the last, drawn as logs. Both are in the editor's tiles.

**Seasons on the Garden,** as ordinary wave events: summer on wave 8 and autumn on 15 each change the colors of five flowers, announced a wave ahead. They change colors rather than add or remove flowers, so the pollen stays the same and every color keeps growing: a season asks for repainting rather than costing honey. The bot replans its honeycomb from the pollen rates before every wave, so it follows them without changes.

Simulator, wave lost on, old map against hex map (seed 1):

| Map | Build | Old | Hex | Target |
| --- | --- | --- | --- | --- |
| Orchard | plain, red, split | 14, 20, 20 | 14, 20, 20 | 14, 20, 20–23 |
| Orchard | split + auto essence | 25 | 25 | 24 |
| Pond | plain, red, split | 14, 17, 22 | 14, 16, 20 | 14, 20, 20 |
| Pond | split + auto essence | 25 | 25 | 25 |
| Garden | plain, red | 15, 20 | 15, 20 | 15, 20 |
| Garden | split (seeds 1, 2), no seasons | 20, 20 | 26, 23 | |
| Garden | split (seeds 1, 2), with seasons | | 27, 25 | 25–27 |
| Garden | split, no gifts | | 22 | |
| Garden | split + auto essence | 25 | 27 | 27 |

The Garden's split gained the most. The old Garden lost split on wave 20 all at once: the Hornet Queen came, 11 insects got through and took all 18 lives. The hex Garden's trees ended up with more purple centers and hold that wave without a leak, so split runs on to 26 before the waves outgrow it. Seasons add a wave or two, because the new colors give hives a second pair to paint. Faster wave growth isn't the fix: at 1.27 split drops to 22, but plain falls to 14, red to 18 and auto essence to 22. The Garden stays at 1.25, and its split target is now 25–27 (with auto essence 27).
On the Pond, one blue flower moved a hex closer to the tree where the trails join and pushed its red out of reach. Moving that blue a hex east brought red back from 15 to 16. Pond red was already three waves under its target before the conversion.

Not built: Steam Workshop (the game isn't on Steam), seasons on other maps, and season tools in the editor beyond its wave changes.

## Questions to settle

1. **Where hives can go:** keep hives on trees only, with saplings as today? Trees are the game's identity, and they let map makers control where players can build.
2. **Old maps:** convert all four maps to hex (my recommendation, one at a time, checking balance each time), or leave them as they are?
3. **Route switches:** controlled by the player with a cooldown, or flipped on a forecast schedule?
4. **Mods:** start with data mods only?

## Sources

- [Bloons Wiki: Removable](https://www.bloonswiki.com/Removable), [Obstacle Demolition](https://www.bloonswiki.com/Obstacle_Demolition), [Flooded Valley](https://www.bloonswiki.com/Flooded_Valley), [Geared](https://www.bloonswiki.com/Geared), [Workshop](https://www.bloonswiki.com/Workshop_(BTD6)), [Challenge Editor](https://www.bloonswiki.com/Challenge_Editor), [Map Editor](https://www.bloonswiki.com/Map_Editor)
- [Kingdom Rush: the wonderful campaign level design](https://www.gamedeveloper.com/design/kingdom-rush---the-wonderful-campaign-level-design), [Kingdom Rush 5 Alliance review](https://gamingtrend.com/reviews/kingdom-rush-5-alliance-td-review-lacking-depth-where-it-matters/), [Kingdom Rush 6 beginner's guide](https://www.pocketgamer.com/kingdom-rush-6-genesis/beginners-guide/)
- [Sanctum 2 level design update](https://www.moddb.com/news/sanctum-2-level-design-update/)
- [Rogue Tower on Steam](https://store.steampowered.com/app/1843760/Rogue_Tower), [Rogue Castle](https://tomparadise.itch.io/rogue-castle)
- [Hexguardian](https://store.epicgames.com/p/hexguardian-2b0cbe), [Portal Sentinels](https://store.steampowered.com/app/3630370/), [Infinitode 2](https://store.steampowered.com/app/937310/)
- [Red Blob Games: Hexagonal Grids](https://www.redblobgames.com/grids/hexagons/)
- [Godot docs: Exporting packs, patches, and mods](https://docs.godotengine.org/en/stable/tutorials/export/exporting_pcks.html)
