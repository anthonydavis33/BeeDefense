## The trails enemies walk, measured in map units. A map has one or more trails, and every one
## ends at the queen. Distances are counted backwards from the queen: `length` is always the queen,
## and a trail shorter than the longest starts above 0. So a bigger distance always means closer to
## the queen, whichever trail an enemy is on, and two trails share the same numbers from the point
## where they join. Two trails join where their points become the same through to the queen.
## Two trails from the same nest (a switch, or a burrow only walkers take) also share their first
## stretch, up to where they part (`parts[a][b]`). There the numbers differ by the trails' starts,
## so compare distances on two trails with `dist_on`, which converts between them.
extends RefCounted

var length := 0.0
var tunnels: Array = []  ## [from, to] distances where nothing can reach an enemy; [from, to, trail] off trail 0
var lanes: Array = []  ## per trail: {points, cum, start}
var joins: Array = []  ## joins[a][b]: distance from which trails a and b are the same (length if never)
var parts: Array = []  ## parts[a][b]: how far along trail a (from its start) it runs on trail b's first stretch


## `under` lists tunnels: [from, to] or [from, to, trail] in distances, {"lane", "segment"} for
## the stretch between a trail's points `segment` and `segment + 1` (a burrow), or {"lane", "from",
## "to"} measured from the trail's first point (tunnel tiles).
func _init(trails: Array, under: Array = []) -> void:
	for pts in trails:
		_add_lane(pts)
	for l in lanes:
		length = maxf(length, l.cum[-1])
	for l in lanes:
		l["start"] = length - l.cum[-1]
	for a in lanes.size():
		joins.append([])
		parts.append([])
		for b in lanes.size():
			joins[a].append(0.0 if a == b else _join(lanes[a], lanes[b]))
			parts[a].append(_part(lanes[a], lanes[b]) if a != b else lanes[a].cum[-1])
	for t in under:
		if t is Dictionary and t.has("from"):
			var l: Dictionary = lanes[int(t.lane)]
			tunnels.append([l.start + float(t.from), l.start + float(t.to), int(t.lane)])
		elif t is Dictionary:
			var l: Dictionary = lanes[int(t.lane)]
			tunnels.append([l.start + l.cum[int(t.segment)], l.start + l.cum[int(t.segment) + 1], int(t.lane)])
		else:
			tunnels.append(t)


## How far two trails run together from their first point (0 if they start apart).
func _part(a: Dictionary, b: Dictionary) -> float:
	var k := 0
	while k < mini(a.points.size(), b.points.size()) and a.points[k] == b.points[k]:
		k += 1
	return 0.0 if k < 2 else a.cum[k - 1]


## Where two trails meet: walk back from the queen while their points agree.
func _join(a: Dictionary, b: Dictionary) -> float:
	var back := 1
	while back < mini(a.points.size(), b.points.size()) and a.points[-back - 1] == b.points[-back - 1]:
		back += 1
	return a.start + a.cum[-back]


func _add_lane(pts: Array) -> void:
	var points := PackedVector2Array()
	var cum := PackedFloat32Array([0.0])
	for p in pts:
		points.append(Vector2(p[0], p[1]))
	for i in range(1, points.size()):
		cum.append(cum[i - 1] + points[i - 1].distance_to(points[i]))
	lanes.append({"points": points, "cum": cum, "start": 0.0})


## Where trail `lane` stops being its own and runs on an earlier trail (length for trail 0).
## Counting each trail up to here counts every stretch of path once.
func own_end(lane: int) -> float:
	var out := length
	for other in lane:
		out = minf(out, joins[lane][other])
	return out


## The stretch [from, to) of trail `lane` that none of the trails in `before` run on.
func own_span(lane: int, before: Array) -> Vector2:
	var from: float = start(lane)
	var to := length
	for other in before:
		to = minf(to, joins[lane][other])
		if parts[lane][other] > 0.0:
			from = maxf(from, start(lane) + parts[lane][other])
	return Vector2(from, to)


## The distance at which a trail begins.
func start(lane: int) -> float:
	return lanes[lane].start


func in_tunnel(d: float, lane: int = 0) -> bool:
	if tunnels.is_empty():
		return false
	for t in tunnels:
		var on := dist_on(d, lane, int(t[2]) if t.size() > 2 else 0)
		if on >= t[0] and on <= t[1]:
			return true
	return false


func position_at(d: float, lane: int = 0) -> Vector2:
	var points: PackedVector2Array = lanes[lane].points
	var cum: PackedFloat32Array = lanes[lane].cum
	d -= lanes[lane].start
	if d <= 0.0:
		return points[0]
	# The first point at or past d. The search rounds d, so step to the exact one from there
	var i := clampi(cum.bsearch(d), 1, points.size() - 1)
	while i > 1 and d <= cum[i - 1]:
		i -= 1
	while i < points.size() and d > cum[i]:
		i += 1
	if i == points.size():
		return points[i - 1]
	var seg: float = cum[i] - cum[i - 1]
	var t: float = (d - cum[i - 1]) / seg if seg > 0.0 else 0.0
	return points[i - 1].lerp(points[i], t)


## Whether something at distance `d` on trail `lane` is also on trail `other`: either it's the
## same trail, or it's past the point where they join.
func shared(d: float, lane: int, other: int) -> bool:
	return not is_nan(dist_on(d, lane, other))


## The distance on trail `other` of the spot at distance `d` on trail `lane`, or NAN if that spot
## isn't on `other`. Past a join the numbers agree; on a shared first stretch they differ by the starts.
func dist_on(d: float, lane: int, other: int) -> float:
	if lane == other or d >= joins[lane][other]:
		return d
	var along: float = d - lanes[lane].start
	if along <= parts[lane][other] and parts[lane][other] > 0.0:
		return lanes[other].start + along
	return NAN


## The spot on any trail nearest to `p`: {dist, lane, gap}, gap being how far off it is.
func nearest(p: Vector2) -> Dictionary:
	var best := {"dist": 0.0, "lane": 0, "gap": INF}
	for lane in lanes.size():
		var l: Dictionary = lanes[lane]
		for i in range(1, l.points.size()):
			var q := Geometry2D.get_closest_point_to_segment(p, l.points[i - 1], l.points[i])
			if p.distance_to(q) < best.gap:
				best = {"dist": l.start + l.cum[i - 1] + l.points[i - 1].distance_to(q), "lane": lane, "gap": p.distance_to(q)}
	return best


## Shortest distance from a point to a trail.
func distance_to(p: Vector2) -> float:
	return nearest(p).gap


## Length of trail (in units) within `radius` of `center`, by sampling. The shared stretch
## counts once, and tunnels don't count. `only` limits it to some trails (the ones in use).
func coverage(center: Vector2, radius: float, step: float = 0.05, only: Array = []) -> float:
	var covered := 0.0
	var counted: Array = range(lanes.size()) if only.is_empty() else only
	for n in counted.size():
		var lane: int = counted[n]
		var span := own_span(lane, counted.slice(0, n))
		var d: float = span.x + step * 0.5
		while d < span.y:
			if position_at(d, lane).distance_to(center) <= radius and not in_tunnel(d, lane):
				covered += step
			d += step
	return covered
