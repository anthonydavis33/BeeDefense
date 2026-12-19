## Pure battle state and rules, with no nodes and no drawing.
## The game renders it and the headless simulator drives it, so both share one set of rules.
## Step it with a fixed dt so results do not depend on frame rate.
extends RefCounted

const PathCurve = preload("res://scripts/core/path_curve.gd")
const WaveBuilder = preload("res://scripts/core/wave_builder.gd")
const Honeycomb = preload("res://scripts/core/honeycomb.gd")
const Effects = preload("res://scripts/core/effects.gd")

const TARGETING: Array[String] = ["first", "last", "strongest", "closest"]

var cfg: Dictionary
var enemy_types: Dictionary
var honey_types: Dictionary
var specials: Dictionary = {}  ## "<color>_<Essence>" -> special data
var trait_types: Dictionary
var combos: Dictionary = {}  ## "colorA+colorB" (sorted) -> border combo data
var castes: Dictionary = {}  ## hive castes (sting, bomb, scout), picked at build
var path
var map_size := Vector2.ZERO
var trees: Array[Vector2] = []
var tree_coverage: Array[float] = []
## First wave each tree can hold a hive (0 = from the start). Saplings and planted trees grow.
var tree_ready: Array[int] = []
## "tree" (on the map from the start), "sapling" (map sapling) or "planted"
var tree_kind: Array[String] = []
var planted := 0
var infusions_made: Dictionary = {}  ## essence kind -> infusions bought, for escalating costs
## per tree: [{flower, dist}], nearest first; the flowers a hive there would forage from
var tree_links: Array = []
## each: {pos, color}
var flowers: Array = []
var slow_cap := 0.6

## tree index -> {tree, level, spent, cooldown, targeting, cells, honey, pollen, links, infusions}
## infusions: [{cells, special, cooldown}]
var hives: Dictionary = {}
## each: {id, type, traits, armor, flying, hp, max_hp, dist, speed, pos, + Effects.new_status()}
var enemies: Array = []
## Pools and drifting clouds on the path: {id, special, dist, half, t, tick, velocity, air}
var zones: Array = []
var shells: Array = []  ## mortar shells in flight: {hive, pos, t}
var spawn_queue: Array = []
var spawn_timer := 0.0
var spawn_interval := 1.0

var wax := 0
var lives := 0
var essence: Dictionary = {}
var wave := 0  ## last wave started
var state := "build"  ## build | wave | lost | won
var endless := false  ## simulator keeps going past stage_waves
var first_leak_wave := 0
var leaks_this_wave := 0
var seen_types: Dictionary = {}
var seen_traits: Dictionary = {}
## Things the renderer may want to show; the consumer clears it.
var events: Array = []
var _next_id := 0
var _next_zone := 0


func _init(data: Dictionary) -> void:
	cfg = data.balance
	enemy_types = data.enemies
	honey_types = data.honey
	trait_types = data.get("traits", {})
	for k in data.get("specials", {}):
		if not str(k).begins_with("_"):
			specials[k] = data.specials[k]
	for k in data.get("combos", {}):
		if not str(k).begins_with("_"):
			combos[k] = data.combos[k]
	var cd: Dictionary = data.get("castes", {})
	for k in cd:
		if not str(k).begins_with("_"):
			castes[k] = cd[k]
	if castes.is_empty():
		castes["sting"] = {"name": "Sting", "desc": "", "cost_mult": 1.0, "range": float(cfg.hive.range),
			"damage_mult": 1.0, "rate_mult": 1.0, "air": true, "targeting": str(cfg.hive.targeting_default)}
	path = PathCurve.new(data.map.path)
	map_size = Vector2(data.map.size[0], data.map.size[1])
	for f in data.map.get("flowers", []):
		flowers.append({"pos": Vector2(f[0], f[1]), "color": str(f[2])})
	for h in honey_types.values():
		if h.has("slow_cap"):
			slow_cap = float(h.slow_cap)
	for t in data.map.trees:
		_add_tree(Vector2(t[0], t[1]), 0, "tree")
	for t in data.map.get("saplings", []):
		_add_tree(Vector2(t[0], t[1]), int(t[2]), "sapling")
	wax = int(cfg.start.wax)
	lives = int(cfg.start.lives)
	for id in enemy_types:
		if enemy_types[id].essence != "":  # hatchlings drop none
			essence[enemy_types[id].essence] = 0


func _add_tree(p: Vector2, ready_wave: int, kind: String) -> void:
	trees.append(p)
	tree_coverage.append(path.coverage(p, hive_range()))
	tree_links.append(_links_for(p))
	tree_ready.append(ready_wave)
	tree_kind.append(kind)


func _links_for(p: Vector2) -> Array:
	var near: Array = []
	for k in flowers.size():
		var d := p.distance_to(flowers[k].pos)
		if d <= float(cfg.forage.range):
			near.append({"flower": k, "dist": d})
	near.sort_custom(func(a, b): return a.dist < b.dist)
	return near.slice(0, int(cfg.forage.max_flowers))


# --- Queries -----------------------------------------------------------------

func stage_waves() -> int:
	return int(cfg.stage_waves)


func hive_cost(caste: String = "sting") -> int:
	return roundi(float(cfg.hive.cost) * float(castes[caste].cost_mult))


## Range of hive `i`'s caste, or the base sting range (used for tree coverage and auras).
func hive_range(i: int = -1) -> float:
	if i >= 0 and hives.has(i):
		return float(castes[hives[i].caste].range)
	return float(cfg.hive.range)


func caste_of(i: int) -> Dictionary:
	return castes[hives[i].caste]


func is_aimed(i: int) -> bool:
	return hives.has(i) and castes[hives[i].caste].has("blast_radius")


## Can hive i's mortar aim at p? It must be in range.
func can_aim(i: int, p: Vector2) -> bool:
	return is_aimed(i) and trees[i].distance_to(p) <= hive_range(i)


## Default mortar aim: the path point in range whose blast covers the most path (bends).
func default_aim(i: int) -> Vector2:
	var c: Dictionary = castes[hives[i].caste]
	var best := trees[i]
	var best_cov := -1.0
	var d := 0.0
	while d <= path.length:
		var p: Vector2 = path.position_at(d)
		if trees[i].distance_to(p) <= float(c.range):
			var cov: float = path.coverage(p, float(c.blast_radius), 0.1)
			if cov > best_cov + 0.01:
				best_cov = cov
				best = p
		d += 0.25
	return best


func max_level() -> int:
	return cfg.hive.level_costs.size()


func cell_cost() -> int:
	return int(cfg.honeycomb.cell_cost)


func essence_kinds() -> Array:
	return cfg.honeycomb.infuse_cost.keys()


## Escalates with each infusion of that essence already bought.
func infuse_cost(kind: String) -> int:
	var base := float(cfg.honeycomb.infuse_cost.get(kind, 0))
	return roundi(base * pow(float(cfg.honeycomb.infuse_cost_growth), int(infusions_made.get(kind, 0))))


## The wave number that comes next (the one being fought during a wave counts as current).
func _upcoming_wave() -> int:
	return wave if state == "wave" else wave + 1


func is_tree_ready(i: int) -> bool:
	return _upcoming_wave() >= tree_ready[i]


## Waves until a growing tree can hold a hive (0 if ready).
func waves_to_grow(i: int) -> int:
	return maxi(0, tree_ready[i] - _upcoming_wave())


## {essence kind: cost} to plant the next tree.
func plant_cost() -> Dictionary:
	var out: Dictionary = {}
	var mult := pow(float(cfg.planting.cost_growth), planted)
	for k in cfg.planting.cost:
		out[k] = roundi(float(cfg.planting.cost[k]) * mult)
	return out


## Why planting at `p` would fail, or "".
func plant_problem(p: Vector2) -> String:
	if not is_active():
		return "Not now"
	if p.x < 0.3 or p.y < 0.3 or p.x > map_size.x - 0.3 or p.y > map_size.y - 0.3:
		return "Outside the meadow"
	if path.distance_to(p) < float(cfg.planting.min_path_distance):
		return "Too close to the path"
	var spacing := float(cfg.planting.min_spacing)
	for t in trees:
		if t.distance_to(p) < spacing:
			return "Too close to another tree"
	for f in flowers:
		if f.pos.distance_to(p) < spacing * 0.6:
			return "Too close to a flower"
	var cost := plant_cost()
	for k in cost:
		if int(essence.get(k, 0)) < cost[k]:
			return "Need %d %s essence" % [cost[k], k]
	return ""


func path_coverage_at(p: Vector2) -> float:
	return path.coverage(p, hive_range())


func is_active() -> bool:
	return state == "build" or state == "wave"


func can_build(i: int, caste: String = "sting") -> bool:
	return is_active() and i >= 0 and i < trees.size() and not hives.has(i) and is_tree_ready(i) \
		and castes.has(caste) and wax >= hive_cost(caste)


func upgrade_cost(i: int) -> int:
	var lv: int = hives[i].level
	var costs: Array = cfg.hive.level_costs
	return int(costs[lv]) if lv < costs.size() else -1


func can_upgrade(i: int) -> bool:
	if not is_active() or not hives.has(i):
		return false
	var c := upgrade_cost(i)
	return c >= 0 and wax >= c


func sell_value(i: int) -> int:
	return floori(float(hives[i].spent) * float(cfg.hive.sell_refund))


func hive_damage(i: int) -> float:
	var h: Dictionary = hives[i]
	var cell_mult := 1.0 + float(cfg.honeycomb.power_per_cell) * int(h.honey.filled)
	return float(cfg.hive.damage) * float(castes[h.caste].damage_mult) * cell_mult


## Stings per second. Levels raise the rate, not the damage: late waves are limited by
## how many enemies a hive can sting, and extra damage per sting is mostly overkill.
func hive_rate(i: int) -> float:
	return float(cfg.hive.attacks_per_second) * float(castes[hives[i].caste].rate_mult) \
		* pow(float(cfg.hive.level_rate_mult), hives[i].level)


func hive_dps(i: int) -> float:
	return hive_damage(i) * hive_rate(i)


## Seconds for one worker round trip to a flower `dist` away, including gathering.
func trip_seconds(dist: float) -> float:
	return 2.0 * dist / float(cfg.forage.worker_speed) + float(cfg.forage.gather_seconds)


## Pollen per second this tree's hive would collect, by color.
func pollen_rates(tree: int) -> Dictionary:
	var out: Dictionary = {}
	for link in tree_links[tree]:
		var color: String = flowers[link.flower].color
		out[color] = out.get(color, 0.0) + float(cfg.forage.pollen_per_trip) / trip_seconds(link.dist)
	return out


## Where worker k of hive i is right now, for drawing.
func worker_position(i: int, k: int) -> Vector2:
	var link: Dictionary = hives[i].links[k]
	var travel: float = link.dist / float(cfg.forage.worker_speed)
	var gather := float(cfg.forage.gather_seconds)
	var home := trees[i]
	var away: Vector2 = flowers[link.flower].pos
	var t: float = link.t
	if t < travel:
		return home.lerp(away, t / travel)
	if t < travel + gather:
		return away
	return away.lerp(home, clampf((t - travel - gather) / travel, 0.0, 1.0))


func wave_counts(n: int) -> Dictionary:
	return WaveBuilder.counts(cfg.waves, enemy_types, n)


func wave_trait_counts(n: int) -> Dictionary:
	return WaveBuilder.trait_counts(cfg.waves, enemy_types, n)


## Types in wave n that have never appeared yet: telegraphed one wave early.
func new_types_in(n: int) -> Array:
	var out: Array = []
	for t in wave_counts(n):
		if not seen_types.has(t):
			out.append(t)
	return out


## Traits in wave n that have never appeared yet.
func new_traits_in(n: int) -> Array:
	var out: Array = []
	for s in WaveBuilder.spawn_order(cfg.waves, enemy_types, n):
		for tr in s.traits:
			if not seen_traits.has(tr) and not out.has(tr):
				out.append(tr)
	return out


func can_paint(i: int, cell: int, color: String) -> bool:
	if not is_active() or not hives.has(i) or cell < 0 or cell >= Honeycomb.CELLS:
		return false
	if state == "wave" and not bool(cfg.honeycomb.paint_during_wave):
		return false
	var h: Dictionary = hives[i]
	if h.cells[cell] == color:
		return false
	if color == "":
		return true
	return honey_types.has(color) and float(h.pollen[color]) >= cell_cost()


## Index into hives[i].infusions of the infusion covering `cell`, or -1.
func infusion_at(i: int, cell: int) -> int:
	var infs: Array = hives[i].infusions
	for k in infs.size():
		if cell in infs[k].cells:
			return k
	return -1


## Why `infuse` would fail, or "" if it would succeed. Shown to the player.
func infuse_problem(i: int, cell: int, kind: String) -> String:
	if not is_active() or not hives.has(i):
		return "No hive"
	var h: Dictionary = hives[i]
	var color: String = h.cells[cell]
	if color == "":
		return "Fill the cell with honey first"
	if infusion_at(i, cell) >= 0:
		return "That cluster is already infused"
	var group := Honeycomb.cluster_cells(h.cells, cell)
	if group.size() < int(cfg.honeycomb.infuse_min_cluster):
		return "Needs a cluster of %d same-color cells" % int(cfg.honeycomb.infuse_min_cluster)
	for c in group:
		if infusion_at(i, c) >= 0:
			return "Part of that cluster is already infused"
	if not specials.has(color + "_" + kind):
		return "No special for %s + %s" % [color, kind]
	if int(essence.get(kind, 0)) < infuse_cost(kind):
		return "Need %d %s essence" % [infuse_cost(kind), kind]
	return ""


func describe_special(id: String) -> String:
	var s: Dictionary = specials[id]
	var air := ", hits flyers" if bool(s.get("air", false)) else ""
	match str(s.kind):
		"burn":
			return "%s: stings burn %d/s for %ds, ignoring armor%s" % [s.name, int(s.dps), int(s.duration), air]
		"chain_burn":
			return "%s: burn %d/s jumps to %d nearby enemies%s" % [s.name, int(s.dps), int(s.jumps), air]
		"hex":
			return "%s: stung enemies take +%d%% damage for %ds" % [s.name, roundi(float(s.bonus) * 100), int(s.duration)]
		"rot":
			return "%s: poison up to %d stacks, each strips %d armor" % [s.name, int(s.max_stacks), int(s.armor_per_stack)]
		"pool":
			return "%s: leaves a %s pool on the path every %ds%s" % [s.name, s.effect, int(s.cooldown),
				", which reveals stealth" if s.has("reveal_seconds") else ""]
		"drift":
			return "%s: %s cloud drifts back up the path every %ds%s" % [s.name, s.effect, int(s.cooldown), air]
		"aura":
			return "%s: enemies in range slowed %d%%%s" % [s.name, roundi(float(s.slow) * 100), air]
	return str(s.name)


## One line describing what this hive's stings do, for the UI and simulator.
func describe_attack(i: int) -> String:
	var h: Dictionary = hives[i]
	var hz: Dictionary = h.honey
	var parts: Array = []
	var c0: Dictionary = caste_of(i)
	var text_caste := "%s hive: %s" % [c0.name, c0.desc]
	if hz.center == "":
		parts.append("Plain sting (fill the center cell to choose an attack)")
	else:
		var ht: Dictionary = honey_types[hz.center]
		var e := _effect_strength(ht, hz.tier)
		match ht.effect:
			"burn":
				parts.append("Burn %.1f/s for %.1f s" % [e.dps, e.duration])
			"slow":
				parts.append("Slow %d%% for %.1f s (all slows cap at %d%%)" % [roundi(e.slow * 100), e.duration, roundi(slow_cap * 100)])
			"poison":
				parts.append("Poison %.1f/s per stack, up to %d stacks, %.0f s" % [e.dps, int(ht.max_stacks), e.duration])
		if hz.tier >= 3:
			parts.append({"spread": "spreads to a neighbor", "splash": "splashes nearby enemies",
				"spread_on_death": "spreads on death"}.get(str(ht.tier3), str(ht.tier3)))
		parts.append("center cluster %d" % hz.cluster)
	if hz.filled > 0:
		parts.append("%d cells +%d%% sting" % [hz.filled, roundi(float(cfg.honeycomb.power_per_cell) * hz.filled * 100)])
	var text := text_caste + "\n" + ", ".join(parts)
	for inf in h.infusions:
		text += "\n" + describe_special(inf.special)
	for key in hz.borders:
		if combos.has(key):
			var c: Dictionary = combos[key]
			text += "\n%s (%s border x%d): %s, every %.1f s" % [c.name, key, hz.borders[key], c.desc, combo_cooldown(key, hz.borders[key])]
	return text


func combo_cooldown(key: String, edges: int) -> float:
	var c: Dictionary = combos[key]
	return float(c.cooldown) / mini(edges, int(c.max_edges))


# --- Commands ----------------------------------------------------------------

func build_hive(i: int, caste: String = "sting") -> bool:
	if not can_build(i, caste):
		return false
	wax -= hive_cost(caste)
	var pollen: Dictionary = {}
	for c in honey_types:
		pollen[c] = 0.0
	var links: Array = []
	for l in tree_links[i]:
		links.append({"flower": l.flower, "dist": l.dist, "t": 0.0})
	var cells := Honeycomb.empty_cells()
	hives[i] = {
		"tree": i,
		"level": 0,
		"caste": caste,
		"spent": hive_cost(caste),
		"cooldown": 0.0,
		"targeting": str(castes[caste].get("targeting", cfg.hive.targeting_default)),
		"cells": cells,
		"honey": Honeycomb.analyze(cells, cfg.honeycomb.cluster_tiers),
		"pollen": pollen,
		"links": links,
		"infusions": [],
		"combo_cd": {},
	}
	if is_aimed(i):
		hives[i]["aim"] = default_aim(i)
	return true


func set_aim(i: int, p: Vector2) -> bool:
	if not can_aim(i, p):
		return false
	hives[i]["aim"] = p
	return true


func upgrade(i: int) -> bool:
	if not can_upgrade(i):
		return false
	var c := upgrade_cost(i)
	wax -= c
	hives[i]["spent"] += c
	hives[i]["level"] += 1
	return true


func sell(i: int) -> bool:
	if not is_active() or not hives.has(i):
		return false
	wax += sell_value(i)
	hives.erase(i)
	return true


func set_targeting(i: int, mode: String) -> void:
	if hives.has(i) and mode in TARGETING:
		hives[i]["targeting"] = mode


## Fill a cell with honey (costs pollen of that color) or clear it with color "" (no refund).
## Changing an infused cell breaks that cluster's special (the essence is lost).
func paint(i: int, cell: int, color: String) -> bool:
	if not can_paint(i, cell, color):
		return false
	var h: Dictionary = hives[i]
	if color != "":
		h.pollen[color] -= cell_cost()
	h.cells[cell] = color
	var k := infusion_at(i, cell)
	if k >= 0:
		h.infusions.remove_at(k)
	h["honey"] = Honeycomb.analyze(h.cells, cfg.honeycomb.cluster_tiers)
	return true


## Spend essence to turn the cluster containing `cell` into a special.
func infuse(i: int, cell: int, kind: String) -> bool:
	if infuse_problem(i, cell, kind) != "":
		return false
	var h: Dictionary = hives[i]
	essence[kind] -= infuse_cost(kind)
	infusions_made[kind] = int(infusions_made.get(kind, 0)) + 1
	h.infusions.append({
		"cells": Honeycomb.cluster_cells(h.cells, cell),
		"special": h.cells[cell] + "_" + kind,
		"cooldown": 0.0,
	})
	return true


## Spend essence to plant a sapling; it can hold a hive after planting.grow_waves waves.
## Returns the new tree's index, or -1.
func plant(p: Vector2) -> int:
	if plant_problem(p) != "":
		return -1
	var cost := plant_cost()
	for k in cost:
		essence[k] -= cost[k]
	planted += 1
	_add_tree(p, _upcoming_wave() + (1 if state == "wave" else 0) + int(cfg.planting.grow_waves), "planted")
	return trees.size() - 1


func start_wave() -> bool:
	if state != "build":
		return false
	wave += 1
	spawn_queue = WaveBuilder.spawn_order(cfg.waves, enemy_types, wave)
	spawn_interval = WaveBuilder.spawn_interval(cfg.waves, spawn_queue.size())
	spawn_timer = 0.0
	leaks_this_wave = 0
	for s in spawn_queue:
		seen_types[s.type] = true
		for tr in s.traits:
			seen_traits[tr] = true
	state = "wave"
	return true


# --- Simulation step ---------------------------------------------------------

func step(dt: float) -> void:
	if state != "wave":
		return

	spawn_timer -= dt
	while not spawn_queue.is_empty() and spawn_timer <= 0.0:
		_spawn(spawn_queue.pop_front())
		spawn_timer += spawn_interval

	_forage(dt)
	_auras()
	_zones(dt)
	for e in enemies:
		Effects.tick(e, dt, slow_cap)

	var alive: Array = []
	for e in enemies:
		e["dist"] += e.speed * Effects.speed_factor(e) * dt
		if e.dist >= path.length:
			lives -= int(enemy_types[e.type].lives)
			leaks_this_wave += 1
			if first_leak_wave == 0:
				first_leak_wave = wave
			events.append({"kind": "leak", "type": e.type, "hidden": Effects.is_hidden(e)})
		else:
			e["pos"] = path.position_at(e.dist)
			alive.append(e)
	enemies = alive

	for i in hives:
		var h: Dictionary = hives[i]
		for inf in h.infusions:
			inf["cooldown"] = maxf(0.0, inf.cooldown - dt)
		for key in h.combo_cd:
			h.combo_cd[key] = maxf(0.0, h.combo_cd[key] - dt)
		# Fast hives may sting more than once per step; leftover time carries over so the
		# average rate is exact, but an idle hive does not bank stings.
		h["cooldown"] = h.cooldown - dt
		var caste: Dictionary = castes[h.caste]
		if caste.has("blast_radius"):
			_fire_mortar(i)
			continue
		while h.cooldown <= 0.0:
			var target = _pick_target(trees[i], h.targeting, hive_range(i), bool(caste.air),
				bool(caste.get("sees_stealth", false)))
			if target == null:
				h["cooldown"] = 0.0
				break
			Effects.deal(target, hive_damage(i), true)
			_apply_honey(i, target)
			_apply_specials(i, target)
			_apply_combos(i, target)
			var splash := float(caste.get("splash_radius", 0.0))
			if splash > 0.0:
				_burst(i, target.pos, splash, target)
			h["cooldown"] += 1.0 / hive_rate(i)
			events.append({"kind": "sting", "from": trees[i], "to": target.pos, "color": h.honey.center,
				"caste": h.caste, "splash": splash,
				"target": {"type": target.type, "id": target.id, "dist": target.dist}})
			_remove_dead()  # so no other sting this step lands on a corpse

	_land_shells(dt)
	_remove_dead()

	if lives <= 0:
		lives = 0
		state = "lost"
		return

	if spawn_queue.is_empty() and enemies.is_empty():
		zones.clear()
		shells.clear()
		var bonus := WaveBuilder.wave_bonus(cfg.waves, wave)
		wax += bonus
		events.append({"kind": "wave_cleared", "wave": wave, "bonus": bonus})
		state = "won" if (not endless and wave >= stage_waves()) else "build"


## Splash around `center`: up to splash_max ground enemies (other than `skip`) take
## splash_mult damage and the hive's honey, but not its specials. The cap keeps splash
## from scaling with crowd size, since waves grow by adding enemies. Returns those hit.
func _burst(i: int, center: Vector2, radius: float, skip) -> Array:
	var caste: Dictionary = castes[hives[i].caste]
	var hit: Array = []
	for e in enemies:
		if hit.size() >= int(caste.get("splash_max", 99)):
			break
		if (skip != null and is_same(e, skip)) or e.hp <= 0.0 or not Effects.reaches(e, bool(caste.air)):
			continue
		if e.pos.distance_to(center) <= radius:
			Effects.deal(e, hive_damage(i) * float(caste.get("splash_mult", 1.0)), true)
			_apply_honey(i, e)
			hit.append(e)
	return hit


## A mortar fires at its aim point whenever a visible ground enemy is in or near the blast,
## and the shell lands flight_seconds later on whoever is there by then.
func _fire_mortar(i: int) -> void:
	var h: Dictionary = hives[i]
	var c: Dictionary = castes[h.caste]
	if h.cooldown > 0.0:
		return
	var watch := float(c.blast_radius) + 2.0
	for e in enemies:
		if Effects.reaches(e, bool(c.air)) and not Effects.is_hidden(e) and e.pos.distance_to(h.aim) <= watch:
			shells.append({"hive": i, "pos": h.aim, "t": float(c.flight_seconds)})
			h["cooldown"] += 1.0 / hive_rate(i)
			events.append({"kind": "sting", "from": trees[i], "to": h.aim, "color": h.honey.center,
				"caste": h.caste, "splash": float(c.blast_radius), "flight": float(c.flight_seconds)})
			return
	h["cooldown"] = 0.0


func _land_shells(dt: float) -> void:
	var flying: Array = []
	for s in shells:
		s["t"] -= dt
		if s.t > 0.0:
			flying.append(s)
			continue
		var i: int = s.hive
		if not hives.has(i):
			continue  # hive sold while the shell was in the air
		var hit := _burst(i, s.pos, float(castes[hives[i].caste].blast_radius), null)
		if not hit.is_empty():
			# Specials and combos trigger once per shell, on the first enemy hit
			_apply_specials(i, hit[0])
			_apply_combos(i, hit[0])
		events.append({"kind": "shell", "pos": s.pos, "radius": float(castes[hives[i].caste].blast_radius),
			"color": hives[i].honey.center})
	shells = flying


func _forage(dt: float) -> void:
	var per_trip := float(cfg.forage.pollen_per_trip)
	for i in hives:
		var h: Dictionary = hives[i]
		for link in h.links:
			var period := trip_seconds(link.dist)
			link["t"] += dt
			while link.t >= period:
				link["t"] -= period
				h.pollen[flowers[link.flower].color] += per_trip


## Always-on effects around a hive: Fog, and castes that reveal stealth (Scout).
func _auras() -> void:
	var r := hive_range()
	for i in hives:
		var caste: Dictionary = castes[hives[i].caste]
		if caste.has("reveal_radius"):
			for e in enemies:
				if e.stealth and e.pos.distance_to(trees[i]) <= float(caste.reveal_radius):
					Effects.reveal(e, float(caste.reveal_seconds), true)
		for inf in hives[i].infusions:
			var s: Dictionary = specials[inf.special]
			if s.kind != "aura":
				continue
			for e in enemies:
				if e.pos.distance_to(trees[i]) <= r:
					Effects.slow(e, "aura%d" % i, float(s.slow), 0.2, bool(s.get("air", false)))


## Pools sit still on the path; drifting clouds move back toward the entrance.
## Every zone_tick seconds each zone applies its effect to enemies inside it.
func _zones(dt: float) -> void:
	var tick := float(cfg.honeycomb.zone_tick)
	var kept: Array = []
	for z in zones:
		z["t"] -= dt
		z["dist"] += z.velocity * dt
		if z.t <= 0.0 or z.dist < 0.0:
			continue
		kept.append(z)
		z["tick"] -= dt
		if z.tick > 0.0:
			continue
		z["tick"] += tick
		var s: Dictionary = specials[z.special]
		var air := bool(s.get("air", false))
		for e in enemies:
			if absf(e.dist - z.dist) > z.half:
				continue
			if s.has("reveal_seconds"):
				Effects.reveal(e, float(s.reveal_seconds), air)
			match str(s.effect):
				"burn":
					Effects.burn(e, float(s.dps), tick * 2.0, air)
				"slow":
					Effects.slow(e, "zone%d" % z.id, float(s.slow), tick * 1.5, air)
				"poison":
					Effects.poison(e, float(s.dps_per_stack), int(s.max_stacks), float(s.duration), air)
	zones = kept


func _remove_dead() -> void:
	var alive: Array = []
	var dead: Array = []
	for e in enemies:
		if e.hp <= 0.0:
			dead.append(e)
		else:
			alive.append(e)
	enemies = alive
	for e in dead:
		var et: Dictionary = enemy_types[e.type]
		wax += int(et.wax)
		if et.essence != "":
			essence[et.essence] += 1
		events.append({"kind": "kill", "type": e.type, "pos": e.pos})
		if e.poison_spread and e.poison_stacks > 0:
			var n = _nearest_enemy(e.pos, float(e.poison_spread_radius), e)
			if n != null and Effects.reaches(n, false):
				n["poison_stacks"] = maxi(n.poison_stacks, e.poison_stacks)
				n["poison_dps"] = maxf(n.poison_dps, e.poison_dps)
				n["poison_t"] = maxf(n.poison_t, e.poison_t)
				n["poison_spread"] = true
				n["poison_spread_radius"] = e.poison_spread_radius
		if et.has("hatches"):
			_hatch(e, et.hatches)


## Effect numbers after the cluster tier: tier 2+ multiplies dps or duration.
func _effect_strength(ht: Dictionary, tier: int) -> Dictionary:
	var mult := float(cfg.honeycomb.cluster_mult) if tier >= 2 else 1.0
	var scales := str(ht.get("tier2_scales", "dps"))
	var dps := float(ht.get("dps", ht.get("dps_per_stack", 0.0)))
	return {
		"dps": dps * (mult if scales == "dps" else 1.0),
		"duration": float(ht.duration) * (mult if scales == "duration" else 1.0),
		"slow": float(ht.get("slow", 0.0)),
	}


## The center honey's effect. Honey effects do not reach Flying enemies.
func _apply_honey(i: int, target: Dictionary) -> void:
	var hz: Dictionary = hives[i].honey
	if hz.center == "":
		return
	var ht: Dictionary = honey_types[hz.center]
	var e := _effect_strength(ht, hz.tier)
	var air := bool(ht.get("air", false))
	var special: bool = hz.tier >= 3
	match ht.effect:
		"burn":
			Effects.burn(target, e.dps, e.duration, air)
			if special:
				var n = _nearest_enemy(target.pos, float(ht.spread_radius), target)
				if n != null:
					Effects.burn(n, e.dps, e.duration, air)
		"slow":
			Effects.slow(target, "hive%d" % i, e.slow, e.duration, air)
			if special:
				for other in enemies:
					if not is_same(other, target) and other.pos.distance_to(target.pos) <= float(ht.splash_radius):
						Effects.slow(other, "hive%d" % i, e.slow, e.duration, air)
		"poison":
			if Effects.poison(target, e.dps, int(ht.max_stacks), e.duration, air) and special:
				target["poison_spread"] = true
				target["poison_spread_radius"] = float(ht.spread_radius)


## Border combos that trigger on a sting, each on its own cooldown.
func _apply_combos(i: int, target: Dictionary) -> void:
	var h: Dictionary = hives[i]
	for key in h.honey.borders:
		if not combos.has(key) or h.combo_cd.get(key, 0.0) > 0.0:
			continue
		var c: Dictionary = combos[key]
		var applied := false
		var radius := float(c.get("radius", 0.0))
		for e in enemies:
			if not is_same(e, target) and e.pos.distance_to(target.pos) > radius:
				continue
			match str(c.kind):
				"root":
					applied = Effects.root(e, float(c.duration)) or applied
				"ground":
					applied = Effects.ground(e, float(c.duration)) or applied
		if applied:
			h.combo_cd[key] = combo_cooldown(key, h.honey.borders[key])
			events.append({"kind": "combo", "combo": key, "pos": target.pos})


## Infused specials that trigger on a sting.
func _apply_specials(i: int, target: Dictionary) -> void:
	for inf in hives[i].infusions:
		var s: Dictionary = specials[inf.special]
		var air := bool(s.get("air", false))
		match str(s.kind):
			"burn":
				Effects.burn(target, float(s.dps), float(s.duration), air)
			"chain_burn":
				Effects.burn(target, float(s.dps), float(s.duration), air)
				var hit: Array = [target]
				for j in int(s.jumps):
					var n = _nearest_enemy_excluding(target.pos, float(s.jump_radius), hit)
					if n == null:
						break
					Effects.burn(n, float(s.dps), float(s.duration), air)
					hit.append(n)
			"hex":
				Effects.hex(target, float(s.bonus), float(s.duration))
			"rot":
				Effects.rot(target, float(s.dps_per_stack), int(s.max_stacks), float(s.duration), float(s.armor_per_stack), air)
			"pool", "drift":
				if inf.cooldown <= 0.0:
					inf["cooldown"] = float(s.cooldown)
					_next_zone += 1
					zones.append({
						"id": _next_zone,
						"special": inf.special,
						"dist": target.dist,
						"half": float(s.half_length),
						"t": float(s.zone_seconds),
						"tick": 0.0,
						"velocity": -float(s.get("drift_speed", 0.0)),
					})


func _nearest_enemy(pos: Vector2, radius: float, exclude):
	return _nearest_enemy_excluding(pos, radius, [exclude])


func _nearest_enemy_excluding(pos: Vector2, radius: float, exclude: Array):
	var best = null
	var best_d := radius
	for e in enemies:
		var skip := false
		for x in exclude:
			if is_same(e, x):
				skip = true
				break
		if skip:
			continue
		var d: float = e.pos.distance_to(pos)
		if d <= best_d:
			best_d = d
			best = e
	return best


## A dead Cicada or Brood Mantis leaves smaller enemies where it fell, strung out behind it.
## They start clean: no traits, status effects or damage carry over from the parent.
func _hatch(parent: Dictionary, hatches: Dictionary) -> void:
	for k in int(hatches.count):
		_spawn({"type": hatches.type, "traits": []}, maxf(0.0, parent.dist - k * float(hatches.spacing)))
	events.append({"kind": "hatch", "type": parent.type, "pos": parent.pos})


func _spawn(entry: Dictionary, dist: float = 0.0) -> void:
	var et: Dictionary = enemy_types[entry.type]
	_next_id += 1
	var armor := 0.0
	for tr in entry.traits:
		armor += float(trait_types.get(tr, {}).get("armor", 0.0))
	var e := {
		"id": _next_id,
		"type": entry.type,
		"traits": entry.traits,
		"armor": armor,
		"flying": "flying" in entry.traits,
		"stealth": "stealth" in entry.traits,
		"hp": float(et.health),
		"max_hp": float(et.health),
		"dist": dist,
		"speed": float(et.speed),
		"pos": path.position_at(dist),
	}
	e.merge(Effects.new_status())
	enemies.append(e)


func _pick_target(origin: Vector2, mode: String, r: float, air: bool = true, sees_stealth: bool = false):
	var best = null
	var best_score := -INF
	for e in enemies:
		var d: float = origin.distance_to(e.pos)
		if d > r or not Effects.reaches(e, air) or (Effects.is_hidden(e) and not sees_stealth):
			continue
		var score: float
		match mode:
			"last":
				score = -e.dist
			"strongest":
				score = e.hp
			"closest":
				score = -d
			_:
				score = e.dist
		if score > best_score:
			best_score = score
			best = e
	return best
