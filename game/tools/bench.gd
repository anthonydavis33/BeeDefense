## Times the frames of a crowded battle. Needs a window.
##   godot --path game --script res://tools/bench.gd -- [--wave=18] [--map=pond] [--crowd=180] [--frames=300]
## By default the bot plays to the wave and its fight is timed as it runs. --crowd=n instead puts n insects
## of mixed types on the path with no hives, which is steadier for comparing two versions.
extends SceneTree

const Bot = preload("res://scripts/core/bot.gd")

var main: Node
var wave := 18
var map := "pond"
var crowd := 0
var frames := 300
var strategy := "split+auto+plant+mortar+lance+nurse+ready"
var started := -1
var n := 0
var t0 := 0
var times: Array = []
var most := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wave="):
			wave = int(a.substr(7))
		elif a.begins_with("--map="):
			map = a.substr(6)
		elif a.begins_with("--crowd="):
			crowd = int(a.substr(8))
		elif a.begins_with("--frames="):
			frames = int(a.substr(9))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = load("res://scenes/main.tscn").instantiate()
	main.tool_run = true
	main.map_id = map
	root.add_child(main)


func _process(_delta: float) -> bool:
	var b = main.battle
	n += 1
	if started < 0:
		if n < 3:
			return false
		if crowd > 0:
			b.state = "wave"
			for k in crowd:
				b._spawn({"type": ["wasp", "beetle", "flatworm", "moth", "centipede", "spider"][k % 6],
					"traits": ["flying"] if k % 6 == 3 else []}, 1.0 + k * 27.0 / crowd, 0)
				b.enemies[-1].merge({"speed": 0.05, "hp": 1e9, "max_hp": 1e9}, true)
		else:
			while b.wave < wave or b.enemies.size() < 60:  # play ahead without drawing
				if b.state == "build":
					Bot.act(b, strategy)
					b.start_wave()
				elif b.state == "wave":
					b.step(0.05)
				else:
					if b.state == "won" and b.wave < wave:
						b.keep_going()
						continue
					print("BENCH: the bot stopped on wave %d (%s)" % [b.wave, b.state])
					quit(1)
					return true
			main.selected_tree = b.hives.keys()[0]
		b.events.clear()
		started = n + 30
	elif n == started:
		t0 = Time.get_ticks_usec()
	elif n > started:
		var t := Time.get_ticks_usec()
		times.append((t - t0) / 1000.0)
		t0 = t
		most = maxi(most, b.enemies.size())
		if times.size() >= frames or b.state != "wave":
			times.sort()
			var sum := 0.0
			for x in times:
				sum += x
			print("BENCH %s: %.2f ms a frame (worst 5%%: %.2f), up to %d insects, %d hives, %d frames, %d draw calls" % [
				map, sum / times.size(), times[int(times.size() * 0.95)], most, b.hives.size(), times.size(),
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
			quit()
			return true
	return false
