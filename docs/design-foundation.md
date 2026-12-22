# Bee tower defense: design foundation

Dec 13, 2026 · @Anthony

## Start here

Build a data-driven greybox first, with one map, three honey colors and three enemies.

- Keep every number in data files, so the game and a simulator share them.
- Use a 1.12 wave growth rate and tune from playtests.
- Give every enemy trait at least two counters.
- Show range, travel time, combo effects and the next wave.
- Add one new currency, wax, for building, so pollen and essence keep distinct jobs.

## Concept

Hives built in trees defend a fixed path, and every hive is a honeycomb puzzle fed by the flowers around it.

| Element | Current design |
| --- | --- |
| Towers | Hives placed on trees; the base hive stings for damage over time |
| Flowers | Each hive forages from up to three; foraging sets upgrade speed, not attack |
| Hexes | 7 cells at start, 19 later; center sets the attack |
| Layout | Same-color clusters add power; borders between colors create combos |
| Essence | Wasps drop Fang, beetles Shell, moths Wing; spent to turn a cluster into a special |
| Late game | Touching upgraded clusters fuse; three upgraded clusters crown a Bee God |
| Enemies | Molting layers, stackable traits, a growing wave budget |

## Design findings

Published advice points to readable information, several counters per threat, and difficulty that rises in spikes with breathers.

| Finding | What it means for this game |
| --- | --- |
| Players need full stats, status icons and wave previews ([Defender's Quest](https://www.fortressofdoors.com/optimizing-tower-defense-for-focus-and-thinking-defenders-quest/)) | Show range, flower travel time, each combo's numbers and the next wave |
| Pausing with commands, plus speed controls, keeps the game about thinking (same source) | Allow hive inspection while paused; add 2–3x speed |
| Enemies with only one counter become memorized answers (same source) | Give every trait at least two answers; see below |
| Range is often overpowered (same source) | Price Wing abilities carefully; let bends and trees supply coverage |
| Spikes followed by breathers beat a steady ramp ([tower defense design guide](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/blob/main/skills/genres/tower-defense/SKILL.md)) | Every 5th wave is hard, the next one easier |
| Telegraph new enemy types a wave early (same guide) | Preview Armored, Flying and others before they appear |
| Default targeting should be the enemy furthest along (same guide) | Offer first, last, strongest and closest per hive |
| Kingdom Rush's makers wanted players to feel busy, not just watching ([interview](https://www.kodeco.com/30636/top-developer-interviews-ironhide-game-studio)) | Triggered hive abilities fill the quiet during waves |

**Proposed trait counters**, replacing the single answers discussed earlier:

| Trait | Counters |
| --- | --- |
| Armored | Rot (strips armor), burn (ignores armor) |
| Flying | Direct stings, Fog slow, Wildfire |
| Stealth | Scout (sees and reveals), Toxic Pool (reveals), Bomb and Mortar splash |
| Regrowing | Burn, poison, high burst |
| Burrowing | Scout, any pool on the path, Scent combo |
| Resistant to one color | Either of the other two colors, plain stings |

## Reference numbers

Bloons TD 6 gets its late-game pressure by raising enemy health and speed while cutting income.

| Bloons TD 6 value | Figure | Source |
| --- | --- | --- |
| Medium start | $650, 150 lives, rounds 1–60 | [Bloons wiki](https://bloons.fandom.com/wiki/Bloons_TD_6) |
| Basic tower (Dart Monkey) | $200 | same |
| Sell refund | 70% | [Selling](https://bloons.fandom.com/wiki/Selling) |
| Blimp health, rounds 81–100 | +2% of base per round | [round data](https://topper64.co.uk/nk/btd6/rounds/) |
| Blimp health, rounds 101–124 | +5% of base per round | same |
| Blimp health, rounds 125–150 | +15% of base per round | same |
| Cash per pop, rounds 51–60 / 61–85 / 86–100 | 50% / 20% / 10% | same |

For wave-based games in general, the [design guide](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/blob/main/skills/genres/tower-defense/SKILL.md) suggests:

- Enemy health growth of about 1.12–1.18x per wave.
- Pressure (damage needed ÷ damage owned) of 0.5–0.7 on wave 1 and 0.6–0.95 later. Above 1.0 is a wall.
- A sell refund of 50–80%.

## Prototype starting data

Start with a wave budget of 20 × 1.12^(wave − 1); in a rough simulation the first leak came at wave 31.

*Greybox update: with traits and specials in, the stage uses 60 × 1.18^(wave − 1) so that plain stings fall around wave 15 and honey with specials reaches wave 24–29.*

Three currencies keep jobs separate. **Wax** (new proposal) buys hives and levels, **pollen** sets color, and **essence** buys specials.

| Setting | Starting value |
| --- | --- |
| Path length | 40 units |
| Trees | 8; a hive covers 6 units of path, 9 on a bend |
| Lives | 20 |
| Starting wax | 250 |
| Hive cost / sell refund | 100 wax / 70% |
| Base sting | 10 damage, 1 sting per second, one target (was 8; with discrete stings, 8 needs 3 hits per wasp and wave 1 leaked) |
| Hive levels | 4; each gives 1.5x sting rate (was 1.5x damage: late waves are limited by stings per second, so extra damage was overkill) and costs 80, 160, 240, 320 wax |
| Wave bonus | 20 + 5 × wave wax |
| Spawning | 1 per second, compressed so a wave spawns within 30 seconds |

| Enemy | Health | Speed (units/s) | Budget cost | Wax | Lives lost | Essence | Joins at wave |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Wasp | 20 | 1.5 | 2 | 4 | 1 | Fang | 1 |
| Beetle | 80 | 0.9 | 6 | 12 | 3 | Shell | 4 |
| Moth | 30 | 2.2 | 3 | 6 | 1 | Wing | 7 |

Budget shares are 100% wasps for waves 1–3, then 60/40 wasps to beetles. From wave 7 the split is 45/35/20 with moths.

| Growth per wave | First leak in simulation |
| --- | --- |
| 1.10 | Wave 37 |
| 1.12 | Wave 31 |
| 1.15 | Wave 26 |

The simulation is simple: a straight path, stings only, and a bot that buys hives (2, plus 1 more allowed every 3 waves) then the cheapest level. It ignores honey effects, traits, bosses and spikes, so treat the results as a starting point.

## Honey: every cell has a job

This replaced the first version, where only the center cell mattered and the colors were burn, slow, poison, freeze and a sticky coat. Playtest feedback was that those felt bland and too alike.

| Color | Job | Each cell adds | Flower |
| --- | --- | --- | --- |
| Red | Power | 8% damage | Poppy |
| Amber | Speed | 6% attack speed | Sunflower |
| Green | Venom | 0.6 damage a second per stack, up to 5 stacks | Flytrap |
| Purple | Reach | 4% range (and wider help and reveal circles) | Foxglove |
| Blue | Cold | 5% slow | Star lily |

The first 5 cells of a color count in full and the rest 40%, so mixing pays. Venom and cold don't reach flyers. Numbers are in `honey.json`.

**The center cell changes how the hive behaves.** Joining more of the center's color to it (3 cells, then 5) makes the trick stronger. Four hives have their own set for this trial, and the other ten share a simpler one (`any` in `centers.json`: more damage, faster, stronger venom, farther, freezing).

| Center | Sting | Bomb | Scout | Nurse |
| --- | --- | --- | --- | --- |
| Red | Haymaker: every 4th sting is huge | Big one: a wider, harder blast | First blood: extra damage to unhurt insects | Helped hives sting harder |
| Amber | Flurry: bursts of three | Bomblets: scatters small bombs | Quick kill: reloads sooner after a kill | Helped hives attack even faster |
| Green | Blister: venom builds up, then pops | Puddle: leaves a toxic patch | Plague: strong venom that spreads on death | Helped hives add venom |
| Purple | Skewer: goes on to a second insect | Skipper: bounces and bursts again | Long shot: goes through a line | Helped hives reach farther |
| Blue | Frostbite: freezes after a few stings | Ice patch: a slowing patch | Pin: holds an insect in place | Helped hives slow insects |

**Recipes:** two colors that touch make one of ten named honeys (the border combos). The field guide's recipe book starts blank and fills in as the player makes them.

**Reading a hive on the map:** the center's color tints the leaves and blooms in the crown, the second color runs down the hive and trails behind its shots, and the third flowers at the roots. One large and two small hexagons beside the level show the same, each with its job's symbol, so color isn't the only clue.

**Crafting feedback:** honey pours into the cell, each color has its own note, and a new center fires a test shot between waves.

**Worker bees** fly out empty and come back carrying pollen in the flower's color. Picking a hive fades the other hives' bees, which shows whose they are without color-coding them.

## Specials (greybox)

Essence sets the shape and the honey color sets the element. Spend essence on any same-color cluster of 3+ cells. A 7-cell hive can hold two specials. Numbers live in `game/data/specials.json`.

| | Fang (strike) | Shell (ground) | Wing (air and reach) |
| --- | --- | --- | --- |
| Red | Inferno: strong burn, ignores armor | Ember Pool: burning patch on the path | Wildfire: burn jumps to 2 nearby enemies, hits flyers |
| Purple | Hex: stung enemies take +25% damage | Mire: slowing pool on the path | Fog: slows everything in range, hits flyers |
| Green | Rot: poison up to 10 stacks, each stack strips 1 armor | Toxic Pool: poison patch on the path | Spores: poison cloud drifts back up the path, hits flyers |

**Border combos (greybox):** purple touching red gives Snare (roots ground enemies near the stung one for 1.2 s), and purple touching green gives Ground (pulls nearby flyers down for 3 s, so pools and honey reach them). More shared edges mean a shorter cooldown (6 s ÷ edges, up to 3). On their own they add about one wave, because hives are already busy every second. With Shell pools they add about eight waves (25 to 33 in the simulator), because snared enemies sit in the pools.

**Infusion costs:** essence keeps dropping on every kill, and each infusion of an essence costs more than the last: Fang 40, Shell 20 and Wing 30, each ×1.6 per infusion. The bot buys about 13–19 specials across a 20-wave stage.

**Trees that grow:** three map saplings become usable at waves 6, 10 and 14. Players can also plant a sapling with Shell essence (30, ×1.5 per tree) on open grass at least 0.9 units from the path; it can hold a hive 3 waves later. Planting competes with Shell specials for the same essence.

Traits so far: Armored (counters: Rot, Inferno, any burn or poison), Flying (counters: plain stings, Fog, Wildfire, Spores) and Stealth (below). Effects that cover the whole path win forever, because waves grow by adding enemies rather than health, so pools and clouds are kept short and local.

## Late game and the second batch (greybox)

All numbers are in `game/data`. Built before the first playtest results, so expect changes.

**Full honeycomb:** a hive at level 4 grows from 7 cells to 19.

**Fusion:** specials whose clusters touch fuse. Each gets 25% stronger per special it touches (up to two) and also reaches flyers.

**Bee Gods:** three fused specials crown a hive as the god of its center color. There is one of each at a time. Every 8 seconds a god acts on the few enemies nearest the queen, anywhere on the map, even flying or hidden.

| Center | Bee God | Power |
| --- | --- | --- |
| Red | Ember Queen | Scorches 8 enemies |
| Purple | Dusk Matron | Slows 10 enemies and makes them take 40% more damage |
| Green | Blight Mother | Rots 10 enemies and strips their armor |
| Blue | Winter Queen | Freezes 8 enemies |

**Frost honey (blue flowers):** a blue center freezes an enemy after a few stings; it then can't be chilled for 2.5 s. Specials: Shatter (Fang; hits frozen enemies for double), Frost Pool (Shell) and Blizzard (Wing; chills everything in range).

**New border combos:** Blast (red and green: area damage), Gust (blue and purple: pushes enemies back), Crack (blue and red: breaks armor and shields) and Scent (blue and green: reveals hidden and burrowed enemies).

**New creatures and traits,** about one per wave:

| From wave | What | Counters |
| --- | --- | --- |
| 8 | Herder Ant: heals insects near it | Scout, burst damage, splash |
| 10 | **Boss: Honey Badger** (1,200 health, armored, resists slows and holds) | Burn, poison, Rot, Crack, Hex |
| 11 | Grasshopper: leaps 2.5 units every 4 s | Any slow or hold, even coverage |
| 12 | Shellback: a shield that grows back after 2 s without damage | Damage over time, fast stings, Crack |
| 14 | Hornet Raider: stops a nearby hive for 3 s; the hive then can't be stopped for 6 s | Kill it at range, Snare, spreading hives out |
| 15 | Mole Cricket: burrows (Burrowing) | Any pool, Scout, Scent |
| 16 | Dragonfly: flies and drops Raider Ants | Anti-air early, splash for the ants |
| 17 | Some beetles Regrow | Burn, poison, burst |
| 18 | Some cicadas are Fireproof | Other colors, plain stings |
| 19 | Some wasps are Toxin-proof | Other colors, plain stings |
| 20 | **Boss: Hornet Queen** (1,800 health, flies, drops Hornet Raiders) | Stings, Wing or fused specials, Ground |

**Player abilities:** free, with cooldowns that only run during waves. Each comes from a kind of hive once one is at level 2, and goes when the last one is sold: Burst gives Caltrops, Fanning Smoke, Swarm Swarm Strike, Nurse Guard Bees and Waxworks Lure. Caltrops hit the next 12 ground enemies to cross them, Smoke turns up to 15 enemies around for 2.5 s, and Swarm Strike deals 60 damage to up to 12 enemies.

**Colony upgrades:** the late-game use for wax. Every level costs more than the last. In the simulator they take a plain honey build from wave 20 to 25, and the strongest build from 30 to 34.

| Upgrade | Per level | Levels | First price |
| --- | --- | --- | --- |
| Bigger brood | Every hive attacks 6% faster | 5 | 400 |
| Sharper stings | 10% more sting damage | 5 | 300 |
| Strong foragers | 25% more pollen per trip | 4 | 200 |
| Swarm drills | Abilities recharge 10% sooner | 4 | 250 |
| Royal jelly | 2 more lives | No limit | 300 |

**Two more hive types:**

| Hive | What it does | Best against |
| --- | --- | --- |
| Static | Its charge jumps to up to 4 more insects, 25% weaker each time | Tight groups |
| Focus | Stays on one insect; each sting in a row hurts more, up to 5 times as much | Bosses and tanks |

**Guard Bees (fourth ability, key R, from a Nurse):** they block the path until they tire. Each insect they hold tires them by the lives it would cost, so a crowd or a boss gets through quickly. Flyers pass over.

**The Bumblebee Captain:** one big bee the player sends around the map (right-click, or F and a click). It stings nearby insects and levels up from kills around it, up to level 9. It gives players something to do during a wave: plug a leak, chase a Grasshopper, or sit where it earns the most experience.

**Royal gifts:** after every fifth wave the queen offers three gifts and the player picks one for the rest of the game. There are 15, such as faster attacks, cheaper infusions, hotter red honey or extra lives. Offers differ every game, so a good pick depends on the build. Each gift comes only once.

**Difficulty:**

| Level | Waves | Lives |
| --- | --- | --- |
| Easy | 75% | 30 |
| Medium | 100% | 20 |
| Hard | 100% at first, growing 2% faster each wave; insects 2% tougher each wave after 15; hives cost 10% more | 10 |

**Endless mode:** after winning, players can keep going for as long as their hives hold. The game remembers the best wave on each map.

**Orchard creatures:** these take the place of the Meadow's Herder Ants, Cicadas, Grasshoppers and Hornet Raiders, so the second map teaches new answers.

| Creature | What it does | Counters |
| --- | --- | --- |
| Gnat | Tiny and weak, comes in clouds | Swarm, Static, pools |
| Slug | Its slime speeds up insects just behind it by 50% | Burn dries the slime; kill it early |
| Rhino Beetle | Charges at triple speed every few seconds | Any slow or hold; even coverage |
| Bombardier | Explodes when killed, stopping hives within 2.5 units for 3 seconds | Freeze it first; kill it from far away (Scout, Mortar) |

**Pond creatures:** these replace the Meadow's Moths, Cicadas, Grasshoppers and Hornet Raiders. Herder Ants come later than they do in the Meadow.

| Creature | What it does | Counters |
| --- | --- | --- |
| Mosquito | Flies. Drains worker bees it passes: the pollen they carry is lost and it heals | Wing specials, the Ground combo; any sting before it reaches the flowers |
| Flatworm | Splits in two when killed, and each half splits again | Splash, pools, Static |
| Spider | Webs a hive, halving its attack speed for 5 seconds. The hive is then safe for 4 | Red honey in the center tears webs off; kill it from far away |
| Bullfrog (boss, wave 10) | Leaps 3 units ahead every 5 seconds, in place of the Honey Badger | Any slow or hold stops the leaps |

**Garden creatures:** Centipedes, Jewel Beetles and Bull Ants replace the Meadow's Herder Ants, Cicadas, Grasshoppers and Hornet Raiders.

| Creature | What it does | Counters |
| --- | --- | --- |
| Centipede | Runs faster the more it's hurt, up to 2.2 times as fast | Any slow or hold; one big burst of damage |
| Jewel Beetle | Shrugs off the last honey color that touched it until a different color does | Two or more colors; plain stings |
| Bull Ant | While it's being hurt, insects near it run 50% faster | Snare or freeze it; kill it quickly |
| Hedgehog (boss, wave 10) | Curls up for 3 seconds at a time, when stings do a tenth of their damage. It doesn't move while curled | Burn, poison, pools, abilities |

**Records:** the profile also keeps totals over all games: games played and won, waves, champions, hives built by type, honey cells by color, specials, trees, Bee Gods and damage by hive type. Modded games don't count. They're meant to feed the skill tree and unlocking champions later.

**Challenges:** optional rule twists, picked on the map screen. Each one won on a map and difficulty earns a star there.

| Challenge | Rule |
| --- | --- |
| Small colony | You can only have 4 hives. |
| Old ways | Only Sting, Scout and Bomb hives, and waves grow faster. |
| On their own | No Captain, no abilities and no royal gifts, and waves grow faster. |
| Lean flowers | Workers bring a quarter of the usual pollen, and waves grow faster. |
| Stormy season | Weather on every wave, and waves grow faster. |
| Giants | Insects have twice the health, but there are 20% fewer. Bosses stay the same. |
| Parade of champions | A champion on every wave from wave 3, bosses' waves too, with 3 times the health. Waves grow faster. |
| Moonless night | From wave 6, one insect in three is hidden, whatever kind it is. Waves grow faster. |
| Iron season | From wave 8, every beetle is an Ironclad, and half the wasps are too. |
| Clouds | Insects have half the health, but there are twice as many. Bosses stay the same. |

In the simulator, a two-color build with essence falls on about wave 23–25 in these, against 29 without, and most of the strongest builds still win.

**Amber honey (sunflowers):** the Speed color. Its specials still use a sticky coat: the insect is slower and stings hurt it more. About half of each map's trees can gather it.

| Amber with | Name | What it does |
| --- | --- | --- |
| Fang | Encase | Every 6 seconds a sting traps an insect for 1.5 seconds, and it takes 50% more damage meanwhile |
| Shell | Resin Pool | Leaves a sticky pool on the path |
| Wing | Sap Mist | Everything in range is sticky, flyers too |
| Three fused specials | Amber Matriarch | Bee God: pulls down, traps and weakens the 8 insects nearest the queen |
| Red border | Flare | Sets the stung insect and up to 4 near it on fire |
| Blue border | Glaze | Freezes the stung insect and up to 3 near it at once |
| Green border | Harvest | The stung insect drops 3 more wax if it dies within 5 seconds |
| Purple border | Hush | Insects near the stung one can't use their powers for 4 seconds |

Alone it holds as long as red (wave 20). In a two-color build it adds a wave at most.

**Help for new players:** first-game tips appear one at a time at the bottom right, and go away once the player has done what they say, or after 40 seconds. They never say which colors react. Clicking an insect shows its health, powers and what is affecting it. Auto (N) starts each next wave after 4 seconds.

**Champions:** from wave 6, about half of the waves bring one champion: an ordinary insect of that wave with much more health, a gold ring and one extra power. Every fifth wave is left alone. The preview names it one wave early. It costs 4 more lives than usual if it gets through, and stopping it pays 50 wax and 10 essence on top of its own.

| Champion | Power and counters |
| --- | --- |
| Swift | Runs 50% faster; slow or hold it |
| Ironclad | Heavy armor; burn, poison, Crack and Rot get past it |
| Mending | Heals over time; burn or poison stops it |
| Stubborn | Shrugs off most slows and holds; hit it hard |
| Rallying | Insects near it run 25% faster unless it's held; kill it early or snare it |
| Brooding | Bursts into 6 Mantlings when it dies; splash and pools clean up |

**Martyr and Lookout hives:**

| Hive | What it does | Best against |
| --- | --- | --- |
| Martyr | Stings very hard, but each sting costs 1 pollen. With none left it stings at a third of the strength | Tanks and champions, with flowers close by |
| Lookout | Hives within 5.5 units reach 20% farther. Its own sting is weak, and Lookouts don't stack | Trees set back from the path |

Their masteries: Martyr picks between Deep stores (20% more damage for half the pollen) and Last stand (each sting also hits up to 3 ground insects nearby for 35%). Lookout picks between High perch (35% more reach instead of 20%) and Spotters (nearby hives also do 20% more damage).

**Field guide and goals:** the Guide button (G) lists every insect the player has stopped, over all games, and 18 goals. Insects not met yet show as ??? with the maps they live on. Goals give a star and nothing else, so they can't change the balance.

**Damage tracking:** selecting a hive shows how much damage it has done and its share of the total. When a game ends, a summary lists who did the damage and what got through.

**Save and resume:** the game saves at the start of each wave, and between waves when it closes. The opening menu then offers Continue. A loss deletes the save, and so does starting a wave in a new game. Saves from another version are ignored, because the numbers may have changed.

**Sound:** placeholder effects made in code, with no audio files. Each has a minimum gap so a crowded wave doesn't become a roar.

**Hive masteries:** at level 3 a hive can pick one of two masteries for 200 wax. The choice is for good, so two hives of the same type can end up doing different jobs. A gold star marks a hive that has one.

| Hive | First | Second |
| --- | --- | --- |
| Sting | **Twin stingers:** each sting also hits a second insect nearby for 60% | **Long flight:** 25% more reach and 30% more damage |
| Bomb | **Big wax:** a wider burst that hits 3 more insects | **Concussive wax:** every 3 seconds a bomb also stops the insects it hits for 0.8 seconds |
| Scout | **Coup sting:** finishes off insects left under 20% health, except bosses | **Watchtower:** reveals hidden insects 50% farther out and reloads 25% faster |
| Mortar | **Wide shells:** a 25% wider blast that hits 2 more insects | **Short fuse:** shells land twice as fast and reload 20% faster |
| Swarm | **Needle stings:** stings ignore armor | **Frenzy:** attacks 25% faster |
| Burst | **Long spines:** reaches 20% farther | **More spines:** stings up to 8 insects at once |
| Lance | **Clean through:** passes through 2 more insects | **Heavy lance:** 30% more damage |
| Static | **Long arcs:** jumps to 2 more insects, 20% farther apart | **Strong arcs:** barely weakens as it jumps |
| Focus | **Deep focus:** builds up to 7 times the damage | **Quick study:** keeps half its build-up when it changes target |
| Nurse | **Royal care:** nearby hives attack 55% faster instead of 40% | **Pollen kitchen:** workers of nearby hives bring 50% more pollen |
| Fanning | **Gale:** every 3 seconds a gust also pushes the insects it hits back | **Broad wings:** a wider cone that hits 3 more insects |
| Waxworks | **Fine wax:** 40% more wax each wave | **Royal pantry:** also gives 1 life each wave, up to 10 in a game |

In the simulator, masteries take a two-color honey build from wave 20 to about 25. The strongest builds gain one wave at most (35 with everything).

**Weather:** from wave 3, a little under half of the waves bring weather that lasts for that wave. The forecast shows it one wave ahead. Each kind helps and hurts, so it changes plans more than it changes difficulty. Every fifth wave stays clear, because spikes and bosses are hard enough to plan for.

| Weather | Effect |
| --- | --- |
| Rain | Insects are 10% slower, but workers bring 40% less pollen and red cells add 30% less power |
| Heatwave | Red cells add 40% more power and venom is 20% stronger, but insects are 8% faster |
| Strong wind | Flyers are 30% slower, but workers bring 25% less pollen |
| Cold snap | Insects are 8% slower and slows and freezes last 40% longer, but hives attack 10% slower |
| Fog | Insects are 12% slower, but hives reach 12% less far |
| Full bloom | Workers bring 50% more pollen, but insects are 5% faster |

**Two more hive types (Fanning and Waxworks):**

| Hive | What it does | Best against |
| --- | --- | --- |
| Fanning | Hits up to 6 insects in a short cone and blows flyers down for 1.2 seconds | Flyers, because honey and pools then reach them |
| Waxworks | Makes 25 wax a wave, plus 12 per level. Its own sting is weak, and you can have 2 | Nothing: it trades an early hive for wax later |

**Lure (fifth ability, key D, from a Waxworks):** pulls up to 15 walking insects to one spot and holds them there for 4 seconds, bunched up for bombs and pools. Bosses and flyers ignore it.

**Maps:** players pick one on the map screen.

| Map | Path | What's different |
| --- | --- | --- |
| Meadow | 40 units, one S-bend | The original. 30 waves with named threats to prepare for, described in [threat-plan.md](threat-plan.md); the other maps have 20 waves |
| Orchard | 56 units, spiraling inward | Middle trees cover two or three stretches of path, but most flowers grow around the outside. It has its own creatures, and its waves grow 23% each instead of 18% |
| Pond | Two trails of 47–48 units that join after about 19 | The second trail opens on wave 6 and takes half of each wave. Trees near the joining point cover both. Nothing can be planted on water. It has its own creatures, and its waves grow 21% each |
| Garden | 62 units that cross over themselves | Trees by the crossing cover it twice. Two tunnels hide insects completely: no hive, pool or ability reaches them inside. It has its own creatures, and its waves grow 25% each |

**What tuning showed:** fused pools never lost until each pool was capped at 15 enemies per tick, the same lesson as Bomb splash. Hornet Raiders needed a cap too, because a crowd of them could keep one hive stopped forever.

## Build plan and open questions

**Stealth (greybox):** hives can't aim at a stealth enemy until it is revealed. 5% of wasps have it from wave 12, and 10% from wave 16.

- **Scout** can sting hidden enemies anywhere, and reveals those within 3.5 units of its tree to every hive.
- **Toxic Pool** reveals anything walking through it, for 2 more seconds after it leaves. One pool is up only 3 seconds in 5, so relying on pools takes two or more.
- **Area damage** (Bomb bursts, Mortar shells, other pools) hits hidden enemies without revealing them. A Mortar won't fire at hidden enemies alone.

It is a "bring an answer" check. In the simulator, honey plus auto essence fell at wave 17 when the bot leaned on one Toxic Pool, and 29 when it added a Scout (measured before the hatching creatures). Builds that answer it stay within about two waves of their results without stealth.

**Hatching creatures (greybox):** some enemies leave others behind when they die.

| Creature | From wave | Health | Speed | Lives | On death |
| --- | --- | --- | --- | --- | --- |
| Cicada | 9 | 70 | 0.8 | 2 | Sheds its shell into 1 Nymph (25 health, speed 2.6) |
| Brood Mantis | 13 | 140 | 0.7 | 5 | Bursts into 8 Mantlings (10 health, speed 1.9) |

Hatchlings appear where the parent died, start with no traits or status effects, and drop a little wax but no essence. Counters for the Cicada: slows and Snare on the fast Nymph, and killing the shell early so several hives still get a shot. Counters for the Brood Mantis: Bomb and Mortar splash, pools, and killing it far from the queen. The extra bodies outgrew the Mortar's old cap of 5 enemies per shell, so it is now 7.

Candidate attack types and creatures for later steps are collected in [attack-and-creature-catalog.md](attack-and-creature-catalog.md). Decided: a hive's delivery (sting, bomb, sniper, mortar, swarm and so on) is a caste picked when it is built; the honeycomb still sets the element.

**Hive castes (greybox):** Sting, Bomb, Scout, Mortar and Swarm are built.

| Caste | Cost | Range | Hit | Rate | Notes |
| --- | --- | --- | --- | --- | --- |
| Sting | 100 | 3.5 | 10 | 1/s | One target; hits flyers |
| Bomb | 130 | 3.0 | 20 | 0.5/s | Splash: 20% damage plus honey to up to 4 more ground enemies within 0.8 units; can't hit flyers |
| Scout | 150 | whole map | 30 | 0.33/s | Targets strongest; sees stealth, and reveals it within 3.5 units of its tree |
| Mortar | 140 | 7.0 (aim point) | 13 | 0.4/s | Shells the aim point you choose; 0.8 s flight; hits up to 7 ground enemies within 1.0; can't hit flyers |
| Burst | 140 | 2.4 | 12 | 0.5/s | Hits up to 6 enemies around it at once, hidden ones too |
| Lance | 150 | 4.5 | 20 | 0.42/s | Pierces up to 3 more enemies in a line |
| Nurse | 120 | 3.0 | 5 | 0.5/s | Hives within 5.5 units attack 40% faster; doesn't stack |
| Swarm | 120 | 3.0 | 4 | 3/s | Applies honey three times as often; armor (4) cuts most of each sting |

Bomb's single-target damage matches a Sting, so it isn't weak on thin early waves; splash is the tuning knob. Splash has to be capped: waves grow by adding enemies, so uncapped splash grew with the crowd and the bot never lost. In the simulator (before the second batch; current numbers are in CLAUDE.md), plain Bomb builds hold to about wave 17 (plain stings about 15), honey plus Bomb about 23 (honey alone about 20), and everything combined 28–30. Scout adds about four waves to a plain build and is neutral with honey; its main job is answering stealth. Mortar holds to about wave 19 plain and 24 with honey; its strength comes from aiming at a bend, so it rewards reading the map. Swarm is the mirror of Scout: no gain without honey (wave 15), about three waves with it (23), because it applies honey effects three times as often. Armored enemies are its weakness.

Prove the hex puzzle is fun before making art or adding late-game content.

1. One path, trees, the base hive and waves loaded from data files. Done when 20 waves play through.
2. A headless simulator using the same data files. Done when it reports the first-leak wave for any build.
3. Three flowers and the 7-cell hive. Done when different layouts give visibly different attacks.
4. Essence and the nine specials. Done when at least two builds can reach wave 20.
5. Playtest with 3–5 people. Watch whether they change layouts unprompted and can say what a combo does. See the [playtest guide](playtest-guide.md).

Open questions (provisional greybox answers are in `game/data`; playtests should confirm or change them):

- [ ] How much pollen does each hex cost, and how fast do workers deliver it? *Greybox: 15 pollen a cell. One worker per flower, each carrying 5 pollen per trip at 1.5 units/s with 1 s gathering, which works out to about 1–2 pollen/s per flower. Hives forage from the 3 nearest flowers within 4.5 units, and only while a wave runs.*
- [ ] Can hexes be rearranged during a paused wave, or only between waves? *Greybox: any time, including while paused (`honeycomb.paint_during_wave`). Clearing a cell refunds nothing.*
- [x] Do essences come from every kill, or as drops you collect? *Decided: every kill, balanced by escalating infusion costs, which are easier to tune than random drops.*
- [ ] Are player abilities best unlocked by wave? *No: the first Meadow playtest found them too early for free. They now come from hives.*
- [x] What should wax buy late in a stage? *Built: colony upgrades. Playtests should check that they feel worth buying.*
- [ ] Does the Captain add fun, or is it one more thing to watch? Should it have its own upgrades?
- [ ] Are some royal gifts always picked, or never?
- [ ] Do both masteries of each hive type get picked? If one always wins, the choice isn't real.
- [ ] Do players look at the field guide, and do goals bring them back for another game?
- [ ] Are champions exciting, or just one more line to read? Is the reward worth changing plans for?
- [ ] Does the Martyr make players think about pollen?
- [ ] Do the tips help new players, or do they turn them off?
- [ ] Are five honey colors too many to learn in one game?
- [ ] Do the center behaviors make the four trial hives fun to craft? If so, which of the other ten should get their own next?
- [ ] Can players name a hive's main, second and third color from the map alone?
- [ ] Is pollen too plentiful? In the simulator, cutting it to a quarter barely changed how far builds get.
- [ ] Do players change anything for the weather, or just read past it?
- [ ] Should some insects spoil honeycomb cells (the Wax Moth idea), or would that feel unfair?
- [ ] How long is one stage: 20, 30 or 40 waves?
- [ ] Which platform comes first, PC or mobile?
