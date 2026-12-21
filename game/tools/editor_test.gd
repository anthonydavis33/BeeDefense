## Checks the map editor and the map check without a window.
##   godot --headless --path game --script res://tools/editor_test.gd   # must print EDITOR OK
extends SceneTree

const MapEditor = preload("res://scripts/game/map_editor.gd")
const MapCheck = preload("res://scripts/core/map_check.gd")
const HexMap = preload("res://scripts/core/hex_map.gd")
const GameData = preload("res://scripts/core/game_data.gd")
const Battle = preload("res://scripts/core/battle.gd")

var failures := 0


func _check(name: String, ok: bool) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", name)


func _initialize() -> void:
	_run.call_deferred()


func _editor(m: Dictionary = {}):
	var e = MapEditor.new()
	e.save_dir = "user://editor_test_maps"
	root.add_child(e)
	e.setup(m)
	return e


## What the game makes of a map: enough to tell two files apart.
func _game_view(m: Dictionary) -> Dictionary:
	var c := HexMap.compile(JSON.parse_string(JSON.stringify(m)))  # numbers as a saved file has them
	return {"trails": c.trails, "trees": c.trees, "saplings": c.saplings, "flowers": c.flowers, "water": c.water,
		"events": c.events, "under": c.under, "toggles": c.get("toggles", []), "routes": c.get("routes", []),
		"boss": c.get("boss_nest", -1)}


func _run() -> void:
	# Built-in hex maps come out of the editor the same as they went in
	for f in ["map.json", "map_thicket.json"]:
		var m: Dictionary = GameData.load_json(GameData.DATA_DIR + f)
		var e = _editor(m)
		_check(f + " passes the check", e.problems.is_empty())
		_check(f + " comes out the same", _game_view(e.to_map()) == _game_view(m))
		e.queue_free()

	# The starter map works
	var e = _editor()
	_check("a new map has no errors", not e.problems.any(func(p): return p.level == "error"))
	_check("but needs trees and flowers", e.problems.size() >= 2)
	_check("its trail is worked out", e.compiled.trails.size() == 1)

	# Painting
	e.brush = "T"
	e.click(Vector2i(5, 6))
	_check("paint a tree", e.cells[Vector2i(5, 6)] == "T")
	e.mirror = true
	e.click(Vector2i(4, 4))
	_check("mirror paints the other half", e.cells[e.mirrored(Vector2i(4, 4))] == "T" and e.mirrored(Vector2i(4, 4)) == Vector2i(23, 4))
	_check("odd rows mirror too", e.mirrored(Vector2i(4, 5)) == Vector2i(22, 5))
	e.mirror = false
	e.brush = "~"
	e.tool = "fill"
	e.click(Vector2i(0, 0))
	_check("fill stops at other tiles", e.cells[Vector2i(0, 0)] == "~" and e.cells[Vector2i(5, 6)] == "T" and e.cells[Vector2i(3, 8)] == "#")
	e.brush = "."
	e.click(Vector2i(0, 0))
	e.tool = "paint"
	e.brush = "Q"
	e.click(Vector2i(20, 8))
	_check("only one queen", e.cells[Vector2i(27, 8)] == "#" and e.cells[Vector2i(20, 8)] == "Q")
	e.brush = "#"
	e.click(Vector2i(20, 8))
	e.brush = "Q"
	e.click(Vector2i(27, 8))
	e.brush = "N"
	e.click(Vector2i(27, 8))
	_check("no queen is an error", e.problems.any(func(p): return p.level == "error"))
	e.brush = "Q"
	e.click(Vector2i(27, 8))

	# Saplings and nests take a wave
	e.brush = "s"
	e.click(Vector2i(10, 10))
	_check("a sapling gets a wave", e.to_map().saplings == {"10,10": 6})
	e.select(Vector2i(10, 10))
	e._set_in(e.saplings, "10,10", 9)
	_check("and it can change", e.to_map().saplings["10,10"] == 9)

	# A burrow: two holes on a bend
	var m: Dictionary = e.to_map()
	for k in 8:
		e.paint(Vector2i(8, 8 - k), "#")
	for c in range(9, 20):
		e.paint(Vector2i(c, 1), "#")
	for k in 7:
		e.paint(Vector2i(19, 1 + k), "#")
	for c in range(9, 19):
		e.paint(Vector2i(c, 8), ".")
	e.brush = "O"
	e.click(Vector2i(8, 5))
	e.click(Vector2i(19, 5))
	_check("two holes join up", e.burrows.size() == 1 and e._burrow_of("8,5") == "19,5")
	e.set_price("8,5", 150)
	e._changed()
	_check("a burrow trail", e.compiled.has("routes") and e.compiled.trails.size() == 2)
	_check("plugging has a price", e.price_of("8,5") == 150 and e.to_map().events.size() == 1)
	e.paint(Vector2i(19, 5), "#")
	e._changed()
	_check("painting over a hole unjoins it", e.burrows.is_empty() and e.to_map().events.is_empty())

	# Obstacles hide things, at a price
	e.brush = "x"
	e.click(Vector2i(12, 4))
	e._set_in(e.under, "12,4", "tree")
	e._set_price("12,4", 200)
	var out: Dictionary = e.to_map()
	_check("an obstacle hides a tree", out.under == {"12,4": "tree"} and out.events[0].do == [{"clear": "12,4"}])
	_check("named after the obstacle", out.events[0].name == "Bramble")

	# A change on a wave, shown in the preview
	e.select(Vector2i(14, 4))
	e._add_change("14,4", 5, "water", "Water rises")
	_check("a wave change is kept", e.wave_actions_at("14,4").size() == 1 and e.to_map().events[1].warn == "Water rises")
	_check("the preview shows it from that wave", e._shown(Vector2i(14, 4)) == "." and (func(): e.preview_wave = 5; return e._shown(Vector2i(14, 4))).call() == "~")
	var pair: Array = e.wave_actions_at("14,4")[0]
	e._remove_action(pair[0], pair[1])
	_check("and can be removed", e.wave_actions_at("14,4").is_empty())

	# A switch and its gates
	e.paint(Vector2i(8, 6), "G")
	e.paint(Vector2i(19, 6), "G")
	e.paint(Vector2i(12, 10), "S")
	e.select(Vector2i(12, 10))
	e._set_pick("gates0")
	e.click(Vector2i(8, 6))
	e._set_pick("gates1")
	e.click(Vector2i(19, 6))
	e.click(Vector2i(8, 6))
	_check("gates go in one position", e.switches["12,10"].gates == [[], ["19,6", "8,6"]])
	e._set_pick("gates0")
	e.click(Vector2i(8, 6))
	_check("picking again moves it", e.switches["12,10"].gates == [["8,6"], ["19,6"]])

	# Saving and opening
	e.map_name = "Test Map!"
	var path: String = e.save()
	_check("saves to user://", path.ends_with("test_map_.json") and FileAccess.file_exists(path))
	var saved: Dictionary = e.to_map()
	var f = _editor()
	_check("saved maps are listed", f.openable().any(func(i): return i[1] == path))
	_check("built-in hex maps are listed", f.openable().any(func(i): return i[1].ends_with("map_thicket.json")))
	f.open_file(path)
	_check("opens the same", _game_view(f.to_map()) == _game_view(saved) and f.map_name == saved.name and f.to_map().tiles == saved.tiles)
	f.queue_free()

	# The game plays an editor map
	var g = _editor(GameData.load_json(GameData.DATA_DIR + "map_thicket.json"))
	var data := GameData.load_all("meadow", "normal", "", g.to_map())
	var b = Battle.new(data)
	_check("a battle on an editor map", b.nest_routes.size() == 2 and b.trees.size() > 6)
	# The report runs on a thread and comes back
	_check("the report starts", g.start_report(2))
	var t := Time.get_ticks_msec()
	while g.report_state == "running" and Time.get_ticks_msec() - t < 60000:
		await process_frame
	_check("the report finishes", g.report_state == "done" and g.report.size() == 4)
	_check("every bot holds two waves", g.report.all(func(r): return r.lost_on == 0))
	g.start_report(30)
	g._changed()
	g.stop_report()
	_check("closing stops it", g._thread == null)
	g.queue_free()

	# The check catches the usual mistakes
	var bad: Dictionary = GameData.load_json(GameData.DATA_DIR + "map_thicket.json")
	bad.tiles[3] = bad.tiles[3].replace("O", "#")
	_check("a burrow with one hole is an error", MapCheck.check(bad).any(func(p): return p.level == "error" and "burrow" in p.text))
	e.queue_free()
	DirAccess.remove_absolute(path)
	print("EDITOR OK" if failures == 0 else "EDITOR FAILED: %d" % failures)
	quit(1 if failures else 0)
