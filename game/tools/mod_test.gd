## Checks data mods and share codes, with sample mods written to a scratch folder.
##   godot --headless --path game --script res://tools/mod_test.gd   # must print MODS OK
extends SceneTree

const GameData = preload("res://scripts/core/game_data.gd")
const Mods = preload("res://scripts/core/mods.gd")
const Share = preload("res://scripts/core/share.gd")
const Battle = preload("res://scripts/core/battle.gd")
const MapEditor = preload("res://scripts/game/map_editor.gd")

const DIR := "user://mod_test_mods"

var failures := 0


func _check(name: String, ok: bool) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", name)


func _write(path: String, value: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(value if value is String else JSON.stringify(value, "  "))


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_clean(DIR)
	# A good mod: changes numbers, adds an insect to the waves, and brings a map
	var thicket: Dictionary = GameData.load_json("res://data/map_thicket.json")
	thicket.name = "Arena"
	_write(DIR + "/big_wasps/mod.json", {"name": "Big wasps", "version": "1.0", "game": _version(), "desc": "Wasps twice as tough",
		"set": {"balance.rules.max_hives": 6}, "mult": {"enemies.wasp.health": 2.0}})
	_write(DIR + "/big_wasps/enemies.json", {"hornetling": {"name": "Hornetling", "health": 30, "speed": 1.2, "cost": 2,
		"wax": 3, "lives": 1, "essence": "Fang", "color": "#d08020", "radius": 0.2}})
	_write(DIR + "/big_wasps/maps/arena.json", thicket)
	# A broken one: a value that isn't there, an insect that hatches nothing, a color with nothing
	_write(DIR + "/broken/mod.json", {"name": "Broken", "mult": {"enemies.wasp.wings": 2.0, "balance.start": 2.0}})
	_write(DIR + "/broken/enemies.json", {"egg": {"name": "Egg", "health": 5, "speed": 0.5, "cost": 1, "wax": 1, "lives": 1,
		"color": "#ffffff", "radius": 0.1, "hatches": {"type": "dragon", "count": 2}}})
	_write(DIR + "/broken/honey.json", {"white": {"name": "White", "color": "#ffffff", "effect": "none"}})
	_write(DIR + "/broken/sounds.json", {})
	_write(DIR + "/bad_json/mod.json", "{ not json")
	_write(DIR + "/not_a_mod/readme.txt", "no mod.json here")

	var mods := Mods.find(DIR)
	_check("finds the three mods, by folder", mods.map(func(m): return m.id) == ["bad_json", "big_wasps", "broken"])
	var big: Dictionary = mods[1]
	var broken: Dictionary = mods[2]
	_check("reads mod.json", big.name == "Big wasps" and big.version == "1.0" and big.desc != "")
	_check("finds its maps", big.maps.has("big_wasps/arena"))
	_check("a bad mod.json says so", mods[0].problems.size() == 1 and "JSON" in mods[0].problems[0])
	_check("a file mods can't change says so", broken.problems.any(func(p): return "sounds.json" in p))

	# Applying the good one
	_check("a good mod has no problems", Mods.check([big]).is_empty())
	var plain := GameData.load_all()
	var data := GameData.load_all("meadow", "normal", "", {}, [big])
	_check("set changes a value", int(data.balance.rules.max_hives) == 6 and int(plain.balance.rules.max_hives) != 6)
	_check("mult scales one", is_equal_approx(float(data.enemies.wasp.health), 2.0 * float(plain.enemies.wasp.health)))
	_check("files add entries", data.enemies.has("hornetling") and data.enemies.has("beetle"))
	_check("without changing the game for others", not GameData.load_all().enemies.has("hornetling"))
	var arena := GameData.load_all("big_wasps/arena", "normal", "", {}, [big])
	_check("a mod's map loads", arena.map.name == "Arena" and Battle.new(arena).nest_routes.size() == 2)
	_check("a challenge still applies on top", int(GameData.load_all("meadow", "normal", "small", {}, [big]).balance.rules.max_hives) == 4)

	# The broken one says what's wrong in words
	var problems := Mods.check([broken])
	_check("a missing value", problems.any(func(p): return "enemies.wasp.wings" in p and "doesn't exist" in p))
	_check("mult needs a number", problems.any(func(p): return "balance.start" in p and "number" in p))
	var fixed := broken.duplicate(true)
	fixed.mult = {}
	fixed.problems = []
	problems = Mods.check([fixed])
	_check("an insect that hatches nothing", problems.any(func(p): return "egg" in p and "dragon" in p))
	_check("a color without specials", problems.any(func(p): return "white" in p and "special" in p))
	_check("a color without a god", problems.any(func(p): return "white" in p and "God" in p))
	_check("a color without combos", problems.any(func(p): return "white" in p and "combo" in p))
	_check("versions", not Mods.other_version(big, _version()) and Mods.other_version({"game": "0.1"}, "9.9.0"))
	_check("the built-in data passes", Mods.check_data(GameData.load_all()).is_empty())

	# Share codes
	var code := Share.encode(thicket)
	_check("a code is one line", code.begins_with(Share.PREFIX) and not "\n" in code and code.length() < 1500)
	_check("and opens the same map", Share.map_hash(Share.decode(code)) == Share.map_hash(thicket))
	_check("spaces and line breaks are fine", Share.map_hash(Share.decode(code.substr(0, 40) + "\n  " + code.substr(40))) == Share.map_hash(thicket))
	_check("other text isn't a map", Share.decode("hello").is_empty() and Share.decode(Share.PREFIX + "10-abc").is_empty()
		and Share.decode(code.substr(0, code.length() - 8)).is_empty())
	var notes := thicket.duplicate(true)
	notes["_note"] = "changed only in a note"
	_check("notes don't change the hash", Share.map_hash(notes) == Share.map_hash(thicket))
	var moved := thicket.duplicate(true)
	moved.saplings["16,11"] = 7
	_check("anything else does", Share.map_hash(moved) != Share.map_hash(thicket))
	var e = MapEditor.new()
	root.add_child(e)
	e.setup(thicket)
	var shared: String = e.share_code()
	_check("the editor's code is on the clipboard", DisplayServer.clipboard_get() == shared or DisplayServer.get_name() == "headless")
	e.new_map()
	_check("and opens again in the editor", e.use_code(shared) and e.map_name == "Arena")
	e._ui.code.text = ""
	DisplayServer.clipboard_set("nope")
	_check("not from other text", not e.use_code("nope") and e.map_name == "Arena")
	e.queue_free()

	# In the game: the Colony panel's mods
	var main = load("res://scenes/main.tscn").instantiate()
	main.tool_run = true
	root.add_child(main)
	await process_frame
	_check("no mods in tool runs", main.mods_found.is_empty() and not main.hud.mod_row.visible)
	main.mods_dir = DIR
	main._load_mods()
	await process_frame
	_check("the panel lists them", main.hud.mod_row.get_child_count() == 4)
	_check("broken ones can't be turned on", main._mod_blocked("broken") and main._mod_blocked("bad_json") and not main._mod_blocked("big_wasps"))
	var key: String = main._record_key("meadow")
	main._on_mod(true, "big_wasps")
	await process_frame
	_check("turning one on starts a game with it", main.battle.cfg.rules.max_hives == 6 and main.battle.wave == 0)
	_check("its records are kept apart", main._record_key("meadow") == key + "+mods:big_wasps@1.0")
	_check("its map gets a button", main.hud.mod_map_buttons.has("big_wasps/arena"))
	main._on_map("big_wasps/arena")
	_check("and plays", main.map_id == "big_wasps/arena" and main.battle.nest_routes.size() == 2)
	main.battle.wave = 3
	main.tool_run = false
	main.save_path = "user://mod_test_save.dat"
	main._save_game()
	main.tool_run = true
	_check("a save remembers the mods", main.saved.mods == ["big_wasps"] and main.saved.map == "big_wasps/arena")
	main._on_mod(false, "big_wasps")
	_check("turning it off goes back to the Meadow", main.map_id == "meadow" and main.battle.cfg.rules.max_hives != 6)
	main.saved = {}
	main._load_save()
	_check("the save loads while the mod is there", not main.saved.is_empty())
	main.mods_found = main.mods_found.filter(func(m): return m.id != "big_wasps")
	main.saved = {}
	main._load_save()
	_check("but not once it's gone", main.saved.is_empty())
	DirAccess.remove_absolute(main.save_path)
	# An editor map's records go by its contents
	main.custom_map = thicket
	var a: String = main._record_key("custom")
	main.custom_map = moved
	_check("editor maps keep records by contents", a.begins_with("custom:") and a != main._record_key("custom"))
	main.custom_map = {}
	main.queue_free()

	_clean(DIR)
	print("MODS OK" if failures == 0 else "MODS FAILED: %d" % failures)
	quit(1 if failures else 0)


func _version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "?"))


func _clean(dir: String) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for sub in d.get_directories():
		_clean(dir.path_join(sub))
	for f in d.get_files():
		d.remove(f)
	DirAccess.remove_absolute(dir)
