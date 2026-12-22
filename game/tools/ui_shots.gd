## Saves a picture of every state of the battle screen. Needs a window (not --headless).
##   godot --path game --script res://tools/ui_shots.gd -- --out=C:/folder [--phone] [--map=garden] [--size=1280x800]
extends SceneTree

const Bot = preload("res://scripts/core/bot.gd")
const STATES := ["home", "maps", "records", "settings", "start", "wave", "build", "hive", "infuse", "paint", "full", "info", "mastery", "act", "colony", "news", "threats", "menu", "gift", "low", "help", "guide", "goals", "recipes", "shot"]

var main: Node
var out := "."
var phone := false
var size := Vector2i(1280, 720)
var map := "meadow"
var frame := 0
var at := -1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--map="):
			map = a.substr(6)
		elif a == "--phone":
			phone = true
			size = Vector2i(1688, 780)
		elif a.begins_with("--size="):
			size = Vector2i(int(a.substr(7).get_slice("x", 0)), int(a.get_slice("x", 1)))
	root.size = size
	main = load("res://scenes/main.tscn").instantiate()
	main.tool_run = true
	main.map_id = map
	root.add_child(main)


func _hive(want: Callable) -> int:
	for i in main.battle.hives:
		if want.call(main.battle.hives[i]):
			return i
	return main.battle.hives.keys()[0]


func _set_up(state: String) -> void:
	var b = main.battle
	var hud = main.hud
	main._cancel_act()
	main._deselect()
	hud.close_popups()
	main.start.close()
	main._close_help()
	main.paused = true
	match state:
		"home", "maps", "settings":
			main.saved = {"map": "garden", "battle": {"wave": 12}} if state == "home" else {}
			main.records = {"meadow": 24, "orchard": 18, "garden": 21, "meadow_hard": 12}
			main.start.open(state)
		"records":
			main.profile.kills = {"wasp": 8312, "beetle": 2204, "moth": 1630}
			main.profile.stats.merge({"games": 31, "won": 6, "waves": 402, "champions": 38, "gods": 9, "specials": 88, "planted": 14, "built": {"sting": 211},
				"honey": {"red": 912}, "damage": {"sting": 412000.0, "lance": 366000.0, "burst": 210500.0, "mortar": 98000.0, "nurse": 4100.0, "captain": 61000.0, "abilities": 22000.0}}, true)
			main.start.open(state)
		"wave":
			while b.wave < 13:
				Bot.act(b, "split+auto+plant+nurse+ready")
				b.start_wave()
				var limit := 12000 if b.wave < 13 else 260
				while b.state == "wave" and limit > 0:
					b.step(0.05)
					limit -= 1
				if not b.offer.is_empty():
					b.take_gift(b.offer[0])
			b.wax += 1000  # a Nurse for the ability button
			var spot: int = range(b.trees.size()).filter(func(t): return b.can_build(t, "nurse"))[0]
			b.build_hive(spot, "nurse")
			b.upgrade(spot)
			b.upgrade(spot)
			main.wave_size = 100
			b.events.clear()
			main._say("Wave 12 cleared  +60 wax")
		"build":
			for i in b.trees.size():
				if not b.hives.has(i) and b.is_tree_ready(i):
					main.selected_tree = i
			hud.pick = "nurse"
		"hive", "info":
			main.selected_tree = _hive(func(h): return h.cells.size() == 7)
			hud.card_page = "info" if state == "info" else "comb"
		"infuse":
			main.selected_tree = _hive(func(h): return h.cells.size() == 7)
			for k in b.hives[main.selected_tree].cells.size():
				b.hives[main.selected_tree].cells[k] = "red" if k in [0, 1, 2, 3] else "purple"
			b.hives[main.selected_tree].infusions.clear()
			b.essence.Fang = 900
			hud.brush = "Fang"
			hud.hover_cell = 1
		"paint":
			main.selected_tree = _hive(func(h): return h.cells.size() == 7)
			b.hives[main.selected_tree].pollen["red"] = 90.0
			hud.brush = "red"
			hud.hover_cell = 4
		"full":
			main.selected_tree = _hive(func(h): return h.cells.size() == 19)
			hud.brush = "Shell"
		"mastery":
			main.selected_tree = _hive(func(h): return h.cells.size() == 7)
			b.hives[main.selected_tree].level = 3
			b.hives[main.selected_tree].mastery = -1
			hud.card_page = "mastery"
		"act":
			main.casting = "smoke"
			main.plant_hover = Vector2(11, 6)
		"colony":
			hud.colony_open = true
		"threats":
			hud.threats_open = true
			b._spawn({"type": "carrier", "traits": []}, 9.0, 0)
			b._spawn({"type": "beetle", "traits": ["ironclad"]}, 7.5, 0)
			b._spawn({"type": "goliath", "traits": ["ironclad"]}, 12.0, 0)
			b._spawn({"type": "goliath", "traits": []}, 15.0, 0)
		"news":
			hud.news_open = true
		"menu":
			hud.open_menu()
		"gift":
			b.offer = b.gift_types.keys().slice(0, 3)
		"low":  # the tree nearest the bottom of the map
			b.offer = []
			var best := 0
			for i in b.trees.size():
				if b.trees[i].y > b.trees[best].y and b.is_tree_ready(i):
					best = i
			main.selected_tree = best
		"guide", "goals", "recipes":
			main.profile.done = {"win": true, "god": true}
			main._show_guide()
			if state == "goals":
				main.help.show_page(main.help.tabs.keys()[2])
			elif state == "recipes":
				main.profile.recipes = {"green+red": true, "amber+blue": true, "purple+red": true}
				main.help.queue_free()
				main.help = null
				main._show_guide()
				main.help.show_page(main.help.tabs.keys()[1])
		"shot":  # a cell just filled: honey pouring in and a test shot
			b.state = "build"
			main.selected_tree = _hive(func(h): return h.cells.size() == 7)
			hud.card_page = "comb"
			b.hives[main.selected_tree].infusions.clear()
			for color in ["amber", "purple", "red"]:
				b.hives[main.selected_tree].pollen[color] = 5000.0
			b.paint(main.selected_tree, 0, "")
			for k in [2, 3]:
				main._on_cell(k, "amber")
			main._on_cell(4, "purple")
			main._on_cell(0, "red")
		"help":
			main._show_help()
	main.ui_dirty = true


func _process(_d: float) -> bool:
	if at < 0 and get_root().size != size:
		root.size = size
		return false
	if frame == 0 and phone and not main.hud.compact:
		main.hud.compact = true
		main.hud.new_battle()
		main._fit_view()
	if frame % 12 == 0:
		at += 1
		if at == STATES.size():
			quit()
			return true
		_set_up(STATES[at])
	elif frame % 12 == 11:
		root.get_texture().get_image().save_png("%s/%s_%02d_%s.png" % [out, "phone" if phone else "steam", at, STATES[at]])
	frame += 1
	return false
