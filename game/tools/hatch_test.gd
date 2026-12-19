## Checks enemies that hatch others on death (Cicada, Brood Mantis), using the real data.
##   godot --headless --path game --script res://tools/hatch_test.gd    # must print HATCH OK
extends SceneTree

const Battle = preload("res://scripts/core/battle.gd")
const GameData = preload("res://scripts/core/game_data.gd")

var failures := 0


func _initialize() -> void:
	for type in ["cicada", "mantis"]:
		_test_parent(type)
	print("HATCH OK" if failures == 0 else "HATCH FAIL: %d" % failures)
	quit(0 if failures == 0 else 1)


func _check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


func _test_parent(type: String) -> void:
	var b = Battle.new(GameData.load_all())
	b.start_wave()
	b.spawn_queue.clear()
	b._spawn({"type": type, "traits": ["armored"]}, 5.0)
	var hatches: Dictionary = b.enemy_types[type].hatches
	var count := int(hatches.count)
	var parent: Dictionary = b.enemies[0]
	var essence_before: int = b.essence[b.enemy_types[type].essence]
	parent["burn_dps"] = 1.0
	parent["burn_t"] = 3.0
	parent["hp"] = 0.0
	b.step(0.05)
	_check(type + " leaves the right number", b.enemies.size() == count)
	_check(type + " keeps the wave going", b.state == "wave")
	for e in b.enemies:
		_check(type + " child type", e.type == hatches.type)
		_check(type + " child hatches where the parent died", e.dist <= 5.1 and e.dist > 5.0 - count * float(hatches.spacing) - 0.1)
		_check(type + " child starts clean", e.armor == 0.0 and e.burn_t <= 0.0 and e.hp == e.max_hp)
	_check(type + " drops one essence", b.essence[b.enemy_types[type].essence] == essence_before + 1)
	for e in b.enemies:
		e["hp"] = 0.0
	var total := 0
	for k in b.essence:
		total += b.essence[k]
	b.step(0.05)
	var after := 0
	for k in b.essence:
		after += b.essence[k]
	_check(type + " children drop no essence", after == total and not b.essence.has(""))
	_check(type + " children's deaths end the wave", b.state == "build")
	# Dying at the very start must not place children before the path
	b.start_wave()
	b.spawn_queue.clear()
	b._spawn({"type": type, "traits": []}, 0.0)
	b.enemies[0]["hp"] = 0.0
	b.step(0.05)
	_check(type + " children stay on the path", b.enemies.all(func(e): return e.dist >= 0.0))
