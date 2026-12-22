## Plays the real scene with simulated clicks and keys, then checks the playtest log.
##   godot --headless --path game --script res://tools/ui_test.gd    # must print UI OK
extends SceneTree

const LOG_DIR := "user://ui_test_logs"

var main: Node
var step := 0
var wait := 0
var failures := 0
var tree := 0
var goal := Vector2.ZERO


func _initialize() -> void:
	root.size = Vector2i(1600, 800)
	main = load("res://scenes/main.tscn").instantiate()
	main.log_dirs = [LOG_DIR]
	main.record_path = LOG_DIR + "/records_%d.json" % Time.get_unix_time_from_system()
	main.save_path = LOG_DIR + "/save_%d.dat" % Time.get_unix_time_from_system()
	main.profile_path = LOG_DIR + "/profile_%d.json" % Time.get_unix_time_from_system()
	main.settings_path = LOG_DIR + "/settings_%d.cfg" % Time.get_unix_time_from_system()
	root.add_child(main)


func _check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


func _click(p: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	root.push_input(m, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.position = p
		e.global_position = p
		root.push_input(e, true)


func _click_control(c: Control) -> void:
	_check("%s can be seen" % (c.text if c is Button else c.name), c.is_visible_in_tree())
	_click(c.get_global_transform_with_canvas() * (c.size * 0.5))


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		root.push_input(e, true)


func _cell(cell: int) -> Vector2:
	return main.hud.hex_ctl.get_global_transform_with_canvas() * main.hud.cell_center(cell)


func _process(_delta: float) -> bool:
	wait += 1
	if wait < 3:  # give the UI a few frames to lay out after each step
		return false
	wait = 0
	step += 1
	var b = main.battle
	match step:
		1:
			_check("the first threats are shown", main.hud.threats.size() == 3 and main.hud.btn_threat.visible and main.hud.threats[0].missing == ["stealth"])
			_check("with what answers them", "Scout" in main.describe_threats(main.hud.threats) and main.threat_warning() == "" and main.wanted_castes().is_empty())
			main.battle.wave = 6
			_check("and a warning close by", "Stealth wave in 2 waves" in main.threat_warning() and "scout" in main.wanted_castes())
			main.battle.wave = 0
			_check("waves start by themselves unless told not to", main.auto_next)
			main.auto_next = false
			_check("the menu opens at launch", main.start.visible and main.start.page == "home" and not main.start.btn_continue.visible)
			_check("tips wait", not main.hud.tip_panel.visible)
			_click(main.to_screen(b.trees[tree]))
			_check("it blocks clicks on the map", main.selected_tree == -1)
			_key(KEY_1)
			_click_control(main.start.home_buttons.settings)
		2:
			_click_control(main.start.setting_buttons.size)
		3, 4:
			pass
		5:
			_check("Large buttons can be turned on in the settings", main.hud.compact)
			_click_control(main.start.setting_buttons.size)
		6, 7:
			pass
		8:
			_check("and off", not main.hud.compact)
			_click_control(main.start.btn_back)
		9:
			_click_control(main.start.home_buttons.records)
		10:
			_check("the records page opens", main.start.page == "records")
			_key(KEY_ESCAPE)
		11:
			_check("Esc goes back to the menu", main.start.page == "home")
			_click_control(main.start.home_buttons.play)
		12:
			_check("Play leads to the maps", main.start.map_buttons.size() == 5)
			_click_control(main.start.btn_play)
		13:
			_check("the first game opens the help", main.help != null and not main.start.visible)
			_click(main.to_screen(b.trees[tree]))
		14:
			_check("help blocks clicks on the map", main.selected_tree == -1)
			_key(KEY_SPACE)
		15:
			_check("Space closes help without starting the wave", main.help == null and b.state == "build")
			_key(KEY_H)
		16:
			_check("H opens help", main.help != null)
			_click_control(main.help.close_button())
		17:
			_check("Play button closes help", main.help == null)
			_check("the first tip is about building", main.hud.tip_panel.visible and main.tip.id == "build")
			b.wax = 1000
			_click(main.to_screen(b.trees[tree]))
		18:
			_check("click selects a tree", main.selected_tree == tree)
			_check("and shows the hive types", main.hud.mode() == "build")
			_click_control(main.hud.build_buttons["mortar"])
			_check("picking a type doesn't build it yet", b.hives.is_empty() and main.hud.pick == "mortar")
			_click_control(main.hud.btn_build)
		19:
			_check("build button builds", b.hives.has(tree) and b.hives[tree].caste == "mortar")
			_key(KEY_B)
			_check("building on a full tree does nothing", b.hives[tree].caste == "mortar" and b.hives.size() == 1)
			_click_control(main.hud.btn_aim)
		20:
			goal = b.hives[tree].aim
			_click(main.to_screen(b.trees[tree] + Vector2(9, 0)))
		21:
			_check("aim out of range is refused", b.hives[tree].aim == goal and main.aiming)
			goal = b.trees[tree] + Vector2(2, 1.5)
			_click(main.to_screen(goal))
		22:
			_check("click aims the Mortar", b.hives[tree].aim.distance_to(goal) < 0.05 and not main.aiming)
			for c in b.hives[tree].pollen:
				b.hives[tree].pollen[c] = 500.0
			for k in b.essence:
				b.essence[k] = 500
			_click_control(main.hud.brush_buttons["green"])
		23:
			for k in 4:
				_click(_cell(k))
			_click_control(main.hud.brush_buttons["purple"])
		24:
			var joins: Dictionary = main.hud.affected(tree, 4, "green")
			_check("painting shows the group a cell would join", joins.cells == [0, 1, 2, 3, 4] and joins.ok and not joins.breaks)
			_click(_cell(4))
			_check("cells are painted", b.hives[tree].cells[0] == "green" and b.hives[tree].cells[4] == "purple")
			_click(_cell(4), MOUSE_BUTTON_RIGHT)
			_click_control(main.hud.brush_buttons["Shell"])
		25:
			_check("groups that essence can change light up", main.hud.open_groups(tree, "Shell") == [[0, 1, 2, 3]])
			_check("with all their cells", main.hud.affected(tree, 2, "Shell").cells == [0, 1, 2, 3])
			_click(_cell(0))
			_check("cluster is infused", b.hives[tree].infusions.size() == 1)
			_check("which then no longer lights up", main.hud.open_groups(tree, "Shell").is_empty())
			_check("and warns before it's broken", not main.hud.affected(tree, 1, "red").breaks)
			_key(KEY_U)
			_key(KEY_Q)
			_check("caltrops are locked on wave 1", main.casting == "")
			_key(KEY_SPACE)
		26:
			_check("Space starts the wave", b.state == "wave")
			var s: Dictionary = main.profile.stats
			_check("the records count what was done", s.games == 1 and s.built.mortar == 1 and s.honey.green == 4 and s.honey.purple == 1 and s.specials == 1)
			_key(KEY_H)
			goal = Vector2(b.spawn_timer, 0)
		27:
			_check("help pauses the wave", is_equal_approx(b.spawn_timer, goal.x))
			_check("a game with no wave behind it isn't saved", main.saved.is_empty())
			_key(KEY_ESCAPE)
			b.spawn_queue.clear()
			b.enemies.clear()
		28, 29:
			pass
		30:
			_check("wave ends", b.state == "build")
			_check("the game is saved after the wave", main.saved.battle.wave == 1 and FileAccess.file_exists(main.save_path))
			while b.hives[tree].level < b.max_level():
				b.upgrade(tree)
			b.wax = 1000
			main.ui_dirty = true  # the panels follow the wax ten times a second
		31:
			_click_control(main.hud.brush_buttons["green"])
			_click(_cell(18))
			_check("the outer ring can be clicked", b.hives[tree].cells.size() == 19 and b.hives[tree].cells[18] == "green")
			main.hud._toggle_page("mastery")
			main.hud.refresh()
		32:
			_click_control(main.hud.master_buttons[1])
			_check("a click picks a mastery", b.hives[tree].mastery == 1)
			_check("no ability without its hive", not main.hud.ability_buttons.caltrops.visible)
			var spare: int = range(b.trees.size()).filter(func(t): return b.can_build(t, "burst"))[0]
			b.build_hive(spare, "burst")
			main._select_tree(spare) if main.has_method("_select_tree") else main.set("selected_tree", spare)
			main._on_upgrade()
			main._on_upgrade()
			_check("a level 2 Burst gives caltrops, and says so", "Caltrops" in main.message)
			_key(KEY_Q)
			_check("Q picks caltrops", main.casting == "caltrops")
			_click(main.to_screen(Vector2(5, 3)))
			_check("a click drops them", b.traps.size() == 1 and main.casting == "")
			b.start_wave()
			b.lives = 1
			b.spawn_queue.clear()
			b._spawn({"type": "wasp", "traits": []}, b.path.length - 0.01)
		33, 34, 35:
			pass
		36:
			_check("stage is lost", b.state == "lost")
			_check("a summary shows what got through", main.hud.summary_panel.visible and "1 Wasp" in main.hud.lbl_summary.text)
			_check("a lost game isn't kept", main.saved.is_empty() and not FileAccess.file_exists(main.save_path))
			_key(KEY_R)
		37:
			_check("and goes away in a new game", not main.hud.summary_panel.visible)
			_check("R restarts", b != main.battle or main.battle.wave == 0)
			b.wax = 1000
			main.ui_dirty = true
		38:
			_click_control(main.hud.btn_colony)
			main.hud.refresh()
		39:
			_check("the Colony button shows its upgrades", main.hud.mode() == "colony")
			_click_control(main.hud.colony_buttons["brood"])
			_click_control(main.hud.btn_buy)
			_check("a colony upgrade is bought", b.colony.brood == 1 and b.wax < 1000)
			_key(KEY_F)
			_check("the Captain says what it needs", not main.sending and "3 different types" in main.message)
			b.captain["summoned"] = true
			_click(main.to_screen(Vector2(6, 5)), MOUSE_BUTTON_RIGHT)
			_check("right-click sends the Captain", b.captain.goal.distance_to(Vector2(6, 5)) < 0.05 and b.captain.pos.distance_to(Vector2(6, 5)) > 1.0)
			_key(KEY_F)
			_click(main.to_screen(Vector2(7, 5)))
			b.state = "wave"
			b._spawn({"type": "shellback", "traits": ["armored"]}, 8.0)
			b.enemies[-1].root_t = 99.0
			_click(main.to_screen(b.enemies[-1].pos))
			_check("a click inspects an insect", main.selected_enemy == b.enemies[-1].id and "shield 40 of 40" in main._describe_enemy(main._inspected()))
			b.enemies.clear()
			_check("until it's gone", main._inspected().is_empty())
			b.state = "build"
			_check("finished tips are kept", main.profile.tips.has("build") and main.profile.tips.has("captain"))
			main.tip_clock = 0.0
			main._on_no_tips()
			_check("so does F and a click", b.captain.goal.distance_to(Vector2(7, 5)) < 0.05 and not main.sending)
			main.start.open("maps")
		40:
			_click_control(main.start.map_buttons["orchard"])
			_click_control(main.start.btn_play)
			_check("Play closes the choice of map", not main.hud.is_paused())
		41:
			_check("the map button changes map", main.battle.path.length > 50.0 and main.battle.colony.brood == 0)
			_check("the best wave is remembered", main.records.get("meadow") == 1 and not main.records.has("orchard"))
			b = main.battle
			b.wave = b.stage_waves() - 1
			b.start_wave()
			b.spawn_queue.clear()
			main._load_records()
			_check("and saved", int(main.records.get("meadow", 0)) == 1)
			b.wax = 5000
			var nursery: int = range(b.trees.size()).filter(func(t): return b.can_build(t, "nurse"))[0]
			b.build_hive(nursery, "nurse")
			b.upgrade(nursery)
			b.upgrade(nursery)
			_key(KEY_R)
			_check("R picks Guard Bees during a game", main.casting == "guards" and main.battle == b)
			_click(main.to_screen(b.path.position_at(8.0)))
			_check("a click posts guards", b.guards.size() == 1)
		42, 43:
			pass
		44:
			_check("a win shows a summary too", main.hud.summary_panel.visible)
			_check("holding the last wave wins", b.state == "won" and int(main.records.get("orchard", 0)) == 20)
			_check("reaching a goal is announced", main.hud.lbl_goal.visible and main.profile.done.has("win") and "★ Safe and sound" in main.hud.lbl_summary.text)
			main.profile = {}
			main._load_profile()
			_check("and kept", main.profile.done.has("win"))
			_check("so are the totals", int(main.profile.stats.won) == 1 and int(main.profile.stats.games) == 1)
			_click_control(main.hud.btn_start)
		45:
			_check("Keep going carries on", b.state == "build" and b.endless)
			_check("a gift is offered", main.hud.gift_panel.visible and b.offer.size() == 3)
			_key(KEY_SPACE)
			_check("the wave waits for the pick", b.state == "build")
			_click_control(main.hud.gift_buttons[1])
		46:
			_check("a click takes the gift", b.gifts.size() == 1 and not main.hud.gift_panel.visible)
			_click_control(main.hud.btn_start)
			_check("wave 21 starts", b.state == "wave" and b.wave == 21)
			# Closing and opening the game in the middle of a wave
			main.saved = {}
			main._load_save()
			main._new_battle()
		47:
			_check("the won game was saved", main.saved.battle.wave == 20)
			main.start.open("home")
		48:
			_click_control(main.start.btn_continue)
		49:
			_check("Continue brings it back", main.map_id == "orchard" and b.wave == 20 and b.endless and b.gifts.size() == 1)
			_check("and closes the menu", not main.hud.is_paused())
			b.start_wave()
			b.spawn_queue.clear()
			b.state = "lost"
		50:
			_check("a lost game offers a new one", main.hud.btn_start.text == "New game")
			main.start.open("maps")
		51:
			_click_control(main.start.difficulty_buttons["hard"])
			_check("the difficulty button starts a hard game", main.battle.lives == int(main.data.difficulty.hard.lives) and main.battle.wave == 0)
			main._on_sound()
			_check("the sound button turns it down", main.sound.level == 1)
			_key(KEY_M)
			_check("and M off", main.sound.level == 2)
			main.start.opt_challenge.item_selected.emit(1)
			var twist: String = main.data.challenges.keys()[0]
			_check("picking a challenge starts it", main.challenge == twist and main.battle.cfg.rules.max_hives == 4)
			main._on_play()
			_check("Play starts it", not main.hud.is_paused())
			main.battle.wax = 10000
			for t in 5:
				main.selected_tree = t
				_key(KEY_B)
			_check("B at the hive limit says why", main.battle.hives.size() == 4 and "challenge" in main.message)
			_key(KEY_G)
			_check("G opens the field guide", main.help != null and main.overlay == "guide")
			_key(KEY_G)
			_check("and closes it", main.help == null)
			_check("tips can be turned off", not main.hud.tip_panel.visible)
			_key(KEY_N)
			main.battle.wave = 2
			main._auto_start(1.0)
			_check("auto waits a few seconds", main.auto_next and main.battle.state == "build")
			main.planting = true
			main._auto_start(99.0)
			_check("and for the player", main.battle.state == "build")
			main.planting = false
			main._auto_start(3.5)
			_check("then starts the wave", main.battle.state == "wave" and main.battle.wave == 3)
			main.battle.state = "build"
			_key(KEY_P)
			main._auto_start(99.0)
			_check("pausing holds the next wave back", main.paused and main.battle.state == "build")
			_key(KEY_P)
			main.battle.state = "wave"
			_key(KEY_N)
			_check("N turns it off again", not main.auto_next)
			_check("it has its own record", main._record_key("meadow") == "meadow_hard+" + twist)
			main.sound.queue_free()
			main._load_sound()
			_check("the sound setting is kept", main.sound.level == 2)
			# Make a map, play it and go back to the editor
			main._show_editor()
			_check("the editor opens", main.overlay == "editor" and main.help.cells.size() == 28 * 16)
			_key(KEY_SPACE)
			_check("keys don't close it", main.help != null)
			main.help.open_file("res://data/map_thicket.json")
		52:
			_click_control(main.help._ui["Playtest"])
			_check("Playtest plays the map", main.help == null and main.map_id == "custom" and main.battle.nest_routes.size() == 2 and main.battle.wave == 0)
			_check("its records go by the map's contents", main._record_key("custom").begins_with("custom:" + main.Share.map_hash(main.custom_map)))
			main._show_editor()
			_check("the editor comes back with it", main.help != null and main.help.map_name == "Thicket")
		53:
			_click_control(main.help._ui["Close"])
			_check("and closes", main.help == null and not main.editor_map.is_empty())
			main._on_map("meadow")
			_check("a map button leaves it", main.map_id == "meadow" and main.custom_map.is_empty())
			_check_log()
			print("UI OK" if failures == 0 else "UI FAIL: %d" % failures)
			quit(0 if failures == 0 else 1)
			return true
	return false


func _check_log() -> void:
	var lines := FileAccess.get_file_as_string(main.playtest_log.path).strip_edges().split("\n")
	var seen := {}
	for l in lines:
		var d: Variant = JSON.parse_string(l)
		_check("log line is JSON: " + l, d is Dictionary)
		if d is Dictionary:
			if not seen.has(d.event):
				seen[d.event] = []
			seen[d.event].append(d)
	var want := {"session_start": 1, "game_start": 10, "gift": 1, "captain": 2, "colony": 1, "help_open": 3, "help_close": 3, "guide_open": 1, "guide_close": 1, "build": 5, "aim": 1,
		"paint": 7, "infuse": 1, "upgrade": 3, "mastery": 1, "ability": 2, "inspect": 1, "tips_off": 1, "auto": 2, "wave_start": 3, "wave_end": 4, "game_end": 3, "endless": 1,
		"editor_open": 2, "editor_close": 2, "playtest": 1}
	for k in want:
		var n: int = seen.get(k, []).size()
		_check("log has %d %s, got %d" % [want[k], k, n], n == want[k])
	if failures == 0:
		_check("log records the combo", seen.paint[4].combos == ["green+purple"])
		_check("log records what a cell was", seen.paint[5].was == "purple" and seen.paint[5].color == "")
		_check("log records the leak", seen.wave_end[1].leaks == {"wasp": 1.0})
	if failures == 0:
		main.playtest_log._file.close()
		DirAccess.remove_absolute(main.playtest_log.path)
		DirAccess.remove_absolute(main.record_path)
		DirAccess.remove_absolute(main.settings_path)
		DirAccess.remove_absolute(main.profile_path)
	else:
		print("log kept: ", main.playtest_log.path)
