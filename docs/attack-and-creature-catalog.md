# Attack and creature catalog

Dec 15, 2026 · ideas list, nothing here is decided

A long list of attack types and creatures, gathered from tower defense games and translated into bee terms. Use it to pick from; [design-foundation.md](design-foundation.md) stays the source of truth for what is actually in the game.

## How the pieces could fit

The game already has two axes, and most new attack ideas are a third one:

| Axis | What it decides | Today |
| --- | --- | --- |
| **Element** (honey color in the center cell) | What the hit does: burn, slow, poison | Red, purple, green |
| **Shape** (essence infused into a cluster) | An extra behavior: stronger hits, pools, reach | Fang, Shell, Wing |
| **Delivery** (new) | *How* the hive attacks: one sting, a bomb, a sniper shot, a mortar, a swarm | Only the regular sting |

**Decided:** delivery is a hive *caste* picked when the hive is built, and elements stay in the honeycomb. Then a Bomb hive with red honey lobs fire bombs, and a Sniper hive with purple honey fires slowing shots across the map, without having to design every combination by hand. Track traps and map-wide strikes fit better as **player abilities** that are unlocked, outside any hive, as you suggested.

Two rules from the design doc still apply to everything below:

- Every enemy trait needs at least two counters.
- Range tends to be overpowered, so long-range options need a high cost, a slow fire rate, or both.

---

**Also built since this list was written:** Burst, Lance and Nurse hives; the Swarm Strike ability; Herder Ant, Grasshopper, Shellback, Hornet Raider, Mole Cricket and Dragonfly; the Honey Badger and Hornet Queen bosses; and the Regrowing, Burrowing and color-resistant traits. Then: Static and Focus hives, the Guard Bees ability, and the Orchard's Gnat, Slug, Rhino Beetle (the Charger) and Bombardier. Then: the Pond's Mosquito, Flatworm (the Splitter), Spider and Bullfrog boss, and the Bumblebee Captain (the Hero). Then: Fanning hives (the Cone), Waxworks (Income), the Lure ability (Pull), and as hive masteries the Coup sting (Execute) and Concussive wax (Stun). Then: the Garden's Bull Ant (the Enrager), Jewel Beetle (close to the Mirror mantis), Centipede and Hedgehog boss. Then: Martyr (the Kamikaze, paid in pollen) and Lookout (the Range buff) hives, and champions. Then: Amber honey, with a Hush combo that stops insects using their powers.

---

## Attack types

### Your list, mapped

| Your idea | Where it fits | Bee version | Status |
| --- | --- | --- | --- |
| Regular | Delivery | Plain sting | **Built** |
| AoE bomb | Delivery | **Bomb hive**: lobs a wax ball that bursts on impact | **Built** |
| Poison that stays on the ground, shows stealth | Element + shape | Toxic Pool already exists; it also reveals stealth inside it | **Built** |
| Damage-over-time fire | Element | Red honey burn | **Built** |
| Ice that freezes | Element | **Frost honey** (blue flowers) freezes solid; purple stays the slow | **Built** |
| Tack-generator-style track items | Player ability | **Wax caltrops**: drop sticky stingers onto the path; each pops a few enemies, then is spent | **Built** |
| Sniper across the map | Delivery | **Scout hive**: one heavy sting at any range, slow to reload | **Built** |
| Mortar you aim | Delivery | **Mortar hive**: you set a target point; it shells that spot on a timer | **Built** |
| Fast attack speed | Delivery | **Swarm hive**: many weak stings very fast; best against crowds of small enemies | **Built** |

### Delivery types (hive castes)

| Type | What it does | Seen in | Bee version | Good against | Watch out for |
| --- | --- | --- | --- | --- | --- |
| Single target | One hit at a time | Almost every TD | Plain sting | Tanks | Crowds outrun it |
| Rapid fire | Fast, weak hits | Gun and dart towers | Swarm hive | Swarms of small enemies | Armor eats weak hits |
| Splash / bomb | Damage in a circle on impact | Artillery, bomb towers | Bomb hive (wax burst) | Clumps; combos with Snare | Weak against spread-out waves |
| Mortar (aimed) | Shells a chosen spot | Mortar towers | Mortar hive | Chokepoints, bends | Needs a targeting control |
| Sniper | Huge range, slow, heavy | Sniper towers | Scout hive | Bosses, flyers, stealth (with detection) | Range is easy to overprice |
| Pierce / line | One shot hits everything in a line | Darts that pierce, railguns | **Lance**: a stinger that passes through | Long straight path segments | Placement-dependent |
| Ring / nova | Hits all around at once, no aiming | Tack-style and splash towers | **Burst hive**: stings in all six directions | Hives right next to the path | Short range |
| Chain / bounce | Jumps between nearby enemies | Tesla and lightning towers | **Static sting** (static-charged hair, which real bees build up) | Dense waves | Fizzles on spread-out waves |
| Beam / ramp-up | Damage rises the longer it holds one target | Laser and beam towers | **Focus sting** | Bosses, tanks | Wasted on swarms |
| Cone / spray | Short-range cone | Flamethrowers, frost cones | **Fanning hive**: wing-fanned blast (bees fan to cool the hive) | Packed groups | Very short range |
| Blockers / soldiers | Units that stand on the path and fight | Barracks towers | **Guard bees** that hold a spot until beaten | Fast enemies, stalling | Flyers skip them |
| Kamikaze | Big hit, then the unit is spent | Mines, suicide units | **Martyr bees**: real honeybees die after stinging; costs workers | Burst on bosses | Slows foraging |
| Mine | Hidden trap on the path | Potato-mine-style traps | **Buried stinger** | Lead enemies of a wave | One use |
| Wall / maze | Changes or blocks the route | Mazing TDs | **Wax wall** that narrows or stalls the path | Everything, by adding path time | Our path is fixed; walls would slow, not reroute |

### Effects (honey elements, specials and combos)

| Effect | What it does | Seen in | Bee version | Status |
| --- | --- | --- | --- | --- |
| Burn | Damage over time, ignores armor | Fire towers | Red honey, Inferno | **Built** |
| Poison | Stacking damage over time | Venom towers | Green honey, Rot | **Built** |
| Slow | Lower speed | Frost and glue towers | Purple honey, Mire, Fog | **Built** |
| Root / snare | Stops movement briefly | Stun towers | Snare combo | **Built** |
| Ground flyers | Pulls flyers down | Anti-air nets | Ground combo | **Built** |
| Vulnerable | Takes more damage | Mark/debuff towers | Hex | **Built** |
| Armor shred | Lowers armor | Acid, corrosion | Rot | **Built** |
| Freeze | Frozen solid; can shatter for bonus damage | Ice towers | Frost honey, Shatter | **Built** |
| Stun | Stops everything briefly, including abilities | Blast towers | Concussive wax (Bomb mastery) | **Built** |
| Sticky / glue | Slow that lasts until it wears off, spreads by contact | Glue towers | **Amber honey** (propolis is the real bee glue) | **Built** |
| Knockback | Pushes enemies back along the path | Wind and gust towers | Gust combo | **Built** |
| Pull / gather | Drags enemies together | Vortex towers | Lure ability: clumps enemies for bombs | **Built** |
| Confuse | Enemies walk backward briefly | Charm effects | Smoke ability | **Built** |
| Reveal | Lets stealth enemies be targeted | Radar and detector towers | Scout hive, Toxic Pool | **Built** |
| Execute | Instantly kills enemies below a health % | Finisher towers | Coup sting (Scout mastery) | **Built** |
| Bounty | Extra currency from kills | Bounty towers | **Harvest**: the amber and green border combo | **Built** |
| Shatter / reaction | Bonus when two effects meet (frozen + bomb, burning + poison) | Element combo TDs | All six color pairs have a border combo | **Built** |

### Support, economy and player abilities

| Type | What it does | Seen in | Bee version |
| --- | --- | --- | --- |
| Buff aura | Nearby towers fire faster or hit harder | Village and commander towers | **Nurse hive**: nearby hives sting faster |
| Range buff | Nearby towers reach farther | Radar towers | **Lookout hive** |
| Income | Makes currency each wave | Farms | **Wax works** or a **flower garden** that boosts pollen |
| Detection | Reveals stealth in an area | Radar | **Scout hive** aura |
| Global strike | Map-wide spell on a cooldown | Rain-of-fire spells | **Swarm strike**: the whole colony dives on one spot |
| Reinforcements | Drop temporary units | Reinforcement spells | **Guard swarm** dropped onto the path |
| Track items | Placed on the path, spent on use | Spike placers | **Wax caltrops** (your tack-generator idea) |
| Hero | One controllable unit that levels up | Hero systems | **The Queen**: a slow, powerful unit you move around |
| Life regain | Heal lives at the queen | Rare | **Royal jelly** reserve |

---

## Creatures

### Your list

| Creature | What it does | Bee-world version | Counters (at least two) |
| --- | --- | --- | --- |
| Ground | Basic walker | Wasp (built) | Anything |
| Ground tank | Slow, lots of health, armor | Beetle (built; armored from wave 8) | Burn, Rot, Hex, poison |
| Russian doll (molting; built) | Big shell breaks off; smaller, faster form inside. Your doc already plans "molting layers." | **Cicada**: hard shell, then a fast nymph inside | Burst damage before it molts, slows for the fast stage, splash |
| Brood carrier (built as the Brood Mantis) | Big monster that bursts into many babies on death | **Mantis egg case** (oothecae really hatch dozens of nymphs) | Splash and pools for the babies, burn spreading, killing it far from the queen |
| Flying | Ignores ground effects | Moth (built) | Stings, Fog, Wildfire, Spores, Ground combo |
| Stealth (built, as a wasp trait) | Can't be targeted unless revealed | **Ghost moth** or a camouflaged **stick insect** | Scout reveal, revealing pools, splash that hits anything in an area |
| Flying dropper | Flies over the path, dropping fast little enemies | **Dragonfly ferrying ant raiders** | Anti-air to kill the carrier early, splash for the drops |

### Five more (recommended)

| Creature | What it does | Why it's interesting | Counters |
| --- | --- | --- | --- |
| **Giant hornet raider** | Attacks hives in reach, disabling one for a few seconds. Asian giant hornets really raid beehives. | Makes hive placement and spacing matter, not only coverage | Kill it at range (Scout), Snare it, Guard bees |
| **Wax moth** | When it dies near a hive, it spoils a honeycomb cell. Wax moth larvae really eat comb. | Attacks the puzzle itself, so players must rebuild | Kill it far from hives, burn it (no spoil on burn death), reveal it early |
| **Aphid herder ant** | Heals nearby enemies. Ants really tend aphids. | Classic priority target; rewards the "strongest" and "first" targeting options | Sniper focus, burst, Hex, splash |
| **Shellback beetle** | Shield that blocks hits and regenerates if it isn't hit for a few seconds | Rewards steady fire over burst; counters slow snipers | Rapid fire, damage over time (keeps it from regenerating), Rot |
| **Grasshopper jumper** | Leaps over a short stretch of path now and then, skipping coverage | Punishes gaps in coverage; makes even spacing matter | Slow or Snare (no leaping while rooted), even coverage, long-range shots |

### More ideas

| Creature | Twist | Counters |
| --- | --- | --- |
| Burrowing (planned) | Tunnels under, immune while underground | Detector upgrade, pools on the path |
| Regrowing (planned) | Regenerates health | Burn, poison, high burst |
| Color-resistant (planned) | Immune to one honey color | The other two colors, plain stings |
| Slug | Slow tank leaving a slime trail that speeds up anything behind it | Kill it early, burn (dries the trail), splash |
| Enrager | Speeds up nearby enemies when hit | Burst it down, Snare, single-target focus |
| Gnat cloud | Dozens of tiny, very weak enemies | Swarm hive, splash, Spores |
| Splitter | Splits into two on death, repeatedly | Splash, damage over time |
| Charger (rhinoceros beetle) | Bursts of speed every few seconds | Snare, slow, even coverage |
| Mosquito | Fast flyer that drains worker bees it passes, healing itself | Fog, Wildfire, coverage near the flowers |
| Spider | Webs a hive, slowing its attack | Burn the web, kill at range |
| Pollen thief (bee fly) | Targets workers, stealing pollen | Guard bees, Fog near flowers |
| Bombardier beetle | Explodes on death, stunning nearby hives | Kill it at range, Ground combo |
| Mirror mantis | Reflects one element back (hive is slowed or burned) | Plain stings, the other elements |
| Boss: honey badger | Huge, armored, ignores the first few stings each second | Everything; a stage finale |
| Boss: hornet queen | Flies, spawns raiders while alive | Anti-air, splash for the spawns |

---

## Suggested first picks

These reuse code that already exists (zones, roots, spawning, damage over time), so each is a small change:

1. **Bomb hive** (splash delivery), which also makes Snare pay off without Shell.
2. **Sniper (Scout) hive**, priced heavily, with detection, which sets up stealth.
3. **Stealth** enemies and **revealing pools**. *(Built)*
4. **Cicada** (molting) and **mantis egg case** (brood carrier), using the existing spawn system. *(Built)*
5. **Wax caltrops** as the first unlockable player ability.

## Open questions

- [x] Delivery as a hive caste chosen at build, or unlocked through levels or essence? *Decided: picked when building.*
- [x] Ice: a new frost honey color (new flowers), or a stronger purple tier? *Built as a new color, blue.*
- [ ] How are player abilities unlocked: by wave, by spending essence, or between stages? *Now: each comes from a kind of hive at level 2, after the first Meadow playtest.*
- [ ] Do hive-attacking enemies (hornet raider, wax moth) fit the puzzle, or make losing cells feel unfair?

## Sources

General archetype and enemy-type surveys used alongside the genre knowledge above:

- [Infinitode 2 wiki: towers](https://infinitode-2.fandom.com/wiki/Towers) and [healer enemy](https://infinitode-2.fandom.com/wiki/Healer_(Enemy))
- [Tower Defense Simulator wiki: enemies](https://tds.fandom.com/wiki/Enemies) and an [enemy wave guide](https://dungeonpath.com/posts/tower-defense-simulator/enemy-wave-guide/)
- [Rogue Station Defense devlog: 7 new enemies](https://cladcake.itch.io/rogue-station-defense/devlog/3005/108-changelog-7-new-enemies)
- [Turret Defense wiki: enemies](https://bwhite8.github.io/turret-defense-wiki/enemies.html)
- [Tower defense as a genre (Stardock forums)](https://forums.sorcererking.com/494035/tower-defense-as-a-genre)
- [Kingdom Rush wiki encyclopedia](https://kingdomrushtd.fandom.com/wiki/Encyclopedia)
