## Renders the game mid-wave and saves a PNG. Needs a window (not --headless).
##   godot --path game --script res://tools/screenshot.gd -- --out=C:/path/shot.png --wave=7
extends SceneTree

const Bot = preload("res://scripts/core/bot.gd")

var main: Node
var out_path := "user://screenshot.png"
var target_wave := 7
var shot_frames := -1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_path = a.substr(6)
		elif a.begins_with("--wave="):
			target_wave = int(a.substr(7))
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
		Bot.act(b, "mixed")
		b.start_wave()
	elif b.wave >= target_wave and b.enemies.size() >= 6:
		main.speed = 1
		main.paused = true
		main.selected_tree = b.hives.keys()[0]
		shot_frames = 5
	return false
