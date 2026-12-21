## The trails enemies walk, measured in map units. A map has one or more trails, and every one
## ends at the queen. Distances are counted backwards from the queen: `length` is always the queen,
## and a trail shorter than the longest starts above 0. So a bigger distance always means closer to
## the queen, whichever trail an enemy is on, and two trails share the same numbers from the point
## where they join. Two trails join where their points become the same through to the queen.
extends RefCounted

var length := 0.0
var tunnels: Array = []  ## [from, to] distances where nothing can reach an enemy; [from, to, trail] off trail 0
var lanes: Array = []  ## per trail: {points, cum, start}
var joins: Array = []  ## joins[a][b]: distance from which trails a and b are the same (length if never)


func _init(trails: Array, under: Array = []) -> void:
	tunnels = under
	for pts in trails:
		_add_lane(pts)
	for l in lanes:
		length = maxf(length, l.cum[-1])
	for l in lanes:
		l["start"] = length - l.cum[-1]
	for a in lanes.size():
		joins.append([])
		for b in lanes.size():
			joins[a].append(0.0 if a == b else _join(lanes[a], lanes[b]))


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


## The distance at which a trail begins.
func start(lane: int) -> float:
	return lanes[lane].start


func in_tunnel(d: float, lane: int = 0) -> bool:
	for t in tunnels:
		if d >= t[0] and d <= t[1] and shared(d, lane, int(t[2]) if t.size() > 2 else 0):
			return true
	return false


func position_at(d: float, lane: int = 0) -> Vector2:
	var points: PackedVector2Array = lanes[lane].points
	var cum: PackedFloat32Array = lanes[lane].cum
	d -= lanes[lane].start
	if d <= 0.0:
		return points[0]
	for i in range(1, points.size()):
		if d <= cum[i]:
			var seg: float = cum[i] - cum[i - 1]
			var t: float = (d - cum[i - 1]) / seg if seg > 0.0 else 0.0
			return points[i - 1].lerp(points[i], t)
	return points[points.size() - 1]


## Whether something at distance `d` on trail `lane` is also on trail `other`: either it's the
## same trail, or it's past the point where they join.
func shared(d: float, lane: int, other: int) -> bool:
	return lane == other or d >= joins[lane][other]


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
## counts once, and tunnels don't count.
func coverage(center: Vector2, radius: float, step: float = 0.05) -> float:
	var covered := 0.0
	for lane in lanes.size():
		var d: float = start(lane) + step * 0.5
		while d < own_end(lane):
			if position_at(d, lane).distance_to(center) <= radius and not in_tunnel(d, lane):
				covered += step
			d += step
	return covered
