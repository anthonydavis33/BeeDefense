## Pure battle state and rules, with no nodes and no drawing.
## The game renders it and the headless simulator drives it, so both share one set of rules.
## Step it with a fixed dt so results do not depend on frame rate.
extends RefCounted

const PathCurve = preload("res://scripts/core/path_curve.gd")
const WaveBuilder = preload("res://scripts/core/wave_builder.gd")
const Honeycomb = preload("res://scripts/core/honeycomb.gd")

const TARGETING: Array[String] = ["first", "last", "strongest", "closest"]

var cfg: Dictionary
var enemy_types: Dictionary
var honey_types: Dictionary
var path
var trees: Array[Vector2] = []
var tree_coverage: Array[float] = []
## per tree: [{flower, dist}], nearest first; the flowers a hive there would forage from
var tree_links: Array = []
## each: {pos, color}
var flowers: Array = []
var slow_cap := 0.6

## tree index -> {tree, level, spent, cooldown, targeting, cells, honey, pollen, links}
var hives: Dictionary = {}
## each: {id, type, hp, max_hp, dist, speed, pos, slow, slows, burn_*, poison_*}
var enemies: Array = []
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
## Things the renderer may want to show; the consumer clears it.
var events: Array = []
var _next_id := 0


func _init(data: Dictionary) -> void:
	cfg = data.balance
	enemy_types = data.enemies
	honey_types = data.honey
	path = PathCurve.new(data.map.path)
	for f in data.map.get("flowers", []):
		flowers.append({"pos": Vector2(f[0], f[1]), "color": str(f[2])})
	for h in honey_types.values():
		if h.has("slow_cap"):
			slow_cap = float(h.slow_cap)
	var r := hive_range()
	for t in data.map.trees:
		var p := Vector2(t[0], t[1])
		trees.append(p)
		tree_coverage.append(path.coverage(p, r))
		tree_links.append(_links_for(p))
	wax = int(cfg.start.wax)
	lives = int(cfg.start.lives)
	for id in enemy_types:
		essence[enemy_types[id].essence] = 0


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


func hive_cost() -> int:
	return int(cfg.hive.cost)


func hive_range() -> float:
	return float(cfg.hive.range)


func max_level() -> int:
	return cfg.hive.level_costs.size()


func cell_cost() -> int:
	return int(cfg.honeycomb.cell_cost)


func is_active() -> bool:
	return state == "build" or state == "wave"


func can_build(i: int) -> bool:
	return is_active() and i >= 0 and i < trees.size() and not hives.has(i) and wax >= hive_cost()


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
	return float(cfg.hive.damage) * cell_mult


## Stings per second. Levels raise the rate, not the damage: late waves are limited by
## how many enemies a hive can sting, and extra damage per sting is mostly overkill.
func hive_rate(i: int) -> float:
	return float(cfg.hive.attacks_per_second) * pow(float(cfg.hive.level_rate_mult), hives[i].level)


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


## Types in wave n that have never appeared yet: telegraphed one wave early.
func new_types_in(n: int) -> Array:
	var out: Array = []
	for t in wave_counts(n):
		if not seen_types.has(t):
			out.append(t)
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


## One line describing what this hive's stings do, for the UI and simulator.
func describe_attack(i: int) -> String:
	var hz: Dictionary = hives[i].honey
	var parts: Array = []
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
	return ", ".join(parts)


# --- Commands ----------------------------------------------------------------

func build_hive(i: int) -> bool:
	if not can_build(i):
		return false
	wax -= hive_cost()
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
		"spent": hive_cost(),
		"cooldown": 0.0,
		"targeting": str(cfg.hive.targeting_default),
		"cells": cells,
		"honey": Honeycomb.analyze(cells, cfg.honeycomb.cluster_tiers),
		"pollen": pollen,
		"links": links,
	}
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
func paint(i: int, cell: int, color: String) -> bool:
	if not can_paint(i, cell, color):
		return false
	var h: Dictionary = hives[i]
	if color != "":
		h.pollen[color] -= cell_cost()
	h.cells[cell] = color
	h["honey"] = Honeycomb.analyze(h.cells, cfg.honeycomb.cluster_tiers)
	return true


func start_wave() -> bool:
	if state != "build":
		return false
	wave += 1
	spawn_queue = WaveBuilder.spawn_order(cfg.waves, enemy_types, wave)
	spawn_interval = WaveBuilder.spawn_interval(cfg.waves, spawn_queue.size())
	spawn_timer = 0.0
	leaks_this_wave = 0
	for t in spawn_queue:
		seen_types[t] = true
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
	_tick_statuses(dt)

	var alive: Array = []
	for e in enemies:
		e["dist"] += e.speed * (1.0 - e.slow) * dt
		if e.dist >= path.length:
			lives -= int(enemy_types[e.type].lives)
			leaks_this_wave += 1
			if first_leak_wave == 0:
				first_leak_wave = wave
			events.append({"kind": "leak", "type": e.type})
		else:
			e["pos"] = path.position_at(e.dist)
			alive.append(e)
	enemies = alive

	for i in hives:
		var h: Dictionary = hives[i]
		# Fast hives may sting more than once per step; leftover time carries over so the
		# average rate is exact, but an idle hive does not bank stings.
		h["cooldown"] = h.cooldown - dt
		while h.cooldown <= 0.0:
			var target = _pick_target(trees[i], h.targeting)
			if target == null:
				h["cooldown"] = 0.0
				break
			target["hp"] -= hive_damage(i)
			_apply_honey(i, target)
			h["cooldown"] += 1.0 / hive_rate(i)
			events.append({"kind": "sting", "from": trees[i], "to": target.pos, "color": h.honey.center})
			if target.hp <= 0.0:
				_remove_dead()  # so no other sting this step lands on a corpse

	_remove_dead()

	if lives <= 0:
		lives = 0
		state = "lost"
		return

	if spawn_queue.is_empty() and enemies.is_empty():
		var bonus := WaveBuilder.wave_bonus(cfg.waves, wave)
		wax += bonus
		events.append({"kind": "wave_cleared", "wave": wave, "bonus": bonus})
		state = "won" if (not endless and wave >= stage_waves()) else "build"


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


func _tick_statuses(dt: float) -> void:
	for e in enemies:
		if e.burn_t > 0.0:
			e["hp"] -= e.burn_dps * minf(dt, e.burn_t)
			e["burn_t"] -= dt
		if e.poison_t > 0.0:
			e["hp"] -= e.poison_stacks * e.poison_dps * minf(dt, e.poison_t)
			e["poison_t"] -= dt
			if e.poison_t <= 0.0:
				e["poison_stacks"] = 0
				e["poison_spread"] = false
		var total := 0.0
		for src in e.slows.keys():
			var s: Array = e.slows[src]
			s[1] -= dt
			if s[1] <= 0.0:
				e.slows.erase(src)
			else:
				total += s[0]
		e["slow"] = minf(total, slow_cap)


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
		essence[et.essence] += 1
		events.append({"kind": "kill", "type": e.type, "pos": e.pos})
		if e.poison_spread and e.poison_stacks > 0:
			var n = _nearest_enemy(e.pos, float(e.poison_spread_radius), e)
			if n != null:
				n["poison_stacks"] = maxi(n.poison_stacks, e.poison_stacks)
				n["poison_dps"] = maxf(n.poison_dps, e.poison_dps)
				n["poison_t"] = maxf(n.poison_t, e.poison_t)
				n["poison_spread"] = true
				n["poison_spread_radius"] = e.poison_spread_radius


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


func _apply_honey(i: int, target: Dictionary) -> void:
	var hz: Dictionary = hives[i].honey
	if hz.center == "":
		return
	var ht: Dictionary = honey_types[hz.center]
	var e := _effect_strength(ht, hz.tier)
	var special: bool = hz.tier >= 3
	match ht.effect:
		"burn":
			_burn(target, e.dps, e.duration)
			if special:
				var n = _nearest_enemy(target.pos, float(ht.spread_radius), target)
				if n != null:
					_burn(n, e.dps, e.duration)
		"slow":
			target.slows[i] = [e.slow, e.duration]
			if special:
				for other in enemies:
					if not is_same(other, target) and other.pos.distance_to(target.pos) <= float(ht.splash_radius):
						other.slows[i] = [e.slow, e.duration]
		"poison":
			target["poison_stacks"] = mini(target.poison_stacks + 1, int(ht.max_stacks))
			target["poison_dps"] = maxf(target.poison_dps if target.poison_t > 0.0 else 0.0, e.dps)
			target["poison_t"] = e.duration
			if special:
				target["poison_spread"] = true
				target["poison_spread_radius"] = float(ht.spread_radius)


func _burn(e: Dictionary, dps: float, duration: float) -> void:
	if e.burn_t <= 0.0 or dps >= e.burn_dps:
		e["burn_dps"] = dps
	e["burn_t"] = maxf(e.burn_t, duration)


func _nearest_enemy(pos: Vector2, radius: float, exclude):
	var best = null
	var best_d := radius
	for e in enemies:
		if is_same(e, exclude):
			continue
		var d: float = e.pos.distance_to(pos)
		if d <= best_d:
			best_d = d
			best = e
	return best


func _spawn(type: String) -> void:
	var et: Dictionary = enemy_types[type]
	_next_id += 1
	enemies.append({
		"id": _next_id,
		"type": type,
		"hp": float(et.health),
		"max_hp": float(et.health),
		"dist": 0.0,
		"speed": float(et.speed),
		"pos": path.position_at(0.0),
		"slow": 0.0,
		"slows": {},
		"burn_dps": 0.0,
		"burn_t": 0.0,
		"poison_stacks": 0,
		"poison_dps": 0.0,
		"poison_t": 0.0,
		"poison_spread": false,
		"poison_spread_radius": 0.0,
	})


func _pick_target(origin: Vector2, mode: String):
	var r := hive_range()
	var best = null
	var best_score := -INF
	for e in enemies:
		var d: float = origin.distance_to(e.pos)
		if d > r:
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
