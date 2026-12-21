## The map editor's check and balance report, kept apart from the screen so tools can run them.
## `check` lists what's wrong with a map file; `play` runs one simulator bot on it. The limits and
## the report's bots are in balance.json `editor`.
extends RefCounted

const GameData = preload("res://scripts/core/game_data.gd")
const HexMap = preload("res://scripts/core/hex_map.gd")
const Battle = preload("res://scripts/core/battle.gd")
const Bot = preload("res://scripts/core/bot.gd")

const COLORS := ["red", "purple", "green", "blue", "amber"]


## [{level: "error" or "warn", text}]. Errors stop a playtest; warnings are advice.
static func check(m: Dictionary) -> Array:
	var out: Array = []
	for p in HexMap.problems_of(m):
		out.append({"level": "error", "text": p})
	if not out.is_empty():
		return out
	var data := GameData.load_all("meadow", "normal", "", m)
	var lim: Dictionary = data.balance.editor
	var b = Battle.new(data)
	var warn := func(text: String): out.append({"level": "warn", "text": text})
	var trees: int = b.trees.size()  # saplings included
	if trees < int(lim.min_trees):
		warn.call("Only %d trees: maps need about %d to build on" % [trees, int(lim.min_trees)])
	var seen := {}
	for f in b.flowers:
		seen[f.color] = true
	for c in COLORS:
		if not seen.has(c):
			warn.call("No %s flowers, so %s honey can't be made" % [c, c])
	for k in b.nest_routes.size():
		var walk: float = b.path.length - b.path.start(b.lane_for(k, false))
		var fly: float = b.path.length - b.path.start(b.lane_for(k, true))
		if walk < float(lim.min_route):
			warn.call("Nest %d's route is only %.0f units long (the Meadow's is 39)" % [k + 1, walk])
		if fly - walk > float(lim.max_burrow_skip):
			warn.call("A burrow from nest %d skips %.0f units of path: keep it under %.0f" % [k + 1, fly - walk, float(lim.max_burrow_skip)])
	for t in b.trees.size():
		var p: Vector2 = b.trees[t]
		var at := " (tree at %s)" % HexMap.key_of(HexMap.cell_at(p))
		if b.tree_coverage[t] < float(lim.min_cover):
			warn.call("A tree covers only %.1f units of path%s" % [b.tree_coverage[t], at])
		if b.pollen_rates(t).size() < 2:
			warn.call("A tree can reach only one flower color%s" % at)
		for u in t:
			if p.distance_to(b.trees[u]) < float(lim.tree_room):
				warn.call("Two trees touch, so their hives crowd each other%s" % at)
	return out


## Plays one bot on `data` until it loses or reaches `max_waves`: {lost_on, first_leak}, with
## lost_on 0 if it held. `stop` is a shared {"stop": bool} so a thread can be told to give up.
static func play(data: Dictionary, strategy: String, max_waves: int, stop: Dictionary = {}) -> Dictionary:
	var b = Battle.new(data)
	b.endless = true
	var dt := float(b.cfg.sim.dt)
	while b.state == "build" and b.wave < max_waves and not stop.get("stop", false):
		Bot.act(b, strategy)
		b.start_wave()
		while b.state == "wave" and not stop.get("stop", false):
			b.step(dt)
			b.events.clear()
	return {"lost_on": b.wave if b.state == "lost" else 0, "first_leak": b.first_leak_wave, "stopped": stop.get("stop", false)}
