## The hive's hex grid. Cell 0 is the center; cells 1-6 ring it, going around.
## A cell holds a honey color id ("red", ...) or "" when empty.
## The 19-cell hive later adds a second ring; only the 7-cell layout exists so far.
extends RefCounted

const CELLS := 7
const NEIGHBORS: Array = [
	[1, 2, 3, 4, 5, 6],
	[0, 2, 6], [0, 1, 3], [0, 2, 4], [0, 3, 5], [0, 4, 6], [0, 5, 1],
]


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
			if not seen.has(n) and cells[n] == color:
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
	for c in CELLS:
		if cells[c] == "" or done.has(c):
			continue
		var group := cluster_cells(cells, c)
		for g in group:
			done[g] = true
		out.append(group)
	return out


## {center, cluster, tier, filled}: the center's color sets the attack, and the size of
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
	for c in cells:
		if c != "":
			filled += 1
	return {"center": center, "cluster": cluster, "tier": tier, "filled": filled, "borders": borders(cells)}


## Shared edges between two different honey colors: {"purple+red": 2}, colors sorted.
static func borders(cells: Array) -> Dictionary:
	var out: Dictionary = {}
	for c in CELLS:
		for n in NEIGHBORS[c]:
			if n <= c:
				continue
			var a: String = cells[c]
			var b: String = cells[n]
			if a == "" or b == "" or a == b:
				continue
			var key := (a + "+" + b) if a < b else (b + "+" + a)
			out[key] = out.get(key, 0) + 1
	return out
