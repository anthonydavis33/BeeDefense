## Loads the real main scene, lets the bot build, and plays waves at high speed.
## Catches script errors in the game layer (drawing, UI) that the simulator does not touch.
##   godot --headless --path game --script res://tools/smoke_test.gd
extends SceneTree

const Bot = preload("res://scripts/core/bot.gd")

var main: Node
var frames := 0
var map := "meadow"  ## pass -- --map=orchard for the other map
var max_waves := 5  ## pass -- --waves=99 to play the whole stage


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--waves="):
			max_waves = int(a.substr(8))
		elif a.begins_with("--map="):
			map = a.substr(6)
	main = load("res://scenes/main.tscn").instantiate()
	main.tool_run = true
	main.map_id = map
	root.add_child(main)


func _process(_delta: float) -> bool:
	frames += 1
	if not "battle" in main or main.battle == null:
		print("SMOKE FAIL: main scene script did not load")
		quit(1)
		return true
	var b = main.battle
	main.speed = 3
	if b.state == "won" or b.state == "lost":
		print("SMOKE %s: stage ended '%s' on wave %d, lives %d" % ["OK" if b.state == "won" else "FAIL", b.state, b.wave, b.lives])
		quit(0 if b.state == "won" else 1)
		return true
	if b.state == "build":
		Bot.act(b, "split+auto+plant+mortar+lance+nurse+ability+colony+ready")
		main.selected_tree = b.hives.keys()[0] if not b.hives.is_empty() else 0
		if b.wave >= max_waves:
			print("SMOKE OK: %d waves, lives %d, wax %d, frames %d" % [b.wave, b.lives, b.wax, frames])
			quit(0)
			return true
		b.start_wave()
	elif b.state == "wave" and frames % 20 == 0:
		Bot.act_wave(b)
	if frames > 200000:
		print("SMOKE FAIL: timed out on wave %d" % b.wave)
		quit(1)
		return true
	return false
