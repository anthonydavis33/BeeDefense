## Pure battle state and rules, with no nodes and no drawing.
## The game renders it and the headless simulator drives it, so both share one set of rules.
## Step it with a fixed dt so results do not depend on frame rate.
extends RefCounted

const PathCurve = preload("res://scripts/core/path_curve.gd")
const HexMap = preload("res://scripts/core/hex_map.gd")
const WaveBuilder = preload("res://scripts/core/wave_builder.gd")
const Honeycomb = preload("res://scripts/core/honeycomb.gd")
const Effects = preload("res://scripts/core/effects.gd")

const TARGETING: Array[String] = ["first", "last", "strongest", "closest"]

var cfg: Dictionary
var enemy_types: Dictionary
var honey_types: Dictionary
var centers: Dictionary = {}  ## caste (or "any") -> color -> what it does in the center cell
var specials: Dictionary = {}  ## "<color>_<Essence>" -> special data
var trait_types: Dictionary
var combos: Dictionary = {}  ## "colorA+colorB" (sorted) -> border combo data
var castes: Dictionary = {}  ## hive castes (sting, bomb, scout...), picked at build
var masteries: Dictionary = {}  ## caste -> its two masteries
var weather_types: Dictionary = {}
var weather_seed := 1  ## with the wave number, decides the weather and the champions
var champion_types: Dictionary = {}
var champions_stopped := 0
var most_hives := 0  ## the most hives standing at once this game
var combos_made: Dictionary = {}  ## combo key -> true once it has gone off this game
var weather := ""  ## this wave's weather; "" when it's clear or between waves
var pantry_lives := 0  ## lives Waxworks have given so far
var lures: Array = []  ## {dist, lane, pos, t, ids}: ids of the enemies a Lure pulls in
var gods: Dictionary = {}  ## center honey color -> the Bee God it crowns
var abilities: Dictionary = {}  ## player abilities: caltrops, smoke, strike
var ability_cd: Dictionary = {}  ## ability id -> seconds left; runs down during waves only
var colony_types: Dictionary = {}  ## colony upgrades bought with wax, shared by every hive
var colony: Dictionary = {}  ## colony upgrade id -> levels bought
var gift_types: Dictionary = {}  ## royal gifts: pick one of a few every few waves
var gifts: Array = []  ## ids taken so far
var offer: Array = []  ## ids to pick from now; empty when there's nothing to pick
var rng := RandomNumberGenerator.new()  ## only for gift offers; seeded by data.seed, like the weather
var captain_type: Dictionary = {}
var captain: Dictionary = {}  ## {pos, goal, cooldown, xp, level, summoned}
var traps: Array = []  ## caltrops on the path: {dist, pos, charges, hit}; they last between waves
var guards: Array = []  ## Guard Bees on the path: {ability, dist, pos, stamina}
var path
var trail_from: Array = []  ## per trail, the wave it opens on (0: open from the start)
## per nest: {from_wave, routes: {setting: [walkers' trail, flyers' trail]}}; a setting is the
## toggles' positions as a string of digits ("" with none)
var nest_routes: Array = []
var toggles: Array = []  ## switches and burrows on a hex map: {kind, cell, start, gates or to}
var boss_nest := -1  ## the nest bosses come from (map `boss_nest`), or -1 to take turns
var toggle_state: Array = []  ## per toggle: a switch's position, or 1 for a plugged burrow
var toggle_cd: Array = []  ## per toggle: seconds before a switch can be flipped again mid-wave
var map_events: Array = []  ## from the map: {id, name, warn, wave or pay, at, do}
var fired: Dictionary = {}  ## event id -> the wave it happened on
var paid := 0  ## events paid for so far; each costs more than the last
var under: Dictionary = {}  ## [col, row] -> what clearing that hex reveals
var tile_changes: Dictionary = {}  ## [col, row] -> tile, for every hex an event changed
var map_version := 0  ## goes up whenever the map's tiles or toggles change, so drawing can catch up
var _active: Array = []  ## the trails in use with the toggles as they are
var water: Array = []  ## ponds nothing can be planted in: {pos, r}
var hex_cells: Dictionary = {}  ## on a hex map, [col, row] -> tile; saplings are planted on grass hexes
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
var wax_part := 0.0  ## of a wax, left over from kills this wave
var endless := false  ## simulator keeps going past stage_waves
var dealt: Dictionary = {}  ## damage done: tree index, "captain", "abilities" or "sold" -> total
var killed: Dictionary = {}  ## enemy type -> kills
var leaked: Dictionary = {}  ## enemy type -> how many got through
var first_leak_wave := 0
var leaks_this_wave := 0
var seen_types: Dictionary = {}
var seen_traits: Dictionary = {}
## Things the renderer may want to show; the consumer clears it.
var events: Array = []
var _owned: Dictionary = {}  ## owned_mult by stat; clear it when an upgrade or gift is gained
var _next_id := 0
var _next_zone := 0


func _init(data: Dictionary) -> void:
	cfg = data.balance.duplicate(true)
	cfg.waves.budget_base = float(cfg.waves.budget_base) * float(data.map.get("budget_mult", 1.0))
	enemy_types = data.enemies
	honey_types = data.honey
	centers = data.get("centers", {})
	trait_types = data.get("traits", {})
	for k in data.get("specials", {}):
		if not str(k).begins_with("_"):
			specials[k] = data.specials[k]
	for k in data.get("combos", {}):
		if not str(k).begins_with("_"):
			combos[k] = data.combos[k]
	for k in data.get("colony", {}):
		if not str(k).begins_with("_"):
			colony_types[k] = data.colony[k]
			colony[k] = 0
	for k in data.get("gods", {}):
		if not str(k).begins_with("_"):
			gods[k] = data.gods[k]
	for k in data.get("abilities", {}):
		if not str(k).begins_with("_"):
			abilities[k] = data.abilities[k]
			ability_cd[k] = 0.0
	var cd: Dictionary = data.get("castes", {})
	for k in cd:
		if not str(k).begins_with("_"):
			castes[k] = cd[k]
	if castes.is_empty():
		castes["sting"] = {"name": "Sting", "desc": "", "cost_mult": 1.0, "range": float(cfg.hive.range),
			"damage_mult": 1.0, "rate_mult": 1.0, "air": true, "targeting": str(cfg.hive.targeting_default)}
	gift_types = data.get("gifts", {})
	masteries = data.get("masteries", {})
	weather_types = data.get("weather", {})
	champion_types = data.get("champions", {})
	weather_seed = int(data.get("seed", 1))
	rng.seed = weather_seed
	var points: Array = []
	for t in data.map.trails:
		points.append(t.points)
		trail_from.append(int(t.get("from_wave", 0)))
	path = PathCurve.new(points, data.map.get("tunnels", []))
	for w in data.map.get("water", []):
		water.append({"pos": Vector2(w[0], w[1]), "r": float(w[2])})
	hex_cells = data.map.get("hex", {}).get("cells", {}).duplicate()
	toggles = data.map.get("toggles", [])
	boss_nest = int(data.map.get("boss_nest", -1))
	for t in toggles:
		toggle_state.append(int(t.start))
		toggle_cd.append(0.0)
	if data.map.has("routes"):
		for k in data.map.routes.size():
			nest_routes.append({"from_wave": trail_from[k], "routes": data.map.routes[k]})
	else:
		for lane in trail_from.size():
			nest_routes.append({"from_wave": trail_from[lane], "routes": {"": [lane, lane]}})
	_active = _lanes_in_use()
	if not hex_cells.is_empty():
		map_events = data.map.get("events", [])
		under = data.map.get("under", {})
	captain_type = data.captain
	var post: Vector2 = path.position_at(path.length * 0.5)
	captain = {"pos": post, "goal": post, "cooldown": 0.0, "xp": 0.0, "level": 0, "summoned": false}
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
	tree_coverage.append(cover(p, _clear_range()))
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

## How many hives have an answer to a threat in threats.json. Border
## combos help but don't count: they go off too seldom to hold a wave.
func answers(need: String) -> int:
	var n := 0
	for i in hives:
		if _has_answer(i, need):
			n += 1
	return n


func _has_answer(i: int, need: String) -> bool:
	var h: Dictionary = hives[i]
	var c: Dictionary = h.data
	match need:
		"flying":
			return bool(c.air)
		"carrier":  # a sting that's still worth something after the hide
			return hive_damage(i) * float(c.get("ramp_max", 1.0)) >= 1.25 * float(enemy_types.carrier.hide)
		"stealth":
			if c.has("reveal_radius") or c.get("sees_stealth", false):
				return true
		"ironclad":
			if c.get("breaks_shell", false):
				return true
	for inf in h.infusions:
		if (need == "stealth" and inf.data.has("reveal_seconds")) or (need == "ironclad" and inf.data.kind == "rot"):
			return true
	return false


## The named waves still ahead, soonest first: [{wave, threat, missing}]. `missing` lists the
## needs no hive answers yet.
func coming_threats(most: int) -> Array:
	var out: Array = []
	var last: int = stage_waves() if not endless else wave + 40
	for n in range(wave + 1, last + 1):
		var t := WaveBuilder.threat(cfg.waves, n)
		if t.is_empty():
			continue
		out.append({"wave": n, "threat": t, "missing": t.get("needs", []).filter(func(need): return answers(need) == 0)})
		if out.size() >= most:
			break
	return out


func stage_waves() -> int:
	return int(cfg.stage_waves)


func hive_cost(caste: String = "sting") -> int:
	return roundi(float(cfg.hive.cost) * float(castes[caste].cost_mult) * colony_mult("hive_cost"))


## Range of hive `i`'s caste, or the base sting range (used for tree coverage and auras).
func hive_range(i: int = -1) -> float:
	if i >= 0 and hives.has(i):
		return float(caste_of(i).range) * reach_mult(i) * colony_mult("range") * nurse_boost(i, "boost_range")
	return float(cfg.hive.range) * colony_mult("range")


## Base range in clear weather, for judging trees.
func _clear_range() -> float:
	return float(cfg.hive.range) * owned_mult("range")


## The numbers of hive i's caste, with its mastery and center honey applied.
func caste_of(i: int) -> Dictionary:
	return hives[i].data


func is_aimed(i: int) -> bool:
	return hives.has(i) and caste_of(i).has("blast_radius")


## Can hive i's mortar aim at p? It must be in range.
func can_aim(i: int, p: Vector2) -> bool:
	return is_aimed(i) and trees[i].distance_to(p) <= hive_range(i)


## Default mortar aim: the path point in range whose blast covers the most path (bends).
func default_aim(i: int) -> Vector2:
	var c: Dictionary = caste_of(i)
	var best := trees[i]
	var best_cov := -1.0
	var d := 0.0
	while d <= path.length:
		for lane in _active:
			var p: Vector2 = path.position_at(d, lane)
			if trees[i].distance_to(p) <= float(c.range):
				var cov: float = cover(p, float(c.blast_radius), 0.1)
				if cov > best_cov + 0.01:
					best_cov = cov
					best = p
		d += 0.25
	return best


func is_trail_open(lane: int, n: int) -> bool:
	return n >= int(trail_from[lane])


## The trails insects take on wave n, with the toggles as they are now.
func open_trails(n: int) -> Array:
	var out: Array = []
	for k in open_nests(n):
		for lane in nest_routes[k].routes[_setting()]:
			if not lane in out:
				out.append(lane)
	out.sort()
	return out


## The nests insects come from on wave n.
func open_nests(n: int) -> Array:
	return range(nest_routes.size()).filter(func(k): return n >= int(nest_routes[k].from_wave))


## The trail a new insect from nest `k` takes.
func lane_for(k: int, flying: bool) -> int:
	return int(nest_routes[k].routes[_setting()][1 if flying else 0])


func _setting() -> String:
	return "".join(toggle_state.map(func(s): return str(s)))


## Every nest's trails with the toggles as they are, open yet or not.
func _lanes_in_use() -> Array:
	var out: Array = []
	for k in nest_routes.size():
		for lane in nest_routes[k].routes[_setting()]:
			if not lane in out:
				out.append(lane)
	out.sort()
	return out


## The walkers' trails from the nests open on wave n, if the toggles were set as `state`.
func walk_lanes_with(state: Array, n: int) -> Array:
	var key := "".join(state.map(func(s): return str(s)))
	var out: Array = []
	for k in open_nests(n):
		var lane: int = nest_routes[k].routes[key][0]
		if not lane in out:
			out.append(lane)
	out.sort()
	return out


## Path within `r` of `p` on the trails in use, each stretch counted once.
func cover(p: Vector2, r: float, step: float = 0.05) -> float:
	return path.coverage(p, r, step, _active)


## The trails in use with the toggles as they are.
func active_lanes() -> Array:
	return _active


## Weather for wave n, or "". It depends only on the game's seed and n, so the forecast
## holds and a loaded game gets the same weather.
func weather_for(n: int) -> String:
	var w: Dictionary = cfg.weather
	if weather_types.is_empty() or n < int(w.from_wave) or n % int(w.never_on) == 0:
		return ""
	var r := RandomNumberGenerator.new()
	r.seed = hash([weather_seed, n])
	if r.randf() >= float(w.chance):
		return ""
	return weather_types.keys()[r.randi_range(0, weather_types.size() - 1)]


## The champion of wave n, {type, traits, champion}, or {}. Like the weather, it depends only
## on the game's seed and n.
func champion_for(n: int) -> Dictionary:
	var c: Dictionary = cfg.champions
	if not WaveBuilder.threat(cfg.waves, n).is_empty():
		return {}  # a named wave is enough by itself
	if champion_types.is_empty() or n < int(c.from_wave) or n % int(c.never_on) == 0:
		return {}
	var r := RandomNumberGenerator.new()
	r.seed = hash([weather_seed, n, "champion"])
	if r.randf() >= float(c.chance):
		return {}
	# Tiny insects that come in clouds and drop nothing don't lead a wave
	var types: Array = WaveBuilder.shares(cfg.waves, n).keys().filter(func(t): return enemy_types[t].essence != "")
	var type: String = types[r.randi_range(0, types.size() - 1)]
	var shares := WaveBuilder.trait_shares(cfg.waves, type, n)
	return {
		"type": type,
		"traits": shares.keys().filter(func(tr): return shares[tr] >= 1.0),
		"champion": champion_types.keys()[r.randi_range(0, champion_types.size() - 1)],
		"health": champion_health(n),
	}


func champion_health(n: int) -> float:
	var c: Dictionary = cfg.champions
	return float(c.health) * pow(float(c.health_growth), n - int(c.from_wave))


func champion_name(c: Dictionary) -> String:
	return "%s %s" % [champion_types[c.champion].name, enemy_types[c.type].name]


## The two masteries hive i can pick from now, or [] if it can't pick yet or has one.
func mastery_choices(i: int) -> Array:
	if not hives.has(i) or hives[i].mastery >= 0 or hives[i].level < int(cfg.hive.mastery_level):
		return []
	return masteries.get(hives[i].caste, [])


func mastery_cost() -> int:
	return int(cfg.hive.mastery_cost)


func can_master(i: int, k: int) -> bool:
	return is_active() and k >= 0 and k < mastery_choices(i).size() and wax >= mastery_cost()


## Damage hive i has done and its share of everyone's, 0 to 1.
func damage_share(i: int) -> Array:
	var total := 0.0
	for v in dealt.values():
		total += v
	return [dealt.get(i, 0.0), dealt.get(i, 0.0) / maxf(1.0, total)]


## Is there room for another hive of this caste? Only a few castes have a limit, but a
## challenge may add its own.
func is_caste_open(caste: String) -> bool:
	if int(cfg.rules.max_hives) > 0 and hives.size() >= int(cfg.rules.max_hives):
		return false
	if not cfg.rules.castes.is_empty() and not caste in cfg.rules.castes:
		return false
	if not castes[caste].has("limit"):
		return true
	return hives.values().filter(func(h): return h.caste == caste).size() < int(castes[caste].limit)


## Wax hive i makes for each wave cleared.
func wax_income(i: int) -> int:
	var c := caste_of(i)
	return roundi(float(c.get("wax_base", 0.0)) + float(c.get("wax_per_level", 0.0)) * hives[i].level)


func max_level() -> int:
	return cfg.hive.level_costs.size()


func cell_cost() -> int:
	return roundi(float(cfg.honeycomb.cell_cost) * colony_mult("cell_cost"))


func essence_kinds() -> Array:
	return cfg.honeycomb.infuse_cost.keys()


## Escalates with each infusion of that essence already bought.
func infuse_cost(kind: String) -> int:
	var base := float(cfg.honeycomb.infuse_cost.get(kind, 0))
	return roundi(base * colony_mult("infuse_cost") * pow(float(cfg.honeycomb.infuse_cost_growth), int(infusions_made.get(kind, 0))))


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


## Where a tree planted at `p` would stand: the middle of its hex on a hex map.
func plant_spot(p: Vector2) -> Vector2:
	return p if hex_cells.is_empty() else HexMap.center(HexMap.cell_at(p))


## Why planting at `p` would fail, or "".
func plant_problem(p: Vector2) -> String:
	if not is_active():
		return "Not now"
	p = plant_spot(p)
	if p.x < 0.3 or p.y < 0.3 or p.x > map_size.x - 0.3 or p.y > map_size.y - 0.3:
		return "Outside the map"
	if not hex_cells.is_empty() and hex_cells.get(HexMap.cell_at(p), "") != "grass":
		return "Trees only grow on grass"
	for w in water:
		if w.pos.distance_to(p) < w.r + 0.3:
			return "Trees don't grow in water"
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
	return cover(p, hive_range())


func is_active() -> bool:
	return state == "build" or state == "wave"


func can_build(i: int, caste: String = "sting") -> bool:
	return is_active() and i >= 0 and i < trees.size() and not hives.has(i) and is_tree_ready(i) \
		and castes.has(caste) and is_caste_open(caste) and wax >= hive_cost(caste)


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
	return float(cfg.hive.damage) * float(h.data.damage_mult) * (1.0 + job(i, "damage")) * colony_mult("damage") * nurse_boost(i, "boost_damage")


## Stings per second. Levels raise the rate, not the damage: late waves are limited by
## how many enemies a hive can sting, and extra damage per sting is mostly overkill.
func hive_rate(i: int) -> float:
	return float(cfg.hive.attacks_per_second) * float(caste_of(i).rate_mult) * (1.0 + job(i, "rate")) \
		* pow(float(cfg.hive.level_rate_mult), hives[i].level) * nurse_boost(i) * web_mult(i) * colony_mult("rate")


## What all cells of hive i add to one stat: damage, rate, reach, venom or slow (honey.json).
func job(i: int, stat: String) -> float:
	var j: Array = hives[i].jobs.get(stat, [])
	return 0.0 if j.is_empty() else j[0] * colony_mult(j[1])


## Reach honey also widens the circle a hive reveals or helps in.
func reach_mult(i: int) -> float:
	return 1.0 + job(i, "reach")


## The radius of hive i's circle, `key` being boost_radius or reveal_radius.
func circle_of(i: int, key: String) -> float:
	return float(caste_of(i)[key]) * reach_mult(i)


## What color `color` does in the center of a hive of this caste.
func center_type(caste: String, color: String) -> Dictionary:
	return centers.get(caste, {}).get(color, centers.get("any", {}).get(color, {}))


## The center's behavior in words, with the numbers for `tier`.
func describe_center(caste: String, color: String, tier: int) -> String:
	var c := center_type(caste, color)
	if c.is_empty():
		return ""
	var text: String = c.desc
	for how in ["mult", "add", "set"]:
		for key in c.get(how, {}):
			var v: Variant = c[how][key]
			v = v[mini(tier, v.size()) - 1] if v is Array else v
			if v is String:
				continue
			# A multiplier reads as how much more: 1.2 is 20%
			var share: float = absf(float(v) - 1.0) if how == "mult" or key.begins_with("boost_") and float(v) >= 1.0 else float(v)
			text = text.replace("{%s%%}" % key, "%d%%" % roundi(share * 100.0)).replace("{%s}" % key, String.num(float(v), 1).trim_suffix(".0"))
	return text


## Work out what the honey does to hive i: `jobs` from every cell, and `data` from the caste's
## numbers with the center's changes. Call it whenever its cells or `base` change.
func _brew(i: int) -> void:
	var h: Dictionary = hives[i]
	h["honey"] = Honeycomb.analyze(h.cells, cfg.honeycomb.cluster_tiers)
	h["jobs"] = {}
	var full := int(cfg.honeycomb.full_cells)
	for color in h.honey.counts:
		var ht: Dictionary = honey_types[color]
		if not ht.has("stat"):
			continue
		var n: int = h.honey.counts[color]
		var worth := minf(n, full) + maxi(0, n - full) * float(cfg.honeycomb.rest_share)
		h.jobs[ht.stat] = [worth * float(ht.per_cell), str(ht.get("boost", ""))]
	var d: Dictionary = h.base.duplicate()
	var c := center_type(h.caste, h.honey.center)
	for how in ["mult", "add", "set"]:
		for key in c.get(how, {}):
			var v: Variant = c[how][key]
			if v is Array:
				v = v[mini(h.honey.tier, v.size()) - 1]
			match how:
				"mult":
					d[key] = float(d[key]) * float(v)
				"add":
					d[key] = float(d[key]) + float(v)
				_:
					# A center never takes away what a mastery gave
					d[key] = maxf(float(d[key]), float(v)) if key.begins_with("boost_") and d.has(key) else v
	h["data"] = d


## Rate multiplier while a Spider's web is on hive i. Red honey in the center tears webs off.
func web_mult(i: int) -> float:
	var h: Dictionary = hives[i]
	return h.web_rate if h.web_t > 0.0 and h.honey.center != "red" else 1.0


## 1 + everything colony upgrades, royal gifts and the weather add to `stat` (costs and
## cooldowns go down).
func colony_mult(stat: String) -> float:
	var now := float(weather_types[weather].effects.get(stat, 0.0)) if weather != "" else 0.0
	return owned_mult(stat) + now


## colony_mult without the weather.
func owned_mult(stat: String) -> float:
	if _owned.has(stat):
		return _owned[stat]
	var out := 1.0
	for id in colony_types:
		if colony_types[id].stat == stat:
			out += float(colony_types[id].amount) * colony[id]
	for id in gifts:
		if gift_types[id].stat == stat:
			out += float(gift_types[id].amount)
	_owned[stat] = out
	return out


## Wax for the next level of a colony upgrade, or -1 if it's finished.
func colony_cost(id: String) -> int:
	var c: Dictionary = colony_types[id]
	if int(c.max_level) > 0 and colony[id] >= int(c.max_level):
		return -1
	return roundi(float(c.cost) * pow(float(c.growth), colony[id]))


func can_buy_colony(id: String) -> bool:
	var cost := colony_cost(id)
	return is_active() and cost >= 0 and wax >= cost


## Rate multiplier from Nurse hives near hive i, or another boost (Lookouts give range). Only
## the strongest counts, and hives that boost others get no boosts themselves.
func nurse_boost(i: int, key: String = "boost_rate") -> float:
	var best := 1.0 if not key in ["boost_venom", "boost_slow"] else 0.0  # these two are added, not multiplied
	if caste_of(i).has("boost_radius"):
		return best
	for j in hives:
		var c: Dictionary = caste_of(j)
		if c.has("boost_radius") and hives[j].stun_t <= 0.0 and c.has(key) \
				and trees[i].distance_to(trees[j]) <= circle_of(j, "boost_radius"):
			best = maxf(best, float(c[key]))
	return best


func is_ability_unlocked(id: String) -> bool:
	var a: Dictionary = abilities[id]
	if not a.has("caste"):
		return true
	for i in hives:
		if hives[i].caste == a.caste and hives[i].level >= int(a.level):
			return true
	return false


## The ability a kind of hive gives, or "".
func ability_from(caste: String) -> String:
	for id in abilities:
		if abilities[id].get("caste", "") == caste and bool(cfg.rules.abilities):
			return id
	return ""


## Why ability `id` can't be used at `p`, or "".
func ability_problem(id: String, p: Vector2) -> String:
	if not is_active():
		return "Not now"
	var a: Dictionary = abilities[id]
	if not bool(cfg.rules.abilities):
		return "This challenge has no abilities"
	if not is_ability_unlocked(id):
		return "%s needs a %s hive at level %d" % [a.name, castes[a.caste].name, int(a.level)]
	if ability_cd[id] > 0.0:
		return "%s is ready in %d s of wave time" % [a.name, ceili(ability_cd[id])]
	if a.kind in ["trap", "guard", "lure"]:
		if path.distance_to(p) > 0.6:
			return "Drop it on the path"
		var spot: Dictionary = path.nearest(p)
		if path.in_tunnel(spot.dist, spot.lane):
			return "It can't go inside a tunnel"
	if not a.kind in ["trap", "guard"] and state != "wave":
		return "Use it during a wave"
	return ""


func hive_dps(i: int) -> float:
	return hive_damage(i) * hive_rate(i)


func pollen_per_trip() -> float:
	return float(cfg.forage.pollen_per_trip) * colony_mult("forage")


## Seconds for one worker round trip to a flower `dist` away, including gathering.
func trip_seconds(dist: float) -> float:
	return 2.0 * dist / float(cfg.forage.worker_speed) + float(cfg.forage.gather_seconds)


## Pollen per second this tree's hive would collect, by color.
func pollen_rates(tree: int) -> Dictionary:
	var out: Dictionary = {}
	for link in tree_links[tree]:
		var color: String = flowers[link.flower].color
		out[color] = out.get(color, 0.0) + pollen_per_trip() / trip_seconds(link.dist)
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
	if not is_active() or not hives.has(i) or cell < 0 or cell >= hives[i].cells.size():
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


## `s` is the special's data with fusion applied; leave it out for the base numbers.
func describe_special(id: String, s: Dictionary = {}) -> String:
	if s.is_empty():
		s = specials[id]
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
		"encase":
			return "%s: every %ds a sting traps an enemy for %.1fs, and it takes +%d%% damage%s" % [s.name, int(s.cooldown), float(s.hold), roundi(float(s.bonus) * 100), air]
		"aura" when s.effect == "coat":
			return "%s: everything in range is sticky: %d%% slower, stings hurt %d%% more%s" % [s.name, roundi(float(s.slow) * 100), roundi(float(s.vuln) * 100), air]
		"pool":
			return "%s: leaves a %s pool on the path every %ds%s" % [s.name, "sticky" if s.effect == "coat" else s.effect, int(s.cooldown),
				", which reveals stealth" if s.has("reveal_seconds") else ""]
		"drift":
			return "%s: %s cloud drifts back up the path every %ds%s" % [s.name, s.effect, int(s.cooldown), air]
		"shatter":
			return "%s: stings chill, and hit frozen enemies for +%d%%" % [s.name, roundi(float(s.bonus) * 100)]
		"aura" when s.effect == "chill":
			return "%s: chills everything in range every %.1fs%s" % [s.name, float(s.cooldown), air]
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
		parts.append("Fill the center cell to change how this hive attacks")
	else:
		parts.append("%s center, %s: %s" % [honey_types[hz.center].name, center_type(h.caste, hz.center).get("name", ""), describe_center(h.caste, hz.center, hz.tier)])
	for color in hz.ranks:
		parts.append(describe_job(i, color))
	if h.mastery >= 0:
		var m: Dictionary = masteries[h.caste][h.mastery]
		text_caste += "\nMastery, %s: %s" % [m.name, m.desc]
	if c0.has("wax_base"):
		text_caste += "\nMakes %d wax for each wave cleared" % wax_income(i)
	if c0.has("pollen_cost"):
		text_caste += "\nUses %.1f pollen/s while stinging" % (float(c0.pollen_cost) * hive_rate(i))
	var text := text_caste + "\n" + "\n".join(parts)
	for inf in h.infusions:
		text += "\n" + describe_special(inf.special, inf.data)
		if inf.links > 0:
			text += " (fused: +%d%%)" % roundi((inf.power - 1.0) * 100)
	if h.god != "":
		text += "\nBEE GOD %s: %s, every %d s" % [gods[h.god].name, gods[h.god].desc, int(gods[h.god].cooldown)]
	for key in hz.borders:
		if combos.has(key):
			var c: Dictionary = combos[key]
			text += "\n%s (%s border x%d): %s, every %.1f s" % [c.name, key, hz.borders[key], c.desc, combo_cooldown(key, hz.borders[key])]
	return text


## What the cells of one color add to hive i, such as "Power +30% (3 cells)".
func describe_job(i: int, color: String) -> String:
	var ht: Dictionary = honey_types[color]
	var n: int = hives[i].honey.counts[color]
	var add := job(i, str(ht.stat))
	var text: String = "%.1f a second per stack" % (add * float(caste_of(i).get("venom_mult", 1.0))) if ht.stat == "venom" else "%s%d%%" % ["" if ht.stat == "slow" else "+", roundi(add * 100)]
	return "%s %s (%d %s)" % [ht.job, text, n, "cell" if n == 1 else "cells"]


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
		"base": castes[caste].duplicate(),  # the caste's numbers, changed by a mastery
		"data": castes[caste].duplicate(),  # `base` with the center honey's changes
		"jobs": {},  # stat -> [what the cells add, the gift stat that boosts it]
		"shots": 0,  # stings so far, for centers that count them
		"puddle_cd": 0.0,
		"mastery": -1,  # which of the caste's two masteries it picked
		"spent": hive_cost(caste),
		"cooldown": 0.0,
		"targeting": str(castes[caste].get("targeting", cfg.hive.targeting_default)),
		"cells": cells,
		"honey": Honeycomb.analyze(cells, cfg.honeycomb.cluster_tiers),
		"pollen": pollen,
		"links": links,
		"infusions": [],
		"combo_cd": {},
		"stun_t": 0.0,  # a Hornet Raider stung it: no attacks
		"guard_t": 0.0,  # on guard after a raid: can't be raided again yet
		"web_t": 0.0,  # a Spider webbed it: slower attacks
		"web_rate": 1.0,
		"focus_id": -1,  # the enemy it stung last, and how many times in a row
		"focus_n": 0,
		"fused": 0,  # most specials joined in one group
		"god": "",  # its color key in gods.json once enough specials fuse
		"god_cd": 0.0,
	}
	if is_aimed(i):
		hives[i]["aim"] = default_aim(i)
	most_hives = maxi(most_hives, hives.size())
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
	if hives[i].level >= int(cfg.honeycomb.full_comb_level):
		while hives[i].cells.size() < Honeycomb.FULL_CELLS:
			hives[i].cells.append("")
	return true


## Pick hive i's mastery (0 or 1). It's for good.
func master(i: int, k: int) -> bool:
	if not can_master(i, k):
		return false
	var m: Dictionary = mastery_choices(i)[k]
	var h: Dictionary = hives[i]
	wax -= mastery_cost()
	h["spent"] += mastery_cost()
	h["mastery"] = k
	for key in m.get("mult", {}):
		h.base[key] = float(h.base[key]) * float(m.mult[key])
	h.base.merge(m.get("set", {}), true)
	_brew(i)
	return true


func sell(i: int) -> bool:
	if not is_active() or not hives.has(i):
		return false
	wax += sell_value(i)
	if dealt.has(i):
		dealt["sold"] = dealt.get("sold", 0.0) + dealt[i]
		dealt.erase(i)
	hives.erase(i)
	_crown_gods()
	return true


func set_targeting(i: int, mode: String) -> void:
	if hives.has(i) and mode in TARGETING:
		hives[i]["targeting"] = mode


## Fill a cell with honey (costs pollen of that color) or clear it with color "" (no refund).
## Changing an infused cell breaks that cluster's special (the essence is lost).
## The cells a special keeps if one of them changes: the biggest piece still joined. It's lost
## when fewer are left than an infusion needs.
func cells_left(i: int, cell: int) -> Array:
	var h: Dictionary = hives[i]
	var old: Array = h.infusions[infusion_at(i, cell)].cells
	var after: Array = h.cells.duplicate()
	after[cell] = ""
	var best: Array = []
	for c in old:
		var piece: Array = Honeycomb.cluster_cells(after, c).filter(func(x): return x in old)
		if piece.size() > best.size():
			best = piece
	return best


func paint(i: int, cell: int, color: String) -> bool:
	if not can_paint(i, cell, color):
		return false
	var h: Dictionary = hives[i]
	if color != "":
		h.pollen[color] -= cell_cost()
	var k := infusion_at(i, cell)
	if k >= 0:
		h.infusions[k]["cells"] = cells_left(i, cell)
		if h.infusions[k].cells.size() < int(cfg.honeycomb.infuse_min_cluster):
			h.infusions.remove_at(k)
	h.cells[cell] = color
	# A special spreads to same-color cells added beside it
	for inf in h.infusions:
		for c in Honeycomb.cluster_cells(h.cells, inf.cells[0]):
			if infusion_at(i, c) < 0:
				inf.cells.append(c)
	_brew(i)
	_fuse(i)
	return true


## Specials whose clusters touch are fused: each is stronger per special it touches (up to
## max_links) and reaches flyers. Enough fused specials can crown a Bee God.
func _fuse(i: int) -> void:
	var h: Dictionary = hives[i]
	var fusion: Dictionary = cfg.honeycomb.fusion
	var groups: Array = h.infusions.map(func(inf): return Honeycomb.cluster_cells(h.cells, inf.cells[0]))
	h["fused"] = 0
	for a in groups.size():
		var links := 0
		var seen := {a: true}
		var stack := [a]
		while not stack.is_empty():
			var x: int = stack.pop_back()
			for y in groups.size():
				if y == x or not Honeycomb.touching(groups[x], groups[y]):
					continue
				if x == a:
					links += 1
				if not seen.has(y):
					seen[y] = true
					stack.append(y)
		h["fused"] = maxi(h.fused, seen.size())
		var inf: Dictionary = h.infusions[a]
		inf["links"] = links
		inf["power"] = 1.0 + float(fusion.power_per_link) * mini(links, int(fusion.max_links))
		var s: Dictionary = specials[inf.special].duplicate()
		for key in fusion.scales:
			if s.has(key):
				s[key] = float(s[key]) * inf.power
		if links > 0:
			s["air"] = true
		inf["data"] = s
	_crown_gods()


## A hive with enough fused specials and a filled center becomes the Bee God of its center
## color. There is one of each god at a time; whoever holds the title keeps it.
func _crown_gods() -> void:
	var need := int(cfg.honeycomb.fusion.god_needs)
	var taken := {}
	for i in hives:
		var h: Dictionary = hives[i]
		if h.fused < need or h.honey.center != h.god:
			h["god"] = ""
		if h.god != "":
			taken[h.god] = true
	for i in hives:
		var h: Dictionary = hives[i]
		var c: String = h.honey.center
		if h.god == "" and h.fused >= need and gods.has(c) and not taken.has(c):
			h["god"] = c
			h["god_cd"] = float(gods[c].cooldown) * 0.5
			taken[c] = true
			events.append({"kind": "crowned", "god": c, "pos": trees[i]})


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
	_fuse(i)
	return true


func buy_colony(id: String) -> bool:
	if not can_buy_colony(id):
		return false
	wax -= colony_cost(id)
	colony[id] += 1
	_owned.clear()
	if colony_types[id].stat == "lives":
		lives += int(colony_types[id].amount)
	return true


## Offer a few gifts that haven't been taken. An old offer nobody picked from is replaced.
func _offer_gifts() -> void:
	var pool: Array = gift_types.keys().filter(func(id): return not id in gifts and (gift_types[id].stat != "captain" or has_captain()))
	offer = []
	while offer.size() < int(cfg.gifts.choices) and not pool.is_empty():
		offer.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))


func take_gift(id: String) -> bool:
	if not is_active() or not id in offer:
		return false
	offer = []
	gifts.append(id)
	_owned.clear()
	var g: Dictionary = gift_types[id]
	match str(g.stat):
		"lives":
			lives += int(g.amount)
		"essence":
			for k in essence:
				essence[k] += int(g.amount)
		"range":
			for t in trees.size():
				tree_coverage[t] = cover(trees[t], _clear_range())
	return true


## Send the Captain to p. The first time, once it's earned, that summons it: it flies out from
## the queen.
func send_captain(p: Vector2) -> bool:
	if not (has_captain() or can_summon()) or not is_active() or not Rect2(Vector2.ZERO, map_size).has_point(p):
		return false
	if not has_captain():
		captain["summoned"] = true
		captain["pos"] = path.position_at(path.length)
		events.append({"kind": "summoned", "pos": captain.pos})
	captain["goal"] = p
	return true


## How close the player is to summoning the Captain: [have, need]. Different types of hive count,
## each upgraded enough; with fewer types allowed than that, hives of the same type do too.
func summon_progress() -> Array:
	var open: int = caste_types_open()
	var need := int(captain_type.summon.types)
	var ready: Array = hives.values().filter(func(h): return h.level >= int(captain_type.summon.level))
	var types := {}
	for h in ready:
		types[h.caste] = true
	return [mini(need, types.size() if open >= need else ready.size()), need]


func caste_types_open() -> int:
	return castes.size() if cfg.rules.castes.is_empty() else cfg.rules.castes.size()


func can_summon() -> bool:
	if not is_captain_allowed() or has_captain():
		return false
	var p := summon_progress()
	return p[0] >= p[1]


## Time passing between waves, when only the Captain moves
func idle(dt: float) -> void:
	if state == "build" and has_captain():
		_fly_captain(dt)


func is_captain_allowed() -> bool:
	return bool(cfg.rules.captain)


## It has been summoned. Games saved before it had to be have it already.
func has_captain() -> bool:
	return is_captain_allowed() and captain.get("summoned", true)


func captain_damage() -> float:
	return float(captain_type.damage) * (1.0 + float(captain_type.level_damage) * captain.level) * colony_mult("captain")


## Xp the Captain needs for the next level, or INF at the top.
func captain_xp_needed() -> float:
	if captain.level >= int(captain_type.max_level):
		return INF
	return float(captain_type.xp_base) * pow(float(captain_type.xp_growth), captain.level)


func _fly_captain(dt: float) -> void:
	captain["pos"] = captain.pos.move_toward(captain.goal, float(captain_type.speed) * dt)


func _captain(dt: float) -> void:
	if not has_captain():
		return
	_fly_captain(dt)
	captain["cooldown"] = maxf(0.0, captain.cooldown - dt)
	if captain.cooldown > 0.0:
		return
	var target = _pick_target(captain.pos, "first", float(captain_type.range))
	if target == null:
		return
	captain["cooldown"] = 1.0 / float(captain_type.rate)
	_hurt(target, captain_damage(), true, "captain")
	events.append({"kind": "captain", "from": captain.pos, "to": target.pos})
	_remove_dead()


func _train_captain(xp: float) -> void:
	captain["xp"] += xp
	while captain.xp >= captain_xp_needed():
		captain["xp"] -= captain_xp_needed()
		captain["level"] += 1
		events.append({"kind": "captain_level", "level": captain.level, "pos": captain.pos})


## Player abilities. Caltrops go on the path and wait; smoke and the strike act at once.
func use_ability(id: String, p: Vector2) -> bool:
	if ability_problem(id, p) != "":
		return false
	var a: Dictionary = abilities[id]
	ability_cd[id] = float(a.cooldown) * colony_mult("cooldown")
	match str(a.kind):
		"trap":
			var at: Dictionary = path.nearest(p)
			traps.append({"ability": id, "dist": at.dist, "lane": at.lane, "pos": path.position_at(at.dist, at.lane), "charges": int(a.charges), "hit": {}})
		"guard":
			var at: Dictionary = path.nearest(p)
			guards.append({"ability": id, "dist": at.dist, "lane": at.lane, "pos": path.position_at(at.dist, at.lane), "stamina": float(a.stamina)})
		"lure":
			var at: Dictionary = path.nearest(p)
			var ids := {}
			for e in _within(p, float(a.radius), 9999):
				if ids.size() < int(a.max_hit) and e.cc >= 1.0 and Effects.reaches(e, false) and path.shared(at.dist, at.lane, e.lane):
					ids[e.id] = true
			lures.append({"ability": id, "dist": at.dist, "lane": at.lane, "pos": path.position_at(at.dist, at.lane), "t": float(a.duration), "ids": ids})
		"smoke":
			for e in _within(p, float(a.radius), int(a.max_hit)):
				Effects.turn(e, float(a.duration))
		"strike":
			for e in _within(p, float(a.radius), int(a.max_hit)):
				_hurt(e, float(a.damage), false, "abilities")
			_remove_dead()
	events.append({"kind": "ability", "ability": id, "pos": p, "radius": float(a.get("radius", 0.4))})
	return true


## Up to `most` enemies within `radius` of `p`, nearest the queen first. Underground ones are safe.
func _within(p: Vector2, radius: float, most: int) -> Array:
	var near := enemies.filter(func(e): return e.hp > 0.0 and not Effects.is_under(e) and e.pos.distance_to(p) <= radius)
	near.sort_custom(func(x, y): return x.dist > y.dist)
	return near.slice(0, most)


## Spend essence to plant a sapling; it can hold a hive after planting.grow_waves waves.
## Returns the new tree's index, or -1.
func plant(p: Vector2) -> int:
	if plant_problem(p) != "":
		return -1
	var cost := plant_cost()
	for k in cost:
		essence[k] -= cost[k]
	planted += 1
	_add_tree(plant_spot(p), _upcoming_wave() + (1 if state == "wave" else 0) + int(cfg.planting.grow_waves), "planted")
	return trees.size() - 1


# --- Map events ---------------------------------------------------------------

## The event a player can pay for at this hex, or {}.
func event_at(cell: Vector2i) -> Dictionary:
	for ev in map_events:
		if ev.has("pay") and ev.get("at") == cell and not fired.has(ev.id):
			return ev
	return {}


## The switch at this hex (its lever), or -1.
func switch_at(cell: Vector2i) -> int:
	for t in toggles.size():
		if toggles[t].kind == "switch" and toggles[t].cell == cell:
			return t
	return -1


## {wax or essence kind: amount} to pay for event `ev`.
func pay_cost(ev: Dictionary) -> Dictionary:
	var out := {}
	var mult := float(cfg.map_events.pay_mult) * pow(float(cfg.map_events.pay_growth), paid)
	for k in ev.pay:
		out[k] = roundi(float(ev.pay[k]) * mult)
	return out


## Why paying for event `ev` would fail, or "".
func pay_problem(ev: Dictionary) -> String:
	if not is_active():
		return "Not now"
	if not ev.has("pay") or fired.has(ev.id):
		return "Nothing to pay for"
	var cost := pay_cost(ev)
	for k in cost:
		var have: int = wax if k == "wax" else int(essence.get(k, 0))
		if have < cost[k]:
			return "Need %d %s" % [cost[k], k if k == "wax" else k + " essence"]
	return ""


func pay(ev: Dictionary) -> bool:
	if pay_problem(ev) != "":
		return false
	var cost := pay_cost(ev)
	for k in cost:
		if k == "wax":
			wax -= cost[k]
		else:
			essence[k] -= cost[k]
	paid += 1
	_fire(ev)
	return true


## Why flipping switch `t` would fail, or "".
func flip_problem(t: int) -> String:
	if not is_active():
		return "Not now"
	if t < 0 or t >= toggles.size() or toggles[t].kind != "switch":
		return "Not a switch"
	if state == "wave" and toggle_cd[t] > 0.0:
		return "Ready in %d s of wave time" % ceili(toggle_cd[t])
	return ""


## Flip a switch: insects that come out from now on take the other route; those walking keep theirs.
func flip(t: int) -> bool:
	if flip_problem(t) != "":
		return false
	_set_toggle(t, 1 - int(toggle_state[t]))
	if state == "wave":
		toggle_cd[t] = float(cfg.map_events.switch_cooldown)
	return true


## What changes on wave n, for the forecast: a line per event that hasn't happened.
func map_news(n: int) -> Array:
	var out: Array = []
	for ev in map_events:
		if int(ev.get("wave", -1)) == n and not fired.has(ev.id):
			out.append(ev.warn if ev.warn != "" else ev.name)
	return out


## Whether a gate hex is shut with the switches as they are.
func is_gate_shut(cell: Vector2i) -> bool:
	for t in toggles.size():
		if toggles[t].kind == "switch":
			for k in toggles[t].gates.size():
				if cell in toggles[t].gates[k]:
					return k != int(toggle_state[t])
	return false


## Whether the burrow starting or ending at this hex is plugged.
func is_plugged(cell: Vector2i) -> bool:
	for t in toggles.size():
		if toggles[t].kind == "burrow" and (toggles[t].cell == cell or toggles[t].to == cell):
			return int(toggle_state[t]) == 1
	return false


func _fire(ev: Dictionary) -> void:
	fired[ev.id] = wave
	for a in ev.do:
		match a.kind:
			"clear":
				_set_tile(a.at, under.get(a.at, "grass"))
			"set_tile":
				_set_tile(a.at, a.to)
			"plug", "unplug", "set_switch":
				_set_toggle(int(a.toggle), int(a.to))
			"message":
				events.append({"kind": "map", "text": a.text})
	if ev.has("wave"):
		events.append({"kind": "map", "text": ev.warn if ev.warn != "" else ev.name, "event": ev.id})


func _set_toggle(t: int, to: int) -> void:
	toggle_state[t] = to
	_active = _lanes_in_use()
	map_version += 1
	for i in trees.size():
		tree_coverage[i] = cover(trees[i], _clear_range())


## Change one hex. A tree appears ready to hold a hive; a flower joins the nearby trees' foraging.
func _set_tile(cell: Vector2i, tile: String) -> void:
	var old: String = hex_cells.get(cell, "")
	if old in HexMap.WALKABLE or old in ["tree", "switch", ""]:
		return
	var c := HexMap.center(cell)
	flowers = flowers.filter(func(f): return HexMap.cell_at(f.pos) != cell)
	if tile.begins_with("flower:"):
		flowers.append({"pos": c, "color": tile.substr(7)})
		tile = "grass"
	hex_cells[cell] = tile
	tile_changes[cell] = tile
	if tile == "tree":
		_add_tree(c, _upcoming_wave(), "revealed")
	_relink()
	map_version += 1


## Work out again which flowers each tree's bees visit, after flowers came or went.
func _relink() -> void:
	for t in trees.size():
		tree_links[t] = _links_for(trees[t])
	for i in hives:
		var old: Array = hives[i].links
		var links: Array = []
		for k in tree_links[i].size():
			var l: Dictionary = tree_links[i][k]
			var t: float = old[k].t if k < old.size() and old[k].flower == l.flower else 0.0  # workers on their way keep going
			links.append({"flower": l.flower, "dist": l.dist, "t": t})
		hives[i].links = links


## After winning the stage, keep playing for as long as the hives hold.
func keep_going() -> bool:
	if state != "won":
		return false
	endless = true
	state = "build"
	if wave % int(cfg.gifts.every) == 0:
		_offer_gifts()
	return true


func start_wave() -> bool:
	if state != "build":
		return false
	wave += 1
	spawn_queue = WaveBuilder.spawn_order(cfg.waves, enemy_types, wave)
	spawn_interval = WaveBuilder.spawn_interval(cfg.waves, spawn_queue.size())
	spawn_timer = 0.0
	wax_part = 0.0
	leaks_this_wave = 0
	weather = weather_for(wave)
	if weather != "":
		events.append({"kind": "weather", "weather": weather})
	var champ := champion_for(wave)
	if not champ.is_empty():
		spawn_queue.insert(spawn_queue.size() / 2, champ)
	for ev in map_events:
		if int(ev.get("wave", -1)) == wave and not fired.has(ev.id):
			_fire(ev)
	# Insects take turns between the open nests; which trail each takes is decided as it comes out
	var open := open_nests(wave)
	if open.is_empty():
		open = [0]
	for k in spawn_queue.size():
		spawn_queue[k]["nest"] = open[k % open.size()]
		if boss_nest in open and enemy_types[spawn_queue[k].type].get("boss", false):
			spawn_queue[k]["nest"] = boss_nest
	for s in spawn_queue:
		seen_types[s.type] = true
		for tr in s.traits:
			seen_traits[tr] = true
	state = "wave"
	return true


# --- Save and load ------------------------------------------------------------

## Everything that changes during a game and still matters between waves.
const SAVED := ["wax", "lives", "essence", "wave", "state", "endless", "first_leak_wave", "hives", "planted",
	"infusions_made", "ability_cd", "colony", "gifts", "offer", "captain", "traps", "guards", "seen_types",
	"seen_traits", "weather_seed", "pantry_lives", "dealt", "killed", "leaked", "champions_stopped", "most_hives",
	"combos_made", "_next_id", "_next_zone", "toggle_state", "toggle_cd", "fired", "paid", "tile_changes", "flowers"]


## A copy of the game as plain data, or {} in the middle of a wave.
func save_state() -> Dictionary:
	if state == "wave":
		return {}
	var out := {"rng": rng.state, "added_trees": []}
	for key in SAVED:
		out[key] = get(key)
	for t in trees.size():
		if not tree_kind[t] in ["tree", "sapling"]:
			out.added_trees.append([trees[t], tree_ready[t], tree_kind[t]])
	return out.duplicate(true)


## Restore a save into a new battle on the same map and difficulty.
func load_state(saved: Dictionary) -> void:
	saved = saved.duplicate(true)
	rng.state = saved.rng
	for key in SAVED:
		set(key, saved[key])
	_owned.clear()
	for cell in tile_changes:
		hex_cells[cell] = tile_changes[cell]
	_active = _lanes_in_use()
	for t in saved.added_trees:
		_add_tree(t[0], t[1], t[2])
	_relink()
	map_version += 1
	for t in trees.size():  # a range gift changes what trees cover
		tree_coverage[t] = cover(trees[t], _clear_range())


# --- Simulation step ---------------------------------------------------------

func step(dt: float) -> void:
	if state != "wave":
		return

	spawn_timer -= dt
	while not spawn_queue.is_empty() and spawn_timer <= 0.0:
		var next: Dictionary = spawn_queue.pop_front()
		_spawn(next, 0.0, lane_for(int(next.get("nest", 0)), "flying" in next.traits))
		spawn_timer += spawn_interval

	_forage(dt)
	_auras()
	_zones(dt)
	_gods(dt)
	for id in ability_cd:
		ability_cd[id] = maxf(0.0, ability_cd[id] - dt)
	for t in toggle_cd.size():
		toggle_cd[t] = maxf(0.0, toggle_cd[t] - dt)
	for e in enemies:
		Effects.tick(e, dt, slow_cap, dealt)
	_behave(dt)

	var alive: Array = []
	var wind := colony_mult("speed")
	var flyer_wind := wind + colony_mult("flyer_speed") - 1.0
	for l in lures:
		l["t"] -= dt
	lures = lures.filter(func(l): return l.t > 0.0)
	for e in enemies:
		var pace: float = e.speed * Effects.speed_factor(e) * dt * (flyer_wind if e.flying else wind)
		for l in lures:
			if l.ids.has(e.id) and not Effects.is_airborne(e):
				var at: float = path.dist_on(l.dist, l.lane, e.lane)
				if not is_nan(at):
					pace = clampf(at - e.dist, -absf(pace), absf(pace))
		var to := maxf(0.0, e.dist + pace)
		for g in guards:
			var gd: float = path.dist_on(g.dist, g.lane, e.lane)
			if g.stamina > 0.0 and not is_nan(gd) and e.dist <= gd and to >= gd and Effects.reaches(e, false):
				to = gd
				g["stamina"] -= float(e.lives) * dt
		_place(e, to)
		if e.dist >= path.length:
			lives -= int(e.lives)
			leaks_this_wave += 1
			leaked[e.type] = leaked.get(e.type, 0) + 1
			if first_leak_wave == 0:
				first_leak_wave = wave
			events.append({"kind": "leak", "type": e.type, "hidden": Effects.is_hidden(e)})
		else:
			alive.append(e)
	enemies = alive
	guards = guards.filter(func(g): return g.stamina > 0.0)
	_spring_traps()

	for i in hives:
		var h: Dictionary = hives[i]
		for inf in h.infusions:
			inf["cooldown"] = maxf(0.0, inf.cooldown - dt)
		for key in h.combo_cd:
			h.combo_cd[key] = maxf(0.0, h.combo_cd[key] - dt)
		# Fast hives may sting more than once per step; leftover time carries over so the
		# average rate is exact, but an idle hive does not bank stings.
		h["cooldown"] = h.cooldown - dt
		var caste: Dictionary = h.data
		h["guard_t"] = maxf(0.0, h.guard_t - dt)
		h["web_t"] = maxf(0.0, h.web_t - dt)
		h["puddle_cd"] = maxf(0.0, h.puddle_cd - dt)
		if h.stun_t > 0.0:
			h["stun_t"] -= dt
			h["cooldown"] = maxf(0.0, h.cooldown)
			continue
		if caste.has("blast_radius"):
			_fire_mortar(i)
			continue
		if caste.has("ring_max"):
			_sting_ring(i)
			continue
		while h.cooldown <= 0.0:
			var target = _focused_target(i) if caste.has("ramp") else null
			if target == null:
				target = _pick_target(trees[i], h.targeting, hive_range(i), bool(caste.air),
					bool(caste.get("sees_stealth", false)))
			if target == null:
				h["cooldown"] = 0.0
				break
			Effects.surface(target, 0.5)  # only a Scout can pick an underground one; it digs it up
			if caste.has("grounds"):
				Effects.ground(target, float(caste.grounds))
			h["shots"] += 1
			var power := _center_power(i, target)
			_sting(i, target, hive_damage(i) * _ramp_up(i, target) * _spend_pollen(i) * power)
			_apply_honey(i, target)
			_apply_specials(i, target)
			_apply_combos(i, target)
			var splash := float(caste.get("splash_radius", 0.0))
			if splash > 0.0:
				var hit := _burst(i, target.pos, splash, target)
				if caste.has("concuss") and h.combo_cd.get("concuss", 0.0) <= 0.0:
					h.combo_cd["concuss"] = float(caste.concuss_every)
					for e in hit + [target]:
						Effects.root(e, float(caste.concuss))
			if caste.has("cone_max"):
				_fan(i, target)
			var tip: Vector2 = target.pos
			if caste.has("pierce"):
				tip = trees[i] + (target.pos - trees[i]).normalized() * hive_range(i)
				_pierce(i, tip, target, int(caste.pierce), float(caste.pierce_width))
			var jumps := _chain(i, target) if caste.has("chain") else []
			jumps.append_array(_center_after(i, target))
			if caste.has("line_max"):
				tip = trees[i] + (target.pos - trees[i]).normalized() * map_size.length()
				_pierce(i, tip, target, int(caste.line_max), float(caste.line_width))
			h["cooldown"] += _reload(i, target)
			events.append({"kind": "sting", "from": trees[i], "to": tip, "color": h.honey.center,
				"caste": h.caste, "splash": splash, "jumps": jumps, "power": ramp_mult(i) * power, "honeys": h.honey.ranks, "line": caste.has("line_max"), "cone": float(caste.get("cone_degrees", 0.0)), "reach": hive_range(i),
				"target": {"type": target.type, "id": target.id, "dist": target.dist, "lane": target.lane}})
			_remove_dead()  # so no other sting this step lands on a corpse

	_captain(dt)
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
		for i in hives:
			bonus += wax_income(i)
			var c := caste_of(i)
			if c.has("pantry") and pantry_lives < int(c.pantry_max):
				pantry_lives += int(c.pantry)
				lives += int(c.pantry)
		weather = ""
		lures.clear()
		wax += bonus
		events.append({"kind": "wave_cleared", "wave": wave, "bonus": bonus})
		state = "won" if (not endless and wave >= stage_waves()) else "build"
		if state == "build" and wave % int(cfg.gifts.every) == 0:
			_offer_gifts()


## Damage with a name on it, so the player can see what each hive has done. `by` is a tree
## index, "captain" or "abilities".
func _hurt(e: Dictionary, amount: float, is_sting: bool, by: Variant) -> void:
	if e.shell > 0 and by is String and by == "abilities":
		_crack_shell(e, 1)
		return
	dealt[by] = dealt.get(by, 0.0) + Effects.deal(e, amount, is_sting)


## Put an enemy at a distance along its trail.
func _place(e: Dictionary, dist: float) -> void:
	e["dist"] = maxf(path.start(e.lane), dist)
	e["pos"] = path.position_at(e.dist, e.lane)
	e["tunnel"] = path.in_tunnel(e.dist, e.lane)


## A Martyr's sting uses up pollen, from whichever color it has most of. Returns the damage
## multiplier: less when there isn't enough.
func _spend_pollen(i: int) -> float:
	var caste := caste_of(i)
	if not caste.has("pollen_cost"):
		return 1.0
	var pollen: Dictionary = hives[i].pollen
	var most := ""
	for c in pollen:
		if most == "" or pollen[c] > pollen[most]:
			most = c
	if pollen[most] < float(caste.pollen_cost):
		return float(caste.starved_mult)
	pollen[most] -= float(caste.pollen_cost)
	return 1.0


## One hive's sting landing. Some masteries ignore armor or finish off weak insects.
func _sting(i: int, e: Dictionary, amount: float) -> void:
	var caste := caste_of(i)
	if e.shell > 0:
		if caste.get("breaks_shell", false):
			_crack_shell(e, 1)
		return
	_hurt(e, amount, not caste.get("ignores_armor", false), i)
	if caste.has("execute") and not enemy_types[e.type].get("boss", false) and e.hp > 0.0 and e.hp <= e.max_hp * float(caste.execute):
		dealt[i] += e.hp
		e["hp"] = 0.0


## A Fanning hive's gust hits more enemies in the cone toward its target.
func _fan(i: int, target: Dictionary) -> void:
	var caste := caste_of(i)
	var ahead: Vector2 = target.pos - trees[i]
	var hit: Array = [target]
	for e in enemies:
		if hit.size() >= int(caste.cone_max):
			break
		if is_same(e, target) or e.hp <= 0.0 or Effects.is_under(e) or trees[i].distance_to(e.pos) > hive_range(i) \
				or absf(ahead.angle_to(e.pos - trees[i])) > deg_to_rad(float(caste.cone_degrees)) / 2.0:
			continue
		Effects.ground(e, float(caste.grounds))
		_sting(i, e, hive_damage(i))
		_apply_honey(i, e)
		hit.append(e)
	if caste.has("push") and hives[i].combo_cd.get("push", 0.0) <= 0.0:
		hives[i].combo_cd["push"] = float(caste.push_every)
		for e in hit:
			_place(e, e.dist - float(caste.push) * e.cc)


## Splash around `center`: up to splash_max ground enemies (other than `skip`) take
## splash_mult damage and the hive's honey, but not its specials. The cap keeps splash
## from scaling with crowd size, since waves grow by adding enemies. Returns those hit.
func _burst(i: int, center: Vector2, radius: float, skip, share := 1.0) -> Array:
	var caste: Dictionary = caste_of(i)
	var hit: Array = []
	for e in enemies:
		if hit.size() >= int(caste.get("splash_max", 99)):
			break
		if (skip != null and is_same(e, skip)) or e.hp <= 0.0 or not Effects.reaches(e, bool(caste.air)):
			continue
		if e.pos.distance_to(center) <= radius:
			_sting(i, e, hive_damage(i) * float(caste.get("splash_mult", 1.0)) * share)
			_apply_honey(i, e)
			hit.append(e)
	return hit


## The damage multiplier the center honey gives this sting: a Haymaker, or First blood.
func _center_power(i: int, target: Dictionary) -> float:
	var c := caste_of(i)
	var out := 1.0
	if c.has("heavy_every") and hives[i].shots % int(c.heavy_every) == 0:
		out *= float(c.heavy)
	if c.has("unhurt") and target.hp >= target.max_hp:
		out *= float(c.unhurt)
	return out


## What the center honey does once a sting has landed. Returns the other spots it hit, for drawing.
func _center_after(i: int, target: Dictionary) -> Array:
	var c := caste_of(i)
	var at: Vector2 = target.pos
	var out: Array = []
	if c.has("pop") and target.poison_stacks >= int(honey_types.green.max_stacks):
		target["poison_stacks"] = 0
		target["poison_t"] = 0.0
		for e in [target] + _others_near(at, float(c.pop_radius), int(c.pop_max) - 1, target, false):
			_hurt(e, hive_damage(i) * float(c.pop), false, i)
		events.append({"kind": "center", "center": "pop", "pos": at, "radius": float(c.pop_radius), "color": hives[i].honey.center})
	if c.has("carry"):
		for e in _others_near(at, float(c.carry_radius), 1, target, bool(c.air)):
			_sting(i, e, hive_damage(i) * float(c.carry))
			_apply_honey(i, e)
			out.append(e.pos)
	if c.has("bomblets"):
		for e in _others_near(at, float(c.bomblet_radius), int(c.bomblets), target, bool(c.air)):
			_sting(i, e, hive_damage(i) * float(c.bomblet_mult))
			_apply_honey(i, e)
			out.append(e.pos)
	if c.has("bounce"):
		for e in _others_near(at, float(c.bounce_radius), 1, target, bool(c.air), float(c.splash_radius)):
			_sting(i, e, hive_damage(i) * float(c.bounce))
			_apply_honey(i, e)
			_burst(i, e.pos, float(c.splash_radius), e, float(c.bounce))
			out.append(e.pos)
	if c.has("pin"):
		Effects.pin(target, float(c.pin), float(c.pin_immune))
	if c.has("puddle") and hives[i].puddle_cd <= 0.0:
		hives[i]["puddle_cd"] = float(c.puddle_every)
		var pool: Dictionary = specials["green_Shell" if c.puddle == "poison" else "blue_Shell"].duplicate()
		pool.erase("reveal_seconds")
		pool["effect"] = c.puddle
		pool["dps_per_stack"] = float(c.puddle_power)
		pool["slow"] = float(c.puddle_power)
		_add_zone("green_Shell" if c.puddle == "poison" else "blue_Shell", i, pool, target)
	return out


## Up to `most` enemies nearest `p` that hives can see, without `skip`, at least `from` away.
func _others_near(p: Vector2, radius: float, most: int, skip: Dictionary, air: bool, from := 0.0) -> Array:
	var found: Array = []
	for e in enemies:
		if e.hp <= 0.0 or is_same(e, skip) or not Effects.reaches(e, air) or Effects.is_hidden(e):
			continue
		var d: float = p.distance_to(e.pos)
		if d <= radius and d >= from:
			found.append([d, e.id, e])
	found.sort_custom(func(a, b): return a[0] < b[0] or a[0] == b[0] and a[1] < b[1])
	return found.slice(0, most).map(func(f): return f[2])


## Seconds until hive i's next sting. A Flurry squeezes stings together and then rests, for the
## same number overall, and Quick kill reloads sooner after a kill.
func _reload(i: int, target: Dictionary) -> float:
	var c := caste_of(i)
	var t := 1.0 / hive_rate(i)
	if c.has("flurry"):
		var n := int(c.flurry)
		return t * (n - 0.25 * (n - 1)) if hives[i].shots % n == 0 else t * 0.25
	if c.has("reload") and target.hp <= 0.0:
		return t * float(c.reload)
	return t


## A Lance's sting carries on past its target, hitting a few more enemies along the line.
func _pierce(i: int, tip: Vector2, skip: Dictionary, left: int, wide: float) -> void:
	var caste: Dictionary = caste_of(i)
	for e in enemies:
		if left <= 0:
			return
		if is_same(e, skip) or e.hp <= 0.0 or not Effects.reaches(e, bool(caste.air)):
			continue
		if e.pos.distance_to(Geometry2D.get_closest_point_to_segment(e.pos, trees[i], tip)) <= wide:
			_sting(i, e, hive_damage(i))
			_apply_honey(i, e)
			left -= 1


## A Static hive's charge jumps to the nearest enemy not hit yet, weaker each time, and
## carries the hive's honey. Returns the positions it jumped to.
func _chain(i: int, target: Dictionary) -> Array:
	var caste: Dictionary = caste_of(i)
	var skip: Array = [target]
	var at: Vector2 = target.pos
	var power := 1.0
	var out: Array = []
	while out.size() < int(caste.chain):
		var n = _nearest_enemy_excluding(at, float(caste.chain_radius), skip)
		if n == null:
			break
		skip.append(n)
		if n.hp <= 0.0 or not Effects.reaches(n, bool(caste.air)):
			continue
		power *= float(caste.chain_falloff)
		_sting(i, n, hive_damage(i) * power)
		_apply_honey(i, n)
		at = n.pos
		out.append(at)
	return out


## The enemy a Focus hive is already stinging, if it can still reach it.
func _focused_target(i: int):
	for e in enemies:
		if e.id == hives[i].focus_id:
			if trees[i].distance_to(e.pos) <= hive_range(i) and not Effects.is_hidden(e) and e.hp > 0.0:
				return e
			break
	return null


## How many times its base damage hive i's last sting did (1 for castes that don't ramp).
func ramp_mult(i: int) -> float:
	var caste: Dictionary = caste_of(i)
	return minf(float(caste.get("ramp_max", 1.0)), 1.0 + float(caste.get("ramp", 0.0)) * hives[i].focus_n)


## Counts stings in a row on the same enemy and returns the damage multiplier for this one.
func _ramp_up(i: int, target: Dictionary) -> float:
	var h: Dictionary = hives[i]
	if h.focus_id == target.id:
		h["focus_n"] += 1
	else:
		# Counted from where the damage tops out, or a long fight would carry over in full
		var top := ceili((float(h.data.get("ramp_max", 1.0)) - 1.0) / maxf(0.01, float(h.data.get("ramp", 0.0))))
		h["focus_n"] = floori(mini(h.focus_n, top) * float(h.data.get("ramp_keep", 0.0)))
	h["focus_id"] = target.id
	return ramp_mult(i)


## A Burst hive stings everything around it at once, up to ring_max, without aiming, so
## stealth doesn't help. Specials and combos trigger once per burst.
func _sting_ring(i: int) -> void:
	var caste: Dictionary = caste_of(i)
	var h: Dictionary = hives[i]
	while h.cooldown <= 0.0:
		var hit := _within(trees[i], hive_range(i), int(caste.ring_max))
		if hit.is_empty():
			h["cooldown"] = 0.0
			return
		for e in hit:
			_sting(i, e, hive_damage(i))
			_apply_honey(i, e)
		_apply_specials(i, hit[0])
		_apply_combos(i, hit[0])
		h["cooldown"] += 1.0 / hive_rate(i)
		events.append({"kind": "sting", "from": trees[i], "to": trees[i], "color": h.honey.center,
			"caste": h.caste, "splash": hive_range(i)})
		_remove_dead()


## Bee Gods act on the enemies nearest the queen, anywhere on the map, flying or hidden.
func _gods(dt: float) -> void:
	for i in hives:
		var h: Dictionary = hives[i]
		if h.god == "" or h.stun_t > 0.0:
			continue
		h["god_cd"] -= dt
		if h.god_cd > 0.0:
			continue
		var g: Dictionary = gods[h.god]
		var hit := _within(trees[i], INF, int(g.max_hit))
		if hit.is_empty():
			h["god_cd"] = 0.0
			continue
		h["god_cd"] = float(g.cooldown)
		for e in hit:
			if g.has("burn_dps"):
				Effects.burn(e, float(g.burn_dps), float(g.duration), true, i)
			if g.has("slow"):
				Effects.slow(e, "god", float(g.slow), float(g.duration), true)
			if g.has("root"):
				Effects.ground(e, float(g.root))
				Effects.root(e, float(g.root))
			if g.has("hex"):
				Effects.hex(e, float(g.hex), float(g.duration))
			if g.has("rot_stacks"):
				for k in int(g.rot_stacks):
					if Effects.rot(e, float(g.rot_dps), int(g.rot_stacks), float(g.duration), 1.0, true, i) and e.shell > 0:
						_crack_shell(e, 1)
			if g.has("freeze"):
				Effects.freeze(e, float(g.freeze), 3.0)
			_hurt(e, float(g.damage), false, i)
		events.append({"kind": "god", "god": h.god, "from": trees[i], "at": hit.map(func(e): return e.pos)})


## Stop hive i for a while; then it's on guard and can't be stopped again for `guard` seconds.
func _stun_hive(i: int, how: Dictionary, from: Vector2) -> void:
	hives[i]["stun_t"] = float(how.seconds)
	hives[i]["guard_t"] = float(how.seconds) + float(how.guard)
	events.append({"kind": "raid", "from": from, "to": trees[i]})


## What some creatures do besides walking: raid hives, heal others, slime, charge, leap, drop passengers.
func _behave(dt: float) -> void:
	# Worked out once for everyone who needs them: who could use healing, and where the worker bees are.
	# Nobody gets hurt in here, and a robbed worker is struck off, so both stay right.
	var hurt = null
	var workers = null
	for e in enemies.duplicate():
		if e.champion != "" and champion_types[e.champion].has("haste") and e.hp > 0.0 and e.hush_t <= 0.0 and not Effects.is_held(e):
			var rally: Dictionary = champion_types[e.champion].haste
			var room := int(rally.max_hit)
			for other in enemies:
				if room > 0 and not is_same(other, e) and other.pos.distance_to(e.pos) <= float(rally.radius):
					Effects.hasten(other, float(rally.amount), dt * 2.0)
					room -= 1
		if not e.has("act_cd") or e.hp <= 0.0 or Effects.is_held(e) or e.hush_t > 0.0:
			continue
		var et: Dictionary = enemy_types[e.type]
		if et.has("heals"):
			var left := int(et.heals.max_hit)
			if hurt == null:
				hurt = enemies.filter(func(x): return x.hp > 0.0 and x.hp < x.max_hp)
			for other in hurt:
				if left <= 0:
					break
				if other.hp < other.max_hp and not is_same(other, e) \
						and other.pos.distance_to(e.pos) <= float(et.heals.radius):
					other["hp"] = minf(other.max_hp, other.hp + float(et.heals.per_second) * dt)
					left -= 1
			continue
		if et.has("rallies"):
			if e.unhurt_t < float(et.rallies.seconds):
				var left := int(et.rallies.max_hit)
				for other in enemies:
					if left <= 0:
						break
					if other.type != e.type and other.pos.distance_to(e.pos) <= float(et.rallies.radius):
						Effects.hasten(other, float(et.rallies.haste), dt * 2.0)
						left -= 1
			continue
		if et.has("slimes"):
			if e.burn_t <= 0.0:
				var reach := float(et.slimes.length)
				for other in enemies:
					var od: float = other.dist if other.lane == e.lane else path.dist_on(other.dist, other.lane, e.lane)
					if not is_nan(od) and od < e.dist and e.dist - od <= reach and other.type != e.type \
							and Effects.reaches(other, false):
						Effects.hasten(other, float(et.slimes.haste), dt * 2.0)
			continue
		e["act_cd"] -= dt
		if e.act_cd > 0.0:
			continue
		if et.has("drains"):
			if workers == null:
				workers = _workers_out()
			if _drain_worker(e, et.drains, workers):
				e["act_cd"] = float(et.drains.every)
		elif et.has("webs"):
			var prey := _nearest_unguarded_hive(e.pos, float(et.webs.range))
			if prey >= 0:
				hives[prey]["web_t"] = float(et.webs.seconds)
				hives[prey]["web_rate"] = float(et.webs.rate)
				hives[prey]["guard_t"] = float(et.webs.seconds) + float(et.webs.guard)
				events.append({"kind": "web", "from": e.pos, "to": trees[prey]})
				e["act_cd"] = float(et.webs.every)
		elif et.has("raids"):
			var prey := _nearest_unguarded_hive(e.pos, float(et.raids.range))
			if prey >= 0:
				_stun_hive(prey, et.raids, e.pos)
				e["act_cd"] = float(et.raids.every)
		elif et.has("curls"):
			e["curl_t"] = float(et.curls.seconds)
			e["act_cd"] = float(et.curls.every)
		elif et.has("charges"):
			if e.slow <= 0.0 and e.turn_t <= 0.0:
				Effects.hasten(e, float(et.charges.haste), float(et.charges.seconds))
				e["act_cd"] = float(et.charges.every)
		elif et.has("leaps"):
			if e.slow <= 0.0 and e.turn_t <= 0.0:
				var from: Vector2 = e.pos
				_place(e, e.dist + float(et.leaps.distance))
				e["act_cd"] = float(et.leaps.every)
				events.append({"kind": "leap", "from": from, "to": e.pos, "id": e.id, "distance": float(et.leaps.distance)})
		elif et.has("drops") and e.drops_left > 0:
			e["drops_left"] -= 1
			e["act_cd"] = float(et.drops.every)
			_spawn({"type": et.drops.type, "traits": []}, e.dist, e.lane)


## The closest hive within `r` of `p` that isn't on guard after a raid or web, or -1.
func _nearest_unguarded_hive(p: Vector2, r: float) -> int:
	var best := -1
	for i in hives:
		var d: float = trees[i].distance_to(p)
		if hives[i].guard_t <= 0.0 and d <= r and (best < 0 or d < trees[best].distance_to(p)):
			best = i
	return best


## A Mosquito drains the first worker bee in reach: the worker starts its trip over, so its
## pollen is lost, and the Mosquito heals.
func _drain_worker(e: Dictionary, how: Dictionary, workers: Array) -> bool:
	var reach := float(how.range)
	for w in workers:
		if w[1].distance_to(e.pos) <= reach:
			w[0]["t"] = 0.0
			e["hp"] = minf(e.max_hp, e.hp + float(how.heal))
			events.append({"kind": "drain", "from": w[1], "to": e.pos})
			workers.erase(w)
			return true
	return false


## Every worker bee away from its hive: [its link, where it is].
func _workers_out() -> Array:
	var out: Array = []
	for i in hives:
		for k in hives[i].links.size():
			if hives[i].links[k].t > 0.0:
				out.append([hives[i].links[k], worker_position(i, k)])
	return out


## Caltrops hit each ground enemy that walks over them once, until the charges run out.
func _spring_traps() -> void:
	for t in traps:
		var a: Dictionary = abilities[t.ability]
		for e in enemies:
			if t.charges <= 0:
				break
			var ed: float = path.dist_on(e.dist, e.lane, t.lane)
			if e.hp > 0.0 and not is_nan(ed) and absf(ed - t.dist) <= float(a.half_length) and not t.hit.has(e.id) and Effects.reaches(e, false):
				_hurt(e, float(a.damage), false, "abilities")
				t.hit[e.id] = true
				t["charges"] -= 1
	traps = traps.filter(func(t): return t.charges > 0)


## A mortar fires at its aim point whenever a visible ground enemy is in or near the blast,
## and the shell lands flight_seconds later on whoever is there by then.
func _fire_mortar(i: int) -> void:
	var h: Dictionary = hives[i]
	var c: Dictionary = h.data
	if h.cooldown > 0.0:
		return
	var watch := float(c.blast_radius) + 2.0
	for e in enemies:
		if e.pos.distance_to(h.aim) <= watch and Effects.reaches(e, bool(c.air)) and not Effects.is_hidden(e):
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
		var hit := _burst(i, s.pos, float(caste_of(i).blast_radius), null)
		if not hit.is_empty():
			# Specials and combos trigger once per shell, on the first enemy hit
			_apply_specials(i, hit[0])
			_apply_combos(i, hit[0])
		events.append({"kind": "shell", "pos": s.pos, "radius": float(caste_of(i).blast_radius),
			"color": hives[i].honey.center})
	shells = flying


func _forage(dt: float) -> void:
	var per_trip := pollen_per_trip()
	for i in hives:
		var h: Dictionary = hives[i]
		for link in h.links:
			var period := trip_seconds(link.dist)
			link["t"] += dt
			while link.t >= period:
				link["t"] -= period
				h.pollen[flowers[link.flower].color] += per_trip * nurse_boost(i, "boost_forage")


## Always-on effects around a hive: Fog, and castes that reveal stealth (Scout).
func _auras() -> void:
	var r := hive_range()
	for i in hives:
		var caste: Dictionary = caste_of(i)
		if caste.has("reveal_radius"):
			for e in enemies:
				if (e.stealth or e.burrows) and e.pos.distance_to(trees[i]) <= circle_of(i, "reveal_radius"):
					Effects.reveal(e, float(caste.reveal_seconds), true)
		for inf in hives[i].infusions:
			var s: Dictionary = inf.data
			if s.kind != "aura":
				continue
			if s.effect == "coat":
				if inf.cooldown <= 0.0:
					inf["cooldown"] = float(s.cooldown)
					for e in enemies:
						if e.pos.distance_to(trees[i]) <= r:
							Effects.coat(e, float(s.slow), float(s.vuln), float(s.duration), bool(s.air))
				continue
			if s.effect == "chill":
				if inf.cooldown <= 0.0:
					inf["cooldown"] = float(s.cooldown)
					for e in enemies:
						if e.pos.distance_to(trees[i]) <= r:
							Effects.chill(e, int(s.stacks), float(s.freeze), float(s.immune), bool(s.air))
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
		if z.t <= 0.0 or z.dist < path.start(z.lane):
			continue
		kept.append(z)
		z["tick"] -= dt
		if z.tick > 0.0:
			continue
		z["tick"] += tick
		var s: Dictionary = z.data
		var air := bool(s.get("air", false))
		# Everything inside comes up and is revealed, but the effect only reaches the
		# zone_max_hit enemies nearest the queen, so it doesn't scale with crowds.
		var inside := enemies.filter(func(e):
			var ed: float = path.dist_on(e.dist, e.lane, z.lane)
			return not is_nan(ed) and absf(ed - z.dist) <= z.half)
		inside.sort_custom(func(x, y): return x.dist > y.dist)
		var left := int(cfg.honeycomb.zone_max_hit)
		for e in inside:
			if s.kind == "pool":
				Effects.surface(e, tick * 1.5)
			if s.has("reveal_seconds"):
				Effects.reveal(e, float(s.reveal_seconds), air)
			if left <= 0 or not Effects.reaches(e, air):
				continue
			left -= 1
			match str(s.effect):
				"burn":
					Effects.burn(e, float(s.dps), tick * 2.0, air, z.hive)
				"slow":
					Effects.slow(e, "zone%d" % z.id, float(s.slow), tick * 1.5, air)
				"poison":
					Effects.poison(e, float(s.dps_per_stack), int(s.max_stacks), float(s.duration), air, z.hive)
				"chill":
					Effects.chill(e, int(s.stacks), float(s.freeze), float(s.immune), air)
				"coat":
					Effects.coat(e, float(s.slow), float(s.vuln), float(s.duration), air)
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
		var rate := WaveBuilder.kill_wax(cfg.waves, wave)
		if rate == 1.0:
			wax += roundi(float(et.wax) * colony_mult("kill_wax"))
		else:  # small pay adds up instead of being rounded away
			wax_part += float(et.wax) * colony_mult("kill_wax") * rate
			wax += int(wax_part)
			wax_part -= int(wax_part)
		wax += int(e.bounty) if e.bounty_t > 0.0 else 0
		if has_captain() and e.pos.distance_to(captain.pos) <= float(captain_type.xp_radius):
			_train_captain(float(et.cost))
		if et.essence != "" and not e.hatched:
			essence[et.essence] += int(et.get("essence_count", 1))
		if e.champion != "":
			champions_stopped += 1
			wax += int(cfg.champions.wax)
			essence[et.essence] += int(cfg.champions.essence)
			events.append({"kind": "champion_down", "name": champion_name(e), "pos": e.pos, "wax": int(cfg.champions.wax),
				"essence": et.essence, "count": int(cfg.champions.essence)})
			if champion_types[e.champion].has("brood"):
				_hatch(e, champion_types[e.champion].brood)
		killed[e.type] = killed.get(e.type, 0) + 1
		events.append({"kind": "kill", "type": e.type, "pos": e.pos})
		if e.poison_spread and e.poison_stacks > 0:
			var n = _nearest_enemy(e.pos, float(e.poison_spread_radius), e)
			if n != null and Effects.reaches(n, false):
				n["poison_stacks"] = maxi(n.poison_stacks, e.poison_stacks)
				n["poison_dps"] = maxf(n.poison_dps, e.poison_dps)
				n["poison_t"] = maxf(n.poison_t, e.poison_t)
				n["poison_by"] = e.poison_by
				n["poison_spread"] = true
				n["poison_spread_radius"] = e.poison_spread_radius
		# A Bombardier goes off when it dies, unless it's frozen
		if et.has("blast") and e.freeze_t <= 0.0:
			events.append({"kind": "blast", "pos": e.pos, "radius": float(et.blast.range)})
			for i in hives:
				if hives[i].guard_t <= 0.0 and trees[i].distance_to(e.pos) <= float(et.blast.range):
					_stun_hive(i, et.blast, e.pos)
		if et.has("hatches"):
			_hatch(e, et.hatches)
		if not e.cargo.is_empty():
			_unload(e)


## Venom and cold from every cell and from a Nurse nearby, and the center's freezing. None of
## them reach Flying enemies.
func _apply_honey(i: int, target: Dictionary) -> void:
	var h: Dictionary = hives[i]
	var c: Dictionary = h.data
	var venom: float = job(i, "venom") * float(c.get("venom_mult", 1.0)) + nurse_boost(i, "boost_venom")
	if venom > 0.0:
		var g: Dictionary = honey_types.green
		if Effects.poison(target, venom, int(g.max_stacks), float(g.duration), false, i) and float(c.get("venom_spread", 0.0)) > 0.0:
			target["poison_spread"] = true
			target["poison_spread_radius"] = float(c.venom_spread)
	var slow: float = job(i, "slow") + nurse_boost(i, "boost_slow")
	if slow > 0.0:
		Effects.slow(target, "hive%d" % i, slow, float(honey_types.blue.duration), false)
	if c.has("chill_stacks"):
		Effects.chill(target, int(c.chill_stacks), float(c.chill_seconds) * colony_mult("cold"), 2.5, false)


## Border combos that trigger on a sting, each on its own cooldown.
func _apply_combos(i: int, target: Dictionary) -> void:
	var h: Dictionary = hives[i]
	for key in h.honey.borders:
		if not combos.has(key) or h.combo_cd.get(key, 0.0) > 0.0:
			continue
		var c: Dictionary = combos[key]
		var applied := false
		var radius := float(c.get("radius", 0.0))
		var left := int(c.get("max_hit", 9999)) - 1  # the stung enemy always gets a place
		for e in enemies:
			if not is_same(e, target):
				if left <= 0 or e.pos.distance_to(target.pos) > radius:
					continue
				left -= 1
			match str(c.kind):
				"root":
					applied = Effects.root(e, float(c.duration)) or applied
				"ground":
					applied = Effects.ground(e, float(c.duration)) or applied
				"blast":
					if not Effects.is_under(e):
						_hurt(e, float(c.damage), false, i)
						applied = true
				"push":
					if not Effects.is_under(e):
						_place(e, e.dist - float(c.distance) * e.cc)
						applied = true
				"crack":
					if e.shell > 0 and is_same(e, target):
						_crack_shell(e, int(c.shell_hits))
						applied = true
					applied = Effects.crack(e, float(c.duration)) or applied
				"ignite":
					applied = Effects.burn(e, float(c.dps), float(c.duration), false, i) or applied
				"glaze":
					if e.thaw_t <= 0.0 and Effects.reaches(e, false):
						Effects.freeze(e, float(c.duration), float(c.immune))
						applied = true
				"bounty":
					if e.bounty_t <= 0.0:
						e["bounty_t"] = float(c.duration)
						e["bounty"] = int(c.wax)
						applied = true
				"hush":
					applied = Effects.hush(e, float(c.duration)) or applied
				"reveal":
					if Effects.is_hidden(e):
						applied = Effects.reveal(e, float(c.duration), true) or applied
		if applied:
			h.combo_cd[key] = combo_cooldown(key, h.honey.borders[key])
			combos_made[key] = true
			events.append({"kind": "combo", "combo": key, "pos": target.pos})


## Infused specials that trigger on a sting.
func _apply_specials(i: int, target: Dictionary) -> void:
	for inf in hives[i].infusions:
		var s: Dictionary = inf.data
		var air := bool(s.get("air", false))
		match str(s.kind):
			"shatter":
				Effects.chill(target, int(s.stacks), float(s.freeze), float(s.immune), air)
				if target.freeze_t > 0.0:
					_hurt(target, hive_damage(i) * float(s.bonus), true, i)
			"burn":
				Effects.burn(target, float(s.dps), float(s.duration), air, i)
			"chain_burn":
				Effects.burn(target, float(s.dps), float(s.duration), air, i)
				var hit: Array = [target]
				for j in int(s.jumps):
					var n = _nearest_enemy_excluding(target.pos, float(s.jump_radius), hit)
					if n == null:
						break
					Effects.burn(n, float(s.dps), float(s.duration), air, i)
					hit.append(n)
			"hex":
				Effects.hex(target, float(s.bonus), float(s.duration))
			"encase":
				if inf.cooldown <= 0.0 and not Effects.is_held(target) and (air or Effects.reaches(target, false)):
					inf["cooldown"] = float(s.cooldown)
					if air:
						Effects.ground(target, float(s.hold))
					Effects.root(target, float(s.hold))
					Effects.hex(target, float(s.bonus), float(s.hold))
			"rot":
				if Effects.rot(target, float(s.dps_per_stack), int(s.max_stacks), float(s.duration), float(s.armor_per_stack), air, i) and target.shell > 0:
					_crack_shell(target, 1)
			"pool", "drift":
				if inf.cooldown <= 0.0:
					inf["cooldown"] = float(s.cooldown)
					_add_zone(inf.special, i, s, target)


## A pool or cloud on the path where `target` is.
func _add_zone(special: String, i: int, s: Dictionary, target: Dictionary) -> void:
	_next_zone += 1
	zones.append({
		"id": _next_zone,
		"special": special,
		"hive": i,
		"data": s,
		"dist": target.dist,
		"lane": target.lane,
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
## A Carrier bursts: everything it held comes out behind it, one after another.
func _unload(parent: Dictionary) -> void:
	var back := 0.0
	for c in parent.cargo:
		for k in int(c.count):
			var entry := {"type": c.type, "traits": c.get("traits", []), "hatched": true}
			if c.has("cargo"):
				entry["cargo"] = c.cargo
			_spawn(entry, parent.dist - back, parent.lane)
			back += float(enemy_types.carrier.cargo_spacing)
	events.append({"kind": "hatch", "type": parent.type, "pos": parent.pos})


## Takes `hits` off an Ironclad's shell. Once it's gone the insect is hurt like any other.
func _crack_shell(e: Dictionary, hits: int) -> void:
	e["shell"] = maxi(0, e.shell - hits)
	if e.shell == 0:
		events.append({"kind": "shell_broken", "pos": e.pos, "id": e.id})


func _hatch(parent: Dictionary, hatches: Dictionary) -> void:
	for k in int(hatches.count):
		_spawn({"type": hatches.type, "traits": []}, parent.dist - k * float(hatches.spacing), parent.lane)
	events.append({"kind": "hatch", "type": parent.type, "pos": parent.pos})


func _spawn(entry: Dictionary, dist: float = 0.0, lane: int = 0) -> void:
	dist = maxf(dist, path.start(lane))
	var et: Dictionary = enemy_types[entry.type]
	_next_id += 1
	var armor := 0.0
	var status: Dictionary = Effects.new_status()
	var health := float(et.health) * float(entry.get("hp_mult", 1.0))
	var champ: Dictionary = champion_types[entry.champion] if entry.has("champion") else {}
	if entry.has("champion"):
		health = float(entry.health)
		armor += float(champ.get("armor", 0.0))
		status["regen"] += health * float(champ.get("regen", 0.0))
	if not et.get("boss", false) and champ.is_empty():
		health *= float(cfg.rules.enemy_health) * WaveBuilder.health(cfg.waves, wave)
	for tr in entry.traits:
		var td: Dictionary = trait_types.get(tr, {})
		armor += float(td.get("armor", 0.0))
		status["regen"] += health * float(td.get("regen", 0.0))
		if td.has("resist"):
			status["resist"] = str(td.resist)
		if td.has("burrow_down"):
			status["burrows"] = true
			status["burrow_up"] = float(td.burrow_up)
			status["burrow_down"] = float(td.burrow_down)
	var e := {
		"id": _next_id,
		"type": entry.type,
		"traits": entry.traits,
		"armor": armor,
		"flying": "flying" in entry.traits,
		"stealth": "stealth" in entry.traits,
		"hp": health,
		"max_hp": health,
		"dist": dist,
		"lane": lane,
		"speed": float(et.speed) * float(champ.get("speed", 1.0)),
		"champion": entry.get("champion", ""),
		"cargo": entry.get("cargo", et.get("cargo", [])),
		"hatched": entry.get("hatched", false),
		"lives": int(et.lives) + (int(cfg.champions.lives) if entry.has("champion") else 0),
		"pos": path.position_at(dist, lane),
	}
	for tr in entry.traits:
		if trait_types.get(tr, {}).has("shell"):
			status["shell"] = maxi(int(trait_types[tr].shell), int(et.get("shell_hits", 0)))
	status["hide"] = float(et.get("hide", 0.0))
	status["hide_rest"] = float(et.get("hide_rest", 1.0))
	status["cc"] = float(champ.get("cc", et.get("cc", 1.0)))
	status["tunnel"] = path.in_tunnel(dist, lane)
	status["frenzy"] = float(et.get("frenzy", 0.0))
	status["adapts"] = bool(et.get("adapts", false))
	status["curl_block"] = float(et.curls.block) if et.has("curls") else 0.0
	if et.has("shield"):
		status["shield"] = float(et.shield.health)
		status["shield_max"] = float(et.shield.health)
		status["shield_rate"] = float(et.shield.per_second)
		status["shield_delay"] = float(et.shield.delay)
	e.merge(status)
	for key in ["heals", "raids", "leaps", "drops", "slimes", "charges", "drains", "webs", "rallies", "curls"]:
		if et.has(key):
			e["act_cd"] = float(et[key].get("first", et[key].get("every", 0.0)))
			e["drops_left"] = int(et[key].get("count", 0))
	enemies.append(e)


func _pick_target(origin: Vector2, mode: String, r: float, air: bool = true, sees_stealth: bool = false):
	var best = null
	var best_score := -INF
	for e in enemies:
		var d: float = origin.distance_to(e.pos)
		if d > r or e.tunnel or (e.flying and not air and Effects.is_airborne(e)) \
				or ((e.stealth or e.burrows) and not sees_stealth and Effects.is_hidden(e)):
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
