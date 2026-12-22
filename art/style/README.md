# Art style (draft, for approval)

Cozy, lush top-down pixel art like the three reference images: rich greens, chunky leaf clusters, soft dark shadows under things, colored (not black) outlines, and a 3/4 top-down view for objects.

- **Palette:** `palette.png`, 36 colors: 16 ground greens and browns taken from the references, plus accents for the five honey colors, bees and wasps, and four stone greys. Pass it as `color_image` so every sprite uses the same colors.
- **Sprites** (`create-image-pixflux`): `outline: selective outline`, `shading: medium shading`, `detail: highly detailed`, `view: high top-down`, `no_background: true`. Descriptions end with "cozy lush top-down pixel art, hand-crafted look". Insects need "seen from directly above, symmetrical" and "plain empty background", or the model adds leaves around them.
- **Ground** (`create-tileset`, standard mode, 32 px tiles): grass as the lower terrain and dirt path as the upper. Standard mode ignores the palette, so the grass was shifted toward the references' green afterwards (hue about 93°, then toned down). The tileset's 16 tiles also give grass-to-dirt edges for later.
- **Sizes:** a hex is 32 art pixels. Trees 64 px, hives, flowers and rocks 32 px, all drawn at 2x. Insects 32 px drawn at 1x, so they read smaller than the things around them.

Test sprites are in `test/`, from `art/style_test.json`. `python tools/art/mock_scene.py` draws them into `test/mock_scene.png`. The run used 16 generations.

## Round 2 (`test2/`, from `art/style_test2.json`)

- **Tree with hive** as one sprite, 64 px: `tree_hive_b` (hive up in the canopy, made from the round 1 tree and hive as `init_image` at strength 300) and `tree_hive_a` (text only; the hive sits at the foot).
- **Insects animate** with `animate-with-text-v3` from their still sprite: the wasp's wings beat over 4 frames, and the beetle's legs step over 8. Sprites face up, and the game turns them toward where they're heading.
- **Ground** is two 16 px Wang tilesets that share one grass tile (`lower_base_tile_id`): grass to dirt path, with a 0.25 grass edge, and grass to clover with tiny flowers for variety. The path tileset's corner labels come out flipped (its "lower" corners show the dirt), so it's loaded flipped.
- `python tools/art/mock_animated.py` draws `test2/mock.gif` (insects moving) and `test2/mock.png`. Round 2 used 7 generations.

## Hive trees (`hives/`)

- **One themed tree per hive type** (`hives/theme/<type>.png`, from `art/hives_theme.json`): the tree and hive are drawn as one 64 px image, and the tree itself shows the type (Bomb a scorched oak, Nurse a blossom tree, Static blue leaves with sparks, Scout a pine, Lance a birch, Martyr a crimson maple...). Lance and Martyr were made with `init_image` from a hive placed in the tree (`tools/art/place_hives.py`) at strength 250, so their hive stays big and in the canopy.
- **Swarm, Burst and Lookout** were redone. Swarm (`try/swarm_81.png`) is a text-only try: a broad tree with small hives hanging around it. Burst is a redraw of a hand-placed hive with bulbs (`init_image`, strength 250), whose canopy was then grown: its own leaves, enlarged, set behind it, and blended with `inpaint-v3` (white mask = the added leaves only, so every original pixel stays). Lookout has a bigger hive under its flag.
- **Finished sprites** (`hives/tree/<type>.png` and `<type>_<color>.png`): `python tools/art/hive_trees.py` takes out the patch of ground each tree was drawn on, so the game's own grass shows under it, and adds a soft dithered shadow. It then makes the honey color versions by touching only the leaves: a light wash of the honey color (stronger in highlights), a rim of the honey's light color on top of each leaf clump, and a few sparks (embers, frost, bubbles, glints). Hives, trunks and flags stay as drawn. `hives/on_grass.png` and `on_grass_colors.png` show them on the game's grass. A hive shows its color version once its center color's cluster reaches 3 cells (the tier where the color counts).
- **Combos are in-game effects, not sprites**: one effect per combo drawn in code over the tree (for example sparks for Crack, roots for Snare, wind lines for Gust), so 10 effects instead of 140 sprites.
- `python tools/art/sheet.py OUT DIR --names=... [--rows=...]` lays sprites out in a labeled grid for review.

## Insects (`insects/`, from `art/insects.json`)

- Every enemy has a still (`<id>.png`, 32 px; bosses 64 px, the bullfrog 64x96) facing up, and animation frames made from it with `animate-with-text-v3`: `<id>_move_<n>.png`, or jumps (`hopper_jump`, `bullfrog_up` then `bullfrog_down`). Replaced versions are in `insects/old/`, unused tries in `insects/try/`.
- **How each one moves** is in `game/art/insects_motion.json`, drawn by `game/scripts/game/insects.gd` in the game and `tools/art/motion.py` in the mocks: the frog and grasshopper sit and hop, worms inch, the slug glides, the centipede winds, mantises rock, spiders and nymphs dash and stop, walkers step in time with the ground they cover, flyers hover over a shadow. It's looks only: the rules keep every enemy at its own `dist`, and the drawing stays around it. Ground movement runs on distance, so slows and freezes work by themselves.
- The rules' big leaps (`leaps` in `enemies.json`) move an enemy at once. The game plays a higher jump from the old spot to the new one.
- Everything with wings spread hovers. The ones the rules call Flying (moth, mosquito, dragonfly, Hornet Queen) are higher up than the wasp, raider and gnat, which pools and honey do reach.
- `direction: north` is what gets most insects drawn facing up; "seen from directly above, symmetrical" alone isn't enough. The rest were redone with a facing-up cousin as `init_image` (strength 130-210).
- For a big change of pose (the frog's leap), draw the end pose roughly, redraw it with pixflux at strength 200, and animate between the two with `last_frame`. Leave room on the canvas: limbs can't stretch past its edge.
- The half worm and worm bit are pieces cut from the flatworm. Worms use only their still, bent by code.
- Hedgehog and badger are side views facing left (the model won't draw them from above). They're mirrored to face left or right instead of turned.
- `python tools/art/pack_insects.py` packs the sprites into `game/art/`. Run it after changing one.
- `python tools/art/mock_insects.py` writes `insects/lanes.gif` (each one in its own lane at 2x), `mock.gif` (all on a winding path at game size) and `moves_sheet.png` (every frame).

## In the game (`game/art/world.png`, `ground.png`)

- `python tools/art/pack_world.py` packs the hive trees, bare tree, flowers, rock, the map sprites in `map/done/` and ground squares. All are drawn at 1x, like the insects.
- The four other flower colors are the red one with its petals recolored, and the sapling is a clump of the tree's leaves on a stem.
- The ground is a shader (`game/scripts/game/world.gd`) that uses the approved grass, clover and dirt squares. It replaces the path tileset's edge tiles, whose lime grass left a square band, with an edge in the same colors that follows the trail at any angle. Clover is blended 75% over the grass. Water has no art of its own; its colors are in the shader.
- Combo effects are in `game/scripts/game/combo_art.gd`.
- Map sprites (`map/`, from `art/map.json`): Captain with wing beats, guard bee, queen's hive, bramble, log, lever, burrow, gate, caltrops. `python tools/art/map_sprites.py` finishes them into `map/done/`, and `map_sheet.py` lays them out for review. The open gate is the closed one's posts, and the plugged burrow has the rock in it. All are in the game.
- `ui/` has the approved mockups for the controls: dark wood, cream text, gold for the main action.
- Attack effects, puddles, the god crown and the Garden's hollow logs are drawn by `python tools/art/make_effects.py` into `effects/` (no PixelLab). Most are grey, and the game tints them with the honey color. `effects_sheet.png` shows them all.
