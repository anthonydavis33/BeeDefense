## Renders the game mid-wave and saves a PNG. Needs a window (not --headless).
##   godot --path game --script res://tools/screenshot.gd -- --out=C:/path/shot.png --wave=7
## --editor opens the map editor on the map instead (--select=col,row picks a hex there).
extends SceneTree

const Bot = preload("res://scripts/core/bot.gd")
const Effects = preload("res://scripts/core/effects.gd")

var main: Node
var out_path := "user://screenshot.png"
var target_wave := 7
var shot_frames := -1
var show_plant := false
var want_stealth := false
var want_enemy := ""
var select_caste := ""  ## "none" shows the colony panel
var map := "meadow"
var editor := false
var editor_select := ""
var strategy := "split+auto+plant+mortar+lance+nurse+ability+ready"  ## --strategy= for another bot


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			map = a.substr(6)
		elif a.begins_with("--strategy="):
			strategy = a.substr(11)
		elif a.begins_with("--out="):
			out_path = a.substr(6)
		elif a.begins_with("--wave="):
			target_wave = int(a.substr(7))
		elif a == "--plant":
			show_plant = true
		elif a == "--stealth":
			want_stealth = true
		elif a.begins_with("--enemy="):
			want_enemy = a.substr(8)
		elif a.begins_with("--caste="):
			select_caste = a.substr(8)
		elif a == "--editor":
			editor = true
		elif a.begins_with("--select="):
			editor_select = a.substr(9)
	main = load("res://scenes/main.tscn").instantiate()
	main.tool_run = true
	main.map_id = map
	root.add_child(main)


func _process(_delta: float) -> bool:
	var b = main.battle
	if shot_frames >= 0:
		shot_frames -= 1
		if shot_frames == 0:
			root.get_texture().get_image().save_png(out_path)
			print("saved ", out_path)
			quit(0)
			return true
		return false
	if editor:
		if main.help == null:
			main._show_editor()
			main.help.open_file("res://data/" + main.GameData.MAPS[map])
			if editor_select != "":
				main.help.select(main.HexMap.cell_of(editor_select))
			shot_frames = 5
		return false
	main.speed = 3
	if b.state == "build":
		Bot.act(b, strategy)
		b.start_wave()
	elif b.wave < target_wave:  # skip ahead without drawing every step
		for k in 200:
			if k % 10 == 0:
				Bot.act_wave(b)
			b.step(0.05)
	elif b.wave >= target_wave and b.enemies.size() >= 25 and _stealth_ready(b) and _enemy_ready(b):
		main.speed = 1
		main.paused = true
		main.selected_tree = b.hives.keys()[0]
		for i in b.hives:  # prefer a hive whose honeycomb has a combo border
			for key in b.hives[i].honey.borders:
				if b.combos.has(key):
					main.selected_tree = i
		for i in b.hives:  # --caste=bomb selects a hive of that caste
			if b.hives[i].caste == select_caste or (select_caste == "god" and b.hives[i].god != ""):
				main.selected_tree = i
		if select_caste == "none":
			main.selected_tree = -1
			main.hud.colony_open = true
		if show_plant:
			main.planting = true
			main.plant_hover = Bot.best_plant_spot(b)
		shot_frames = 5
	return false


## --stealth waits until a hidden enemy is past the first stretch of path.
func _stealth_ready(b) -> bool:
	return not want_stealth or b.enemies.any(func(e): return Effects.is_hidden(e) and e.dist > 5.0)


## --enemy=mantling waits until one of that type is on the path.
func _enemy_ready(b) -> bool:
	return want_enemy == "" or b.enemies.any(func(e): return e.type == want_enemy and e.dist > 2.0)
