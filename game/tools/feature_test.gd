## Checks the late game, frost, combos, new creatures, castes and abilities with the real data.
##   godot --headless --path game --script res://tools/feature_test.gd    # must print FEATURE OK
extends SceneTree

const Battle = preload("res://scripts/core/battle.gd")
const Effects = preload("res://scripts/core/effects.gd")
const GameData = preload("res://scripts/core/game_data.gd")
const Bot = preload("res://scripts/core/bot.gd")
const Tips = preload("res://scripts/game/tips.gd")
const Goals = preload("res://scripts/core/goals.gd")
const Sound = preload("res://scripts/game/sound.gd")
const Honeycomb = preload("res://scripts/core/honeycomb.gd")
const HexMap = preload("res://scripts/core/hex_map.gd")

const DT := 0.05

var failures := 0


func _initialize() -> void:
	for test in ["_test_comb", "_test_fusion", "_test_gods", "_test_freeze", "_test_combos", "_test_traits",
			"_test_creatures", "_test_bosses", "_test_castes", "_test_abilities", "_test_colony", "_test_maps", "_test_hex", "_test_nests", "_test_events", "_test_boss_nest", "_test_crossings",
			"_test_chain_and_focus", "_test_guards", "_test_orchard_creatures", "_test_endless",
			"_test_captain", "_test_spread", "_test_gifts", "_test_difficulty",
			"_test_trails", "_test_pond_creatures", "_test_save", "_test_sounds",
			"_test_masteries", "_test_mastery_effects", "_test_weather", "_test_fan_and_waxworks", "_test_lure",
			"_test_tunnels", "_test_garden_creatures", "_test_challenges", "_test_damage",
			"_test_champions", "_test_martyr_and_lookout", "_test_goals",
			"_test_jobs", "_test_centers", "_test_amber", "_test_tips"]:
		call(test)
	print("FEATURE OK" if failures == 0 else "FEATURE FAIL: %d" % failures)
	quit(0 if failures == 0 else 1)


func _check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


## A battle in an empty wave, with plenty of everything. A far-off enemy keeps the wave going.
func _battle(wave: int = 19, map: String = "meadow"):
	var b = Battle.new(GameData.load_all(map))
	b.wax = 100000
	b.lives = 1000
	for k in b.essence:
		b.essence[k] = 100000
	b.wave = wave
	b.weather_types = {}  # clear skies; _test_weather sets its own
	b.send_captain(Vector2(0.1, 12.9))  # out of the way
	b.start_wave()
	b.spawn_queue.clear()
	return b


func _add(b, type: String, dist: float, traits: Array = [], lane: int = 0) -> Dictionary:
	b._spawn({"type": type, "traits": traits}, dist, lane)
	return b.enemies[-1]


func _run(b, seconds: float) -> void:
	for k in roundi(seconds / DT):
		b.step(DT)


## A hive on tree 0 with the given cells, grown to the full comb if more than 7 are given.
func _hive(b, tree: int, caste: String, cells: Array) -> Dictionary:
	b.build_hive(tree, caste)
	if cells.size() > 7:
		while b.hives[tree].level < b.max_level():
			b.upgrade(tree)
	for c in b.hives[tree].pollen:
		b.hives[tree].pollen[c] = 10000.0
	for k in cells.size():
		b.paint(tree, k, cells[k])
	return b.hives[tree]


const R := "red"
const P := "purple"
const G := "green"
const B := "blue"
## Center cluster 0-3 plus 7-9; second 4-6 plus 15-17; third 11-13.
const THREE := [R, R, R, R, P, P, P, R, R, R, "", G, G, G, "", P, P, P, ""]


func _test_comb() -> void:
	var inner := [[1, 2, 3, 4, 5, 6], [0, 2, 6], [0, 1, 3], [0, 2, 4], [0, 3, 5], [0, 4, 6], [0, 1, 5]]
	for c in 7:
		_check("inner neighbors of %d" % c, Honeycomb.NEIGHBORS[c].filter(func(n): return n < 7) == inner[c])
	for c in 19:
		var want := 6 if c < 7 else (3 if c % 2 == 1 else 4)
		_check("cell %d has %d neighbors" % [c, want], Honeycomb.NEIGHBORS[c].size() == want)
	var b = _battle()
	_hive(b, 0, "sting", [])
	_check("starts with 7 cells", b.hives[0].cells.size() == 7 and not b.can_paint(0, 7, ""))
	for k in int(b.cfg.honeycomb.full_comb_level):
		b.upgrade(0)
	_check("grows to 19 cells", b.hives[0].cells.size() == 19)


func _test_spread() -> void:
	var b = _battle()
	var h := _hive(b, 0, "sting", [R, R, R, "", "", P, P])
	b.infuse(0, 0, "Fang")
	b.paint(0, 3, R)
	_check("a special spreads to a cell added to its cluster", h.infusions[0].cells.size() == 4 and b.infusion_at(0, 3) == 0)
	b.paint(0, 3, P)
	_check("and shrinks when one is taken away", h.infusions.size() == 1 and h.infusions[0].cells.size() == 3)
	b.paint(0, 2, P)
	_check("until too few are left", h.infusions.is_empty())


func _test_fusion() -> void:
	var b = _battle()
	var h := _hive(b, 0, "sting", [R, R, R, R, P, P, P])
	b.infuse(0, 0, "Fang")
	var base: float = b.specials.red_Fang.dps
	_check("one special isn't fused", h.infusions[0].links == 0 and is_equal_approx(h.infusions[0].data.dps, base))
	b.infuse(0, 4, "Shell")
	_check("touching specials fuse", h.infusions[0].links == 1 and h.infusions[0].data.dps > base and h.infusions[1].data.air)
	b.paint(0, 4, "")
	_check("breaking one ends the fusion", h.infusions.size() == 1 and is_equal_approx(h.infusions[0].data.dps, base))


func _test_gods() -> void:
	var b = _battle()
	for t in 2:
		var h := _hive(b, t, "sting", THREE)
		for cell in [0, 4, 12]:
			_check("infuse %d" % cell, b.infuse(t, cell, "Fang"))
		_check("three specials fuse", h.fused == 3)
	_check("first hive is the red god", b.hives[0].god == "red")
	_check("only one of each god", b.hives[1].god == "")
	var e := _add(b, "beetle", 30.0)
	var hidden := _add(b, "wasp", 25.0, ["stealth"])
	_run(b, 4.2)
	_check("the god reaches across the map", e.hp < e.max_hp)
	_check("the god reaches hidden enemies", hidden.hp < hidden.max_hp)
	b.sell(0)
	_check("selling the god passes the title on", b.hives[1].god == "red")
	b.paint(1, 12, "")
	_check("losing a special loses the title", b.hives[1].god == "")
	for c in [P, G, B]:
		var b2 = _battle()
		_hive(b2, 0, "sting", THREE.map(func(x): return c if x == R else (R if x == c else x)))
		for cell in [0, 4, 12]:
			b2.infuse(0, cell, "Shell")
		_check(c + " god", b2.hives[0].god == c)
		var e2 := _add(b2, "badger", 30.0)
		_run(b2, 4.2)
		_check(c + " god acts", e2.hp < e2.max_hp)


func _test_freeze() -> void:
	var b = _battle()
	_hive(b, 0, "swarm", [B, B, B, B])
	_check("chill reads well", "freeze" in b.describe_attack(0))
	var e := _add(b, "badger", 4.0)
	e["cc"] = 1.0
	_run(b, 2.2)
	_check("stings freeze", e.freeze_t > 0.0)
	e["freeze_t"] = 1.0  # it may be about to thaw
	var at: float = e.dist
	b.step(DT)
	_check("frozen means still", e.dist == at)
	for kind in b.essence_kinds():
		var b2 = _battle()
		_hive(b2, 0, "sting", [R, "", "", "", B, B, B])
		b2.infuse(0, 4, kind)
		var t := _add(b2, "badger", 3.5)
		t["cc"] = 1.0
		var froze := false
		for k in 160:
			b2.step(DT)
			froze = froze or t.freeze_t > 0.0
		_check("blue %s freezes" % kind, froze)


func _test_combos() -> void:
	for key in ["green+red", "blue+purple", "blue+red", "blue+green"]:
		var b = _battle()
		var colors: PackedStringArray = key.split("+")
		_hive(b, 0, "sting", [colors[0], colors[1]])
		var e := _add(b, "shellback", 4.5, ["armored"])
		var shy := _add(b, "wasp", 4.0, ["stealth"])
		shy["hp"] = 1000.0
		var fired := false
		for k in 40:
			b.step(DT)
			for ev in b.events:
				if ev.kind == "combo" and ev.combo == key:
					fired = true
					match key:
						"blue+red":
							_check("Crack breaks armor and shield", Effects.effective_armor(e) == 0.0 and e.shield == 0.0)
						"blue+green":
							_check("Scent reveals", not Effects.is_hidden(shy))
						"green+red":
							_check("Blast hits both", shy.hp < 1000.0)
			b.events.clear()
		_check(key + " fires", fired)


func _test_traits() -> void:
	var b = _battle()
	var e := _add(b, "beetle", 1.0, ["regrowing"])
	e["hp"] = 20.0
	_run(b, 1.0)
	_check("regrowing heals", e.hp > 20.0)
	Effects.burn(e, 0.1, 2.0, false)
	var before: float = e.hp
	_run(b, 1.0)
	_check("burn stops regrowing", e.hp < before)
	var f := _add(b, "cicada", 1.0, ["fireproof"])
	_check("fireproof", not Effects.burn(f, 5.0, 1.0, true) and Effects.poison(f, 1.0, 5, 1.0, true))
	var t := _add(b, "wasp", 1.0, ["toxinproof"])
	_check("toxin-proof", not Effects.poison(t, 5.0, 5, 1.0, true) and Effects.burn(t, 1.0, 1.0, true))

	var b2 = _battle()
	_hive(b2, 0, "sting", [])
	var c := _add(b2, "cricket", 4.0, ["burrowing"])
	c["speed"] = 0.0
	c["hp"] = 1000.0
	c["burrow_clock"] = c.burrow_up
	_run(b2, 1.0)
	_check("nothing hits it underground", c.hp == 1000.0 and Effects.is_under(c))
	Effects.surface(c, 1.0)
	_run(b2, 0.5)
	_check("surfacing exposes it", c.hp < 1000.0)
	b2.build_hive(7, "scout")
	c["surface_t"] = 0.0
	c["burrow_clock"] = c.burrow_up
	b2.sell(0)
	before = c.hp
	_run(b2, 0.2)
	_check("a Scout digs it up", c.hp < before)


func _test_creatures() -> void:
	var b = _battle()
	var herder := _add(b, "herder", 2.0)
	var hurt := _add(b, "badger", 2.0)
	hurt["hp"] = 100.0
	_run(b, 1.0)
	_check("herder heals others", hurt.hp > 104.0 and herder.hp == herder.max_hp)

	b = _battle()
	var hop := _add(b, "hopper", 0.0)
	_run(b, 4.1)
	_check("grasshopper leaps", hop.dist > 4.1 * hop.speed + 2.0)
	b = _battle()
	hop = _add(b, "hopper", 0.0)
	for k in 90:
		Effects.slow(hop, "t", 0.1, 1.0, true)
		b.step(DT)
	_check("slow stops leaps", hop.dist < 4.5 * hop.speed)

	b = _battle()
	var sb := _add(b, "shellback", 0.0)
	Effects.deal(sb, 30.0, true)
	_check("shield soaks", sb.hp == sb.max_hp and is_equal_approx(sb.shield, 10.0))
	_run(b, 4.5)
	_check("shield grows back", sb.shield == sb.shield_max)

	b = _battle()
	_hive(b, 0, "sting", [])
	_add(b, "raider", 4.0)
	_run(b, 1.1)
	_check("raider stops a hive", b.hives[0].stun_t > 0.0)
	for k in 5:
		_add(b, "raider", 3.0)
	_run(b, 3.5)
	_check("the hive recovers, and more raiders can't stop it right away", b.hives[0].stun_t <= 0.0)

	b = _battle()
	_add(b, "dragonfly", 0.0, ["flying"])
	_run(b, 13.0)
	_check("dragonfly drops 4 ants", b.enemies.size() == 5)


func _test_bosses() -> void:
	for pair in [[10, "badger"], [20, "hornet_queen"], [30, "goliath"], [40, "badger"]]:
		var b = Battle.new(GameData.load_all())
		b.wave = pair[0] - 1
		b.start_wave()
		var found: Array = b.spawn_queue.filter(func(s): return s.type == pair[1])
		_check("one %s on wave %d" % [pair[1], pair[0]], found.size() == 1)
		if pair[0] == 40:
			_check("repeat bosses are tougher", found[0].hp_mult > 5.0)
	var b2 = _battle()
	var boss := _add(b2, "badger", 5.0)
	Effects.root(boss, 1.0)
	_check("bosses shrug off holds", boss.root_t < 0.5)
	var had: int = b2.essence.Shell
	boss["hp"] = 0.0
	b2.step(DT)
	_check("bosses drop extra essence", b2.essence.Shell == had + int(b2.enemy_types.badger.essence_count))


func _test_castes() -> void:
	var b = _battle()
	_hive(b, 0, "burst", [])
	var crowd := []
	for k in 9:
		crowd.append(_add(b, "badger", 4.5, ["stealth"]))
	b.step(DT)
	_check("burst hits 6, hidden or not", crowd.filter(func(e): return e.hp < e.max_hp).size() == 6)

	b = _battle()
	_hive(b, 1, "lance", [])  # tree 1 sits just above the first straight
	crowd = []
	for k in 8:
		crowd.append(_add(b, "badger", 9.9, ["flying"]))
	b.step(DT)
	_check("lance pierces 3 more", crowd.filter(func(e): return e.hp < e.max_hp).size() == 4)

	b = _battle()
	_hive(b, 0, "sting", [])
	var rate: float = b.hive_rate(0)
	for t in b.trees.size():
		if t > 0 and b.trees[t].distance_to(b.trees[0]) <= float(b.castes.nurse.boost_radius):
			b.build_hive(t, "nurse")
	_check("a tree is close enough to nurse", b.hives.size() > 1)
	_check("nurse speeds up neighbors", is_equal_approx(b.hive_rate(0), rate * float(b.castes.nurse.boost_rate)))


## Every ability without the hives, so they don't sting what a test looks at.
func _able(b):
	for id in b.abilities:
		b.abilities[id].erase("caste")
	return b


func _test_abilities() -> void:
	var b = Battle.new(GameData.load_all())
	_check("locked at first", not b.use_ability("caltrops", Vector2(5, 3)))
	b = _battle()
	for id in b.abilities:
		var a: Dictionary = b.abilities[id]
		_check("%s needs its hive" % id, not b.is_ability_unlocked(id) and b.ability_from(a.caste) == id)
		b.build_hive(0, a.caste)
		b.upgrade(0)
		_check("%s needs the level" % id, not b.is_ability_unlocked(id))
		b.upgrade(0)
		_check("%s comes from its hive" % id, b.is_ability_unlocked(id))
		b.sell(0)
		_check("%s goes with it" % id, not b.is_ability_unlocked(id))
	b = _able(_battle())
	_check("caltrops need the path", not b.use_ability("caltrops", Vector2(5, 6)))
	_check("caltrops drop", b.use_ability("caltrops", Vector2(5, 3.2)))
	_check("caltrops cool down", not b.use_ability("caltrops", Vector2(6, 3)))
	for k in 15:
		_add(b, "beetle", 4.0)
	_run(b, 2.0)
	var hit: Array = b.enemies.filter(func(e): return e.hp < e.max_hp)
	_check("caltrops hit 12 and are spent", hit.size() == 12 and b.traps.is_empty())

	var e := _add(b, "beetle", 15.0)
	b.use_ability("smoke", e.pos)
	_run(b, 1.0)
	_check("smoke turns enemies back", e.dist < 15.0)
	var moth := _add(b, "badger", 20.0, ["flying"])
	b.use_ability("strike", moth.pos)
	_check("strike hits flyers", moth.hp < moth.max_hp)


func _test_colony() -> void:
	var b = _battle()
	_hive(b, 0, "sting", [])
	var before := {"rate": b.hive_rate(0), "damage": b.hive_damage(0), "forage": b.pollen_per_trip()}
	var lives: int = b.lives
	for id in b.colony_types:
		var cost: int = b.colony_cost(id)
		var wax: int = b.wax
		_check("buy " + id, b.buy_colony(id) and b.wax == wax - cost)
		_check(id + " costs more next time", b.colony_cost(id) > cost)
	_check("brood speeds hives up", b.hive_rate(0) > before.rate)
	_check("stingers add damage", b.hive_damage(0) > before.damage)
	_check("foragers carry more", b.pollen_per_trip() > before.forage)
	_check("jelly adds lives", b.lives > lives)
	_able(b).use_ability("caltrops", b.path.position_at(5.0))
	_check("drills shorten cooldowns", b.ability_cd.caltrops < float(b.abilities.caltrops.cooldown))
	for k in 20:
		b.buy_colony("brood")
	_check("power upgrades have a limit", b.colony.brood == int(b.colony_types.brood.max_level) and b.colony_cost("brood") == -1)
	b.wax = 0
	_check("can't buy without wax", not b.buy_colony("jelly"))


func _test_hex() -> void:
	for cell in [Vector2i(0, 0), Vector2i(5, 3), Vector2i(12, 8), Vector2i(27, 15)]:
		_check("hex %s round trip" % cell, HexMap.cell_at(HexMap.center(cell) + Vector2(0.2, -0.2)) == cell)
		for n in HexMap.neighbors(cell):
			_check("hex %s neighbor %s is one apart" % [cell, n], is_equal_approx(HexMap.center(cell).distance_to(HexMap.center(n)), 1.0))
	var m := HexMap.compile({"name": "test", "tiles": [
		"N # # . .",
		" . . # . .",
		". . T # Q",
		" . s r . .",
	], "saplings": {"1,3": 4}})
	_check("a hex path runs from nest to queen", m.path[0] == [0.0, 0.0] and m.path[-1] == [4.0, snappedf(2 * HexMap.H, 0.001)])
	_check("hex trees, saplings and flowers", m.trees.size() == 1 and m.saplings.size() == 1 and m.saplings[0][2] == 4
		and Vector2(m.saplings[0][0], m.saplings[0][1]).is_equal_approx(HexMap.center(Vector2i(1, 3))) and m.flowers[0][2] == "red")
	var b = _battle()
	_check("the Meadow is a hex map", not b.hex_cells.is_empty())
	var spot: Vector2 = b.plant_spot(Vector2(14.3, 1.6))
	_check("planting snaps to a hex", spot == HexMap.center(HexMap.cell_at(Vector2(14.3, 1.6))))
	_check("no planting on the path", b.plant_problem(b.path.position_at(5.0)) != "")
	var t: int = b.plant(Vector2(14.3, 1.6))
	_check("a planted tree stands in its hex", t >= 0 and b.trees[t] == spot)


## A hex map with three nests: two open later, and their trails join on the way to the queen.
func _test_nests() -> void:
	var m := HexMap.compile({"name": "nests", "size": [12, 6], "nests": {"0,5": 3, "6,0": 5}, "tiles": [
		". . . . . . N . . . . .",
		" . . . . . . # . . . . .",
		"N # # # # # # # # # # Q",
		" . . . # . . . . . . . .",
		". . . . # . . . . . . .",
		" N # # # . . . . . . . .",
	]})
	m = GameData.trails_of(m)
	_check("one trail per nest", m.trails.size() == 3)
	var waves: Array = m.trails.map(func(t): return t.from_wave)
	waves.sort()
	_check("each nest opens on its wave", waves == [0, 3, 5])
	_check("the longest trail comes first", m.trails[0].points.size() >= 2 and m.trails[0].from_wave == 3)
	var data := GameData.load_all()
	data.map = m
	var b = Battle.new(data)
	var path = b.path
	for l in 3:
		_check("trail %d ends at the queen" % l, path.position_at(path.length, l).distance_to(HexMap.center(Vector2i(11, 2))) < 0.01)
	for l in [1, 2]:
		var j: float = path.joins[l][0]
		_check("trail %d joins the first" % l, j > path.start(l) and j < path.length)
		_check("and runs with it from there", path.position_at(j + 1.0, l).is_equal_approx(path.position_at(j + 1.0, 0)))
		_check("but not before", path.position_at(j - 1.0, l).distance_to(path.position_at(j - 1.0, 0)) > 0.5)
		_check("each stretch counts once", path.own_end(l) == j)
	var all: float = path.coverage(Vector2(6, 2), 100.0)
	var want: float = path.length + path.own_end(1) - path.start(1) + path.own_end(2) - path.start(2)
	_check("coverage counts every stretch once", absf(all - want) < 0.2)
	b.lives = 1000
	for n in [2, 4, 6]:
		b.wave = n - 1
		b.state = "build"
		b.start_wave()
		var used := {}
		for s in b.spawn_queue:
			used[int(s.nest)] = true
		_check("wave %d uses %d trails" % [n, b.open_trails(n).size()], used.size() == b.open_trails(n).size())


## A small hex map with a switch between two routes, a burrow on the upper one, obstacles to clear
## and events on set waves.
## The switch picks the loop over the top or the straight way along the bottom; the burrow cuts
## across the loop.
const EVENTS_MAP := {"name": "events", "tiles": [
	". . # # # # # # # # . .",
	" . . # . . . . . . # . .",
	". . # . . . . . . # . .",
	" . . # . . S x o . # . .",
	". . O . . . . . . O . .",
	" . . G . . b T . . # . .",
	"N # # G # # # # # # # Q",
	], "switches": {"5,3": {"gates": [["2,5"], ["3,6"]]}}, "burrows": {"2,4": {"to": "9,4"}},
	"under": {"6,3": "tree", "7,3": "flower:red"},
	"events": [
		{"id": "thorns", "name": "Bramble", "at": "6,3", "when": {"pay": {"wax": 100}}, "do": [{"clear": "6,3"}]},
		{"id": "stone", "name": "Stone", "at": "7,3", "when": {"pay": {"wax": 100}}, "do": [{"clear": "7,3"}]},
		{"id": "plug", "name": "Plug the burrow", "at": "2,4", "when": {"pay": {"wax": 50}}, "do": [{"plug": "2,4"}]},
		{"id": "flood", "when": {"wave": 3}, "warn": "Water rises", "do": [{"set_tile": "4,2", "to": "water"}]},
		{"id": "gate", "when": {"wave": 4}, "do": [{"set_switch": "5,3", "to": 1}, {"message": "The gate swings"}]},
	]}


func _events_battle():
	var data := GameData.load_all()
	data.map = GameData.trails_of(HexMap.compile(EVENTS_MAP.duplicate(true)))
	return Battle.new(data)


func _test_events() -> void:
	var m := HexMap.compile(EVENTS_MAP.duplicate(true))
	_check("every route is a trail", m.trails.size() == 3)
	_check("walkers take the burrow, flyers the path", m.routes[0]["00"] == [0, 1])
	_check("a plugged burrow sends walkers along the path", m.routes[0]["01"] == [1, 1])
	_check("the switch sends everyone the other way", m.routes[0]["10"] == [2, 2] and m.routes[0]["11"] == [2, 2])
	var b = _events_battle()
	var path = b.path
	var hole := HexMap.center(Vector2i(5, 4))
	_check("walkers go underground", path.lanes[0].points.size() > 2 and path.nearest(hole).gap < 0.1)
	_check("where nothing reaches them", path.coverage(hole, 0.4, 0.05, [0]) < 0.01 and path.in_tunnel(path.nearest(hole).dist, 0))
	_check("flyers go over the top", path.coverage(HexMap.center(Vector2i(5, 0)), 0.4, 0.05, [1]) > 0.3)
	_check("the burrow is a shortcut", path.start(0) > path.start(1) + 5.0)
	_check("trails from one nest share their start", path.parts[0][1] > 1.5 and path.shared(path.start(0) + 1.0, 0, 1))
	_check("distances convert between them", is_equal_approx(path.dist_on(path.start(0) + 1.0, 0, 1), path.start(1) + 1.0))
	_check("they part before the burrow", is_nan(path.dist_on(path.start(0) + path.parts[0][1] + 1.0, 0, 1)))
	_check("trails in use", b.active_lanes() == [0, 1])
	_check("a burrow adds no path to cover", absf(b.cover(Vector2(6, 3), 100.0) - (path.length - path.start(1))) < 0.2)
	# Insects pick their trail as they come out
	b.wax = 10000
	b.lives = 1000
	b.weather_types = {}
	b.send_captain(Vector2(0.1, 0.1))  # out of the way
	b.start_wave()
	b.spawn_queue = [{"type": "ant", "traits": [], "nest": 0}, {"type": "wasp", "traits": ["flying"], "nest": 0}]
	b.spawn_timer = 0.0
	_run(b, 1.2)
	_check("a walker takes the burrow", b.enemies.size() >= 1 and b.enemies[0].lane == 0)
	_check("a flyer takes the path", b.enemies.size() >= 2 and b.enemies[1].lane == 1)
	# A pool on one trail's start catches insects on the other
	var e: Dictionary = b.enemies[0]
	b._place(e, path.start(0) + 0.8)
	b.zones.append({"id": 999, "dist": path.start(1) + 0.8, "lane": 1, "half": 2.0, "t": 0.3, "tick": 0.0, "hive": -1,
		"velocity": 0.0, "data": {"kind": "pool", "effect": "burn", "dps": 5.0}})
	_run(b, 0.1)
	_check("a pool reaches both trails at the start", e.burn_t > 0.0)
	# Switches
	var s: int = b.switch_at(Vector2i(5, 3))
	_check("the switch is found", s == 0)
	_check("it flips during a wave", b.flip(s) and b.toggle_state[0] == 1)
	_check("walkers already out keep their trail", e.lane == 0)
	_check("new insects take the new route", b.lane_for(0, false) == 2 and b.lane_for(0, true) == 2)
	_check("then it needs a rest", b.flip_problem(s) != "" and not b.flip(s))
	_check("the trees' coverage follows the switch", b.active_lanes() == [2])
	while b.state == "wave":
		b.step(DT)
	_check("between waves it flips freely", b.flip(s) and b.flip(s) and b.flip(s) and b.toggle_state[0] == 0)
	# Paying to clear
	var bramble: Dictionary = b.event_at(Vector2i(6, 3))
	var trees: int = b.trees.size()
	var wax: int = b.wax
	_check("the bramble can be paid for", not bramble.is_empty() and b.pay_problem(bramble) == "" and b.pay(bramble))
	_check("it costs its price", b.wax == wax - 100)
	_check("and hides a tree", b.trees.size() == trees + 1 and b.hex_cells[Vector2i(6, 3)] == "tree" and b.is_tree_ready(trees))
	_check("a hive can go there", b.build_hive(trees))
	_check("it's paid for once", b.event_at(Vector2i(6, 3)).is_empty())
	var stone: Dictionary = b.event_at(Vector2i(7, 3))
	_check("each clearing costs more", b.pay_cost(stone).wax == 125)
	var flowers: int = b.flowers.size()
	b.pay(stone)
	_check("the stone hides a flower", b.flowers.size() == flowers + 1 and b.flowers[-1].color == "red")
	_check("trees nearby forage from it", b.tree_links[trees].any(func(l): return l.flower == flowers))
	_check("the hive's bees go there too", b.hives[trees].links.any(func(l): return l.flower == flowers))
	var plug: Dictionary = b.event_at(Vector2i(2, 4))
	b.pay(plug)
	_check("a plugged burrow", b.is_plugged(Vector2i(9, 4)) and b.lane_for(0, false) == 1)
	b.wax = 0
	_check("paying needs the wax", b.pay_problem({"id": "x", "pay": {"wax": 10}, "do": []}) != "")
	# Events on set waves, forecast a wave ahead
	_check("the forecast warns of the flood", b.map_news(3) == ["Water rises"] and b.map_news(2).is_empty())
	b.events.clear()
	b.wave = 2
	b.start_wave()
	_check("the water rises on its wave", b.hex_cells[Vector2i(4, 2)] == "water" and b.fired.has("flood"))
	_check("and says so", b.events.any(func(ev): return ev.kind == "map" and ev.text == "Water rises"))
	_check("nothing grows in it", b.plant_problem(HexMap.center(Vector2i(4, 2))) != "")
	while b.state == "wave":
		b.step(DT)
	b.start_wave()
	_check("a wave can set a switch", b.toggle_state[0] == 1 and b.events.any(func(ev): return ev.kind == "map" and ev.text == "The gate swings"))
	_check("insects follow it that wave", b.spawn_queue.all(func(q): return b.lane_for(q.nest, "flying" in q.traits) == 2))
	# The bot and saving
	var c = _events_battle()
	c.endless = true
	c.lives = 500
	_play(c, 2)
	_check("the bot pays for what helps", c.fired.has("thorns") or c.fired.has("plug") or c.fired.has("stone"))
	var copy: Dictionary = bytes_to_var(var_to_bytes(c.save_state()))
	var d = _events_battle()
	d.load_state(copy)
	_check("map changes come back", d.hex_cells == c.hex_cells and d.trees == c.trees and d.toggle_state == c.toggle_state
		and d.flowers == c.flowers and d.fired == c.fired)
	_play(c, 6)
	_play(d, 6)
	_check("a loaded map game goes on the same", var_to_str(c.save_state()) == var_to_str(d.save_state()))


func _test_boss_nest() -> void:
	var b = Battle.new(GameData.load_all("thicket"))
	_check("the Thicket sends bosses from the west nest", b.boss_nest >= 0 and b.nest_routes[b.boss_nest].from_wave == 0)
	b.wave = 9
	b.start_wave()
	var bosses: Array = b.spawn_queue.filter(func(s): return b.enemy_types[s.type].get("boss", false))
	_check("a boss wave has a boss", not bosses.is_empty())
	_check("every boss comes from that nest", bosses.all(func(s): return s.nest == b.boss_nest))
	_check("the rest still take turns", b.spawn_queue.any(func(s): return s.nest != b.boss_nest))
	_check("maps without it take turns", Battle.new(GameData.load_all("pond")).boss_nest == -1)


## Hex crossings, tunnel tiles and the Garden's seasons.
func _test_crossings() -> void:
	# A path that loops back over itself: straight through the crossing, never around it
	var m := {"name": "loop", "tiles": [
		". . . . . . . .",
		" . . . # # . . .",
		". . . # . # . .",
		" N # + # # # . .",
		". . # . . . . .",
		" . # . . . . . .",
		". Q . . . . . .",
	]}
	var c := HexMap.compile(m.duplicate(true))
	_check("a crossing compiles", HexMap.problems.is_empty())
	var route := HexMap._route(Vector2i(0, 3), Vector2i(1, 6), c.hex.cells, [], [], true)
	var x := route.find(Vector2i(2, 3))
	_check("the walk goes through the crossing twice", route.count(Vector2i(2, 3)) == 2)
	_check("and straight through it", x > 0 and HexMap.straight_on(route[x - 1], route[x]) == route[x + 1])
	var plain := m.duplicate(true)
	plain.tiles[3] = " N # # # # # . ."
	var short := HexMap._route(Vector2i(0, 3), Vector2i(1, 6), HexMap.compile(plain).hex.cells, [], [], true)
	_check("without one the walk cuts the loop", short.size() < route.size() - 4)
	# Tunnel tiles become tunnels on the trail
	var g := GameData.load_all("garden")
	var b = Battle.new(g)
	_check("the Garden has two tunnels from its tiles", b.path.tunnels.size() == 2)
	var mid: float = (b.path.tunnels[0][0] + b.path.tunnels[0][1]) * 0.5
	_check("on tunnel hexes", b.hex_cells.get(HexMap.cell_at(b.path.position_at(mid)), "") == "tunnel")
	_check("its loop isn't cut at the crossing", b.path.length > 55.0)
	# Seasons: flowers change color on a wave, announced a wave before
	_check("summer is forecast", b.map_news(8).any(func(t): return "Summer" in t))
	var before: Array = b.flowers.map(func(f): return f.color)
	b.wave = 7
	b.start_wave()
	var after: Array = b.flowers.map(func(f): return f.color)
	_check("summer changes flowers' colors", after.size() == before.size() and before != after)
	for color in ["red", "purple", "green", "blue", "amber"]:
		_check("every color still grows (%s)" % color, color in after)


func _test_maps() -> void:
	for id in GameData.MAPS:
		var b = Battle.new(GameData.load_all(id))
		var size: Vector2 = b.map_size
		for t in b.trees.size():
			var p: Vector2 = b.trees[t]
			var name := "%s tree %d" % [id, t]
			_check(name + " is on the map, off the path", Rect2(0.3, 0.3, size.x - 0.6, size.y - 0.6).has_point(p) and b.path.distance_to(p) >= 0.85)
			_check(name + " covers some path", b.tree_coverage[t] >= 2.5)
			_check(name + " can forage two colors", b.pollen_rates(t).size() >= 2)
			for u in t:
				_check(name + " has room", p.distance_to(b.trees[u]) >= 1.4)
		for f in b.flowers:
			_check("%s flower %s is off the path" % [id, f.pos], b.path.distance_to(f.pos) >= 0.75)
			for p in b.trees:
				_check("%s flower %s isn't in a tree" % [id, f.pos], p.distance_to(f.pos) >= 0.8)


func _test_chain_and_focus() -> void:
	var b = _battle()
	_hive(b, 0, "static", [])
	var crowd := []
	for k in 8:
		crowd.append(_add(b, "badger", 4.5 + 0.1 * k))
	b.step(DT)
	_check("static hits its target and 4 more", crowd.filter(func(e): return e.hp < e.max_hp).size() == 5)

	b = _battle()
	_hive(b, 0, "focus", [])
	var e := _add(b, "badger", 4.0)
	e["speed"] = 0.0
	b.step(DT)
	var first: float = e.max_hp - e.hp
	_run(b, 15.0)
	_check("focus ramps up to its limit", is_equal_approx(b.ramp_mult(0), float(b.castes.focus.ramp_max)))
	var before: float = e.hp
	_run(b, 0.5)
	_check("a later sting hurts more", before - e.hp > first * 3.0)
	var bigger := _add(b, "hornet_queen", 4.0)
	_run(b, 1.0)
	_check("focus stays on its target", bigger.hp == bigger.max_hp)
	e["hp"] = 0.0
	_run(b, 0.55)
	_check("focus starts over on a new target", b.ramp_mult(0) < 2.0 and bigger.hp < bigger.max_hp)


func _test_guards() -> void:
	var b = _able(_battle())
	_check("guards stand on the path", b.use_ability("guards", b.path.position_at(10.0)))
	var wasp := _add(b, "wasp", 9.5)
	var flyer := _add(b, "moth", 9.5, ["flying"])
	var ahead := _add(b, "wasp", 10.5)
	_run(b, 3.0)
	_check("guards stop walkers", is_equal_approx(wasp.dist, 10.0))
	_check("guards don't stop flyers or those past them", flyer.dist > 12.0 and ahead.dist > 12.0)
	for k in 30:
		_add(b, "beetle", 10.0)
	_run(b, 1.0)
	_check("a crowd tires them out", b.guards.is_empty() and wasp.dist > 10.0)


func _test_orchard_creatures() -> void:
	var b = _battle()
	var slug := _add(b, "slug", 5.0)
	var near := _add(b, "beetle", 4.0)
	var far := _add(b, "beetle", 1.0)
	_run(b, 1.0)
	_check("slime speeds up those just behind", near.dist - 4.0 > (far.dist - 1.0) * 1.3)
	Effects.burn(slug, 1.0, 5.0, true)
	_run(b, 0.2)
	_check("burning dries the slime", near.haste_t <= 0.0)

	b = _battle()
	var rhino := _add(b, "rhino", 0.0)
	var slowed := _add(b, "rhino", 0.0)
	for k in 110:
		Effects.slow(slowed, "t", 0.01, 1.0, true)
		b.step(DT)
	_check("rhino charges", rhino.dist > 5.5 * rhino.speed + 1.5)
	_check("slow stops charges", slowed.dist < 5.5 * rhino.speed + 0.1)

	for frozen in [false, true]:
		b = _battle()
		_hive(b, 0, "sting", [])
		var bomb := _add(b, "bombardier", 4.5)
		if frozen:
			Effects.freeze(bomb, 2.0, 1.0)
		bomb["hp"] = 0.0
		b.step(DT)
		_check("bombardier stops hives unless frozen", (b.hives[0].stun_t > 0.0) != frozen)

	var meadow = Battle.new(GameData.load_all("meadow"))
	var orchard = Battle.new(GameData.load_all("orchard"))
	for id in ["gnat", "slug", "rhino", "bombardier"]:
		_check(id + " only lives in the Orchard", orchard.wave_counts(20).has(id) and not meadow.wave_counts(20).has(id))
	for m in [meadow, orchard]:
		for rule in m.cfg.waves.mix:
			var total := 0.0
			for t in rule.shares:
				total += rule.shares[t]
			_check("wave %d shares add to 1" % rule.from_wave, is_equal_approx(total, 1.0))


func _test_endless() -> void:
	var b = Battle.new(GameData.load_all())
	_check("endless needs a win", not b.keep_going())
	b.wave = b.stage_waves() - 1
	b.start_wave()
	b.spawn_queue.clear()
	b.step(DT)
	_check("the last wave wins", b.state == "won")
	_check("then play can go on", b.keep_going() and b.start_wave() and b.wave == b.stage_waves() + 1)
	b.spawn_queue.clear()
	b.step(DT)
	_check("endless waves end in a build phase", b.state == "build")


func _test_captain() -> void:
	var b = _battle()
	_check("the captain has to be earned", not b.send_captain(Vector2(5, 3)) and b.summon_progress() == [0, 3])
	b.wax = 100000
	for k in 3:
		b.build_hive(k, ["sting", "sting", "bomb"][k])
		b.upgrade(k)
		b.upgrade(k)
	_check("two hives of one type count once", b.summon_progress() == [2, 3] and not b.can_summon())
	b.build_hive(3, "lance")
	b.upgrade(3)
	_check("and hives have to be upgraded enough", not b.can_summon())
	b.upgrade(3)
	_check("the captain stays on the map", b.can_summon() and not b.send_captain(Vector2(-1, 3)) and not b.has_captain())
	_check("it comes from the queen", b.send_captain(Vector2(5, 3)) and b.has_captain() and b.captain.pos == b.path.position_at(b.path.length))
	b.state = "build"
	b.idle(1.0)
	_check("and flies between waves too", is_equal_approx(b.captain.pos.distance_to(b.path.position_at(b.path.length)), float(b.captain_type.speed)))
	b.state = "wave"
	for k in 4:
		b.sell(k)
	_check("it stays when they're sold", b.has_captain())
	var far := _add(b, "badger", 20.0)
	b.captain["pos"] = b.path.position_at(5.0)
	_check("the captain takes orders", b.send_captain(b.path.position_at(9.0)))
	_run(b, 0.5)
	_check("it flies there, not at once", is_equal_approx(b.captain.pos.distance_to(b.path.position_at(5.0)), 0.5 * float(b.captain_type.speed)))
	_run(b, 4.0)
	_check("and arrives", b.captain.pos.distance_to(b.path.position_at(9.0)) < 0.01)
	var e := _add(b, "badger", 9.0)
	b.step(DT)
	_check("it stings only what's near", e.hp < e.max_hp and far.hp == far.max_hp)
	var weak: float = b.captain_damage()
	for k in 6:
		_add(b, "mantis", 9.0)["hp"] = 0.0
	b.step(DT)
	_check("kills nearby level it up", b.captain.level >= 1 and b.captain_damage() > weak)
	b._train_captain(1e9)
	_check("levels have a limit", b.captain.level == int(b.captain_type.max_level))


func _test_gifts() -> void:
	var b = Battle.new(GameData.load_all())
	b.lives = 1000
	for id in b.gift_types:
		_check(id + " isn't on offer yet", not b.take_gift(id))
	b.wave = 4
	b.start_wave()
	b.spawn_queue.clear()
	b.step(DT)
	_check("wave 5 brings 3 different gifts", b.offer.size() == 3 and b.offer[0] != b.offer[1] and b.offer[1] != b.offer[2] and b.offer[0] != b.offer[2])
	var first: String = b.offer[0]
	_check("take one", b.take_gift(first) and b.gifts == [first] and b.offer.is_empty())
	_hive(b, 0, "sting", [])
	b.wax = 100000
	b.build_hive(0, "sting")
	# What one cell of a color adds, without changing the hive
	var cells := func(color: String, stat: String) -> float:
		b.hives[0].jobs = {stat: [1.0, b.honey_types[color].boost]}
		var out: float = b.job(0, stat)
		b.hives[0].jobs = {}
		return out
	var stats := func(): return {
		"rate": b.hive_rate(0), "damage": b.hive_damage(0), "forage": b.pollen_per_trip(), "range": b.hive_range(0),
		"hive_cost": b.hive_cost(), "cell_cost": b.cell_cost(), "infuse_cost": b.infuse_cost("Fang"),
		"burn": cells.call(R, "damage"), "poison": cells.call(G, "venom"),
		"cold": cells.call(B, "slow"), "coat": cells.call("amber", "rate"), "captain": b.captain_damage(),
		"lives": b.lives, "essence": b.essence.Fang, "kill_wax": b.colony_mult("kill_wax"), "cooldown": b.colony_mult("cooldown")}
	for id in b.gift_types:
		if id == first:
			continue
		var before: Dictionary = stats.call()
		b.offer = [id]
		_check("take " + id, b.take_gift(id))
		var after: Dictionary = stats.call()
		for k in before:
			_check("%s changes only its stat (%s)" % [id, k], (before[k] != after[k]) == (k == b.gift_types[id].stat))
	b._offer_gifts()
	_check("each gift comes once", b.offer.is_empty())


func _test_difficulty() -> void:
	var lives := {}
	var budget := {}
	for id in ["easy", "normal", "hard"]:
		var b = Battle.new(GameData.load_all("meadow", id))
		lives[id] = b.lives
		budget[id] = b.WaveBuilder.budget(b.cfg.waves, 20) * b.WaveBuilder.health(b.cfg.waves, 20)
	_check("harder means fewer lives", lives.easy > lives.normal and lives.normal > lives.hard)
	_check("harder means bigger waves", budget.easy < budget.normal and budget.normal < budget.hard)


func _test_trails() -> void:
	var b = _battle(19, "pond")
	var path = b.path
	_check("the first trail is the longer one", path.lanes[1].start > 0.0)
	_check("both trails end at the queen", path.position_at(path.length, 0) == path.position_at(path.length, 1))
	var merge: float = path.joins[0][1]
	_check("they join", merge > path.lanes[1].start and merge < path.length and is_equal_approx(path.joins[1][0], merge))
	for d in [merge, merge + 3.0, path.length - 1.0]:
		_check("and stay together at %.1f" % d, path.position_at(d, 0).distance_to(path.position_at(d, 1)) < 0.01)
	_check("but are apart before", path.position_at(merge - 2.0, 0).distance_to(path.position_at(merge - 2.0, 1)) > 2.0)
	_check("the shared part counts once", absf(path.coverage(Vector2(14, 6), 100.0) - (path.length + merge - path.lanes[1].start)) < 0.2)
	_check("nearest finds the second trail", path.nearest(Vector2(4, 2.2)).lane == 1)
	_check("nothing grows in water", b.plant_problem(b.water[0].pos) != "")

	b = Battle.new(GameData.load_all("pond"))
	b.lives = 1000
	b.wave = b.trail_from[1] - 2
	b.start_wave()
	_check("one trail at first", b.spawn_queue.all(func(s): return int(s.nest) == 0))
	b.state = "build"
	b.start_wave()
	var second: int = b.spawn_queue.filter(func(s): return s.nest == 1).size()
	_check("then half take the second", absi(second * 2 - b.spawn_queue.size()) <= 1)
	_run(b, 3.0)
	var on_second: Array = b.enemies.filter(func(e): return e.lane == 1)
	_check("they walk it", not on_second.is_empty() and on_second.all(func(e): return path.position_at(e.dist, 1) == e.pos))

	b = _able(_battle(19, "pond"))
	_check("guards stand on the second trail", b.use_ability("guards", path.position_at(8.0, 1)) and b.guards[0].lane == 1)
	var there := _add(b, "wasp", 7.5, [], 1)
	var elsewhere := _add(b, "wasp", 7.5, [], 0)
	_run(b, 1.0)
	_check("and hold only that trail", absf(there.dist - 8.0) < 0.1 and elsewhere.dist > 8.5)


func _test_pond_creatures() -> void:
	var b = _battle(19, "pond")
	_add(b, "badger", 0.0)
	_hive(b, 1, "nurse", [])
	var link: Dictionary = b.hives[1].links[0]
	_run(b, 1.0)
	var m := _add(b, "mosquito", 10.0, ["flying"])
	m["hp"] = 5.0
	m["pos"] = b.worker_position(1, 0)
	m["act_cd"] = 0.0
	b._behave(DT)
	_check("a Mosquito drains a worker and heals", link.t == 0.0 and m.hp > 5.0)

	b = _battle(19, "pond")
	_add(b, "badger", 0.0)
	var w := _add(b, "flatworm", 20.0, [], 1)
	w["hp"] = 0.0
	b._remove_dead()
	var halves: Array = b.enemies.filter(func(e): return e.type == "halfworm")
	_check("a Flatworm splits on its own trail", halves.size() == 2 and halves.all(func(e): return e.lane == 1))
	for h in halves:
		h["hp"] = 0.0
	b._remove_dead()
	_check("and each half splits again", b.enemies.filter(func(e): return e.type == "wormbit").size() == 4)

	for center in ["", R]:
		b = _battle(19, "pond")
		_hive(b, 1, "sting", [] if center == "" else [R])
		var rate: float = b.hive_rate(1)
		var s := _add(b, "spider", 0.0)
		s["pos"] = b.trees[1]
		s["act_cd"] = 0.0
		b._behave(DT)
		_check("a Spider webs the hive", b.hives[1].web_t > 0.0)
		_check("red honey burns the web off" if center == R else "the web halves its rate",
			is_equal_approx(b.hive_rate(1), rate if center == R else rate * 0.5))
	b = Battle.new(GameData.load_all("pond"))
	_check("the Bullfrog comes instead of the Badger", b.wave_counts(10).has("bullfrog") and not b.wave_counts(10).has("badger"))


## A game saved after wave 7, written out and read back, must go on exactly like the original.
func _test_save() -> void:
	var b = Battle.new(GameData.load_all("pond"))
	b.endless = true
	b.lives = 500
	for k in b.essence:
		b.essence[k] = 200
	_play(b, 5)
	b.plant(Bot.best_plant_spot(b))
	_play(b, 7)
	_check("a save has planted trees and a gift", b.planted > 0 and not b.gifts.is_empty())
	var copy: Dictionary = bytes_to_var(var_to_bytes(b.save_state()))
	var c = Battle.new(GameData.load_all("pond"))
	c.load_state(copy)
	_check("trees come back", c.trees == b.trees and c.tree_ready == b.tree_ready)
	_play(b, 11)
	_check("playing on doesn't change the save", copy.wave == 7)
	_play(c, 11)
	_check("a loaded game goes on the same", var_to_str(b.save_state()) == var_to_str(c.save_state()))
	c.start_wave()
	_check("no save in the middle of a wave", c.save_state().is_empty())


func _play(b, until: int) -> void:
	while b.wave < until and b.state == "build":
		Bot.act(b, "split+auto+plant+mortar")
		b.start_wave()
		while b.state == "wave":
			b.step(DT)
		b.events.clear()


func _test_sounds() -> void:
	for id in Sound.SOUNDS:
		var samples: PackedFloat32Array = Sound.mix(Sound.SOUNDS[id])
		var peak := 0.0
		var jump := 0.0
		for k in samples.size():
			peak = maxf(peak, absf(samples[k]))
		for k in [0, samples.size() - 1]:
			jump = maxf(jump, absf(samples[k]))
		_check("sound %s is audible and doesn't clip (%.2f)" % [id, peak], peak > 0.05 and peak < 1.0)
		_check("sound %s starts and ends silent" % id, jump < 0.01)


## A hive of `caste` on tree 0 that has picked mastery k.
func _mastered(b, caste: String, k: int) -> Dictionary:
	var h := _hive(b, 0, caste, [])
	while h.level < int(b.cfg.hive.mastery_level):
		b.upgrade(0)
	b.master(0, k)
	return h


## A spot on the path near tree 0.
func _near(b) -> float:
	return b.path.nearest(b.trees[0]).dist


func _test_masteries() -> void:
	var b = _battle()
	for caste in b.castes:
		_check("%s has two masteries" % caste, b.masteries.get(caste, []).size() == 2)
		for m in b.masteries[caste]:
			for key in m.get("mult", {}):
				_check("%s %s multiplies a number it has" % [caste, key], b.castes[caste].has(key))
		for k in 2:
			b = _battle()
			_check("%s takes mastery %d" % [caste, k], _mastered(b, caste, k).mastery == k)
			_add(b, "beetle", _near(b))
			_run(b, 2.0)  # every mastery runs without errors
			_check("%s describes it" % caste, b.masteries[caste][k].name in b.describe_attack(0))
	b = _battle()
	_hive(b, 0, "sting", [])
	_check("too early to master", not b.master(0, 0))
	for k in int(b.cfg.hive.mastery_level):
		b.upgrade(0)
	var wax: int = b.wax
	var spent: int = b.hives[0].spent
	var reach: float = b.hive_range(0)
	_check("mastering costs wax", b.master(0, 1) and b.wax == wax - b.mastery_cost() and b.hives[0].spent == spent + b.mastery_cost())
	_check("Long flight reaches farther", is_equal_approx(b.hive_range(0), reach * 1.25))
	_check("it's for good", not b.master(0, 0))
	_hive(b, 1, "sting", [])
	_check("other hives keep their numbers", is_equal_approx(b.hive_range(1), reach))


func _test_mastery_effects() -> void:
	var b = _battle()
	_mastered(b, "scout", 0)
	var e := _add(b, "beetle", _near(b))
	e.hp = e.max_hp * 0.15 + b.hive_damage(0)
	var boss := _add(b, "badger", _near(b))
	b._sting(0, e, b.hive_damage(0))
	_check("Coup sting finishes weak insects", e.hp <= 0.0)
	boss.hp = boss.max_hp * 0.1 + 1.0
	b._sting(0, boss, 1.0)
	_check("but not bosses", boss.hp > 0.0)

	b = _battle()
	_mastered(b, "swarm", 0)
	e = _add(b, "beetle", _near(b), ["armored"])
	b._sting(0, e, 4.0)
	_check("Needle stings ignore armor", is_equal_approx(e.hp, e.max_hp - 4.0))

	b = _battle()
	_mastered(b, "bomb", 1)
	e = _add(b, "beetle", _near(b))
	_run(b, 0.1)
	_check("Concussive wax stops insects", e.root_t > 0.0)

	b = _battle()
	_mastered(b, "focus", 1)
	var one := _add(b, "beetle", _near(b))
	var two := _add(b, "beetle", _near(b))
	for k in 60:
		b._ramp_up(0, one)
	b._ramp_up(0, two)
	_check("Quick study keeps half the build-up", b.hives[0].focus_n == 8)

	b = _battle()
	_hive(b, 1, "sting", [])
	_mastered(b, "nurse", 1)
	b.trees[1] = b.trees[0]
	_check("Pollen kitchen boosts foraging", is_equal_approx(b.nurse_boost(1, "boost_forage"), 1.5) and b.nurse_boost(1) > 1.0)


func _test_weather() -> void:
	var b = Battle.new(GameData.load_all())
	var seen := {}
	for n in range(1, 400):
		var w: String = b.weather_for(n)
		_check("no weather on wave %d" % n, w == "" or (n >= int(b.cfg.weather.from_wave) and n % int(b.cfg.weather.never_on) != 0))
		_check("the forecast holds", w == b.weather_for(n))
		seen[w] = true
	_check("every kind of weather comes", seen.size() == b.weather_types.size() + 1)
	var stats := ["forage", "burn", "poison", "cold", "range", "rate", "speed", "flyer_speed"]
	for id in b.weather_types:
		for key in b.weather_types[id].effects:
			_check("%s changes something real: %s" % [id, key], key in stats)
	b = _battle()
	b.weather_types = GameData.load_all().weather
	var walker := _add(b, "wasp", 2.0)
	var flyer := _add(b, "moth", 2.0, ["flying"])
	_run(b, 1.0)
	var walked: float = walker.dist
	var flown: float = flyer.dist
	b.weather = "wind"
	_run(b, 1.0)
	_check("wind leaves walkers alone", is_equal_approx(walker.dist - walked, walked - 2.0))
	_check("wind slows flyers", is_equal_approx(flyer.dist - flown, (flown - 2.0) * 0.7))
	b.weather = "rain"
	_check("rain weakens burns and foraging", is_equal_approx(b.colony_mult("burn"), 0.7) and is_equal_approx(b.colony_mult("forage"), 0.6))
	b.enemies.clear()
	_run(b, 0.1)
	_check("weather ends with the wave", b.state == "build" and b.weather == "")


func _test_fan_and_waxworks() -> void:
	var b = _battle(18)
	_hive(b, 0, "fan", [R])
	var at := _near(b)
	var flyer := _add(b, "moth", at + 0.1, ["flying"])
	var crowd := []
	for k in 10:
		crowd.append(_add(b, "beetle", at))
	b.step(DT)
	_check("the fan blows flyers down", flyer.grounded_t > 0.0)
	_check("it has a cap", crowd.filter(func(e): return e.hp < e.max_hp).size() == 5)

	b = _battle(18)
	_check("two Waxworks at most", b.build_hive(0, "waxworks") and b.build_hive(1, "waxworks") and not b.build_hive(2, "waxworks"))
	b.upgrade(0)
	_check("levels raise the income", b.wax_income(0) > b.wax_income(1))
	while b.hives[0].level < 3:
		b.upgrade(0)
	b.master(0, 1)
	var wax: int = b.wax
	var lives: int = b.lives
	b.step(DT)
	_check("the wave pays out", b.wax == wax + Battle.WaveBuilder.wave_bonus(b.cfg.waves, b.wave) + b.wax_income(0) + b.wax_income(1))
	_check("the pantry gives a life", b.lives == lives + 1)
	b.pantry_lives = 10
	b.state = "build"
	b.start_wave()
	b.spawn_queue.clear()
	b.step(DT)
	_check("but only so many", b.lives == lives + 1)


func _test_lure() -> void:
	var b = _able(_battle())
	var ahead := _add(b, "beetle", 11.5)
	var behind := _add(b, "beetle", 8.5)
	var boss := _add(b, "badger", 10.0)
	var flyer := _add(b, "moth", 10.0, ["flying"])
	_check("a Lure goes on the path", not b.use_ability("lure", Vector2(0.1, 0.1)) and b.use_ability("lure", b.path.position_at(10.0)))
	_run(b, 3.9)
	_check("it gathers walkers", absf(ahead.dist - 10.0) < 0.01 and absf(behind.dist - 10.0) < 0.01)
	_check("bosses and flyers walk on", boss.dist > 10.5 and flyer.dist > 10.5)
	_run(b, 1.0)
	_check("then lets go", ahead.dist > 10.0 and b.lures.is_empty())
	b = _able(_battle())
	for k in 30:
		_add(b, "wasp", 10.0)
	b.use_ability("lure", b.path.position_at(10.0))
	_check("it has a cap", b.lures[0].ids.size() == 15)


func _test_tunnels() -> void:
	var b = _battle(19, "garden")
	for t in b.path.tunnels:
		_check("a tunnel is on the path", t[0] > 0.0 and t[1] > t[0] and t[1] < b.path.length)
	var from: float = b.path.tunnels[0][0]
	var inside := _add(b, "beetle", from + 2.0)
	_add(b, "badger", 0.0)
	_check("an insect in a tunnel can't be reached", Effects.is_under(inside) and b._within(inside.pos, 1.0, 9).is_empty())
	_check("not even by a Scout", b._pick_target(inside.pos, "first", 1.0, true, true) == null)
	Effects.reveal(inside, 5.0, true)
	_check("or by revealing it", Effects.is_under(inside))
	_able(b)
	_check("nothing can be dropped in there", b.ability_problem("caltrops", inside.pos) != "" and b.ability_problem("caltrops", b.path.position_at(5.0)) == "")
	b._place(inside, float(b.path.tunnels[0][1]) + 0.1)
	_check("it can be reached once it's out", not Effects.is_under(inside))
	var mid: Vector2 = b.path.position_at(from + 2.5)
	_check("tunnels don't count as coverage", b.path.coverage(mid, 1.0) < 0.1)


func _test_garden_creatures() -> void:
	var b = _battle(19, "garden")
	var c := _add(b, "centipede", 5.0)
	var calm: float = Effects.speed_factor(c)
	c["hp"] = c.max_hp * 0.5
	_check("a hurt Centipede runs faster", is_equal_approx(Effects.speed_factor(c), calm * 1.6))

	var j := _add(b, "jewel", 5.0)
	_check("a Jewel Beetle can burn once", Effects.burn(j, 5.0, 3.0, false) and not Effects.burn(j, 5.0, 3.0, false))
	_check("then another color gets through", Effects.slow(j, "x", 0.3, 1.0, false) and not Effects.slow(j, "x", 0.3, 1.0, false))
	_check("and the first works again", Effects.burn(j, 5.0, 3.0, false))
	_check("stings always do", Effects.deal(j, 5.0, true) == 5.0)

	b = _battle(19, "garden")
	var ant := _add(b, "bullant", 5.0)
	var near := _add(b, "wasp", 5.0)
	var far := _add(b, "wasp", 14.0)
	_run(b, 1.0)
	_check("a calm Bull Ant does nothing", near.haste_t <= 0.0)
	Effects.deal(ant, 1.0, false)
	b._behave(DT)
	_check("a hurt one rallies those near it", near.haste_t > 0.0 and far.haste_t <= 0.0)
	near["haste_t"] = 0.0
	Effects.root(ant, 1.0)
	b._behave(DT)
	_check("unless it's held", near.haste_t <= 0.0)

	b = _battle(19, "garden")
	var hog := _add(b, "hedgehog", 5.0)
	hog["act_cd"] = 0.0
	b._behave(DT)
	var at: float = hog.dist
	_check("a curled Hedgehog shrugs off stings", is_equal_approx(Effects.deal(hog, 10.0, true), 1.0))
	_check("but not burns", is_equal_approx(Effects.deal(hog, 10.0, false), 10.0))
	_run(b, 2.0)
	_check("and stays put", is_equal_approx(hog.dist, at))
	_run(b, 2.0)
	_check("then walks on", hog.dist > at)
	b = Battle.new(GameData.load_all("garden"))
	_check("the Hedgehog comes on wave 10", b.wave_counts(10).has("hedgehog"))


func _challenge(id: String):
	var b = Battle.new(GameData.load_all("meadow", "normal", id))
	b.wax = 100000
	return b


func _test_challenges() -> void:
	var plain = Battle.new(GameData.load_all())
	for id in GameData.load_all().challenges:
		var b = _challenge(id)
		Bot.act(b, "split+auto+bomb")
		_check("%s starts" % id, b.start_wave())
		_run(b, 2.0)
	var b = _challenge("small")
	for t in 5:
		b.build_hive(t)
	_check("Small colony stops at 4 hives", b.hives.size() == 4)
	b.sell(0)
	_check("selling makes room", b.build_hive(0))
	b = _challenge("oldways")
	_check("Old ways has only the first three kinds of hive", not b.build_hive(0, "lance") and b.build_hive(0, "sting"))
	b = _challenge("alone")
	_check("On their own has no Captain", not b.send_captain(Vector2(5, 5)))
	b.wave = 4
	b.start_wave()
	_check("or abilities", not _able(b).use_ability("caltrops", b.path.position_at(5.0)))
	b.spawn_queue.clear()
	b.step(DT)
	_check("or gifts", b.state == "build" and b.offer.is_empty())
	b = _challenge("night")
	_check("Moonless night hides insects of every kind", b.wave_trait_counts(9).keys().filter(func(k): return k.begins_with("stealth ")).size() >= 3)
	b = _challenge("iron")
	_check("Iron season has only Ironclad beetles", b.wave_trait_counts(9)["ironclad beetle"] == b.wave_counts(9)["beetle"])
	b = _challenge("storms")
	_check("Stormy season always has weather", range(1, 41).all(func(n): return b.weather_for(n) != ""))
	b = _challenge("lean")
	_check("Lean flowers quarters the pollen", is_equal_approx(b.pollen_per_trip(), plain.pollen_per_trip() / 4.0))
	b = _challenge("giants")
	b.start_wave()
	_check("Giants have twice the health", _add(b, "wasp", 1.0).max_hp == 40.0)
	_check("but not the bosses", _add(b, "badger", 1.0).max_hp == 1200.0)


## Everything the hives, Captain and abilities do must be credited to someone.
func _test_damage() -> void:
	var b = Battle.new(GameData.load_all())
	b.weather_types = {}
	b.endless = true
	b.lives = 100000
	b.captain["summoned"] = true
	_play(b, 12)
	var total := 0.0
	for v in b.dealt.values():
		total += v
	var health := 0.0
	for type in b.killed:
		health += float(b.enemy_types[type].health) * b.killed[type]
	_check("damage adds up to at least the health of what died", total >= health * 0.999)
	_check("and nobody is missing a name", not b.dealt.has(""))
	_check("some went to the Captain and hives", b.dealt.get("captain", 0.0) > 0.0 and b.dealt.keys().any(func(k): return k is int))
	var i: int = b.hives.keys()[0]
	var share: Array = b.damage_share(i)
	_check("a hive knows its share", share[0] > 0.0 and share[1] > 0.0 and share[1] < 1.0)
	b.sell(i)
	_check("a sold hive's damage is kept", is_equal_approx(b.dealt.sold, share[0]) and not b.dealt.has(i))


func _champion(b, kind: String, type: String = "wasp", dist: float = 5.0) -> Dictionary:
	b._spawn({"type": type, "traits": [], "champion": kind, "health": 500.0}, dist)
	return b.enemies[-1]


func _test_champions() -> void:
	var b = Battle.new(GameData.load_all())
	var found := range(1, 41).filter(func(n): return not b.champion_for(n).is_empty())
	_check("some waves have a champion, but not all", found.size() > 3 and found.size() < 30)
	_check("never early or on a fifth wave", found.all(func(n): return n >= 6 and n % 5 != 0))
	b.wave = found[0] - 1
	b.start_wave()
	_check("it is in the wave", b.spawn_queue.filter(func(s): return s.has("champion")).size() == 1)
	var other = Battle.new(GameData.load_all())
	_check("the same seed brings the same one", other.champion_for(found[0]) == b.champion_for(found[0]))

	b = _battle()
	var e := _champion(b, "thick")
	_check("a champion has its own health and lives", e.max_hp == 500.0 and e.lives == 5)
	_check("Ironclad is armored", is_equal_approx(Effects.deal(e, 10.0, true), 4.0))
	_check("Swift is fast", is_equal_approx(_champion(b, "swift").speed, 2.25))
	e = _champion(b, "stubborn")
	Effects.root(e, 1.0)
	_check("Stubborn shrugs off holds", is_equal_approx(e.root_t, 0.25))
	e = _champion(b, "mending")
	e["hp"] = 100.0
	Effects.tick(e, 1.0, 0.6, {})
	_check("Mending heals", is_equal_approx(e.hp, 115.0))
	Effects.burn(e, 1.0, 5.0, false)
	Effects.tick(e, 1.0, 0.6, {})
	_check("unless it burns", e.hp < 115.0)

	b = _battle()
	e = _champion(b, "banner")
	var near := _add(b, "wasp", 5.0)
	b._behave(DT)
	_check("Rallying hurries those near it", near.haste_t > 0.0 and e.haste_t <= 0.0)
	near["haste_t"] = 0.0
	Effects.root(e, 1.0)
	b._behave(DT)
	_check("unless it's held", near.haste_t <= 0.0)

	b = _battle()
	b.cfg.waves.erase("kill_wax")
	e = _champion(b, "brood")
	var wax: int = b.wax
	var fang: int = b.essence.Fang
	e["hp"] = 0.0
	b._remove_dead()
	_check("Brooding bursts into Mantlings", b.enemies.filter(func(x): return x.type == "mantling").size() == 6)
	_check("stopping one pays", b.wax == wax + 54 and b.essence.Fang == fang + 11 and b.champions_stopped == 1)
	var lives: int = b.lives
	b.enemies.clear()
	_champion(b, "swift", "wasp", b.path.length - 0.01)
	b.step(DT)
	_check("and letting it through costs more", b.lives == lives - 5)


func _test_martyr_and_lookout() -> void:
	var b = _battle()
	b.build_hive(0, "martyr")
	var h: Dictionary = b.hives[0]
	h.pollen["red"] = 2.0
	h.pollen["blue"] = 1.0
	_check("a Martyr pays in its most common pollen", b._spend_pollen(0) == 1.0 and h.pollen.red == 1.0)
	b._spend_pollen(0)
	b._spend_pollen(0)
	_check("down to nothing", h.pollen.red == 0.0 and h.pollen.blue == 0.0)
	_check("then its stings are weak", is_equal_approx(b._spend_pollen(0), 0.33))
	b = _battle()
	b.build_hive(0, "sting")
	var reach: float = b.hive_range(0)
	var hurt: float = b.hive_damage(0)
	var spot := -1
	for t in range(1, b.trees.size()):
		if b.is_tree_ready(t) and (spot < 0 or b.trees[t].distance_to(b.trees[0]) < b.trees[spot].distance_to(b.trees[0])):
			spot = t
	var look: Dictionary = _hive(b, spot, "lookout", [])
	_check("a Lookout lends reach", is_equal_approx(b.hive_range(0), reach * 1.2))
	_check("but not to itself", is_equal_approx(b.hive_range(spot), 3.5))
	while look.level < 3:
		b.upgrade(spot)
	b.master(spot, 1)
	_check("Spotters adds damage", is_equal_approx(b.hive_damage(0), hurt * 1.2))
	b.sell(spot)
	_check("selling it ends both", is_equal_approx(b.hive_range(0), reach) and is_equal_approx(b.hive_damage(0), hurt))


func _test_goals() -> void:
	var data := GameData.load_all()
	var b = Battle.new(data)
	var p := Goals.new_profile()
	var s := Goals.stats(b, p, {})
	for id in data.goals:
		for k in data.goals[id].get("min", {}).keys() + data.goals[id].get("max", {}).keys():
			_check("goal %s asks for a real stat" % id, s.has(k))
	_check("a new game reaches none", Goals.check(data.goals, b, p, {}).is_empty())
	b.wave = 20
	b.state = "won"
	for t in 4:
		b.build_hive(t)
	b.most_hives = 4
	var got := Goals.check(data.goals, b, p, {"meadow": 20})
	_check("a clean win with few hives reaches three", got.size() == 3 and "win" in got and "flawless" in got and "few" in got)
	_check("each only once", Goals.check(data.goals, b, p, {"meadow": 20}).is_empty())
	s = Goals.stats(b, p, {"meadow": 30, "pond_hard+small": 21, "orchard": 19})
	_check("records are read", s.maps_won == 2 and s.hard_won == 1 and s.challenges_won == 1)
	for t in b.enemy_types:
		p.kills[t] = 500
	got = Goals.check(data.goals, b, p, {})
	_check("kills count over all games", "guide" in got and "kills" in got)


## Every cell adds its color's job, whatever the center is.
func _test_jobs() -> void:
	var b = _battle()
	var h := _hive(b, 0, "sting", [])
	var was := {"damage": b.hive_damage(0), "rate": b.hive_rate(0), "range": b.hive_range(0)}
	b.paint(0, 1, R)
	b.paint(0, 2, "amber")
	b.paint(0, 3, P)
	_check("red adds power", is_equal_approx(b.hive_damage(0), was.damage * (1.0 + b.honey_types.red.per_cell)))
	_check("amber adds speed", is_equal_approx(b.hive_rate(0), was.rate * (1.0 + b.honey_types.amber.per_cell)))
	_check("purple adds reach", is_equal_approx(b.hive_range(0), was.range * (1.0 + b.honey_types.purple.per_cell)))
	b.paint(0, 4, G)
	b.paint(0, 5, B)
	var e := _add(b, "beetle", 5.0)
	var moth := _add(b, "moth", 5.0, ["flying"])
	b._apply_honey(0, e)
	b._apply_honey(0, moth)
	_check("green adds venom", e.poison_t > 0.0)
	Effects.tick(e, DT, 0.6, {})
	_check("blue slows", is_equal_approx(e.slow, b.honey_types.blue.per_cell))
	_check("neither reaches flyers", moth.poison_t <= 0.0 and moth.slows.is_empty())
	_check("an empty center has no main honey", h.honey.center == "" and h.honey.ranks.size() == 5)
	b.paint(0, 0, G)
	b.paint(0, 6, R)
	_check("the center's color ranks first, then the most cells", h.honey.ranks.slice(0, 2) == [G, R])
	var full := int(b.cfg.honeycomb.full_cells)
	for k in 7:
		b.paint(0, k, R)
	_check("cells past the first few add less", is_equal_approx(b.job(0, "damage"),
		b.honey_types.red.per_cell * (full + (7 - full) * float(b.cfg.honeycomb.rest_share))))


## What the center does, for each of the four hives with their own and for the rest.
func _test_centers() -> void:
	var b = _battle()
	for caste in b.castes:
		for color in b.honey_types:
			for tier in [1, 2, 3]:
				var text: String = b.describe_center(caste, color, tier)
				_check("%s %s %d is described" % [caste, color, tier], text != "" and not "{" in text)
	var hive := func(caste: String, color: String):
		var made = _battle()
		_hive(made, 0, caste, [color])
		return made
	b = hive.call("sting", R)
	var h: Dictionary = b.hives[0]
	var e := _add(b, "badger", 5.0)
	var power := []
	for n in range(1, 9):
		h["shots"] = n
		power.append(b._center_power(0, e))
	_check("a Haymaker is every 4th sting", power == [1.0, 1.0, 1.0, 2.5, 1.0, 1.0, 1.0, 2.5])
	b = hive.call("sting", "amber")
	h = b.hives[0]
	var wait := 0.0
	for n in range(1, 4):
		h["shots"] = n
		wait += b._reload(0, _add(b, "badger", 5.0))
	_check("a Flurry takes as long as three stings", is_equal_approx(wait, 3.0 / b.hive_rate(0)))
	b = hive.call("sting", G)
	e = _add(b, "badger", 5.0)
	e["poison_stacks"] = 5
	b._center_after(0, e)
	_check("a Blister pops and starts over", e.hp < e.max_hp and e.poison_stacks == 0)
	b = hive.call("sting", P)
	e = _add(b, "badger", 5.0)
	var next := _add(b, "badger", 5.5)
	_check("a Skewer goes on to one more", b._center_after(0, e).size() == 1 and next.hp < next.max_hp)
	next["hp"] = next.max_hp
	next["stealth"] = true
	next["reveal_t"] = 0.0
	b._center_after(0, e)
	_check("but not to a hidden one", next.hp == next.max_hp)
	for color in ["amber", P]:
		b = hive.call("bomb", color)
		e = _add(b, "badger", 5.0)
		next = _add(b, "badger", 6.4)
		b._center_after(0, e)
		_check("%s bombs hit more insects" % color, next.hp < next.max_hp)
	for color in [G, B]:
		b = hive.call("bomb", color)
		e = _add(b, "badger", 5.0)
		b._center_after(0, e)
		b._center_after(0, e)
		_check("%s bombs leave one puddle at a time" % color, b.zones.size() == 1)
		for n in 10:
			b.step(DT)
		_check("which works", e.poison_t > 0.0 if color == G else e.slow > 0.2)
	b = hive.call("scout", R)
	e = _add(b, "badger", 5.0)
	var fresh: float = b._center_power(0, e)
	e["hp"] = e.max_hp - 1.0
	_check("First blood is for unhurt insects", fresh == 2.0 and b._center_power(0, e) == 1.0)
	b = hive.call("scout", "amber")
	var slow: float = b._reload(0, e)
	e["hp"] = 0.0
	_check("a Quick kill reloads sooner", is_equal_approx(b._reload(0, e), slow * 0.5))
	b = hive.call("scout", G)
	e = _add(b, "badger", 5.0)
	b._apply_honey(0, e)
	_check("Plague spreads", e.poison_spread)
	b = hive.call("scout", B)
	e = _add(b, "badger", 5.0)
	e["cc"] = 1.0
	b._center_after(0, e)
	_check("a Pin holds", e.root_t > 0.0)
	e["root_t"] = 0.0
	b._center_after(0, e)
	_check("but not again at once", e.root_t <= 0.0)
	b = _battle()
	b.build_hive(0, "sting")
	var spot := -1
	for t in range(1, b.trees.size()):
		if b.is_tree_ready(t) and (spot < 0 or b.trees[t].distance_to(b.trees[0]) < b.trees[spot].distance_to(b.trees[0])):
			spot = t
	_hive(b, spot, "nurse", [])
	var plain := [b.hive_damage(0), b.hive_rate(0), b.hive_range(0)]
	b.paint(spot, 0, R)
	_check("red Nurse: power", b.hive_damage(0) > plain[0])
	b.paint(spot, 0, "amber")
	_check("amber Nurse: more speed", b.hive_rate(0) > plain[1])
	b.paint(spot, 0, P)
	_check("purple Nurse: reach", b.hive_range(0) > plain[2])
	b.paint(spot, 0, G)
	_check("green Nurse: venom", b.nurse_boost(0, "boost_venom") > 0.0)
	b.paint(spot, 0, B)
	_check("blue Nurse: cold", b.nurse_boost(0, "boost_slow") > 0.0)
	b.paint(spot, 0, "")
	_check("and nothing once it's emptied", [b.hive_damage(0), b.hive_rate(0), b.hive_range(0)] == plain)


func _test_amber() -> void:
	var b
	var e: Dictionary
	var next: Dictionary
	b = _battle()
	e = _add(b, "beetle", 5.0)
	_hive(b, 0, "sting", ["amber", "amber", "amber"])
	b.infuse(0, 0, "Fang")
	b._apply_specials(0, e)
	_check("Encase holds and exposes", e.root_t > 1.0 and is_equal_approx(e.vuln, 0.5))
	next = _add(b, "beetle", 5.0)
	b._apply_specials(0, next)
	_check("then has to recharge", next.root_t <= 0.0)

	b = _battle()
	e = _add(b, "wasp", 5.0)
	_hive(b, 0, "sting", ["amber", "red"])
	b._apply_combos(0, e)
	_check("Flare sets fires", e.burn_t > 0.0)
	b = _battle()
	e = _add(b, "wasp", 5.0)
	_hive(b, 0, "sting", ["amber", "blue"])
	b._apply_combos(0, e)
	_check("Glaze freezes", e.freeze_t > 0.0)
	e["freeze_t"] = 0.0
	b.hives[0].combo_cd.clear()
	b._apply_combos(0, e)
	_check("but not again at once", e.freeze_t <= 0.0)
	b = _battle()
	e = _add(b, "wasp", 5.0)
	_hive(b, 0, "sting", ["amber", "green"])
	b.cfg.waves.erase("kill_wax")
	b._apply_combos(0, e)
	var wax: int = b.wax
	e["hp"] = 0.0
	b._remove_dead()
	_check("Harvest pays 3 more wax", b.wax == wax + 7)
	b = _battle()
	e = _add(b, "hopper", 5.0)
	_hive(b, 0, "sting", ["amber", "purple"])
	b._apply_combos(0, e)
	e["act_cd"] = 0.0
	b._behave(DT)
	_check("Hush stops a Grasshopper leaping", is_equal_approx(e.dist, 5.0))
	e["hush_t"] = 0.0
	b._behave(DT)
	_check("until it wears off", e.dist > 5.0)
	for id in GameData.load_all().honey:
		for kind in b.essence_kinds():
			_check("%s + %s has a special" % [id, kind], b.specials.has(id + "_" + kind))
		_check("%s has a god" % id, b.gods.has(id))
		for other in GameData.load_all().honey:
			_check("%s + %s has a combo" % [id, other], id >= other or b.combos.has(id + "+" + other))


func _test_tips() -> void:
	var tips: Array = GameData.load_all().tips.tips
	var b = Battle.new(GameData.load_all())
	var done := {}
	_check("the first tip is to build", Tips.pick(tips, b, done).id == "build")
	b.build_hive(0)
	_check("then to start", Tips.pick(tips, b, done).id == "start" and done.has("build"))
	b.start_wave()
	b.spawn_queue.clear()
	_check("then nothing until there's pollen", Tips.pick(tips, b, done).is_empty())
	b.hives[0].pollen["red"] = 50.0
	_check("then honey", Tips.pick(tips, b, done).id == "honey")
	b.paint(0, 0, "red")
	_check("then more of it", Tips.pick(tips, b, done).id == "cluster")
	for t in tips:
		_check("tip %s is handled" % t.id, not Tips.is_done(t.id, Battle.new(GameData.load_all())))
