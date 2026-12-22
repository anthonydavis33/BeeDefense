## Films every enemy in the real game, close up: a grid of frames, one row per type. Needs a window.
##   godot --path game --script res://tools/insect_film.gd -- --out=C:/path/film.png [--types=bullfrog,flatworm] [--state=freeze]
extends SceneTree

const COLS := 10
const CELL := Vector2i(104, 84)

var main: Node
var out_path := "user://film.png"
var types: Array = []
var state := ""
var col := -1
var film: Image
var wait := 3


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_path = a.substr(6)
		elif a.begins_with("--types="):
			types = a.substr(8).split(",")
		elif a.begins_with("--state="):
			state = a.substr(8)
	main = load("res://scenes/main.tscn").instantiate()
	main.tool_run = true
	root.add_child(main)


func _process(_delta: float) -> bool:
	wait -= 1
	if wait > 0:
		return false
	var b = main.battle
	if col < 0:
		if types.is_empty():
			types = b.enemy_types.keys()
		film = Image.create(CELL.x * COLS, CELL.y * types.size(), false, Image.FORMAT_RGB8)
		main.set_process(false)  # it would draw the whole crowd
		b.state = "wave"
		for k in types.size():
			b._spawn({"type": types[k], "traits": ["flying"] if types[k] in ["moth", "mosquito", "dragonfly", "hornet_queen"] else []}, 2.0, 0)
			var e: Dictionary = b.enemies[-1]
			e["burrows"] = false
			if state == "freeze":
				e["freeze_t"] = 9.0
			elif state == "turn":
				e["turn_t"] = 9.0
		col = 0
	else:
		# One enemy is shown at a time, so each frame is drawn once per type
		var shot := root.get_texture().get_image()
		var row: int = wait_row
		var at: Vector2i = Vector2i(main.insects.spot(cast[row])) - CELL / 2
		film.blit_rect(_rgb(shot), Rect2i(at.clamp(Vector2i.ZERO, shot.get_size() - CELL), CELL), Vector2i(col * CELL.x, row * CELL.y))
		wait_row += 1
	if cast.is_empty():
		cast = b.enemies.duplicate()
	if wait_row >= cast.size():
		wait_row = 0
		col += 1
		if col >= COLS:
			film.save_png(out_path)
			print("saved ", out_path)
			quit(0)
			return true
		b.enemies = cast
		for n in 6:  # 0.1 s between frames, in the game's own steps
			if n % 3 == 0:
				for e in cast:
					if state != "freeze":
						b._place(e, e.dist + float(b.enemy_types[e.type].speed) * 0.05)
			main.insects.sync()
			main.insects.advance(0.1 / 6.0)
	b.enemies = cast
	main.insects.sync()
	main.insects.order = main.insects.order.filter(func(v): return v.id == cast[wait_row].id)
	main.layers.live.queue_redraw()
	wait = 2
	return false


var cast: Array = []
var wait_row := 0


func _rgb(im: Image) -> Image:
	im.convert(Image.FORMAT_RGB8)
	return im
