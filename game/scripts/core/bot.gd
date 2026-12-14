## The simple buyer from the design doc's simulation: build hives first (2, plus 1 more
## allowed every N waves) on the trees that cover the most path, then buy the cheapest level.
## When a hive slot is open but unaffordable, it saves for the hive.
##
## Honey strategies (how it fills each hive's 7 cells with pollen):
##   plain     never fills cells
##   dominant  fills every cell with the color the hive gathers fastest
##   red / purple / green   fills only with that color, where the hive can gather it
##   mixed     center and two ring cells in the fastest color, the rest in the others
extends RefCounted

const STRATEGIES: Array[String] = ["plain", "dominant", "red", "purple", "green", "mixed"]
## Fill order: center first, then a connected arc, so clusters grow from the center.
const FILL_ORDER := [0, 1, 2, 3, 4, 5, 6]


static func allowed_hives(b) -> int:
	var sim: Dictionary = b.cfg.sim
	var next: int = b.wave + 1
	var allowed := int(sim.bot_start_hives) + floori(float(next - 1) / float(sim.bot_extra_hive_every))
	return mini(allowed, b.trees.size())


static func act(b, strategy: String = "plain") -> void:
	while true:
		if b.hives.size() < allowed_hives(b):
			if not b.build_hive(best_free_tree(b)):
				break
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
	paint(b, strategy)


static func best_free_tree(b) -> int:
	var best := -1
	for i in b.trees.size():
		if b.hives.has(i):
			continue
		if best < 0 or b.tree_coverage[i] > b.tree_coverage[best]:
			best = i
	return best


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
		_:
			if rates.has(strategy):
				out.fill(strategy)
	return out


static func paint(b, strategy: String) -> void:
	for i in b.hives:
		var want := plan_cells(b, i, strategy)
		for cell in FILL_ORDER:
			if want[cell] != "" and b.hives[i].cells[cell] != want[cell]:
				if not b.paint(i, cell, want[cell]):
					break
