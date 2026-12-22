## Checks the Meadow's named waves: hives that ignore a threat must lose badly to its wave, and the
## same number of hives with an answer among them must hold it. Also the rules behind the threats.
##   godot --headless --path game --script res://tools/threat_test.gd    # must print THREATS OK
## Add "-- --verbose" to see the lives each group of hives loses.
extends SceneTree

const Battle = preload("res://scripts/core/battle.gd")
const GameData = preload("res://scripts/core/game_data.gd")

## wave, how many hives, their level, castes that ignore the threat, castes that answer it (these
## replace the first hives; the rest stay as they are)
const CASES := [
	[8, 4, 3, "sting", [["scout"], ["lookout"]]],
	[14, 6, 4, "sting", [["bomb", "bomb"], ["mortar", "mortar"], ["lance", "lance"]]],
	[24, 9, 4, "sting", [["martyr", "martyr", "martyr", "martyr"], ["focus", "focus", "focus", "focus"], ["scout", "scout", "scout", "scout"]]],
	[26, 10, 4, "sting", [["lookout", "lance", "lance", "lance"], ["lookout", "bomb", "bomb", "bomb"]]],
]

var failures := 0


func _initialize() -> void:
	_test_rules()
	for c in CASES:
		var ignoring := _lost(c[0], c[1], c[2], c[3], [])
		var said := "wave %d: ignoring it %d" % [c[0], ignoring]
		_check("wave %d punishes hives that ignore it (%d lives)" % [c[0], ignoring], ignoring >= 10)
		for answer in c[4]:
			var lost := _lost(c[0], c[1], c[2], c[3], answer)
			said += ", %s %d" % ["+".join(answer), lost]
			_check("%s answers wave %d (%d lives, against %d)" % [answer[-1], c[0], lost, ignoring], lost * 2 <= ignoring)
		if "--verbose" in OS.get_cmdline_user_args():
			print(said)
	print("THREATS OK" if failures == 0 else "THREATS FAIL: %d" % failures)
	quit(0 if failures == 0 else 1)


func _check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


## Lives lost to wave n with these hives on the trees that cover the most path, all in one honey color.
func _lost(n: int, hives: int, level: int, usual: String, answer: Array) -> int:
	var b = Battle.new(GameData.load_all())
	b.weather_types = {}
	b.endless = true
	b.wax = 1000000
	b.lives = 100000
	b.wave = n - 1
	var trees: Array = range(b.trees.size()).filter(func(i): return b.is_tree_ready(i))
	trees.sort_custom(func(x, y): return b.tree_coverage[x] > b.tree_coverage[y])
	for k in mini(hives, trees.size()):
		var i: int = trees[k]
		b.build_hive(i, answer[k] if k < answer.size() else usual)
		for l in level:
			b.upgrade(i)
		var rates: Dictionary = b.pollen_rates(i)
		var color := ""
		for c in rates:
			if color == "" or rates[c] > rates[color]:
				color = c
		for c in b.hives[i].cells.size():
			b.hives[i].pollen[color] = 1000.0
			b.paint(i, c, color)
	b.start_wave()
	for k in 20000:
		if b.state != "wave":
			break
		b.step(0.05)
		b.events.clear()
	return 100000 - b.lives


func _battle():
	var b = Battle.new(GameData.load_all())
	b.wax = 100000
	b.wave = 19
	b.weather_types = {}
	b.start_wave()
	b.spawn_queue.clear()
	b._spawn({"type": "wasp", "traits": []}, 0.0)  # keeps the wave going
	return b


func _test_rules() -> void:
	var b = _battle()
	b._spawn({"type": "beetle", "traits": ["ironclad"]}, 5.0)
	var e: Dictionary = b.enemies[-1]
	b.Effects.burn(e, 50.0, 5.0, true, 0)
	b.step(0.05)
	_check("a shell stops burning", e.hp == e.max_hp)
	e["burn_t"] = 0.0
	b.build_hive(0, "sting")
	b.build_hive(1, "lance")
	b._sting(0, e, 1000.0)
	_check("a shell stops stings", e.hp == e.max_hp and e.shell == 2)
	b._sting(1, e, 1000.0)
	b._sting(1, e, 1000.0)
	_check("two Lance stings break it without hurting the insect", e.shell == 0 and e.hp == e.max_hp)
	b._sting(0, e, 10.0)
	_check("then anything hurts it", e.hp == e.max_hp - 10.0)
	b._spawn({"type": "carrier", "traits": [], "cargo": [{"type": "beetle", "count": 3, "traits": ["ironclad"]}]}, 6.0)
	e = b.enemies[-1]
	b._sting(0, e, 25.0)
	_check("a Carrier's hide shrugs off weak stings", is_equal_approx(e.hp, e.max_hp - 1.0))
	var shell: int = b.essence.Shell
	e["hp"] = 0.0
	b._remove_dead()
	var out: Array = b.enemies.filter(func(x): return x.hatched)
	_check("it bursts into what it carried", out.size() == 3 and out.all(func(x): return x.shell == 2))
	_check("which drops no essence", b.essence.Shell == shell + int(b.enemy_types.carrier.essence_count))
	for x in out:
		x["hp"] = 0.0
	b._remove_dead()
	_check("when killed either", b.essence.Shell == shell + int(b.enemy_types.carrier.essence_count))
	_check("a Lance answers Ironclads but nothing sees stealth", b.answers("ironclad") == 1 and b.answers("stealth") == 0)
	var list: Array = b.coming_threats(2)
	_check("coming threats say what's missing", list.size() == 2 and list[0].wave == 22 and list[0].missing == ["stealth"])
	b.wave = 30
	b.endless = true
	_check("they go round again after the last", not b.coming_threats(1).is_empty())
	_check("other maps have none yet", Battle.new(GameData.load_all("pond")).coming_threats(1).is_empty())
	for w in range(1, 41):
		var counts: Dictionary = b.wave_counts(w)
		var total := 0
		for t in counts:
			total += counts[t]
		_check("wave %d's forecast matches what comes" % w, total == b.WaveBuilder.spawn_order(b.cfg.waves, b.enemy_types, w).size())
