# Playtest guide

For build plan step 5: 3–5 people, one at a time, about an hour each. The goals from the [design doc](design-foundation.md):

1. Do players change honeycomb layouts **without being told to**?
2. Can they **say what a combo does**?

## Before

- Build the game: `python tools/playtest/build.py`. Send the zip, or run it on your own PC.
- The Meadow now has 30 waves with named threats. Watch whether people notice the threat button, and whether they prepare or lose first
- Have every tester play the Meadow first, so their results compare. The other maps and the challenges are for later games. Start on Normal, and switch to Easy only if someone loses before wave 10 and wants to go on.
- Give each tester a label (P1, P2, ...) and keep names out of your notes.
- Say: "The game is being tested, not you. Think out loud. I may not answer questions until the end."

## During (30–45 minutes)

Stay quiet, and don't explain the honeycomb or combos. The help screen says some colors react where they touch, but not which ones or what happens. If someone is completely stuck for 3 minutes, give one hint and write it down.

Note the wave when each of these first happens:

| Moment | Wave | What they said or did |
| --- | --- | --- |
| Fills a honeycomb cell | | |
| Changes a cell that was already filled | | |
| Makes a combo, and whether they noticed | | |
| Infuses a special | | |
| Builds a hive type other than Sting | | |
| Uses an ability (a Burst, Fanning, Swarm, Nurse or Waxworks hive at level 2 gives one) | | |
| Finds the Colony button and buys an upgrade | | |
| Moves the Captain during a wave | | |
| Says why they picked a gift | | |
| Picks a hive's mastery, and why that one | | |
| Reads the weather forecast, and whether they change anything for it | | |
| Reads a tip and does what it says (which tips?) | | |
| Turns tips off | | |
| Clicks an insect to inspect it | | |
| Opens the field guide, or talks about a goal | | |
| Changes plans for a champion | | |
| Reads the summary at the end of a game, and what they say about it | | |
| After a win, chooses to keep going (endless) | | |
| Meets the Honey Badger (wave 10) and stealth wasps (wave 12), and how they respond | | |
| Grows a hive to 19 cells, and what they do with the space | | |
| Fuses specials or crowns a Bee God, and whether they meant to | | |
| Turns the sound down or off | | |
| Gets confused, bored or frustrated | | |

## After (10 minutes)

Ask these in order. The first ones are open so they don't give anything away.

1. What was going on in that game? Explain it as if to a friend.
2. What did you change during the game, and why?
3. What does the honeycomb do?
4. Did you see a bright line between two cells? What do you think it does? (**Goal 2.** Correct means something like: purple and red holds them in place, purple and green pulls flyers down, red and green explodes, blue and purple blows them back, blue and red breaks armor, blue and green reveals hidden ones. Only count combos they made.)
5. Which hive type did you like most? Was there one you never used? Why?
6. How did you lose, or come closest to losing? Did it feel fair?
7. Did pollen come in too slowly, too fast, or about right?
8. Was the game too long, too short, or about right?
9. Were there too many new things at once, too few, or about right? When did you lose track?
10. Would you play again right now? What would you try?

## Reading the results

Collect each tester's `playtest_logs` folder, then run:

```
python tools/playtest/summary.py path/to/playtest_logs
```

Games carried on from a save are marked as resumed, and games where nothing was built are left out. For each game it lists how far they got, filled cells they changed, combos, specials, hive types, masteries, the weather they had, and what got through on each wave.

| Question | Good sign | If not |
| --- | --- | --- |
| Goal 1: change layouts | Most testers change filled cells on two or more waves | The puzzle isn't inviting changes: try cheaper cells or a refund for clearing |
| Goal 2: explain a combo | Most testers answer question 4 correctly | Make the effect more visible before adding more combos |
| Sudden losses | Testers leak a little for a few waves before losing | The bot usually loses on the wave it first leaks, so soften the jump |
| Unused hive types | Each type is built by at least one tester | Rework or cut it |
| Pace of new things | Testers can name what most insects do | Version 0.2 adds something nearly every wave; spread it out or cut some |
| Stage length | Testers want another go | Try a shorter stage before a longer one |

With 3–5 people, look for problems that several of them share. The numbers are too small to mean much alone.
