## Headless balance simulator. Runs the same battle core and data files as the game.
##
## Usage (from the repo root):
##   godot --headless --path game --script res://tools/simulate.gd -- [options]
## Options:
##   --growth=1.12          override waves.growth
##   --sweep=1.10,1.12,1.15 run once per growth value
##   --waves=60             stop after this many waves
##   --strategy=dominant    honey strategy from bot.gd, a comma list, or "all"
##   --verbose              print a row per wave
##   --set=hive.range=4     override a balance value (dotted path); repeatable.
##                          Prefix another data file to reach it: --set=honey.purple.slow=0
extends SceneTree

const GameData = preload("res://scripts/core/game_data.gd")
const Battle = preload("res://scripts/core/battle.gd")
const Bot = preload("res://scripts/core/bot.gd")
const WaveBuilder = preload("res://scripts/core/wave_builder.gd")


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
	print("strategy | growth | first leak | lost on | waves held")
	for strategy in strategies:
		for g in growths:
			var res := run(_load(opts, g), int(opts.get("waves", probe.cfg.sim.max_waves)), opts.has("verbose"), strategy)
			print("%-8s | %6.3f | %10s | %7s | %d" % [
				strategy,
				res.growth,
				"wave %d" % res.first_leak if res.first_leak > 0 else "none",
				"wave %d" % res.lost_on if res.lost_on > 0 else "-",
				res.held])
	quit(0)


func _load(opts: Dictionary, growth) -> Dictionary:
	var data := GameData.load_all()
	for kv in opts.get("set", []):
		var parts: PackedStringArray = str(kv).split("=")
		var keys := parts[0].split(".")
		# Paths start in balance.json unless they name another data file: honey.purple.slow=0
		var node: Dictionary = data.balance
		if data.has(keys[0]) and keys[0] != "balance":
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
	if verbose:
		print("[%s] wave | budget | enemies | leaks | lives |  wax | hives | level+center/cluster" % strategy)
	while b.state == "build" and b.wave < max_waves:
		Bot.act(b, strategy)
		b.start_wave()
		var total: int = b.spawn_queue.size()
		var guard := 0
		while b.state == "wave" and guard < 200000:
			b.step(dt)
			guard += 1
		b.events.clear()
		if verbose:
			var levels := []
			for i in b.hives:
				var h: Dictionary = b.hives[i]
				var center: String = h.honey.center
				levels.append("%d%s" % [h.level, "" if center == "" else "%s/%d" % [center.substr(0, 1), h.honey.cluster]])
			print("%4d | %6.1f | %7d | %5d | %5d | %4d | %5d | %s" % [
				b.wave, WaveBuilder.budget(b.cfg.waves, b.wave), total,
				b.leaks_this_wave, b.lives, b.wax, b.hives.size(), ",".join(levels)])
	var lost_on: int = b.wave if b.state == "lost" else 0
	return {
		"growth": float(b.cfg.waves.growth),
		"first_leak": b.first_leak_wave,
		"lost_on": lost_on,
		"held": b.wave - (1 if lost_on > 0 else 0),
	}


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
