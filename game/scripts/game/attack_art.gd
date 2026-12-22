## Draws attacks, pools and one-off effects with the fx_ sprites (tools/art/make_effects.py), looks only.
## A shot is a dictionary: {from, to (map units), t, max_t, color, caste, ...}; a pop is {pos, r, t, max_t, kind, color}.
extends RefCounted

const HIVE := Vector2(0, -16)  ## where on a tree its hive hangs, from its place on the map
## How long each hive type's shot shows. Damage is instant, so these stay short.
const SECONDS := {"bomb": 0.4, "fan": 0.3, "burst": 0.28, "lance": 0.26, "static": 0.2, "focus": 0.14, "scout": 0.26,
	"martyr": 0.26, "web": 0.45, "drain": 0.35, "raid": 0.35}
const MAX_POPS := 60

var world  ## world.gd: the sprites
var ink: CanvasItem
var trail := Color.WHITE  ## the second honey's color, for what a shot leaves behind it


func shot(canvas: CanvasItem, f: Dictionary, a: Vector2, b: Vector2, jumps: Array, unit: float) -> void:
	ink = canvas
	var k := 1.0 - clampf(f.t / f.max_t, 0.0, 1.0)
	var col: Color = f.color
	trail = f.get("trail", col)
	var big := clampf(sqrt(float(f.get("power", 1.0))), 1.0, 2.0)  # a Haymaker or First blood looks heavier
	var way := (b - a).normalized() if a.distance_to(b) > 0.5 else Vector2.UP
	match str(f.caste):
		"bomb":
			_lob("fx_glob", a, b, minf(k * 2.2, 1.0), 30.0, col)
			for n in 3:  # its second honey drips off it
				var past := k * 2.2 - 0.12 * (n + 1)
				if past > 0.0 and past < 1.0:
					_at("fx_drop", _arc(a, b, past, 30.0), 1.0, trail.lightened(0.2))
			for j in jumps:
				if k > 0.4 and k < 0.75:
					_at("fx_glob", _arc(b, j, (k - 0.4) / 0.35, 16.0), 0.6, col)
				elif k >= 0.75:
					_burst(j, 14.0, (k - 0.75) / 0.25, col)
			if k > 0.45:
				_burst(b, f.splash * unit * 1.25, (k - 0.45) / 0.55, col)
		"mortar":
			_lob("fx_shell", a, b, k, unit * 2.2, Color.WHITE)
			for n in 3:  # smoke behind it
				var past := k - 0.06 * (n + 1)
				if past > 0.0:
					_at("fx_puff_%d" % (n + 2), _arc(a, b, past, unit * 2.2), 0.45, Color(1, 1, 1, 0.55 - n * 0.13))
		"scout":
			var tip := a.lerp(b, minf(k * 1.8, 1.0))
			ink.draw_line(a.lerp(b, maxf(0.0, k * 1.8 - 0.7)), tip, Color(trail.lightened(0.4), 0.55 * (1.0 - k)), 2.0)
			_fly("fx_stinger", a, b, k, 1.4 * big, col, 0.55)
		"swarm":
			for n in 3:
				var at := clampf(k * 1.5 - n * 0.16, 0.0, 1.0)
				var side := way.orthogonal() * sin(PI * at) * (n - 1) * 9.0
				if at > 0.0 and at < 1.0:
					world.draw_turned(ink, "fx_bee_%d" % (1 + (n + int(k * 12.0)) % 2), a.lerp(b, at) + side, way, 0.8)
			if k > 0.6:
				_hit(b, (k - 0.6) / 0.4, col, 0.7)
		"burst":
			for n in 12:
				var out := Vector2.from_angle(TAU * n / 12.0)
				world.draw_turned(ink, "fx_stinger", a + out * f.splash * unit * (0.2 + 0.8 * k), out, 1.0, Color(col.lightened(0.25), 1.0 - k * k))
		"lance":
			var at := a.lerp(b, minf(k * 1.3, 1.0))
			ink.draw_line(a, at, Color(col.lightened(0.4), 0.45 * (1.0 - k)), 4.0)
			if k < 0.8:
				world.draw_turned(ink, "fx_spear", at - way * 18.0, way, 1.0, col.lightened(0.35))
		"static":
			var from := a
			for to in [b] + jumps:
				_bolt(from, to, col, 1.0 - k * 0.6, int(k * 4.0))
				_at("fx_hit_%d" % (1 + int(k * 2.9)), to, 0.9, col.lightened(0.6))
				from = to
		"focus":  # the beam thickens as the damage ramps up
			var wide: float = 1.5 + 1.6 * f.power
			ink.draw_line(a, b, Color(col, 0.35), wide + 4.0)
			ink.draw_line(a, b, Color(col.lightened(0.45), 0.9), wide)
			ink.draw_line(a, b, Color.WHITE, maxf(1.0, wide * 0.35))
			_at("fx_orb", a.lerp(b, k), 0.6 + 0.12 * f.power, Color.WHITE)
			_hit(b, k, col, 0.7 + 0.12 * f.power)
		"fan":
			var half := deg_to_rad(f.cone) / 2.0
			for row in 3:
				var far: float = f.reach * unit * clampf(k * 1.25 - row * 0.2 + 0.1, 0.0, 1.0)
				for n in 3:
					if far > 6.0:
						var out := way.rotated(half * (n - 1) * 0.75)
						world.draw_turned(ink, "fx_gust_%d" % (1 + int(k * 2.9)), a + out * far, out, 0.6 + 0.5 * far / (f.reach * unit),
							Color(col.lerp(Color.WHITE, 0.6), 0.9 * (1.0 - k)))
		"martyr":
			_fly("fx_stinger", a, b, k, 1.7, col.lerp(Color("#ff3b30"), 0.5), 0.6)
			for n in 3:
				_at("fx_drop", a.lerp(b, clampf(k * 1.4 - 0.12 * (n + 1), 0.0, 1.0)) + Vector2(0, n * 3.0), 0.7, Color(0.95, 0.25, 0.2, 1.0 - k))
			if k > 0.6:
				_burst(b, 15.0, (k - 0.6) / 0.4, Color("#ff5a4a"))
		"web":
			_at("fx_web", a.lerp(b, minf(k * 1.6, 1.0)), 0.5 + 0.7 * k, Color(1, 1, 1, 1.0 - maxf(0.0, k - 0.6) * 2.0))
		"drain":
			for n in 3:
				_at("fx_drop", a.lerp(b, clampf(k * 1.3 - n * 0.12, 0.0, 1.0)), 1.0, col)
		"raid":
			_fly("fx_stinger", a, b, k, 1.6, col, 0.7)
		_:
			_fly("fx_stinger", a, b, k, big, col, 0.6)
			for j in jumps:
				_fly("fx_stinger", b, j, k, 0.8, col, 0.6)


## Something flies straight to its target, leaving a short trail, and hits with a star.
func _fly(sprite: String, a: Vector2, b: Vector2, k: float, size: float, col: Color, lands: float) -> void:
	if k < lands:
		var at := a.lerp(b, k / lands)
		var way := (b - a).normalized() if a != b else Vector2.UP
		ink.draw_line(a.lerp(b, maxf(0.0, k / lands - 0.35)), at, Color(trail, 0.6), 2.0)
		world.draw_turned(ink, sprite, at, way, size, col.lightened(0.3))
	else:
		_hit(b, (k - lands) / (1.0 - lands), col, size)


func _lob(sprite: String, a: Vector2, b: Vector2, k: float, high: float, col: Color) -> void:
	if k < 1.0:
		_at(sprite, a.lerp(b, k), 0.8, Color(0, 0, 0, 0.3))
		_at(sprite, _arc(a, b, k, high), 1.0, col)


static func _arc(a: Vector2, b: Vector2, k: float, high: float) -> Vector2:
	return a.lerp(b, k) - Vector2(0, sin(k * PI) * high)


func _at(sprite: String, at: Vector2, size: float, col: Color) -> void:
	world.draw_turned(ink, sprite, at, Vector2.UP, size, col)


func _hit(at: Vector2, k: float, col: Color, size: float) -> void:
	_at("fx_hit_%d" % (1 + mini(int(k * 3.0), 2)), at, size, Color(col.lightened(0.45), 1.0 - k * 0.5))


## `r` is the radius in pixels it grows to.
func _burst(at: Vector2, r: float, k: float, col: Color) -> void:
	_at("fx_burst_%d" % (1 + clampi(int(k * 6.0), 0, 5)), at, r / 30.0, Color(col.lightened(0.25), 0.9))


## Lightning: a jagged line that changes shape `turn` by `turn`.
func _bolt(a: Vector2, b: Vector2, col: Color, alpha: float, turn: int) -> void:
	var pts := PackedVector2Array([a])
	var n := maxi(2, int(a.distance_to(b) / 11.0))
	var side := (b - a).normalized().orthogonal()
	for i in range(1, n):
		pts.append(a.lerp(b, float(i) / n) + side * (fposmod((i * 7 + turn * 5) * 0.618, 1.0) - 0.5) * 15.0)
	pts.append(b)
	ink.draw_polyline(pts, Color(col, 0.5 * alpha), 5.0)
	ink.draw_polyline(pts, Color(col.lightened(0.6), alpha), 2.0)


## Effects that stay in one spot.
func pop(canvas: CanvasItem, p: Dictionary, at: Vector2, unit: float) -> void:
	ink = canvas
	var k := 1.0 - clampf(p.t / p.max_t, 0.0, 1.0)
	var r: float = maxf(p.r, 0.3) * unit
	var col: Color = p.color
	match str(p.kind):
		"burst":
			_burst(at, r * 1.1, k, col)
		"blast":  # fire, then smoke
			for n in 6:
				_at("fx_puff_%d" % (1 + int(k * 3.9)), at + Vector2.from_angle(n * 1.05) * r * 0.55 * k, 1.1, Color(0.35, 0.3, 0.32, 0.8 * (1.0 - k)))
			_burst(at, r, k, Color("#ff8a1f"))
		"poof":
			_at("fx_puff_%d" % (1 + int(k * 3.9)), at - Vector2(0, 6.0 * k), 0.75 * maxf(0.8, p.r), Color(col, 0.75 * (1.0 - k * 0.6)))
		"smoke":
			for n in 14:
				var out := Vector2.from_angle(n * 2.4) * r * sqrt(n / 14.0) * minf(1.0, 0.4 + k * 1.2)
				var each := clampf(k * 1.15 - (n % 4) * 0.05, 0.0, 0.99)
				_at("fx_puff_%d" % (1 + int(each * 3.9)), at + out - Vector2(0, 10.0 * k), 1.6, Color(0.88, 0.88, 0.9, 0.75 * (1.0 - k * k)))
		"strike":  # bees diving in from above
			for n in 10:
				var land := at + Vector2.from_angle(n * 2.4) * r * sqrt(n / 10.0) * 0.9
				var each := k * 1.9 - (n % 5) * 0.14
				if each > 0.0 and each < 1.0:
					var from := land + Vector2(-60, -130)
					ink.draw_line(from.lerp(land, maxf(0.0, each - 0.3)), from.lerp(land, each), Color(1, 0.85, 0.3, 0.5), 2.0)
					world.draw_turned(ink, "fx_bee_%d" % (1 + n % 2), from.lerp(land, each), land - from, 1.2)
				elif each >= 1.0 and each < 1.6:
					_burst(land, 17.0, (each - 1.0) / 0.6, Color("#ffc23a"))
		"shine":  # a golden ring with sparks: levels, crowns and stopped champions
			ink.draw_arc(at, r * k, 0, TAU, 32, Color(col, 1.0 - k), 3.0)
			for n in 8:
				_at("fx_spark", at + Vector2.from_angle(TAU * n / 8.0 + k) * r * (0.3 + 0.8 * k) - Vector2(0, 12.0 * k), 1.0 + k, Color(col.lightened(0.4), 1.0 - k * k))
		_:
			ink.draw_arc(at, r, 0, TAU, 32, Color(col, 1.0 - k), 3.0)


## A Bee God's strike: an orb goes to each enemy, and its element breaks over it.
func god(canvas: CanvasItem, honey: String, a: Vector2, at: Array, k: float, col: Color) -> void:
	ink = canvas
	for n in at.size():
		var b: Vector2 = at[n]
		var side: Vector2 = (b - a).orthogonal() * 0.18 * (1.0 if n % 2 == 0 else -1.0)
		if k < 0.45:
			for j in 4:
				var f := k / 0.45 - j * 0.07
				if f > 0.0:
					_at("fx_orb", a.lerp(b, f) + side * sin(PI * f), 1.3 - j * 0.25, Color(col.lightened(0.35), 1.0 - j * 0.22))
			continue
		var g := (k - 0.45) / 0.55
		_burst(b, 24.0, g, col)
		for j in 4:
			var out := Vector2.from_angle(TAU * j / 4.0 + n) * 16.0 * minf(1.0, g * 2.0)
			var tint := Color(col.lightened(0.35), 1.0 - g)
			match honey:
				"red":
					_at("fx_flame_%d" % (1 + (j + int(g * 8.0)) % 2), b + out - Vector2(0, 10.0 * g), 1.2, tint)
				"blue":
					_at("fx_ice", b + out, 1.4, tint)
				"green":
					_at("fx_bubble_%d" % (1 + j % 2), b + out - Vector2(0, 12.0 * g), 1.4, tint)
				"amber":
					_at("fx_drop", b + out, 1.4, tint)
				_:
					_at("fx_spark", b + out, 1.4, tint)


## Pools on the path and drifting spores. `spots` are pixels along the path, `left` the seconds it still has.
func zone(canvas: CanvasItem, id: int, honey: String, drifts: bool, spots: PackedVector2Array, left: float, col: Color) -> void:
	ink = canvas
	var now := Time.get_ticks_msec() / 1000.0
	if drifts:
		for n in spots.size():
			var bob := Vector2(sin(now * 1.7 + n * 2.1), cos(now * 1.3 + n * 1.4)) * 5.0
			_at("fx_puff_%d" % (1 + (n + int(now * 2.0)) % 2), spots[n] + bob, 0.95, Color(col.lightened(0.2), 0.5 * minf(1.0, left * 2.0)))
		return
	var size := clampf(left * 2.5, 0.3, 1.0)  # dries up at the end
	# Each turned another way, so the outline doesn't repeat
	for n in spots.size():
		world.draw_turned(ink, "fx_pool_edge", spots[n], Vector2.UP.rotated((n * 3 + id) * PI / 2.0), size, col.darkened(0.25))
	for n in spots.size():
		world.draw_turned(ink, "fx_pool", spots[n], Vector2.UP.rotated((n * 3 + id) * PI / 2.0), size, Color(col.darkened(0.08), 1.0))
	for n in spots.size():
		var turn := now * 1.1 + n * 0.37 + id * 0.61
		var life := fposmod(turn, 1.0)
		var seed := int(turn) * 5 + n * 3
		var p := spots[n] + Vector2(fposmod(seed * 0.618, 1.0) - 0.5, fposmod(seed * 0.381, 1.0) - 0.5) * 24.0 * size
		var tint := Color(col.lightened(0.5), sin(PI * life))
		match honey:
			"red":
				_at("fx_flame_%d" % (1 + int(life * 6.0) % 2), p - Vector2(0, 5.0 * life), 1.0, Color(1.0, 0.75, 0.3, tint.a))
			"blue":
				_at("fx_ice", p, 0.9, Color(0.9, 0.98, 1.0, tint.a))
			"purple":
				_at("fx_bubble_1", p, 1.0, Color(tint, tint.a * 0.8))
			"amber":
				_at("fx_spark", p, 1.0, Color(1.0, 0.92, 0.65, tint.a))
			_:
				_at("fx_bubble_%d" % (1 + int(life * 1.9)), p - Vector2(0, 3.0 * life), 1.0, tint)


## Wisps in an aura's area.
func aura(canvas: CanvasItem, honey: String, c: Vector2, r: float, inside: Rect2, col: Color) -> void:
	ink = canvas
	var now := Time.get_ticks_msec() / 1000.0
	for n in 12:
		var a := n * 2.4 + now * 0.12
		var at := c + Vector2.from_angle(a) * r * (0.25 + 0.65 * sqrt(n / 12.0)) + Vector2(sin(now * 0.7 + n) * 8.0, 0)
		if not inside.has_point(at):
			continue
		var glow := 0.5 + 0.5 * sin(now * 0.9 + n * 1.9)
		if honey == "blue":
			_at("fx_spark", at + Vector2(0, fposmod(now * 14.0 + n * 9.0, 24.0) - 12.0), 1.2, Color(0.9, 0.97, 1.0, 0.75 * glow))
		else:
			_at("fx_puff_%d" % (1 + n % 3), at, 1.3, Color(col.lightened(0.35), 0.16 + 0.12 * glow))
