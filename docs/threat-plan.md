# Threat plan: waves that ask questions

Built on the Meadow (22 December 2026), after the first full playtest showed that nothing but the last wave was a danger. The other four maps still have their old waves.

## What was built, and how it measures

Steps 1 to 3 of the order of work below are done. Numbers are lives lost on the Meadow in `tools/threat_test.gd`, with the same number of hives in each column:

| Wave | Ignoring it | With an answer |
|---|---|---|
| 8, stealth | 19 | 0 |
| 14, Ironclads | 75 | 0 |
| 24, Carriers | 144 | 0 to 39 |
| 26, stealth Ironclads | 299 | 30 with Lances, 136 with Bombs |

The simulator on normal: ignoring stealth loses on wave 8, seeing it but not breaking shells on 14, answers without essence on 26 to 29, answers and essence win. Wax in hand on wave 20 went from about 11,000 to about 800.

Changes from the plan: wave 8 has fewer stealth wasps than first meant, so a player who missed the warning can still recover. Combos that reveal or crack help but don't count as an answer. Old ways now allows Scout and Bomb hives, since Sting alone can't answer anything. Late waves grow partly by health, so there are fewer insects on screen.

Known gap: the bot plays with full knowledge and buys well, so people will find it harder than these numbers. Watch waves 8, 14 and 22 in the next playtest.

## What went wrong

The log of that game:

- No insect got through on waves 6 to 19. All 20 lives went on wave 20, when the Hornet Queen came.
- 12,162 wax was unspent at the end. Wax piled up from wave 10 on.
- Most waves were over in about 20 seconds.

The data explains it:

- **Special insects are a sprinkle, not a threat.** On the Meadow, stealth is about 2% of a wave's health, armor 11 to 24%, burrowing 7%. The rest dies to anything.
- **Nothing is a real lock.** Armor takes 4 off a sting of 10, so more attack speed solves it. Bloons' lead can't be hurt by darts at all.
- **Threats arrive mixed into every wave.** No wave is about one thing, so there's no wave to prepare for.
- **Money grows with the waves, but prices don't.** A wave pays about 145 wax at first, 700 on wave 10 and 2,000 on wave 19. A hive with every level costs about 900.
- **The first real test is the last wave**, and nothing prepares the player for it.

## What Bloons does

- A new threat comes on a fixed, known round: Camo on 24, Lead on 28, the first MOAB on 40.
- Each one shuts out most towers. Camo can't be targeted without detection, and Lead isn't hurt by sharp attacks.
- Seeing and hurting are separate jobs, so one tower rarely covers both.
- A MOAB is slow and tough and lets out tougher bloons, so it needs its own kind of damage and something behind it.
- Late threats combine earlier ones: the DDT on round 90 is a MOAB with Camo, Lead and Black.

So the player is always preparing for something with a name and a date.

## The plan

### 1. Three real locks

| Lock | What it does | What opens it |
|---|---|---|
| **Stealth** | Can't be aimed at (as now), but comes in whole groups | Scout, Toxic Pool, Scent, Lookout (new) |
| **Ironclad** (new) | Stings do nothing until the shell is broken | Bomb, Mortar, Lance, Crack, Rot |
| **Carrier** (new) | Slow, huge health, bursts into a crowd. Shrugs off small stings | Focus, Martyr, Scout, plus splash behind them for the crowd |

Flying stays as the fourth: Bomb and Mortar can't reach it, so the answer to Ironclad isn't an answer to everything.
Every lock keeps at least two ways to open it, and each map must be able to grow at least one of them.

### 2. A calendar with names

30 waves instead of 20, so there's room to meet a threat, learn it, and then face it combined.

| Wave | Threat |
|---|---|
| 1–5 | Plain insects: build the base |
| 6 | A first handful of stealth wasps: a warning that costs a few lives at most |
| 8 | **Stealth wave** |
| 10 | **Boss: Honey Badger** (ground, armored) |
| 12 | First few Ironclads |
| 14 | **Ironclad wave** |
| 16 | **Flyer wave** |
| 18 | First Carrier |
| 20 | **Boss: Hornet Queen** (flying, brings raiders) |
| 22 | **Stealth flyers** |
| 24 | **Carrier wave** |
| 26 | **Stealth Ironclads**: needs a hive that sees beside one that breaks shells |
| 28 | Stealth Carriers full of Ironclads |
| 30 | **Final boss**, different on each map |

Each map gets its own order and its own final boss. Waves in between are lighter, so there's time to spend.

### 3. Tell the player early

A strip at the top shows the next few named waves and how far off they are. Clicking one says what it does and what kinds of hive answer it. A warning appears when a threat is 2 waves away and nothing the player owns can answer it.

### 4. Make wax matter

- Wax per kill falls as waves rise, as Bloons does with cash per pop, so income levels off.
- Aim: about one wave's income in hand on a good run, never five.

### 5. How we'll know it works

The simulator gets a check for each lock: a build that ignores the lock must lose within 2 waves of its named wave, and a build with either answer must hold it. Targets for normal:

- One type of hive, whatever its level: lost by wave 14.
- Mixed hives without looking at the calendar: lost around 20 to 24.
- Prepared for each threat: holds 30 with some lives lost.
- Easy: a prepared first-timer wins. Hard: needs essence and masteries as well.

## Order of work

1. Ironclad and Carrier rules, with their checks.
2. The Meadow's calendar, wax curve and 30 waves, tuned with the simulator.
3. The strip of coming threats and the warning.
4. A playtest on the Meadow before touching the other maps.
5. The other four maps, each with its own calendar and final boss.
6. Art for Ironclad, Carrier and the new bosses (needs PixelLab generations).
