"""Summarize Bee Defense playtest logs.

    python tools/playtest/summary.py path/to/playtest_logs [more files or folders]
"""
import json
import sys
from collections import Counter
from pathlib import Path


def load(path):
    events = []
    for line in path.read_text(encoding="utf-8").splitlines():
        try:
            events.append(json.loads(line))
        except json.JSONDecodeError:
            pass  # a crash can cut off the last line
    return events


def split_games(events):
    games = []
    for e in events:
        if e["event"] == "game_start":
            games.append([])
        if games:
            games[-1].append(e)
    return games


def counts(counter):
    return ", ".join(f"{k} x{int(v)}" for k, v in counter.most_common()) or "none"


def report(game):
    def of(kind):
        return [e for e in game if e["event"] == kind]

    end = of("game_end")
    last_wave = max((int(e.get("wave", 0)) for e in game), default=0)
    minutes = (game[-1]["sec"] - game[0]["sec"]) / 60
    paints = of("paint")
    changed = [p for p in paints if p["was"] and p["color"] != p["was"]]
    first_combo = {}
    for p in paints:
        for c in p["combos"]:
            first_combo.setdefault(c, int(p["wave"]))
    triggers = Counter()
    for w in of("wave_end"):
        triggers.update(w["combo_triggers"])

    print(f"  Map: {game[0].get('map', 'meadow')}, {game[0].get('difficulty', 'normal')}"
          + (f", challenge: {game[0]['challenge']}" if game[0].get("challenge") else ""))
    if game[0].get("resumed"):
        print(f"  Resumed a saved game after wave {int(game[0]['resumed'])}")
    result = end[0]["result"] if end else "stopped early"
    if of("endless"):
        result += ", then played on (endless)"
    print(f"  Result: {result}, reached wave {last_wave}, {minutes:.0f} min")
    print(f"  Hives built: {counts(Counter(e['caste'] for e in of('build')))}"
          f"; {len(of('upgrade'))} upgrades, {len(of('sell'))} sold")
    waves = sorted({int(p["wave"]) for p in changed})
    print(f"  Cells filled: {sum(1 for p in paints if p['color'])}; filled cells changed or cleared: {len(changed)}"
          + (f" (after waves {', '.join(map(str, waves))})" if waves else ""))
    print("  Combos made: " + (", ".join(f"{c} (first after wave {w})" for c, w in first_combo.items()) or "none")
          + f"; triggers: {counts(triggers)}")
    print(f"  Specials: {counts(Counter(e['special'] for e in of('infuse')))}; trees planted: {len(of('plant'))}"
          f"; Mortars re-aimed: {len(of('aim'))}; help opened: {len(of('help_open'))}")
    gods = ", ".join(f"{g['god']} (wave {int(g['wave'])})" for g in of("god")) or "none"
    print(f"  Abilities used: {counts(Counter(e['ability'] for e in of('ability')))}; Bee Gods: {gods}")
    masteries = ", ".join(f"{m['mastery']} ({m['caste']})" for m in of("mastery")) or "none"
    weather = Counter(w["weather"] for w in of("wave_start") if w.get("weather"))
    print(f"  Masteries: {masteries}; weather: {counts(weather)}")
    print(f"  Colony upgrades: {counts(Counter(e['upgrade'] for e in of('colony')))}")
    picked = ", ".join(f"{g['gift']} (over {', '.join(o for o in g['offered'] if o != g['gift'])})" for g in of("gift"))
    print(f"  Gifts: {picked or 'none'}; Captain sent {len(of('captain'))} times")
    if end and end[-1].get("damage"):
        print("  Most damage: " + ", ".join(f"{d['name']} {int(d['damage'])}" for d in end[-1]["damage"][:5]))
    champions = [w["champion"] for w in of("wave_start") if w.get("champion")]
    print(f"  Champions met: {', '.join(champions) or 'none'}"
          + (f" ({int(end[-1].get('champions', 0))} stopped)" if end else ""))
    print(f"  Goals reached: {', '.join(g['goal'] for g in of('goal')) or 'none'}; field guide opened: {len(of('guide_open'))}"
          f"; insects inspected: {len(of('inspect'))}")
    if of("auto") or of("tips_off"):
        print("  " + "; ".join(["turned auto waves on"] * bool([a for a in of("auto") if a["on"]]) + ["turned tips off"] * bool(of("tips_off"))))
    for w in of("wave_end"):
        if w["leaks"]:
            print(f"    Wave {int(w['wave'])}: {counts(Counter(w['leaks']))} got through, {int(w['lives'])} lives left")


def main():
    files = []
    for arg in sys.argv[1:]:
        p = Path(arg)
        files += sorted(p.rglob("playtest_*.jsonl")) if p.is_dir() else [p]
    if not files:
        sys.exit(__doc__.strip() + "\n\nNo logs found.")
    for f in files:
        print(f"\n{f}")
        # A game nobody built or fought in is only someone looking at a map
        games = [g for g in split_games(load(f)) if any(e["event"] in ("build", "wave_start") for e in g)]
        for n, game in enumerate(games, 1):
            print(f" Game {n}")
            report(game)
        if not games:
            print("  (no games in this log)")


if __name__ == "__main__":
    main()
