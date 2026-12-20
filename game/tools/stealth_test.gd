## Checks the Stealth rules against the real data: one stealth wasp, one hive, one counter each.
##   godot --headless --path game --script res://tools/stealth_test.gd    # must print STEALTH OK
extends SceneTree

const Battle = preload("res://scripts/core/battle.gd")
const Effects = preload("res://scripts/core/effects.gd")
const GameData = preload("res://scripts/core/game_data.gd")

var failures := 0


func _initialize() -> void:
	_check("Sting can't hit stealth", _run("sting").hp, false)
	_check("Swarm can't hit stealth", _run("swarm").hp, false)
	_check("Scout hits stealth", _run("scout").hp, true)
	_check("Scout reveals it", _run("sting", "near").seen, true)
	_check("Scout lets a Sting hive hit it", _run("sting", "near").stung, true)
	_check("Toxic Pool reveals it", _run("sting", "green_Shell").seen, true)
	_check("Toxic Pool lets a Sting hit it", _run("sting", "green_Shell").stung, true)
	_check("Ember Pool does not reveal it", _run("sting", "red_Shell").seen, false)
	_check("Ember Pool still damages it", _run("sting", "red_Shell").hp, true)
	_check("Mortar won't fire at stealth alone", _run("mortar").hp, false)
	_check("Mortar shell hits stealth", _run("mortar", "shell").hp, true)
	_check("Bomb burst hits stealth", _run("bomb", "decoy").hp, true)
	print("STEALTH OK" if failures == 0 else "STEALTH FAIL: %d" % failures)
	quit(0 if failures == 0 else 1)


func _check(label: String, got: bool, want: bool) -> void:
	if got != want:
		failures += 1
		print("FAIL ", label)


## Walks a stealth wasp past hive 0 for 6 s. Returns whether it lost health, was ever
## revealed, and was ever the target of a Sting hive.
func _run(caste: String, extra: String = "") -> Dictionary:
	var b = Battle.new(GameData.load_all())
	b.wax = 100000
	var tree := 0
	for i in b.trees.size():
		if b.is_tree_ready(i) and b.tree_coverage[i] > b.tree_coverage[tree]:
			tree = i
	b.build_hive(tree, caste)
	b.start_wave()
	b.spawn_queue.clear()
	b._spawn({"type": "wasp", "traits": ["stealth"]})
	var e: Dictionary = b.enemies[0]
	e["hp"] = 100000.0
	var start := _first_in_range(b, tree)
	if extra == "near":
		# A Scout next to the Sting hive, kept from firing so only its reveal counts
		b._add_tree(b.trees[tree] + Vector2(0.5, 0), 0, "tree")
		b.build_hive(b.trees.size() - 1, "scout")
		b.hives[b.trees.size() - 1]["cooldown"] = 1000.0
	if extra == "shell":
		start = _dist_at(b, b.hives[tree].aim)
		b.shells.append({"hive": tree, "pos": b.hives[tree].aim, "t": 0.05})
	e["dist"] = start
	if extra in b.specials:
		b.zones.append({"id": 1, "special": extra, "hive": tree, "data": b.specials[extra], "dist": start + 1.0, "lane": 0, "half": 0.8, "t": 6.0, "tick": 0.0, "velocity": 0.0})
	if extra == "decoy":
		var d: Dictionary = e.duplicate(true)
		d["stealth"] = false
		b.enemies.append(d)
	var out := {"hp": false, "seen": false, "stung": false}
	for k in 120:
		b.step(0.05)
		if Effects.is_hidden(e) == false:
			out.seen = true
		for ev in b.events:
			if ev.kind == "sting":
				out.stung = true
		b.events.clear()
	out.hp = e.hp < 100000.0
	return out


func _first_in_range(b, tree: int) -> float:
	var d := 0.0
	while d < b.path.length and b.path.position_at(d).distance_to(b.trees[tree]) > 2.8:
		d += 0.1
	return d


func _dist_at(b, p: Vector2) -> float:
	var d := 0.0
	while d < b.path.length and b.path.position_at(d).distance_to(p) > 0.15:
		d += 0.05
	return d
