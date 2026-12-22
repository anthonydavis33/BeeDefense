## Draws the map's ground, trees, hives and flowers from game/art (packed by tools/art/pack_world.py). Looks only.
##
## The ground is one rectangle with a shader. The shader reads a small picture of how far each spot is from
## the path and from water (`_field`), so edges follow the trails at any angle, and that picture is made
## again only when the map changes.
extends RefCounted

const HexMap = preload("res://scripts/core/hex_map.gd")

const PATH_HALF := 0.42  ## half the path's width, in map units
const WATER_HALF := 0.5
const PER_UNIT := 8  ## field points per map unit
const FOOT := 24.0  ## how far below its place a tree's foot is
const SHADER := "
shader_type canvas_item;
uniform sampler2D field : filter_linear, repeat_disable;  // distance outside the path and water, in units: 0.5 is the edge
uniform sampler2D tiles : filter_nearest;
uniform vec2 size;
uniform float unit;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// A ground square, mirrored at random so it doesn't repeat
vec3 tile(float k, vec2 px) {
	vec2 cell = floor(px / 16.0);
	vec2 at = px - cell * 16.0;
	if (hash(cell + 3.0) > 0.5) at.x = 15.0 - at.x;
	if (hash(cell + 71.0) > 0.5) at.y = 15.0 - at.y;
	return texelFetch(tiles, ivec2(int(k) * 16 + int(at.x), int(at.y)), 0).rgb;
}
void fragment() {
	vec2 px = floor(UV * size);
	vec2 d = (texture(field, (px + 0.5) / size).rg - 0.5) * 2.0 * unit;
	float rough = (noise(px / 5.0) - 0.5) * 4.0 + (hash(floor(px / 2.0)) - 0.5) * 1.2;
	float path = d.r + rough;
	float water = d.g + rough;
	vec3 col = tile(0.0, px);
	float patch = noise(px / 74.0 + 9.0) * 0.7 + noise(px / 27.0) * 0.3 + rough * 0.006;
	if (patch > 0.6) {
		float pick = hash(floor(px / 16.0) + 19.0);
		col = mix(col, tile(pick > 0.93 ? 3.0 : pick > 0.8 ? 2.0 : 1.0, px), 0.75);
	} else if (patch > 0.585) {
		col *= 0.8;
	}
	vec3 fringe = vec3(0.243, 0.471, 0.271);
	if (water < 5.0) col = fringe;
	if (water < 2.0) col = vec3(0.60, 0.52, 0.33);
	if (water < 0.0) {
		col = mix(vec3(0.25, 0.55, 0.72), vec3(0.16, 0.40, 0.62), step(9.0, -water + rough));
		if (water > -2.0) col = vec3(0.62, 0.83, 0.88);
		else if (noise(vec2(px.x / 10.0 + TIME * 0.25, px.y / 3.0)) > 0.86) col += 0.13;
	}
	if (path < 4.0 && water > 0.0) col = fringe;
	if (path < 1.0) col = vec3(0.373, 0.396, 0.239);
	if (path < 0.0) col = vec3(0.514, 0.322, 0.204);
	if (path < -2.0) {
		col = tile(4.0, px) * (path < -9.0 ? 1.07 : 1.0);
		float stone = hash(floor(px / 2.0) + 7.0);
		if (stone > 0.985) col *= stone > 0.992 ? 1.13 : 0.88;
	}
	COLOR = vec4(col, 1.0);
}
"

var sheet: Texture2D
var marks: Dictionary = {}  ## caste -> {drips: [[x, y, width]], leaves: [[x, y]]} from the tree's foot
var places: Dictionary = {}  ## sprite name -> Rect2
var material := ShaderMaterial.new()


func _init() -> void:
	sheet = _texture("res://art/world.png")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/world.json"))
	marks = JSON.parse_string(FileAccess.get_file_as_string("res://art/hive_marks.json"))
	for name in raw:
		var a: Array = raw[name]
		places[name] = Rect2(a[0], a[1], a[2], a[3])
	var shader := Shader.new()
	shader.code = SHADER
	material.shader = shader
	material.set_shader_parameter("tiles", _texture("res://art/ground.png"))


## Read as a plain file, so tools work without an editor import.
static func _texture(path: String) -> Texture2D:
	var im := Image.new()
	im.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
	return ImageTexture.create_from_image(im)


func has(name: String) -> bool:
	return places.has(name)


## A sprite with the middle of its bottom edge at `foot`.
func draw(canvas: CanvasItem, name: String, foot: Vector2, tint := Color.WHITE) -> void:
	var src: Rect2 = places[name]
	canvas.draw_texture_rect_region(sheet, Rect2((foot - Vector2(src.size.x * 0.5, src.size.y)).round(), src.size), src, tint)


## A sprite seen from above, facing `way`, with its middle at `at`.
func draw_turned(canvas: CanvasItem, name: String, at: Vector2, way: Vector2, scale := 1.0, tint := Color.WHITE) -> void:
	var src: Rect2 = places[name]
	canvas.draw_set_transform(at.round(), way.angle() + PI / 2.0, Vector2(scale, scale))
	canvas.draw_texture_rect_region(sheet, Rect2(src.size * -0.5, src.size), src, tint)
	canvas.draw_set_transform(Vector2.ZERO)


## The Garden's tunnels: bark repeated along the points, with a cut end at each side.
func draw_log(canvas: CanvasItem, pts: PackedVector2Array) -> void:
	var bark: Rect2 = places.fx_tunnel
	for k in pts.size() - 1:
		var length := pts[k].distance_to(pts[k + 1])
		canvas.draw_set_transform(pts[k].round(), (pts[k + 1] - pts[k]).angle())
		canvas.draw_rect(Rect2(0, bark.size.y * 0.5 - 3.0, length, 7.0), Color(0.07, 0.13, 0.09, 0.4))
		var x := 0.0
		while x < length:
			var part := minf(bark.size.x, length - x)
			canvas.draw_texture_rect_region(sheet, Rect2(x, -bark.size.y * 0.5, part, bark.size.y), Rect2(bark.position, Vector2(part, bark.size.y)))
			x += part
	var end: Rect2 = places.fx_tunnel_end
	for k in 2:
		var at := pts[0] if k == 0 else pts[-1]
		var into := pts[1] - pts[0] if k == 0 else pts[-2] - pts[-1]
		# The far end is mirrored rather than turned, so the light stays on top
		canvas.draw_set_transform(at.round(), into.angle(), Vector2(1, 1 if absf(into.angle()) < PI * 0.6 else -1))
		canvas.draw_texture_rect_region(sheet, Rect2(Vector2(-11, -end.size.y * 0.5), end.size), end)
	canvas.draw_set_transform(Vector2.ZERO)


## The sprite for a hive: its type's tree, its leaves in its center honey's color.
func hive_sprite(h: Dictionary) -> String:
	var colored := "%s_%s" % [h.caste, h.honey.center]
	return colored if h.honey.center != "" and has(colored) else str(h.caste)


func set_map(battle, map_size: Vector2, unit: float) -> void:
	material.set_shader_parameter("field", ImageTexture.create_from_image(_field(battle, map_size)))
	material.set_shader_parameter("size", map_size * unit)
	material.set_shader_parameter("unit", unit)


func _field(battle, map_size: Vector2) -> Image:
	var w := int(map_size.x * PER_UNIT)
	var h := int(map_size.y * PER_UNIT)
	var path_d := PackedFloat32Array()
	path_d.resize(w * h)
	path_d.fill(1.0)
	var water_d := path_d.duplicate()
	var cells: Dictionary = battle.hex_cells
	var done := {}
	var path = battle.path
	for lane in path.lanes.size():
		var l: Dictionary = path.lanes[lane]
		for k in l.points.size() - 1:
			var a: Vector2 = l.points[k]
			var b: Vector2 = l.points[k + 1]
			if done.has([a, b]):
				continue
			done[[a, b]] = true
			# Under the ground between two burrows there's no path to see
			if cells.get(HexMap.cell_at((a + b) * 0.5), "tunnel") != "tunnel" and path.in_tunnel(l.start + (l.cum[k] + l.cum[k + 1]) * 0.5, lane):
				continue
			_stroke(path_d, w, h, a, b, PATH_HALF)
	# Path tiles no trail uses. Those just beside one are corners it cuts
	for cell in cells:
		if cells[cell] in HexMap.WALKABLE:
			var c := HexMap.center(cell)
			if path.distance_to(c) > 1.0:
				_stroke(path_d, w, h, c, c, PATH_HALF)
	for i in battle.water.size():
		var p: Vector2 = battle.water[i].pos
		var r: float = WATER_HALF if not cells.is_empty() else battle.water[i].r
		_stroke(water_d, w, h, p, p, r)
		if not cells.is_empty():
			for j in i:
				if p.distance_to(battle.water[j].pos) < 1.1:
					_stroke(water_d, w, h, p, battle.water[j].pos, r)
	var bytes := PackedByteArray()
	bytes.resize(w * h * 2)
	for k in w * h:
		bytes[k * 2] = int(clampf(path_d[k] * 0.5 + 0.5, 0.0, 1.0) * 255.0)
		bytes[k * 2 + 1] = int(clampf(water_d[k] * 0.5 + 0.5, 0.0, 1.0) * 255.0)
	return Image.create_from_data(w, h, false, Image.FORMAT_RG8, bytes)


## Lowers each point's distance to a line from a to b with rounded ends.
static func _stroke(field: PackedFloat32Array, w: int, h: int, a: Vector2, b: Vector2, half: float) -> void:
	var reach := half + 0.3
	var from := Vector2i((a.min(b) - Vector2(reach, reach)) * PER_UNIT).clamp(Vector2i.ZERO, Vector2i(w - 1, h - 1))
	var to := Vector2i((a.max(b) + Vector2(reach, reach)) * PER_UNIT).clamp(Vector2i.ZERO, Vector2i(w - 1, h - 1))
	var way := b - a
	var len2 := maxf(way.length_squared(), 0.000001)
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var p := Vector2(x + 0.5, y + 0.5) / PER_UNIT - a
			var d := (p - way * clampf(p.dot(way) / len2, 0.0, 1.0)).length() - half
			if d < field[y * w + x]:
				field[y * w + x] = d
