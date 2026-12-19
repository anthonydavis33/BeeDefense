## Renders the game mid-wave and saves a PNG. Needs a window (not --headless).
##   godot --path game --script res://tools/screenshot.gd -- --out=C:/path/shot.png --wave=7
extends SceneTree

const Bot = preload("res://scripts/core/bot.gd")

var main: Node
var out_path := "user://screenshot.png"
var target_wave := 7
var shot_frames := -1
var show_plant := false
var select_caste := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_path = a.substr(6)
		elif a.begins_with("--wave="):
			target_wave = int(a.substr(7))
		elif a == "--plant":
			show_plant = true
		elif a.begins_with("--caste="):
			select_caste = a.substr(8)
	main = load("res://scenes/main.tscn").instantiate()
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
	main.speed = 3
	if b.state == "build":
		Bot.act(b, "split+auto+plant+mortar+swarm")
		b.start_wave()
	elif b.wave >= target_wave and b.enemies.size() >= 25:
		main.speed = 1
		main.paused = true
		main.selected_tree = b.hives.keys()[0]
		for i in b.hives:  # prefer a hive whose honeycomb has a combo border
			for key in b.hives[i].honey.borders:
				if b.combos.has(key):
					main.selected_tree = i
		for i in b.hives:  # --caste=bomb selects a hive of that caste
			if b.hives[i].caste == select_caste:
				main.selected_tree = i
		if show_plant:
			main.planting = true
			main.plant_hover = Bot.best_plant_spot(b)
		shot_frames = 5
	return false
