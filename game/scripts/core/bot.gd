## The simple buyer from the design doc's simulation: build hives first (2, plus 1 more
## allowed every N waves) on the trees that cover the most path, then buy the cheapest level.
## When a hive slot is open but unaffordable, it saves for the hive.
##
## Honey strategies (how it fills each hive's 7 cells with pollen):
##   plain     never fills cells
##   dominant  fills every cell with the color the hive gathers fastest
##   red / purple / green   fills only with that color, where the hive can gather it
##   mixed     center and two ring cells in the fastest color, the rest in the others
##   split     two clusters: center + cells 1-3 in the fastest color, cells 4-6 in the
##             second color (if the hive has one), so the hive can hold two specials
##
## Add "+<essence>" to infuse every cluster of 3+ cells once affordable:
##   +Fang, +Shell, +Wing, or +auto (whichever essence the bot holds most of).
## Add "+plant" to plant a sapling (with essence) wherever it would cover clearly more
## path than any free tree. Flags combine: "split+auto+plant".
## Caste flags: "+bomb" makes every second hive a Bomb hive; "+scout" makes every third
## hive a Scout hive, on the worst free tree (its sting reaches everywhere; only
## its stealth reveal depends on the tree).
## "+mortar" makes every third hive (the 2nd, 5th...) a Mortar aimed at the best bend in
## reach; "+swarm" makes every second hive a Swarm hive. Precedence: scout, mortar, bomb, swarm.
##
## Every strategy except "plain" answers stealth: if it is coming and the bot has no Scout
## and fewer than two Toxic Pools, the next hive is a Scout. One pool leaves gaps.
extends RefCounted

const Honeycomb = preload("res://scripts/core/honeycomb.gd")

const STRATEGIES: Array[String] = [
	"plain", "dominant", "red", "purple", "green", "mixed", "split",
	"dominant+auto", "split+auto", "split+Fang", "split+Shell", "split+Wing", "split+auto+plant",
	"plain+bomb", "plain+scout", "split+bomb", "split+scout", "split+auto+bomb+scout",
	"split+auto+plant+bomb+scout",
	"plain+mortar", "plain+swarm", "split+mortar", "split+swarm", "split+auto+plant+mortar+swarm",
]
const NON_ESSENCE_FLAGS := ["plant", "bomb", "scout", "mortar", "swarm"]
## Plant only where a spot covers at least this much more path than the best free tree.
const PLANT_MARGIN := 2.0
## Fill order: center first, then a connected arc, so clusters grow from the center.
const FILL_ORDER := [0, 1, 2, 3, 4, 5, 6]


static func allowed_hives(b) -> int:
	var sim: Dictionary = b.cfg.sim
	var next: int = b.wave + 1
	var allowed := int(sim.bot_start_hives) + floori(float(next - 1) / float(sim.bot_extra_hive_every))
	return mini(allowed, b.trees.size())


static func next_caste(b, parts: Array) -> String:
	var n: int = b.hives.size()
	if parts[0] != "plain" and needs_detection(b):
		return "scout"
	if "scout" in parts and n % 3 == 2:
		return "scout"
	if "mortar" in parts and n % 3 == 1:
		return "mortar"
	if "bomb" in parts and n % 2 == 1:
		return "bomb"
	if "swarm" in parts and n % 2 == 1:
		return "swarm"
	return "sting"


## Whether the next wave brings stealth and the hives can't reliably reveal it yet.
static func needs_detection(b) -> bool:
	var coming := false
	var pools := 0
	for key in b.wave_trait_counts(b.wave + 1):
		coming = coming or str(key).begins_with("stealth ")
	if not coming:
		return false
	for i in b.hives:
		if b.caste_of(i).has("reveal_radius"):
			return false
		for inf in b.hives[i].infusions:
			if b.specials[inf.special].has("reveal_seconds"):
				pools += 1
	return pools < 2


static func act(b, strategy: String = "plain") -> void:
	var parts := strategy.split("+")
	while true:
		var caste := next_caste(b, parts)
		var free := worst_free_tree(b) if caste == "scout" else best_free_tree(b)
		if b.hives.size() < allowed_hives(b) and free >= 0:
			if not b.build_hive(free, caste):
				break  # save wax for the hive
			continue
		var cheapest := -1
		var cost := 1 << 30
		for i in b.hives:
			var c: int = b.upgrade_cost(i)
			if c >= 0 and c < cost:
				cost = c
				cheapest = i
		if cheapest < 0 or not b.upgrade(cheapest):
			break
	paint(b, parts[0])
	if "plant" in parts:
		plant(b)
	for p in parts.slice(1):
		if not p in NON_ESSENCE_FLAGS:
			infuse(b, p)


static func best_free_tree(b) -> int:
	var best := -1
	for i in b.trees.size():
		if b.hives.has(i) or not b.is_tree_ready(i):
			continue
		if best < 0 or b.tree_coverage[i] > b.tree_coverage[best]:
			best = i
	return best


static func worst_free_tree(b) -> int:
	var worst := -1
	for i in b.trees.size():
		if b.hives.has(i) or not b.is_tree_ready(i):
			continue
		if worst < 0 or b.tree_coverage[i] < b.tree_coverage[worst]:
			worst = i
	return worst


## The color each cell should end up with for this hive, or "" to leave it empty.
static func plan_cells(b, i: int, strategy: String) -> Array:
	var rates: Dictionary = b.pollen_rates(i)
	var ranked: Array = rates.keys()
	ranked.sort_custom(func(x, y): return rates[x] > rates[y])
	var out: Array = []
	out.resize(7)
	out.fill("")
	if ranked.is_empty() or strategy == "plain":
		return out
	match strategy:
		"dominant":
			out.fill(ranked[0])
		"mixed":
			for k in 7:
				out[k] = ranked[0] if k <= 2 else ranked[(k - 2) % ranked.size()]
		"split":
			var second: String = ranked[1] if ranked.size() > 1 else ranked[0]
			for k in 7:
				out[k] = ranked[0] if k <= 3 else second
		_:
			if rates.has(strategy):
				out.fill(strategy)
	return out


static func plant(b) -> void:
	var cost: Dictionary = b.plant_cost()
	for k in cost:
		if b.essence.get(k, 0) < cost[k]:
			return
	# Don't plant while another tree is still growing.
	for i in b.trees.size():
		if not b.is_tree_ready(i):
			return
	var best_free := 0.0
	for i in b.trees.size():
		if not b.hives.has(i):
			best_free = maxf(best_free, b.tree_coverage[i])
	var spot := best_plant_spot(b)
	if spot.x >= 0.0 and b.path_coverage_at(spot) >= best_free + PLANT_MARGIN:
		b.plant(spot)


## Grid search for the valid spot covering the most path; (-1, -1) if none.
static func best_plant_spot(b) -> Vector2:
	var best := Vector2(-1, -1)
	var best_cov := -1.0
	var y := 0.5
	while y < b.map_size.y:
		var x := 0.5
		while x < b.map_size.x:
			var p := Vector2(x, y)
			if b.plant_problem(p) == "":
				var cov: float = b.path.coverage(p, b.hive_range(), 0.2)
				if cov > best_cov:
					best_cov = cov
					best = p
			x += 0.5
		y += 0.5
	return best


## Infuse each un-infused cluster of 3+ cells, if the bot can afford it.
static func infuse(b, policy: String) -> void:
	for i in b.hives:
		for group in Honeycomb.all_clusters(b.hives[i].cells):
			var kind := policy
			if policy == "auto":
				kind = ""
				for k in b.essence_kinds():
					if kind == "" or b.essence[k] > b.essence[kind]:
						kind = k
			b.infuse(i, group[0], kind)


static func paint(b, strategy: String) -> void:
	for i in b.hives:
		var want := plan_cells(b, i, strategy)
		for cell in FILL_ORDER:
			if want[cell] != "" and b.hives[i].cells[cell] != want[cell]:
				if not b.paint(i, cell, want[cell]):
					break
