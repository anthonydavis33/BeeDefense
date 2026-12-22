## Effects for border combos, looks only: `burst` where one goes off, and `drift` around the tree of a
## hive that has it. One of each per combo kind, all drawn in code (see art/style/README.md).
extends RefCounted


## `k` runs from 0 to 1 over the effect's life, `r` is the combo's reach in pixels.
static func burst(ink: CanvasItem, kind: String, at: Vector2, r: float, k: float, col: Color) -> void:
	var fade := 1.0 - k
	col = Color(col, fade)
	match kind:
		"root":  # roots reaching out of the ground
			for n in 7:
				var way := Vector2.from_angle(TAU * n / 7.0 + 0.3)
				var tip := at + way * r * minf(1.0, k * 2.5)
				var bend := at + way * r * 0.5 * minf(1.0, k * 2.5) + way.orthogonal() * (5.0 if n % 2 == 0 else -5.0)
				ink.draw_polyline(PackedVector2Array([at, bend, tip]), Color(0.36, 0.23, 0.14, fade), 3.0)
				ink.draw_line(bend, tip, col, 1.0)
		"ground":  # everything in it falls
			for n in 8:
				var x := (n - 3.5) / 4.0 * r
				var y := lerpf(-34.0, 0.0, minf(1.0, k * 1.4)) + absf(x) * 0.15
				ink.draw_line(at + Vector2(x, y - 9), at + Vector2(x, y), col, 2.0)
				ink.draw_polyline(PackedVector2Array([at + Vector2(x - 3, y - 3), at + Vector2(x, y), at + Vector2(x + 3, y - 3)]), col, 2.0)
		"blast":
			ink.draw_circle(at, r * (0.35 + 0.6 * k), Color(1.0, 0.5, 0.15, 0.45 * fade))
			ink.draw_circle(at, r * 0.5 * fade, Color(1.0, 0.95, 0.6, fade))
			_rays(ink, at, r * k * 0.6, r * (0.4 + 0.8 * k), 9, col, 3.0)
		"push":  # curls of wind
			for n in 3:
				ink.draw_arc(at + Vector2((k - 0.5) * -r, (n - 1) * 9.0), r * (0.4 + 0.2 * n), PI * 0.75, PI * 1.35, 10, col, 2.5)
		"crack":
			for n in 6:
				var way := Vector2.from_angle(TAU * n / 6.0 + 0.5)
				var a := at + way * r * 0.35 + way.orthogonal() * 4.0
				ink.draw_polyline(PackedVector2Array([at, a, a + way * r * 0.25 - way.orthogonal() * 7.0, at + way * r * minf(1.0, 0.6 + k)]), col, 2.0)
		"reveal":  # a scent spreading out
			for n in 3:
				ink.draw_arc(at, r * clampf(k * 1.3 - n * 0.15, 0.0, 1.0), 0, TAU, 32, Color(col, col.a * (0.8 - n * 0.2)), 2.0)
		"ignite":
			for n in 7:
				var foot := at + Vector2.from_angle(TAU * n / 7.0) * r * (0.3 + 0.35 * (n % 2))
				var high := (15.0 if n % 2 == 0 else 10.0) * (1.0 - absf(k - 0.4))
				ink.draw_primitive(PackedVector2Array([foot + Vector2(-4, 0), foot + Vector2(0, -high), foot + Vector2(4, 0)]),
					PackedColorArray([Color(0.95, 0.35, 0.12, fade), col, Color(0.95, 0.35, 0.12, fade)]), PackedVector2Array())
		"glaze":  # a six-armed frost star
			ink.draw_circle(at, r * 0.8, Color(0.8, 0.95, 1.0, 0.25 * fade))
			for n in 6:
				var way := Vector2.from_angle(TAU * n / 6.0)
				var tip := at + way * r * minf(1.0, 0.4 + k * 2.0)
				var knot := at.lerp(tip, 0.65)
				ink.draw_line(at, tip, col, 2.0)
				ink.draw_line(knot, knot + way.rotated(0.9) * 6.0, col, 1.5)
				ink.draw_line(knot, knot + way.rotated(-0.9) * 6.0, col, 1.5)
		"bounty":  # drops of wax jumping up
			for n in 5:
				var x := (n - 2) * 8.0 * (0.5 + k)
				var y := -sin(PI * k) * (24.0 - absf(n - 2) * 5.0)
				ink.draw_circle(at + Vector2(x, y), 3.0, Color(0.95, 0.72, 0.2, fade))
				ink.draw_circle(at + Vector2(x - 1, y - 1), 1.0, col)
		"hush":  # rings closing in
			for n in 3:
				ink.draw_arc(at, r * maxf(0.1, 1.0 - k - n * 0.2), 0, TAU, 24, col, 2.0)
		_:
			ink.draw_arc(at, maxf(r, 12.0), 0, TAU, 32, col, 3.0)


static func _rays(ink: CanvasItem, at: Vector2, from: float, to: float, n: int, col: Color, width: float) -> void:
	for i in n:
		var way := Vector2.from_angle(TAU * i / n)
		ink.draw_line(at + way * from, at + way * to, col, width)


## The sprite each combo's specks are drawn with, and its size
const SPECKS := {"root": ["fx_mound", 0.35], "ground": ["fx_drop", 1.0], "blast": ["fx_flame_1", 1.0], "ignite": ["fx_flame_2", 1.0],
	"push": ["fx_gust_1", 0.4], "crack": ["fx_spark", 1.0], "reveal": ["fx_bubble_1", 1.0], "glaze": ["fx_ice", 1.0], "bounty": ["fx_pollen", 1.0], "hush": ["fx_puff_1", 0.3]}


## A few specks around a tree with the combo, moving the way the combo does. `dot` draws one: (at, color).
static func drift(kind: String, at: Vector2, now: float, seed: int, col: Color, dot: Callable) -> void:
	for n in 3:
		var k := fposmod(now * 0.45 + n / 3.0 + seed * 0.37, 1.0)
		var x := sin(n * 2.4 + seed) * 20.0
		var p := at
		match kind:
			"root":
				p += Vector2(x * (0.4 + k), 24.0 - 3.0 * sin(PI * k))
			"ground", "crack":
				p += Vector2(x, -24.0 + 44.0 * k * k)
			"push":
				p += Vector2(-34.0 + 68.0 * k, -14.0 + n * 9.0 + sin(k * TAU) * 4.0)
			"reveal", "hush":
				p += Vector2.from_angle(TAU * (k + n / 3.0) * (1.0 if kind == "reveal" else -1.0)) * Vector2(28, 12) + Vector2(0, -8)
			"glaze":
				p += Vector2(x + sin(k * TAU) * 4.0, -30.0 + 48.0 * k)
			_:  # embers and drops rise
				p += Vector2(x + sin(k * 9.0) * 2.0, 6.0 - 46.0 * k)
		dot.call(p, Color(col, sin(PI * k) * 0.9))
