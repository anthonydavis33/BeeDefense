## Headless balance simulator. Runs the same battle core and data files as the game.
##
## Usage (from the repo root):
##   godot --headless --path game --script res://tools/simulate.gd -- [options]
## Options:
##   --growth=1.12          override waves.growth
##   --sweep=1.10,1.12,1.15 run once per growth value
##   --waves=60             stop after this many waves
##   --strategy=dominant    honey strategy from bot.gd, a comma list, or "all"
##   --map=orchard          a map from GameData.MAPS (default meadow)
##   --map-file=user://maps/my_map.json   a map file instead, such as one from the map editor
##   --mods=user://mods/big_wasps,...    data mods to play with (a mod's map: --map=big_wasps/arena)
##   --difficulty=hard      easy, normal (default) or hard
##   --challenge=small      a rule twist from challenges.json
##   --seed=2               which royal gifts are offered (default 1)
##   --verbose              print a row per wave
##   --set=hive.range=4     override a balance value (dotted path); repeatable.
##                          Prefix another data file to reach it: --set=honey.purple.slow=0
##                          weather and gifts are both a file and part of balance.json, so
##                          write --set=balance.weather.chance=0 for the balance one.
extends SceneTree

const GameData = preload("res://scripts/core/game_data.gd")
const Battle = preload("res://scripts/core/battle.gd")
const Bot = preload("res://scripts/core/bot.gd")
const WaveBuilder = preload("res://scripts/core/wave_builder.gd")
const Mods = preload("res://scripts/core/mods.gd")


func _initialize() -> void:
	var opts := _parse_args(OS.get_cmdline_user_args())
	var growths: Array = []
	if opts.has("sweep"):
		for s in str(opts.sweep).split(","):
			growths.append(float(s))
	elif opts.has("growth"):
		growths.append(float(opts.growth))
	else:
		growths.append(null)

	var strategies: Array = []
	var s_opt := str(opts.get("strategy", "plain"))
	if s_opt == "all":
		strategies.assign(Bot.STRATEGIES)
	else:
		strategies.assign(s_opt.split(","))

	var probe = Battle.new(_load(opts, null))
	print("Path length %.1f units, %d trees, hive range %.1f" % [probe.path.length, probe.trees.size(), probe.hive_range()])
	for i in probe.trees.size():
		var rates := []
		var r: Dictionary = probe.pollen_rates(i)
		for c in r:
			rates.append("%s %.2f/s" % [c, r[c]])
		print("  tree %d: covers %.1f path, pollen %s" % [i, probe.tree_coverage[i], ", ".join(rates) if rates else "none"])
	print("")
	print("strategy | growth | first leak | lost on | waves held | notes")
	for strategy in strategies:
		for g in growths:
			var res := run(_load(opts, g), int(opts.get("waves", probe.cfg.sim.max_waves)), opts.has("verbose"), strategy)
			print("%-8s | %6.3f | %10s | %7s | %10d | %s" % [
				strategy,
				res.growth,
				"wave %d" % res.first_leak if res.first_leak > 0 else "none",
				"wave %d" % res.lost_on if res.lost_on > 0 else "-",
				res.held, res.notes])
	quit(0)


func _load(opts: Dictionary, growth) -> Dictionary:
	var custom: Dictionary = GameData.load_json(str(opts["map-file"])) if opts.has("map-file") else {}
	var mods: Array = []
	for path in str(opts.get("mods", "")).split(",", false):
		var found := Mods.find(path.get_base_dir()).filter(func(m): return m.id == path.get_file())
		if found.is_empty():
			push_error("No mod at %s" % path)
			quit(1)
			return {}
		for p in Mods.check(found):
			print("mod problem: ", p)
		mods.append(found[0])
	var data := GameData.load_all(str(opts.get("map", "meadow")), str(opts.get("difficulty", "normal")), str(opts.get("challenge", "")), custom, mods)
	data["seed"] = int(opts.get("seed", 1))
	for kv in opts.get("set", []):
		var parts: PackedStringArray = str(kv).split("=")
		var keys := parts[0].split(".")
		# Paths start in balance.json unless they name another data file: honey.purple.slow=0
		var node: Dictionary = data.balance
		if data.has(keys[0]):
			node = data[keys[0]]
			keys = keys.slice(1)
		for k in keys.slice(0, keys.size() - 1):
			node = node[k]
		node[keys[keys.size() - 1]] = str_to_var(parts[1])
	if growth != null:
		data.balance.waves.growth = growth
	return data


func run(data: Dictionary, max_waves: int, verbose: bool, strategy: String = "plain") -> Dictionary:
	var b = Battle.new(data)
	b.endless = true
	var dt := float(b.cfg.sim.dt)
	var combo_counts := {}
	var hidden_leaks := 0
	var gods := []
	if verbose:
		print("[%s] wave | budget | enemies | leaks | lives |  wax | essence F/S/W | hives | level+center/cluster+specials" % strategy)
	while b.state == "build" and b.wave < max_waves:
		Bot.act(b, strategy)
		b.start_wave()
		var total: int = b.spawn_queue.size()
		var guard := 0
		while b.state == "wave" and guard < 200000:
			b.step(dt)
			guard += 1
			if guard % 10 == 0 and "ability" in strategy:
				Bot.act_wave(b)
			for ev in b.events:
				if ev.kind == "combo":
					combo_counts[ev.combo] = combo_counts.get(ev.combo, 0) + 1
				elif ev.kind == "leak" and ev.hidden:
					hidden_leaks += 1
				elif ev.kind == "crowned":
					gods.append("%s w%d" % [ev.god, b.wave])
			b.events.clear()
		if verbose:
			var levels := []
			for i in b.hives:
				var h: Dictionary = b.hives[i]
				var center: String = h.honey.center
				var tag := "%d%s" % [h.level, "" if center == "" else "%s/%d" % [center.substr(0, 1), h.honey.cluster]]
				for inf in h.infusions:
					tag += inf.special.get_slice("_", 1).substr(0, 1)
				levels.append(tag)
			var ess := "%d/%d/%d" % [b.essence.get("Fang", 0), b.essence.get("Shell", 0), b.essence.get("Wing", 0)]
			print("%4d | %6.1f | %7d | %5d | %5d | %4d | %13s | %5d | %s" % [
				b.wave, WaveBuilder.budget(b.cfg.waves, b.wave), total,
				b.leaks_this_wave, b.lives, b.wax, ess, b.hives.size(), ",".join(levels)])
	var lost_on: int = b.wave if b.state == "lost" else 0
	return {
		"growth": float(b.cfg.waves.growth),
		"first_leak": b.first_leak_wave,
		"lost_on": lost_on,
		"held": b.wave - (1 if lost_on > 0 else 0),
		"notes": _notes(b, combo_counts, hidden_leaks) + ("; gods: " + ", ".join(gods) if gods else ""),
	}


func _notes(b, combo_counts: Dictionary, hidden_leaks: int) -> String:
	var parts := []
	for k in combo_counts:
		parts.append("%s x%d" % [b.combos[k].name, combo_counts[k]])
	if b.planted > 0:
		parts.append("planted %d" % b.planted)
	var specials := 0
	for k in b.infusions_made:
		specials += b.infusions_made[k]
	if specials > 0:
		parts.append("%d specials" % specials)
	var bought := 0
	for k in b.colony:
		bought += b.colony[k]
	if bought > 0:
		parts.append("%d colony upgrades" % bought)
	parts.append("Captain level %d" % b.captain.level)
	if not b.gifts.is_empty():
		parts.append("gifts: " + " ".join(b.gifts))
	if hidden_leaks > 0:
		parts.append("%d hidden leaks" % hidden_leaks)
	return ", ".join(parts)


func _parse_args(args: PackedStringArray) -> Dictionary:
	var out := {"set": []}
	for a in args:
		if not a.begins_with("--"):
			continue
		var body := a.substr(2)
		var eq := body.find("=")
		if eq < 0:
			out[body] = true
			continue
		var key := body.substr(0, eq)
		var val := body.substr(eq + 1)
		if key == "set":
			out.set.append(val)
		else:
			out[key] = val
	return out
