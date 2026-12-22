## The hive's hex grid. Cell 0 is the center; cells 1-6 ring it, going around. A fully
## grown hive adds a second ring, cells 7-18: 7 is outside 1, 8 lies between 1 and 2, and so on.
## A cell holds a honey color id ("red", ...) or "" when empty.
extends RefCounted

const CELLS := 7
const FULL_CELLS := 19
## Cell centers, in units of the distance between touching cells.
static var POSITIONS: Array = _make_positions()
## Touching cells for the full comb; smaller combs ignore cells they don't have.
static var NEIGHBORS: Array = _make_neighbors()


static func _make_positions() -> Array:
	var dirs: Array = []
	for k in 6:
		dirs.append(Vector2.from_angle(deg_to_rad(60.0 * k - 60.0)))
	var out: Array = [Vector2.ZERO]
	out.append_array(dirs)
	for k in 6:
		out.append(dirs[k] * 2.0)
		out.append(dirs[k] + dirs[(k + 1) % 6])
	return out


static func _make_neighbors() -> Array:
	var out: Array = []
	for a in FULL_CELLS:
		var near: Array = []
		for b in FULL_CELLS:
			if a != b and POSITIONS[a].distance_to(POSITIONS[b]) < 1.1:
				near.append(b)
		out.append(near)
	return out


static func empty_cells() -> Array:
	var cells: Array = []
	cells.resize(CELLS)
	cells.fill("")
	return cells


## Cells of the same-color group that contains `start`, sorted (empty if that cell is empty).
static func cluster_cells(cells: Array, start: int) -> Array:
	var color: String = cells[start]
	if color == "":
		return []
	var seen := {start: true}
	var stack := [start]
	while not stack.is_empty():
		var c: int = stack.pop_back()
		for n in NEIGHBORS[c]:
			if n < cells.size() and not seen.has(n) and cells[n] == color:
				seen[n] = true
				stack.append(n)
	var out: Array = seen.keys()
	out.sort()
	return out


static func cluster_size(cells: Array, start: int) -> int:
	return cluster_cells(cells, start).size()


## Every same-color group, each as a sorted cell list.
static func all_clusters(cells: Array) -> Array:
	var done := {}
	var out: Array = []
	for c in cells.size():
		if cells[c] == "" or done.has(c):
			continue
		var group := cluster_cells(cells, c)
		for g in group:
			done[g] = true
		out.append(group)
	return out


## {center, cluster, tier, filled, counts, ranks}: `ranks` lists the colors, the center's first and
## then by how many cells they fill. The center's color sets the attack, and the size of
## the center's same-color cluster sets the tier (1 = base, then one per threshold reached).
static func analyze(cells: Array, tiers: Array) -> Dictionary:
	var center: String = cells[0]
	var cluster := cluster_size(cells, 0)
	var tier := 1
	if center != "":
		for t in tiers:
			if cluster >= int(t):
				tier += 1
	var filled := 0
	var counts := {}
	for c in cells:
		if c != "":
			filled += 1
			counts[c] = counts.get(c, 0) + 1
	var ranks: Array = counts.keys()
	ranks.sort_custom(func(a, b): return a == center or b != center and (counts[a] > counts[b] or counts[a] == counts[b] and a < b))
	return {"center": center, "cluster": cluster, "tier": tier, "filled": filled, "counts": counts, "ranks": ranks, "borders": borders(cells)}


## Shared edges between two different honey colors: {"purple+red": 2}, colors sorted.
static func borders(cells: Array) -> Dictionary:
	var out: Dictionary = {}
	for c in cells.size():
		for n in NEIGHBORS[c]:
			if n <= c or n >= cells.size():
				continue
			var a: String = cells[c]
			var b: String = cells[n]
			if a == "" or b == "" or a == b:
				continue
			var key := (a + "+" + b) if a < b else (b + "+" + a)
			out[key] = out.get(key, 0) + 1
	return out


## Whether two groups of cells share a cell or touch.
static func touching(a: Array, b: Array) -> bool:
	for c in a:
		if c in b:
			return true
		for n in NEIGHBORS[c]:
			if n in b:
				return true
	return false
