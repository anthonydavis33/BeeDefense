## A polyline path measured in map units.
extends RefCounted

var points := PackedVector2Array()
var cum := PackedFloat32Array()
var length := 0.0


func _init(pts: Array) -> void:
	for p in pts:
		points.append(Vector2(p[0], p[1]))
	cum.append(0.0)
	for i in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
		cum.append(length)


func position_at(d: float) -> Vector2:
	if d <= 0.0:
		return points[0]
	if d >= length:
		return points[points.size() - 1]
	for i in range(1, points.size()):
		if d <= cum[i]:
			var seg: float = cum[i] - cum[i - 1]
			var t: float = (d - cum[i - 1]) / seg if seg > 0.0 else 0.0
			return points[i - 1].lerp(points[i], t)
	return points[points.size() - 1]


## Shortest distance from a point to the path.
func distance_to(p: Vector2) -> float:
	var best := INF
	for i in range(1, points.size()):
		var q := Geometry2D.get_closest_point_to_segment(p, points[i - 1], points[i])
		best = minf(best, p.distance_to(q))
	return best


## Distance along the path of the point on it nearest to `p`.
func nearest_dist(p: Vector2) -> float:
	var best := INF
	var out := 0.0
	for i in range(1, points.size()):
		var q := Geometry2D.get_closest_point_to_segment(p, points[i - 1], points[i])
		if p.distance_to(q) < best:
			best = p.distance_to(q)
			out = cum[i - 1] + points[i - 1].distance_to(q)
	return out


## Length of path (in units) within `radius` of `center`, by sampling.
func coverage(center: Vector2, radius: float, step: float = 0.05) -> float:
	var covered := 0.0
	var d := step * 0.5
	while d < length:
		if position_at(d).distance_to(center) <= radius:
			covered += step
		d += step
	return covered
