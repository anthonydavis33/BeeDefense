## Draws enemies as moving sprites, from art/insects_motion.json (how each one moves) and the sheet
## art/insects.png (packed by tools/art/pack_insects.py). Looks only: the rules keep every enemy at its
## own `dist` on the path, and this draws it around that spot, never more than about half a stride away.
## tools/art/motion.py is the same thing for the art mocks.
##
## Ground movement runs on distance walked, so slows and freezes show by themselves. Flight runs on time.
##
## This is the busiest drawing in the game, so it's built to be cheap for a crowd:
## - `sync` reads the enemies' dictionaries once per step of the rules; `advance` runs every frame on typed Views.
## - The path is looked up in tables made once per game (Track).
## - Sprites, bars, dots and rings share one texture, so the engine can draw them together.
extends RefCounted

const Effects = preload("res://scripts/core/effects.gd")

const DRAWN_AT := 64.0  ## pixels per map unit the movement numbers were made for
const WING_FPS := 20.0
const LEAP_SECONDS := 0.55  ## how long the rules' instant leaps take to show
const PER_UNIT := 20.0  ## path table entries per map unit
const LOOPS := 40
const BENDS := 10  ## pieces a long body bends in
const LOW := 10.0  ## height of winged insects that aren't Flying, so that height tells them apart
const SHADOW := Color(0, 0, 0, 0.35)
const FROZEN := Color(0.6, 0.95, 1.7)
const HURT := Color(1.4, 0.5, 0.4)
const IRON := Color(0.5, 0.58, 0.72)  ## an Ironclad, until its shell is broken
const GHOST := Color(0.5, 0.89, 0.88, 0.45)
const BAR_BACK := Color(0, 0, 0, 0.6)
const BAR := Color("#6fdc5a")
const CHAMPION_SCALE := 1.5
const STATUS_COLORS := {
	"burn": Color("#d9452b"), "slow": Color("#8a4fd1"), "poison": Color("#4fb54a"),
	"rot": Color("#8a8f2a"), "hex": Color("#e85fd8"), "root": Color("#ffffff"),
	"reveal": Color("#7fe3e0"), "freeze": Color("#d5f3ff"), "chill": Color("#58c4f0"),
	"crack": Color("#ff9d7a"), "turn": Color("#bdbdbd"),
	"haste": Color("#ffb03a"), "coat": Color("#f0a030"), "hush": Color("#c9a2ff"), "bounty": Color("#d7e34a"),
}

enum { NONE, WALK, FLY, HOP, INCH, GLIDE, WAVE, SCURRY, ROCK }
const KINDS := {"walk": WALK, "fly": FLY, "hop": HOP, "inch": INCH, "glide": GLIDE, "wave": WAVE, "scurry": SCURRY, "rock": ROCK}


## A strip of frames on the sheet.
class Strip:
	var first := Rect2()
	var frames := 1
	var uvs: Array[PackedVector2Array] = []  ## for bending bodies: per frame, the edge points down its length


## What the drawing knows about an enemy type.
class Kind:
	var move := NONE  ## NONE: no sprite (a mod's creature), drawn as a circle
	var stride := 1.0
	var part_rate := 0.0
	var waddle := 0.0
	var waddle_stride := 1.0
	var bob := 0.0
	var bob_rate := 1.0
	var weave := 0.0
	var weave_rate := 1.0
	var surge := 0.0
	var steps := 1.0
	var rest := 0.0
	var rock := 0.0
	var height := 0.0
	var stretch := 0.0
	var dart := 0.0
	var dart_stride := 1.0
	var length := 0.0  ## of a bending body, in pixels
	var width := 0.0
	var side_view := false
	var still: Strip
	var main: Strip
	var jump: Array[Strip] = []
	var jump_frames := 0
	var radius := 10.0
	var reach := 10.0  ## how far the sprite reaches from its middle, for placing the health bar
	var lane := 0.0  ## how far to the side of the path it keeps
	var group := 0  ## drawing order: small, big, those that hatch others, flyers
	var frenzy := false
	var scale := 1.0
	var tint := Color.WHITE
	var marked := false  ## main.gd draws something extra for its powers
	var color := Color.WHITE


## One enemy on screen. The first block is copied from the rules by `sync`.
class View:
	var e: Dictionary
	var kind: Kind
	var track: Track
	var id := 0
	var stamp := 0
	var dist := 0.0
	var frozen := false
	var back := 1.0  ## -1 while smoke turns it around
	var flying := false
	var lift_goal := 1.0
	var scale := 1.0
	var tint := Color.WHITE
	var health := 1.0
	var armor: Rect2  ## its ring on the sheet, if it has armor
	var dots: Array[Rect2] = []
	var gems: Array[Rect2] = []
	var curled := false
	var tunnel := false
	var hidden := false
	var special := false  ## main.gd has more to draw on it

	var d := 0.0
	var walked := 0.0
	var clock := 0.0
	var leap := 0.0
	var leap_from := 0.0
	var lift_k := 1.0
	var mirror := false
	var gone := false

	var at := Vector2.ZERO  ## on the ground, in pixels
	var lift := 0.0
	var spot := Vector2.ZERO  ## where the body is
	var ahead := Vector2.RIGHT
	var strip: Strip
	var frame := 0
	var shadow := false
	var body := PackedVector2Array()  ## outline of a bending body


## A trail as a table: spots in pixels and directions to the side, PER_UNIT to a map unit.
class Track:
	var spots := PackedVector2Array()
	var sides := PackedVector2Array()
	var start := 0.0
	var last := 0.0


var motion: Dictionary
var places: Dictionary
var sheet_image: Image
var sheet: Texture2D
var strips: Dictionary = {}  ## name -> Strip
var kinds: Dictionary = {}  ## enemy type -> Kind
var marks: Dictionary = {}  ## name -> Rect2 on the sheet: "white", a status, a trait, "worker"
var rings: Dictionary = {}  ## [radius, width] -> Rect2
var marks_for: Array = []  ## what the marks were made for
var tracks: Dictionary = {}  ## lane -> Track
var loops := PackedFloat32Array()  ## loop heights for bodies of length 1, by how far apart the ends are
var bend_index := PackedInt32Array()
var origin := Vector2.ZERO
var unit := DRAWN_AT
var battle
var views: Dictionary = {}  ## enemy id -> View
var order: Array[View] = []  ## those to draw, in order
var hidden: Array[View] = []  ## stealthy or underground
var stamp := 0
var tick := 0


func _init() -> void:
	motion = _json("res://art/insects_motion.json").insects
	places = _json("res://art/insects.json")
	for type in motion:
		var m: Dictionary = motion[type]
		if m.has("like"):  # borrows another insect's sprites
			places[type] = places[m.like].merged({"tint": m.tint})
			if places.has(m.like + "_move"):
				places[type + "_move"] = places[m.like + "_move"]
			m.merge(motion[m.like])
	# Read as a plain file, so tools work without an editor import
	sheet_image = Image.new()
	sheet_image.load_png_from_buffer(FileAccess.get_file_as_bytes("res://art/insects.png"))
	for n in LOOPS + 1:
		loops.append(_solve_loop(float(n) / LOOPS))
	for k in BENDS:
		bend_index.append_array([k * 2, k * 2 + 1, k * 2 + 3, k * 2, k * 2 + 3, k * 2 + 2])


static func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## Creatures added by mods have no sprite, and are drawn as circles.
func has(type: String) -> bool:
	return motion.has(type)


func reset(for_battle, map_origin: Vector2, map_unit: float) -> void:
	battle = for_battle
	origin = map_origin
	unit = map_unit
	views.clear()
	order.clear()
	hidden.clear()
	tracks.clear()
	kinds.clear()
	for type in battle.enemy_types:
		kinds[type] = _make_kind(type, battle.enemy_types[type])
	_make_marks()


# --- What each type needs, worked out once ---------------------------------------

func _make_kind(type: String, et: Dictionary) -> Kind:
	var k := Kind.new()
	k.radius = float(et.radius) * unit
	k.reach = k.radius + 1.0
	k.color = Color(et.color)
	var big := float(et.radius) >= 0.3
	# Small insects keep to the sides of the path and big ones to the middle, so they overlap less
	k.lane = 0.0 if big else unit * 0.2
	k.group = 2 if et.has("hatches") else (1 if big else 0)
	k.frenzy = et.has("frenzy")
	k.marked = et.has("heals") or et.has("rallies") or et.has("adapts")
	if not motion.has(type):
		return k
	var m: Dictionary = motion[type]
	var size := unit / DRAWN_AT
	k.scale = float(m.get("scale", 1.0))
	k.tint = Color(str(m.get("tint", "#ffffff")))
	k.radius /= k.scale
	k.move = KINDS[m.kind]
	k.stride = float(m.get("stride", 1.0)) * size
	k.waddle = float(m.get("waddle", 0.0))
	k.waddle_stride = k.stride * float(m.get("waddle_strides", 1))
	k.surge = float(m.get("surge", 0.0)) * k.stride * 0.5
	k.steps = float(m.get("steps", 1))
	k.rest = float(m.get("rest", 0.0))
	k.rock = float(m.get("rock", 0.0))
	k.height = float(m.get("height", 0.0))
	k.stretch = float(m.get("stretch", 0.0))
	k.side_view = bool(m.get("side", false))
	k.still = _strip(type)
	var box := _box(type)
	k.reach = maxf(box.size.x, box.size.y) * 0.45 * float(m.get("size", 1.0))
	if k.move == FLY:
		var bob: Array = m.get("bob", [0, 1])
		var weave: Array = m.get("weave", [0, 1])
		k.bob = float(bob[0])
		k.bob_rate = TAU / float(bob[1])
		k.weave = float(weave[0]) / 1.5
		k.weave_rate = TAU / float(weave[1])
		k.dart_stride = float(m.get("dart_stride", 1.0)) * size
		k.dart = float(m.get("dart", 0.0)) * k.dart_stride
	else:
		k.bob = float(m.get("bob", 0.0))
		k.weave = float(m.get("wave", 0.0))
	if k.move == HOP:
		for a in m.anims:
			k.jump.append(_strip(a))
			k.jump_frames += k.jump[-1].frames
		k.main = k.still
	elif k.move == INCH:
		k.main = k.still
		k.length = box.size.y * float(m.size)
		k.width = box.size.x * float(m.size)
		k.stride = k.length * float(m.squeeze)  # each loop carries it as far as it shortens
	else:
		k.main = _strip(type + "_move")
		k.length = box.size.y
		k.width = box.size.x
	if k.move in [INCH, GLIDE, WAVE]:
		_make_uvs(k.main, box)
	k.part_rate = WING_FPS / k.main.frames
	return k


func _strip(name: String) -> Strip:
	if not strips.has(name):
		var s := Strip.new()
		var a: Array = places[name].at
		s.first = Rect2(a[0], a[1], a[2], a[3])
		s.frames = int(places[name].frames)
		strips[name] = s
	return strips[name]


func _box(type: String) -> Rect2:
	var b: Array = places[type].box
	return Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1])


## Where the body's two edges are on the sheet, head to tail, for each frame.
func _make_uvs(s: Strip, box: Rect2) -> void:
	if not s.uvs.is_empty():
		return
	var full := Vector2(_sheet_size())
	for f in s.frames:
		var at := s.first.position + box.position + Vector2(s.first.size.x * f, 0)
		var uv := PackedVector2Array()
		for k in BENDS + 1:
			var y := at.y + box.size.y * k / BENDS
			uv.append(Vector2(at.x, y) / full)
			uv.append(Vector2(at.x + box.size.x, y) / full)
		s.uvs.append(uv)


## The packed sprites, and room under them for the marks.
func _sheet_size() -> Vector2i:
	return Vector2i(sheet_image.get_width(), sheet_image.get_height() + 256)


## Dots, rings and a white pixel, drawn onto the sheet itself so that everything on an insect comes
## from one texture. A change of texture between two drawings is what stops the engine joining them.
func _make_marks() -> void:
	var radii := {}
	for type in kinds:
		radii[kinds[type].radius] = true
	var want := [unit, radii.keys(), battle.trait_types.keys()]
	if marks_for == want:
		return
	marks_for = want
	marks.clear()
	rings.clear()
	var size := _sheet_size()
	var im := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	im.blit_rect(sheet_image, Rect2i(Vector2i.ZERO, sheet_image.get_size()), Vector2i.ZERO)
	var pen := Vector2i(0, sheet_image.get_height() + 1)
	var row := 0
	var todo: Array = [["white", 4, func(_p: Vector2): return Color.WHITE]]
	for status in STATUS_COLORS:
		var col: Color = STATUS_COLORS[status]
		todo.append([status, 9, func(p: Vector2): return _over(Color(col, _disc(p, 2.5)), Color(0, 0, 0, 0.7 * _disc(p, 3.5)))])
	todo.append(["worker", 8, func(p: Vector2): return _over(Color(0, 0, 0, _disc(p, 1.2)), Color(1.0, 0.85, 0.29, _disc(p, 3.0)))])
	todo.append(["flake", 8, func(p: Vector2): return Color(1, 1, 1, _disc(p, 2.5))])
	for tr in ["regrowing", "fireproof", "toxinproof"]:
		if battle.trait_types.has(tr):
			var col := Color(battle.trait_types[tr].color)
			todo.append([tr, 14, func(p: Vector2): return _over(Color(col, _disc(p, 3.0)), Color(1, 1, 1, clampf(6.5 - absf(p.x) - absf(p.y), 0.0, 1.0)))])
	for r in radii:
		for w in [2.5, 1.0]:
			todo.append([[r, w], ceili(r * 2.0 + w) + 3, func(p: Vector2): return Color(1, 1, 1, clampf(w / 2.0 + 0.5 - absf(p.length() - r), 0.0, 1.0))])
	for t in todo:
		var n: int = t[1]
		if pen.x + n + 1 > size.x:
			pen = Vector2i(0, pen.y + row + 1)
			row = 0
		if pen.y + n > size.y:
			push_error("insects.gd: no room on the sheet for the mark %s" % [t[0]])
			continue
		for y in n:
			for x in n:
				im.set_pixel(pen.x + x, pen.y + y, t[2].call(Vector2(x + 0.5 - n / 2.0, y + 0.5 - n / 2.0)))
		var place := Rect2(pen, Vector2(n, n))
		if t[0] is Array:
			rings[t[0]] = place
		else:
			marks[t[0]] = place
		pen.x += n + 1
		row = maxi(row, n)
	marks["white"] = marks.white.grow(-1.0)
	sheet = ImageTexture.create_from_image(im)


static func _disc(p: Vector2, r: float) -> float:
	return clampf(r + 0.5 - p.length(), 0.0, 1.0)


static func _over(top: Color, under: Color) -> Color:
	return under.blend(top)


func _track(lane: int) -> Track:
	if tracks.has(lane):
		return tracks[lane]
	var path = battle.path
	var t := Track.new()
	t.start = path.start(lane)
	for k in ceili((path.length - t.start) * PER_UNIT) + 2:
		var d := t.start + k / PER_UNIT
		t.spots.append(origin + path.position_at(d, lane) * unit)
		# Measured over a short stretch, so insects turn through corners instead of snapping
		var way: Vector2 = path.position_at(d + 0.3, lane) - path.position_at(d - 0.3, lane)
		t.sides.append((way.normalized() if way.length() > 0.001 else Vector2.RIGHT).orthogonal())
	t.last = t.spots.size() - 1.001
	tracks[lane] = t
	return t


static func _solve_loop(chord: float) -> float:
	var lo := 0.0
	var hi := 1.0
	for _n in 12:
		var mid := (lo + hi) / 2.0
		var got := 0.0
		var last := Vector2.ZERO
		for k in range(1, 25):
			var p := Vector2(chord * k / 24.0, mid * pow(sin(PI * k / 24.0), 2))
			got += p.distance_to(last)
			last = p
		if got < 1.0:
			lo = mid
		else:
			hi = mid
	return lo


## How high a loop must be for a body of this length to fit over a shorter stretch of ground.
func _loop_height(chord: float, length: float) -> float:
	var x := clampf(chord / length, 0.0, 1.0) * LOOPS
	var n := mini(int(x), LOOPS - 1)
	return lerpf(loops[n], loops[n + 1], x - n) * length


# --- Following the battle ----------------------------------------------------------

## Copies what the drawing needs from the rules. Only needed after the rules have moved on.
func sync() -> void:
	stamp += 1
	var groups: Array = [[], [], [], []]
	hidden.clear()
	for e in battle.enemies:
		var v: View = views.get(e.id)
		if v == null:
			v = _new_view(e)
		_read(v, e)
		v.stamp = stamp
		if v.tunnel:  # out of sight, but it should come out in the right place
			v.d = v.dist
			_pose_view(v)
			continue
		if v.hidden:
			hidden.append(v)
		else:
			groups[3 if v.flying and v.lift_goal > 0.0 else v.kind.group].append(v)
	order.clear()
	for g in groups:
		order.append_array(g)
	if views.size() > battle.enemies.size():
		for id in views.keys():
			var v: View = views[id]
			if v.stamp != stamp:
				if v.gone:
					views.erase(id)
				v.gone = true  # kept a step longer, for the sting that killed it


func _new_view(e: Dictionary) -> View:
	var v := View.new()
	v.id = e.id
	v.kind = kinds[e.type]
	v.track = _track(e.lane)
	v.d = e.dist
	# Starting each one at its own point in the step keeps a crowd from marching in time
	v.walked = v.id * 17.3
	v.clock = v.id * 0.37
	views[v.id] = v
	_read(v, e)
	v.lift_k = v.lift_goal
	_pose_view(v)
	return v


func _read(v: View, e: Dictionary) -> void:
	v.e = e
	v.dist = e.dist
	v.frozen = e.freeze_t > 0.0
	v.back = -1.0 if e.turn_t > 0.0 else 1.0
	v.flying = e.flying
	var held: bool = v.frozen or e.root_t > 0.0
	# Off the ground when it can be, and on it when something holds it down
	v.lift_goal = 0.0 if held or (v.flying and e.grounded_t > 0.0) else 1.0
	v.scale = v.kind.scale * (CHAMPION_SCALE if e.champion != "" else 1.0)
	v.health = clampf(e.hp / e.max_hp, 0.0, 1.0)
	v.tunnel = e.tunnel
	v.curled = e.curl_t > 0.0
	v.hidden = (e.stealth or e.burrows) and Effects.is_hidden(e)
	v.tint = v.kind.tint
	if v.frozen:
		v.tint = FROZEN
	elif e.shell > 0:
		v.tint = IRON
	elif v.kind.frenzy:  # redder the more it's hurt
		v.tint = Color.WHITE.lerp(HURT, 1.0 - v.health)
	v.armor = Rect2()
	if e.shell > 0:
		v.armor = rings.get([v.kind.radius, 2.5], Rect2())
	elif e.armor > 0.0:
		v.armor = rings.get([v.kind.radius, 2.5 if Effects.effective_armor(e) > 0.0 else 1.0], Rect2())
	v.dots.clear()
	for status in Effects.active(e):
		v.dots.append(marks[status])
	if v.gems.is_empty():
		for tr in e.traits:
			if marks.has(tr):
				v.gems.append(marks[tr])
	v.special = v.kind.marked or e.shield > 0.0 or e.champion != ""


## Moves the drawings on by `dt` seconds of battle.
func advance(dt: float) -> void:
	tick += 1
	# The rules move in steps of 1/20 s; following a little behind them smooths that out
	var ease_by := 1.0 - exp(-dt * 25.0)
	var fast := dt < 0.022
	for list in [order, hidden]:
		for v: View in list:
			var gap := v.dist - v.d
			if absf(gap) > 0.6:
				v.d = v.dist
			else:
				v.d += gap * ease_by
				v.walked += absf(gap) * ease_by * unit
			if v.leap > 0.0:
				v.leap = maxf(0.0, v.leap - dt)
			if not v.frozen:
				v.clock += dt
			if v.lift_k != v.lift_goal:
				v.lift_k = move_toward(v.lift_k, v.lift_goal, dt * 4.0)
			# Long bodies are the dearest to pose and among the slowest movers, so every other frame will do
			if fast and v.kind.move >= INCH and v.kind.move <= WAVE and (v.id + tick) & 1:
				continue
			_pose_view(v)


## The rules moved an enemy `length` units ahead at once; show it as a jump.
func leap(id: int, length: float) -> void:
	if views.has(id):
		var v: View = views[id]
		v.dist = v.e.dist
		v.d = v.dist
		v.leap = LEAP_SECONDS
		v.leap_from = length
		_pose_view(v)


func view_of(e: Dictionary) -> View:
	return views[e.id] if views.has(e.id) else _new_view(e)


## Where an enemy is drawn, in pixels, with its height off the ground.
func spot(e: Dictionary) -> Vector2:
	return view_of(e).spot


## Where an enemy was last drawn, even if it has just died; `other` if it never was.
func last_spot(id: int, other: Vector2) -> Vector2:
	return views[id].spot if views.has(id) else other


## Works out where an enemy is and which frame it shows.
func _pose_view(v: View) -> void:
	var k := v.kind
	var off := 0.0  # ahead of its place, in pixels
	var side := k.lane if v.id & 1 == 0 else -k.lane
	var part := 0.0  # how far through its strip, 0 to 1
	var phase := fposmod(v.walked / k.stride, 1.0)
	v.lift = 0.0
	v.shadow = false
	v.strip = k.main

	match k.move:
		WALK:
			part = phase
			if k.waddle != 0.0:
				side += k.waddle * sin(TAU * v.walked / k.waddle_stride)
			if k.bob != 0.0:
				v.lift = k.bob * absf(sin(TAU * phase))
			if k.surge != 0.0:
				off = k.surge * (smoothstep(0.0, 1.0, phase) - phase)
		FLY:
			var t := v.clock
			part = fposmod(t * k.part_rate, 1.0)
			if k.weave != 0.0:
				side += k.weave * (sin(t * k.weave_rate) + 0.5 * sin(t * k.weave_rate * 1.7 + 1.0))
			v.lift = maxf((k.height if v.flying else minf(k.height, LOW)) + k.bob * sin(t * k.bob_rate), 3.0) * v.lift_k
			if k.dart != 0.0:  # hovers, then darts ahead
				var p := fposmod(v.walked / k.dart_stride, 1.0)
				off = k.dart * (smoothstep(0.55, 1.0, p) - p + 0.27)
			v.shadow = true
		HOP:
			var go := maxf(0.0, (phase - k.rest) / (1.0 - k.rest))
			var height := k.height
			if v.leap > 0.0:
				go = 1.0 - v.leap / LEAP_SECONDS
				height *= 1.6
			# Pushes off before leaving the ground, and folds its legs just after landing
			var air := clampf((go - 0.12) / 0.76, 0.0, 1.0)
			if v.leap > 0.0:
				off = -v.leap_from * unit * (1.0 - air) * v.back
			else:
				off = k.stride * (air + (0.12 + 0.88 * k.rest) / 2.0 - phase)
			v.lift = height * 4.0 * air * (1.0 - air) * v.lift_k
			v.shadow = v.lift > 1.0
			if go > 0.0:
				# The jump may be made of several strips, one after another
				var n := mini(int(go * k.jump_frames), k.jump_frames - 1)
				for s in k.jump:
					if n < s.frames:
						v.strip = s
						part = (n + 0.5) / s.frames
						break
					n -= s.frames
		SCURRY:
			var go := minf(1.0, phase / (1.0 - k.rest))
			off = k.stride * (go - 0.5 * k.rest - phase)
			part = fposmod(go * k.steps, 1.0)
		ROCK:
			off = k.rock * sin(TAU * phase)
			part = phase
		INCH, GLIDE, WAVE:
			part = phase

	var track := v.track
	var spots := track.spots
	var sides := track.sides
	var x := clampf((v.d + v.back * off / unit - track.start) * PER_UNIT, 0.0, track.last)
	var i := int(x)
	var out := sides[i].lerp(sides[i + 1], x - i)
	v.at = spots[i].lerp(spots[i + 1], x - i) + out * side
	v.spot = Vector2(v.at.x, v.at.y - v.lift)
	v.ahead = Vector2(-out.y, out.x) * v.back
	if absf(v.ahead.x) > 0.1:
		v.mirror = v.ahead.x > 0.0  # side views are drawn facing left
	if v.strip != null:
		v.frame = mini(int(part * v.strip.frames), v.strip.frames - 1)
	if k.move >= INCH and k.move <= WAVE:
		_bend(v, phase, side)


## Lays a long body along the path, head first.
func _bend(v: View, phase: float, side: float) -> void:
	var k := v.kind
	var head := 0.0
	var chord := k.length
	var high := 0.0
	var turn := 0.0
	if k.move == INCH:
		# First half: the tail comes up to the planted head. Second half: the head reaches out.
		var reach := smoothstep(0.5, 1.0, phase)
		chord = k.length - k.stride * (smoothstep(0.0, 0.5, phase) - reach)
		head = k.stride * (reach - phase) + k.length / 2.0
		high = _loop_height(chord, k.length) * (1.0 if v.ahead.x * v.back > -0.01 else -1.0)  # toward the side that looks like up
	else:
		if k.stretch != 0.0:
			chord *= 1.0 + k.stretch * sin(TAU * phase)
		head = chord / 2.0
		turn = -TAU * v.walked / (k.stride * 2.0)
	var track := v.track
	var spots := track.spots
	var sides := track.sides
	var from := (v.d - track.start) * PER_UNIT
	var per := v.back * PER_UNIT / unit
	var line := PackedVector2Array()
	line.resize(BENDS + 1)
	for n in BENDS + 1:
		var u := float(n) / BENDS
		var sway := side
		if high != 0.0:
			var s := sin(PI * u)
			sway += high * s * s
		elif k.weave != 0.0:
			sway += k.weave * sin(TAU * u * 1.1 + turn) * (0.4 + 0.6 * u)
		var x := clampf(from + (head - chord * u) * per, 0.0, track.last)
		var i := int(x)
		line[n] = spots[i].lerp(spots[i + 1], x - i) + sides[i].lerp(sides[i + 1], x - i) * sway
	var half := k.width * v.scale / 2.0
	v.body.resize(BENDS * 2 + 2)
	for n in BENDS + 1:
		var q := v.at + (line[n] - v.at) * v.scale
		var across := (line[maxi(n - 1, 0)] - line[mini(n + 1, BENDS)]).normalized().orthogonal() * half
		v.body[n * 2] = q + across
		v.body[n * 2 + 1] = q - across


# --- Drawing -------------------------------------------------------------------------

## Every body in view, shadows first.
func draw_bodies(canvas: CanvasItem) -> void:
	var item := canvas.get_canvas_item()
	for v in order:
		if v.shadow:
			_draw_sprite(item, v, v.at, v.scale * maxf(0.45, 0.85 - v.lift / 110.0), SHADOW)
	for v in order:
		if v.curled:
			RenderingServer.canvas_item_add_set_transform(item, Transform2D.IDENTITY)
			for n in 16:  # a ball of spikes
				var spike := Vector2.from_angle(TAU * n / 16.0) * v.kind.radius * v.scale
				canvas.draw_line(v.spot + spike * 0.8, v.spot + spike * 1.45, Color("#4a3826"), 3.0)
		_draw_body(canvas, item, v, v.tint)
	RenderingServer.canvas_item_add_set_transform(item, Transform2D.IDENTITY)


## A hidden enemy, seen through.
func draw_ghost(canvas: CanvasItem, v: View) -> void:
	_draw_body(canvas, canvas.get_canvas_item(), v, GHOST)
	canvas.draw_set_transform(Vector2.ZERO)


func _draw_body(canvas: CanvasItem, item: RID, v: View, tint: Color) -> void:
	var k := v.kind
	if k.move >= INCH and k.move <= WAVE:
		RenderingServer.canvas_item_add_set_transform(item, Transform2D.IDENTITY)
		RenderingServer.canvas_item_add_triangle_array(item, bend_index, v.body, PackedColorArray([tint]), v.strip.uvs[v.frame],
			PackedInt32Array(), PackedFloat32Array(), sheet.get_rid())
	elif k.move == NONE:
		RenderingServer.canvas_item_add_set_transform(item, Transform2D.IDENTITY)
		canvas.draw_circle(v.spot, k.radius * v.scale, k.color * tint)
		canvas.draw_arc(v.spot, k.radius * v.scale, 0, TAU, 16, Color(0, 0, 0, 0.6), 1.5)
	else:
		_draw_sprite(item, v, v.spot, v.scale, tint)


func _draw_sprite(item: RID, v: View, at: Vector2, scale: float, tint: Color) -> void:
	var way: Transform2D
	if v.kind.side_view:
		way = Transform2D(Vector2(-scale if v.mirror else scale, 0), Vector2(0, scale), at.round())
	else:  # drawn facing up, turned to where it's going
		var a := v.ahead * scale
		way = Transform2D(Vector2(-a.y, a.x), -a, at.round())
	RenderingServer.canvas_item_add_set_transform(item, way)
	var src := v.strip.first
	src.position.x += src.size.x * v.frame
	RenderingServer.canvas_item_add_texture_rect_region(item, Rect2(src.size * -0.5, src.size), sheet.get_rid(), src, tint)


## A mark from the sheet, centered on `at`.
func draw_mark(item: RID, mark: Rect2, at: Vector2, tint := Color.WHITE) -> void:
	RenderingServer.canvas_item_add_texture_rect_region(item, Rect2(at - mark.size * 0.5, mark.size), sheet.get_rid(), mark, tint)


## Armor rings, health bars, and a dot for each status, over every body so a crowd doesn't bury them.
func draw_bars(canvas: CanvasItem, armor_color: Color) -> void:
	var item := canvas.get_canvas_item()
	var tex := sheet.get_rid()
	var white: Rect2 = marks.white
	for v in order:
		var p := v.spot
		var r := v.kind.radius * v.scale
		if v.armor.size.x > 0.0:
			RenderingServer.canvas_item_add_texture_rect_region(item, Rect2(p - v.armor.size * 0.5 * v.scale, v.armor.size * v.scale), tex, v.armor, armor_color)
		for n in v.gems.size():
			draw_mark(item, v.gems[n], p + Vector2(r * 0.8 + n * 10.0, r * 0.8))
		var top := p.y - v.kind.reach * v.scale - 6.0
		if v.health < 1.0:
			RenderingServer.canvas_item_add_texture_rect_region(item, Rect2(p.x - r, top, r * 2.0, 4.0), tex, white, BAR_BACK)
		RenderingServer.canvas_item_add_texture_rect_region(item, Rect2(p.x - r, top, r * 2.0 * v.health, 4.0), tex, white, BAR)
		if not v.dots.is_empty():
			var x := p.x - (v.dots.size() - 1) * 3.5
			for dot in v.dots:
				draw_mark(item, dot, Vector2(x, top - 5.0))
				x += 7.0
