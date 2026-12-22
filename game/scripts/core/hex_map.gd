## Hex tile maps. A map file with `tiles` is drawn as rows of pointy-top hexes; `compile` turns it
## into the same map data an older map file holds (path points, trees, saplings, flowers, water),
## so the rules never deal with tiles. The tiles are kept under `hex` for drawing and planting.
##
## Grid: "odd-r" offset coordinates [col, row]. Odd rows sit half a hex to the right. A hex is one
## map unit across, so the center of [col, row] is (col + 0.5 for odd rows, row * H).
## In `tiles`, each row is a string with two characters per hex: tile `col` of row `row` is the
## character at index 2 * col + (row % 2). Spaces in between keep the text looking like a honeycomb.
##
## Maps that change (see docs/map-design.md):
## - Obstacles (x bramble, o rock, l log) block planting. `under` keyed "col,row" says what a
##   `clear` action reveals there (grass if unlisted): a tree, a flower or water.
## - A switch (S) has `switches` keyed "col,row": {"gates": [[cells], [cells]], "start": 0}. In
##   position k the gate hexes (G) of list k are open and the others shut.
## - `boss_nest` "col,row" sends every boss from that nest; without it bosses take turns with the rest.
## - A burrow (O) has `burrows` keyed "col,row": {"to": "col,row", "plugged": false}. Walkers that
##   reach it go underground to the other hole; flyers stay on the path.
## - A crossing (+) is path that insects only go straight through, so a path can cross itself
##   without a shortcut at the crossing. Hexes around a crossing connect only through it.
## - A tunnel (=) is path underground: nothing reaches an insect there, and nothing can be put on it.
## Switches and burrows are toggles. Every setting of them gets its own trails, worked out here,
## so the rules only pick which trail a new insect takes (`routes`). Insects already walking keep
## theirs. `events` (a trigger and actions) are checked here and kept for the rules to run.
extends RefCounted

const H := 0.8660254037844386  ## distance between rows: sqrt(3) / 2
const RADIUS := 0.5773502691896258  ## center to corner: 1 / sqrt(3)
const SMOOTH := 0.51  ## path points closer than this to a straight line are dropped: a straight run across rows zigzags by half a hex
const MAX_TOGGLES := 6  ## switches plus burrows on one map: each setting of them is worked out at load

const LEGEND := {
	".": "grass", "#": "path", "N": "nest", "Q": "queen", "T": "tree", "s": "sapling", "~": "water",
	"r": "flower:red", "p": "flower:purple", "g": "flower:green", "b": "flower:blue", "a": "flower:amber",
	"x": "bramble", "o": "rock", "l": "log", "G": "gate", "S": "switch", "O": "burrow",
	"+": "crossing", "=": "tunnel",
}
const WALKABLE := ["path", "nest", "queen", "gate", "burrow", "crossing", "tunnel"]
const OBSTACLES := ["bramble", "rock", "log"]
## Tiles an event may turn a hex into. Trees can appear but never go, and the path never changes.
const SETTABLE := ["grass", "tree", "water", "bramble", "rock", "log", "flower:red", "flower:purple",
	"flower:green", "flower:blue", "flower:amber"]


static var problems: Array = []  ## what the last `compile` found wrong, for the map check
static var _quiet := false


static func _problem(text: String) -> void:
	problems.append(text)
	if not _quiet:
		push_error(text)


## What's wrong with a map file, as sentences; [] when it compiles cleanly.
static func problems_of(m: Dictionary) -> Array:
	_quiet = true
	compile(m.duplicate(true))
	_quiet = false
	return problems.duplicate()


static func key_of(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


static func cell_of(key: String) -> Vector2i:
	var p := key.split(",")
	return Vector2i(int(p[0]), int(p[1]))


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
	problems = []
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
					_problem("%s: unknown tile '%s' at [%d, %d]" % [m.get("name", "map"), ch, col, row])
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
						_problem("%s: sapling at [%s] has no wave in `saplings`" % [m.get("name", "map"), key])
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
		_problem("%s: a hex map needs a nest (N) and a queen (Q)" % m.get("name", "map"))
		return out
	var name: String = m.get("name", "map")
	var toggles := _toggles(m, cells, name)
	# One trail per nest, the longest first. `nests` gives the wave a nest opens on, keyed "col,row"
	var opens: Dictionary = m.get("nests", {})
	var start_state: Array = toggles.map(func(t): return t.start)
	var trails: Array = []
	for n in nests:
		var route := _route(n, queen, cells, toggles, start_state, true)
		trails.append({"route": route, "from_wave": int(opens.get(key_of(n), 0)), "nest_cell": n})
	trails.sort_custom(func(a, b): return a.route.size() > b.route.size())
	for k in trails.size():
		trails[k]["nest"] = k
	# `boss_nest` ("col,row") is the nest bosses come from; without it they take turns like the rest
	var boss_nest := -1
	if m.has("boss_nest"):
		boss_nest = trails.map(func(t): return key_of(t.nest_cell)).find(str(m.boss_nest))
		if boss_nest < 0:
			_problem("%s: boss_nest %s isn't a nest" % [m.get("name", "map"), m.boss_nest])
	# Every other setting of the toggles, for walkers and for flyers. A route seen before reuses
	# its trail. routes[nest][setting] = [walkers' trail, flyers' trail]
	var known := {}
	for k in trails.size():
		known[str(trails[k].route)] = k
	var routes: Array = []
	var nest_count := trails.size()
	for k in nest_count:
		routes.append({})
	for mask in 1 << toggles.size():
		var state: Array = []
		for t in toggles.size():
			state.append((mask >> t) & 1)
		var key := "".join(state.map(func(s): return str(s)))
		for k in nest_count:
			var pair: Array = []
			for walkers in [true, false]:
				var route := _route(trails[k].nest_cell, queen, cells, toggles, state, walkers)
				if route.size() < 2:
					_problem("%s: the nest at %s can't reach the queen with toggles %s" % [name, key_of(trails[k].nest_cell), key])
				if not known.has(str(route)):
					known[str(route)] = trails.size()
					trails.append({"route": route, "from_wave": trails[k].from_wave, "nest": k})
				pair.append(known[str(route)])
			routes[k][key] = pair
	# Where a trail meets or leaves an earlier one, and both ends of a burrow. Smoothing keeps
	# these hexes, so trails that share a stretch get the very same points along it and
	# path_curve.gd sees where they join and part.
	var junctions := {}
	var seen := {}
	for t in toggles:
		if t.kind == "burrow":
			junctions[t.cell] = true
			junctions[t.to] = true
	# Both ends of a run of tunnel hexes, so their centers stay among the points
	for t in trails:
		for k in t.route.size():
			var under: bool = cells.get(t.route[k], "") == "tunnel"
			if under and (k == 0 or cells.get(t.route[k - 1], "") != "tunnel" or k == t.route.size() - 1 or cells.get(t.route[k + 1], "") != "tunnel"):
				junctions[t.route[k]] = true
	for t in trails:
		var was_seen := false
		for k in t.route.size():
			var now: bool = seen.has(t.route[k])
			if k > 0 and now != was_seen:
				junctions[t.route[k] if now else t.route[k - 1]] = true
			was_seen = now
		for cell in t.route:
			seen[cell] = true
	out["trails"] = []
	out.erase("boss_nest")
	if boss_nest >= 0:
		out["boss_nest"] = boss_nest
	var tunnels: Array = m.get("tunnels", []).duplicate()
	for lane in trails.size():
		var t: Dictionary = trails[lane]
		var pts := _points(t.route, junctions)
		out.trails.append({"points": pts, "from_wave": t.from_wave, "nest": t.nest})
		# A step between hexes that don't touch is a burrow: underground, nothing reaches them
		for k in t.route.size() - 1:
			if not t.route[k + 1] in neighbors(t.route[k]):
				var c := center(t.route[k])
				var at := pts.find([snappedf(c.x, 0.001), snappedf(c.y, 0.001)])
				tunnels.append({"lane": lane, "segment": at})
		tunnels.append_array(_tunnels_of(t.route, pts, cells, lane))
	out["path"] = out.trails[0].points
	for a in out.trails.size():
		for b in a:
			if out.trails[a].points == out.trails[b].points:
				_problem("%s: two routes come out the same; a burrow has to cut a corner" % name)
	if not toggles.is_empty():
		out["toggles"] = toggles
		out["routes"] = routes
	if not tunnels.is_empty():
		out["tunnels"] = tunnels
	out["events"] = _events(m, cells, toggles, name)
	var under := {}
	for key in m.get("under", {}):
		under[cell_of(key)] = str(m.under[key])
		if not under[cell_of(key)] in SETTABLE:
			_problem("%s: can't hide '%s' under %s" % [name, m.under[key], key])
	out["under"] = under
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


## Switches and burrows from the map file, checked: [{kind, cell, start, gates or to}].
static func _toggles(m: Dictionary, cells: Dictionary, name: String) -> Array:
	var out: Array = []
	for key in m.get("switches", {}):
		var s: Dictionary = m.switches[key]
		var gates: Array = []
		for list in s.gates:
			var cs: Array = []
			for g in list:
				cs.append(cell_of(g))
				if cells.get(cell_of(g), "") != "gate":
					_problem("%s: switch %s lists %s, which isn't a gate (G)" % [name, key, g])
			gates.append(cs)
		if cells.get(cell_of(key), "") != "switch" or gates.size() != 2:
			_problem("%s: switch %s needs an S tile and two lists of gates" % [name, key])
		out.append({"kind": "switch", "cell": cell_of(key), "gates": gates, "start": int(s.get("start", 0))})
	for key in m.get("burrows", {}):
		var b: Dictionary = m.burrows[key]
		if cells.get(cell_of(key), "") != "burrow" or cells.get(cell_of(b.to), "") != "burrow":
			_problem("%s: burrow %s to %s needs an O tile at both ends" % [name, key, b.to])
		out.append({"kind": "burrow", "cell": cell_of(key), "to": cell_of(b.to), "start": 1 if b.get("plugged", false) else 0})
	if out.size() > MAX_TOGGLES:
		_problem("%s: at most %d switches and burrows" % [name, MAX_TOGGLES])
	for cell in cells:
		if cells[cell] == "gate" and not out.any(func(t): return t.kind == "switch" and t.gates.any(func(l): return cell in l)):
			_problem("%s: gate %s belongs to no switch" % [name, key_of(cell)])
	return out


## Events from the map file, checked, with cells as Vector2i and each action as {kind, at, ...}.
static func _events(m: Dictionary, cells: Dictionary, toggles: Array, name: String) -> Array:
	var out: Array = []
	var ids := {}
	for ev in m.get("events", []):
		var id := str(ev.get("id", ""))
		if id == "" or ids.has(id):
			_problem("%s: every event needs its own id (%s)" % [name, id])
		ids[id] = true
		var when: Dictionary = ev.get("when", {})
		var e := {"id": id, "name": str(ev.get("name", id)), "warn": str(ev.get("warn", "")), "do": []}
		if when.has("wave"):
			e["wave"] = int(when.wave)
		elif when.has("pay"):
			e["pay"] = when.pay
			if not ev.has("at"):
				_problem("%s: event %s is paid for, so it needs an `at` hex to click" % [name, id])
		else:
			_problem("%s: event %s needs `when` with `wave` or `pay`" % [name, id])
		if ev.has("at"):
			e["at"] = cell_of(ev.at)
		for a in ev.get("do", []):
			var act := {}
			for kind in ["clear", "set_tile", "plug", "unplug", "set_switch"]:
				if a.has(kind):
					act = {"kind": kind, "at": cell_of(a[kind])}
			if a.has("message"):
				act = {"kind": "message", "text": str(a.message)}
			if act.is_empty():
				_problem("%s: event %s has an action I don't know: %s" % [name, id, a])
				continue
			if act.kind in ["clear", "set_tile"]:
				var tile: String = cells.get(act.at, "")
				if tile in WALKABLE or tile in ["tree", "switch", ""]:
					_problem("%s: event %s can't change the %s hex at %s" % [name, id, tile, key_of(act.at)])
				if act.kind == "set_tile":
					act["to"] = str(a.get("to", "grass"))
					if not act.to in SETTABLE:
						_problem("%s: event %s can't make a '%s' hex" % [name, id, act.to])
			if act.kind in ["plug", "unplug", "set_switch"]:
				var want := "switch" if act.kind == "set_switch" else "burrow"
				act["toggle"] = -1
				for t in toggles.size():
					if toggles[t].kind == want and toggles[t].cell == act.at:
						act.toggle = t
				if act.toggle < 0:
					_problem("%s: event %s: no %s at %s" % [name, id, want, key_of(act.at)])
				act["to"] = int(a.get("to", 0)) if act.kind == "set_switch" else (1 if act.kind == "plug" else 0)
			e.do.append(act)
		out.append(e)
	return out


## Whether insects may step on this hex with the toggles set as `state`.
static func _open(cell: Vector2i, cells: Dictionary, toggles: Array, state: Array) -> bool:
	if not cells.get(cell, "") in WALKABLE:
		return false
	if cells[cell] != "gate":
		return true
	for t in toggles.size():
		if toggles[t].kind == "switch":
			for k in toggles[t].gates.size():
				if cell in toggles[t].gates[k]:
					return k == state[t]
	return true


## Hexes one step on from `cell`: walkable neighbors, then the far end of an open burrow
## (walkers only).
static func _steps_from(cell: Vector2i, cells: Dictionary, toggles: Array, state: Array, walkers: bool) -> Array:
	var out: Array = neighbors(cell).filter(func(n): return _open(n, cells, toggles, state))
	if walkers:
		for t in toggles.size():
			if toggles[t].kind == "burrow" and state[t] == 0 and toggles[t].cell == cell:
				out.append(toggles[t].to)
	return out


## The shortest walk from a nest to the queen with the toggles set as `state`; [nest] if none.
static func _route(nest: Vector2i, queen: Vector2i, cells: Dictionary, toggles: Array, state: Array, walkers: bool) -> Array:
	if cells.values().has("crossing"):
		return _route_crossing(nest, queen, cells, toggles, state, walkers)
	# Steps from each hex to the queen, by searching back from the queen
	var back := {}
	for cell in cells:
		if _open(cell, cells, toggles, state):
			for n in _steps_from(cell, cells, toggles, state, walkers):
				if not back.has(n):
					back[n] = []
				back[n].append(cell)
	var steps := {queen: 0}
	var todo: Array = [queen]
	while not todo.is_empty():
		var cell: Vector2i = todo.pop_front()
		for n in _neighbors_back(cell, back):
			if not steps.has(n):
				steps[n] = steps[cell] + 1
				todo.append(n)
	if not steps.has(nest):
		_problem("The nest at %s can't reach the queen" % key_of(nest))
		return [nest]
	var out: Array = [nest]
	var cell := nest
	while steps[cell] > 0:
		for n in _steps_from(cell, cells, toggles, state, walkers):
			if steps.get(n, -1) == steps[cell] - 1:
				cell = n
				break
		out.append(cell)
	return out


## The shortest walk when the path has crossings: a walk that enters a crossing leaves it on the
## far side, so the search keeps the hex it came from.
static func _route_crossing(nest: Vector2i, queen: Vector2i, cells: Dictionary, toggles: Array, state: Array, walkers: bool) -> Array:
	var start := [nest, nest]
	var came := {start: null}
	var todo: Array = [start]
	var end = null
	while not todo.is_empty():
		var now: Array = todo.pop_front()
		var cell: Vector2i = now[0]
		if cell == queen:
			end = now
			break
		var next: Array = _steps_from(cell, cells, toggles, state, walkers)
		if cells.get(cell, "") == "crossing" and now[1] != cell:
			var ahead := straight_on(now[1], cell)
			next = next.filter(func(n): return n == ahead)
		else:
			# Hexes around a crossing only connect through it, or the walk would cut the corner
			next = next.filter(func(n): return not _around_same_crossing(cell, n, cells))
		for n in next:
			var s := [n, cell]
			if not came.has(s):
				came[s] = now
				todo.append(s)
	if end == null:
		_problem("The nest at %s can't reach the queen" % key_of(nest))
		return [nest]
	var out: Array = []
	var at = end
	while at != null:
		out.push_front(at[0])
		at = came[at]
	return out


static func _around_same_crossing(a: Vector2i, b: Vector2i, cells: Dictionary) -> bool:
	for c in neighbors(a):
		if cells.get(c, "") == "crossing" and c != b and b in neighbors(c):
			return true
	return false


## The hex on the far side of `cell` from `from`.
static func straight_on(from: Vector2i, cell: Vector2i) -> Vector2i:
	var a := _axial(from)
	var b := _axial(cell)
	var c := b * 2 - a
	return Vector2i(c.x + (c.y - (c.y & 1)) / 2, c.y)


static func _axial(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x - (cell.y - (cell.y & 1)) / 2, cell.y)


## Runs of tunnel hexes on a route, as {lane, from, to} with distances from the trail's first point:
## from the edge of the first tunnel hex to the edge of the last.
static func _tunnels_of(route: Array, pts: Array, cells: Dictionary, lane: int) -> Array:
	var cum: Array = [0.0]
	for k in range(1, pts.size()):
		cum.append(cum[-1] + Vector2(pts[k][0], pts[k][1]).distance_to(Vector2(pts[k - 1][0], pts[k - 1][1])))
	var out: Array = []
	var k := 0
	var from_pt := 0
	while k < route.size():
		if cells.get(route[k], "") != "tunnel":
			k += 1
			continue
		var first: Vector2i = route[k]
		while k + 1 < route.size() and cells.get(route[k + 1], "") == "tunnel":
			k += 1
		var a := _point_index(pts, first, from_pt)
		var b := _point_index(pts, route[k], maxi(a, 0))
		if a >= 0 and b >= 0:
			out.append({"lane": lane, "from": snappedf(maxf(cum[a] - 0.5, 0.0), 0.001), "to": snappedf(cum[b] + 0.5, 0.001)})
			from_pt = b
		k += 1
	return out


static func _point_index(pts: Array, cell: Vector2i, from: int) -> int:
	var c := center(cell)
	for k in range(from, pts.size()):
		if is_equal_approx(pts[k][0], snappedf(c.x, 0.001)) and is_equal_approx(pts[k][1], snappedf(c.y, 0.001)):
			return k
	return -1


## The hexes one step before `cell`, in neighbor order so routes come out the same every time.
static func _neighbors_back(cell: Vector2i, back: Dictionary) -> Array:
	var from: Array = back.get(cell, [])
	var out: Array = neighbors(cell).filter(func(n): return n in from)
	for n in from:
		if not n in out:
			out.append(n)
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
