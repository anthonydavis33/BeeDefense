## Hex tile maps. A map file with `tiles` is drawn as rows of pointy-top hexes; `compile` turns it
## into the same map data an older map file holds (path points, trees, saplings, flowers, water),
## so the rules never deal with tiles. The tiles are kept under `hex` for drawing and planting.
##
## Grid: "odd-r" offset coordinates [col, row]. Odd rows sit half a hex to the right. A hex is one
## map unit across, so the center of [col, row] is (col + 0.5 for odd rows, row * H).
## In `tiles`, each row is a string with two characters per hex: tile `col` of row `row` is the
## character at index 2 * col + (row % 2). Spaces in between keep the text looking like a honeycomb.
extends RefCounted

const H := 0.8660254037844386  ## distance between rows: sqrt(3) / 2
const RADIUS := 0.5773502691896258  ## center to corner: 1 / sqrt(3)
const SMOOTH := 0.51  ## path points closer than this to a straight line are dropped: a straight run across rows zigzags by half a hex

const LEGEND := {
	".": "grass", "#": "path", "N": "nest", "Q": "queen", "T": "tree", "s": "sapling", "~": "water",
	"r": "flower:red", "p": "flower:purple", "g": "flower:green", "b": "flower:blue", "a": "flower:amber",
}
const WALKABLE := ["path", "nest", "queen"]


static func center(cell: Vector2i) -> Vector2:
	return Vector2(cell.x + 0.5 * (cell.y & 1), cell.y * H)


## The hex that contains `p`.
static func cell_at(p: Vector2) -> Vector2i:
	# To axial coordinates, round in cube coordinates, then back to offset ones
	var r := p.y / H
	var q := p.x - r * 0.5
	var s := -q - r
	var rq := roundf(q)
	var rr := roundf(r)
	var rs := roundf(s)
	var dq := absf(rq - q)
	var dr := absf(rr - r)
	var ds := absf(rs - s)
	if dq > dr and dq > ds:
		rq = -rr - rs
	elif dr > ds:
		rr = -rq - rs
	var row := int(rr)
	return Vector2i(int(rq) + (row - (row & 1)) / 2, row)


static func neighbors(cell: Vector2i) -> Array:
	var odd := cell.y & 1
	var out: Array = [cell + Vector2i(1, 0), cell + Vector2i(-1, 0)]
	for dy in [-1, 1]:
		out.append(cell + Vector2i(odd - 1, dy))
		out.append(cell + Vector2i(odd, dy))
	return out


## Corners of the hex around `c`, in map units.
static func corners(c: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in 6:
		var a := TAU * k / 6.0 + PI / 6.0
		out.append(c + Vector2(cos(a), sin(a)) * RADIUS)
	return out


## Turn a hex map into plain map data. Maps without `tiles` come back unchanged.
static func compile(m: Dictionary) -> Dictionary:
	if not m.has("tiles"):
		return m
	var legend: Dictionary = LEGEND.duplicate()
	legend.merge(m.get("legend", {}), true)
	var cells := {}
	var cols := 0
	var rows: Array = m.tiles
	for row in rows.size():
		var line: String = rows[row]
		var col := 0
		while 2 * col + (row & 1) < line.length():
			var ch := line[2 * col + (row & 1)]
			if ch != " ":
				if not legend.has(ch):
					push_error("%s: unknown tile '%s' at [%d, %d]" % [m.get("name", "map"), ch, col, row])
				else:
					cells[Vector2i(col, row)] = legend[ch]
			col += 1
		cols = maxi(cols, col)
	var out := m.duplicate(true)
	out.erase("tiles")
	out.erase("legend")
	var trees: Array = []
	var saplings: Array = []
	var flowers: Array = []
	var water: Array = []
	var nests: Array = []
	var queen := Vector2i(-1, -1)
	var waves: Dictionary = m.get("saplings", {})
	for row in rows.size():
		for col in cols:
			var cell := Vector2i(col, row)
			var tile: String = cells.get(cell, "")
			var c := center(cell)
			match tile:
				"tree":
					trees.append([c.x, c.y])
				"sapling":
					var key := "%d,%d" % [col, row]
					if not waves.has(key):
						push_error("%s: sapling at [%s] has no wave in `saplings`" % [m.get("name", "map"), key])
					saplings.append([c.x, c.y, int(waves.get(key, 1))])
				"water":
					water.append([c.x, c.y, RADIUS])
				"nest":
					nests.append(cell)
				"queen":
					queen = cell
			if tile.begins_with("flower:"):
				flowers.append([c.x, c.y, tile.substr(7)])
				cells[cell] = "grass"
	if nests.is_empty() or queen.x < 0:
		push_error("%s: a hex map needs a nest (N) and a queen (Q)" % m.get("name", "map"))
		return out
	# One trail per nest, the longest first. `nests` gives the wave a nest opens on, keyed "col,row"
	var opens: Dictionary = m.get("nests", {})
	var trails: Array = []
	var steps := _steps_to(queen, cells)
	for n in nests:
		var route := _route(n, steps)
		trails.append({"route": route, "from_wave": int(opens.get("%d,%d" % [n.x, n.y], 0))})
	trails.sort_custom(func(a, b): return a.route.size() > b.route.size())
	# Where a trail first meets an earlier one. Smoothing keeps these hexes, so trails that
	# share a stretch get the very same points along it and path_curve.gd sees them join.
	var junctions := {}
	var seen := {}
	for t in trails:
		for cell in t.route:
			if seen.has(cell):
				junctions[cell] = true
				break
		for cell in t.route:
			seen[cell] = true
	out["trails"] = []
	for t in trails:
		out.trails.append({"points": _points(t.route, junctions), "from_wave": t.from_wave})
	out["path"] = out.trails[0].points
	# Number trees from the entrance to the queen, so tree 0 is the first one insects pass
	var by_progress := func(a, b): return _progress(out.path, a) < _progress(out.path, b)
	trees.sort_custom(by_progress)
	saplings.sort_custom(by_progress)
	out["trees"] = trees
	out["saplings"] = saplings
	out["flowers"] = flowers
	out["water"] = water
	if not out.has("size"):
		out["size"] = [cols, (rows.size() - 1) * H]
	out["hex"] = {"cells": cells, "cols": cols, "rows": rows.size()}
	return out


## How many steps each walkable hex is from the queen.
static func _steps_to(queen: Vector2i, cells: Dictionary) -> Dictionary:
	var steps := {queen: 0}
	var todo: Array = [queen]
	while not todo.is_empty():
		var cell: Vector2i = todo.pop_front()
		for n in neighbors(cell):
			if not steps.has(n) and cells.get(n, "") in WALKABLE:
				steps[n] = steps[cell] + 1
				todo.append(n)
	return steps


## The shortest walk from a nest to the queen.
static func _route(nest: Vector2i, steps: Dictionary) -> Array:
	if not steps.has(nest):
		push_error("The nest at %s can't reach the queen" % nest)
		return [nest]
	var out: Array = [nest]
	var cell := nest
	while steps[cell] > 0:
		for n in neighbors(cell):
			if steps.get(n, -1) == steps[cell] - 1:
				cell = n
				break
		out.append(cell)
	return out


## Hex centers along a route, with the zigzag of a hex line smoothed out. Junction hexes are
## kept, and each piece between them is smoothed on its own.
static func _points(route: Array, junctions: Dictionary = {}) -> Array:
	var pts: Array = []
	var piece: Array = []
	for k in route.size():
		piece.append(center(route[k]))
		if (junctions.has(route[k]) and piece.size() > 1) or k == route.size() - 1:
			var smooth := _simplify(piece)
			pts += smooth if pts.is_empty() else smooth.slice(1)
			piece = [center(route[k])]
	var out: Array = []
	for p in pts:
		out.append([snappedf(p.x, 0.001), snappedf(p.y, 0.001)])
	return out


## Ramer-Douglas-Peucker: keep only the points that bend the line by more than SMOOTH.
static func _simplify(pts: Array) -> Array:
	if pts.size() < 3:
		return pts
	var far := 0.0
	var at := 0
	for k in range(1, pts.size() - 1):
		var d := _off_line(pts[k], pts[0], pts[-1])
		if d > far:
			far = d
			at = k
	if far <= SMOOTH:
		return [pts[0], pts[-1]]
	var left := _simplify(pts.slice(0, at + 1))
	var right := _simplify(pts.slice(at))
	return left.slice(0, -1) + right


## How far along the path points the nearest point to `at` is.
static func _progress(path: Array, at: Array) -> float:
	var p := Vector2(at[0], at[1])
	var best := INF
	var out := 0.0
	var walked := 0.0
	for k in path.size() - 1:
		var a := Vector2(path[k][0], path[k][1])
		var b := Vector2(path[k + 1][0], path[k + 1][1])
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(q) < best - 0.001:
			best = p.distance_to(q)
			out = walked + a.distance_to(q)
		walked += a.distance_to(b)
	return out


static func _off_line(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
