## The map editor overlay: paint hex tiles, set what each special hex does, check the map, play
## it, and run the simulator bots on it in the background. It edits a map file's contents (the
## format in scripts/core/hex_map.gd) and saves them to user://maps.
extends ColorRect

signal closed
signal playtest(map: Dictionary)

const HexMap = preload("res://scripts/core/hex_map.gd")
const MapCheck = preload("res://scripts/core/map_check.gd")
const GameData = preload("res://scripts/core/game_data.gd")
const Share = preload("res://scripts/core/share.gd")

const ORIGIN := Vector2(30, 70)
const PX := 40.0  ## pixels per map unit, as in the game
const PANEL_X := 1180.0
const TILES := [
	[".", "Grass"], ["#", "Path"], ["N", "Nest"], ["Q", "Queen"], ["T", "Tree"], ["s", "Sapling"],
	["~", "Water"], ["r", "Red flower"], ["p", "Purple flower"], ["g", "Green flower"], ["b", "Blue flower"],
	["a", "Amber flower"], ["x", "Bramble"], ["o", "Rock"], ["l", "Log"], ["G", "Gate"], ["S", "Switch"],
	["O", "Burrow"], ["+", "Crossing"], ["=", "Tunnel"],
]
const OBSTACLE_CHARS := ["x", "o", "l"]
const COL_BG := Color("#2b2b2b")
const COL_GRASS := Color("#5b8f45")
const COL_PATH := Color("#c9a86a")
const COL_WATER := Color("#4a86b8")
const COL_TREE := Color("#2f5a2a")
const COL_SAPLING := Color("#8fcf6a")
const COL_PICK := Color(1, 1, 0.5)
const TRAIL_COLORS := [Color(1, 0.9, 0.3, 0.8), Color(1, 0.5, 0.8, 0.8), Color(0.5, 0.9, 1, 0.8), Color(1, 0.6, 0.3, 0.8)]

var save_dir := "user://maps"  ## tools point this somewhere else
var cols := 28
var rows := 16
var cells: Dictionary = {}  ## Vector2i -> legend character
var saplings: Dictionary = {}  ## "col,row" -> wave
var nests: Dictionary = {}  ## "col,row" -> wave it opens on
var switches: Dictionary = {}  ## "col,row" -> {gates: [[keys], [keys]], start}
var burrows: Dictionary = {}  ## entry "col,row" -> {to, plugged}
var under: Dictionary = {}  ## obstacle "col,row" -> tile it hides
var events: Array = []  ## as in the map file
var boss_nest := ""
var extra: Dictionary = {}  ## keys the editor doesn't change (budget_mult, waves, notes...)
var map_name := "My map"
var author := ""

var brush := "#"
var tool := "paint"  ## paint, fill or select
var mirror := false
var preview_wave := 0
var selected := Vector2i(-1, -1)
var picking := ""  ## "gates0", "gates1" or "burrow", while choosing hexes for the selected one
var hover := Vector2i(-1, -1)
var dragging := false
var problems: Array = []
var compiled: Dictionary = {}  ## the map as the game sees it, when it has no errors
var report: Array = []  ## [{strategy, target, lost_on, first_leak}] as they finish
var report_state := ""  ## "", "running", "done", "stale" (the map changed since it ran)

var _letters := {}  ## legend character -> tile name
var _ui: Dictionary = {}
var _inspector: VBoxContainer
var _thread: Thread
var _mutex := Mutex.new()
var _stop := {"stop": false}
var _results: Array = []
var _jobs := 0
var _changed_while_running := false


func setup(m: Dictionary = {}) -> void:
	color = COL_BG
	position = Vector2.ZERO
	size = Vector2(1600, 800)
	mouse_filter = Control.MOUSE_FILTER_STOP
	for t in TILES:
		_letters[t[0]] = HexMap.LEGEND[t[0]]
	_build_ui()
	if m.is_empty():
		new_map()
	else:
		load_map(m)


# --- The map as data ------------------------------------------------------------

## A starter map: a nest on the left, the queen on the right and a straight path between.
func new_map() -> void:
	var m := {"name": "My map", "unit_px": 40, "tiles": []}
	for r in 16:
		var row: Array = []
		for c in 28:
			row.append("#" if r == 8 else ".")
		if r == 8:
			row[0] = "N"
			row[27] = "Q"
		m.tiles.append((" " if r & 1 else "") + " ".join(row))
	load_map(m)


func load_map(m: Dictionary) -> void:
	extra = m.duplicate(true)
	for k in ["name", "author", "tiles", "saplings", "nests", "switches", "burrows", "under", "events", "boss_nest"]:
		extra.erase(k)
	if not extra.has("unit_px"):
		extra["unit_px"] = 40
	map_name = str(m.get("name", "My map"))
	author = str(m.get("author", ""))
	cells = {}
	rows = m.tiles.size()
	cols = 0
	for r in rows:
		var line: String = m.tiles[r]
		var c := 0
		while 2 * c + (r & 1) < line.length():
			var ch := line[2 * c + (r & 1)]
			cells[Vector2i(c, r)] = ch if _letters.has(ch) else "."
			c += 1
		cols = maxi(cols, c)
	saplings = m.get("saplings", {}).duplicate(true)
	nests = m.get("nests", {}).duplicate(true)
	switches = m.get("switches", {}).duplicate(true)
	burrows = m.get("burrows", {}).duplicate(true)
	under = m.get("under", {}).duplicate(true)
	events = m.get("events", []).duplicate(true)
	# JSON reads every number as a float: keep waves, prices and positions whole
	for ev in events:
		var when: Dictionary = ev.get("when", {})
		if when.has("wave"):
			when["wave"] = int(when.wave)
		for k in when.get("pay", {}):
			when.pay[k] = int(when.pay[k])
		for a in ev.get("do", []):
			if a.has("set_switch"):
				a["to"] = int(a.get("to", 0))
	for s in switches.values():
		s["start"] = int(s.get("start", 0))
	boss_nest = str(m.get("boss_nest", ""))
	selected = Vector2i(-1, -1)
	picking = ""
	if _ui.has("name"):
		_ui.name.text = map_name
		_ui.author.text = author
	_changed()


## The map file's contents.
func to_map() -> Dictionary:
	var m := extra.duplicate(true)
	m["name"] = map_name
	if author != "":
		m["author"] = author
	var tiles: Array = []
	for r in rows:
		var row: Array = []
		for c in cols:
			row.append(cells.get(Vector2i(c, r), "."))
		tiles.append((" " if r & 1 else "") + " ".join(row))
	m["tiles"] = tiles
	var out_saplings := {}
	var out_nests := {}
	var out_switches := {}
	var out_burrows := {}
	var out_under := {}
	for cell in _sorted_cells():
		var key := HexMap.key_of(cell)
		match cells[cell]:
			"s":
				out_saplings[key] = int(saplings.get(key, 6))
			"N":
				if int(nests.get(key, 0)) > 0:
					out_nests[key] = int(nests[key])
			"S":
				var s: Dictionary = switches.get(key, {"gates": [[], []], "start": 0})
				out_switches[key] = {"gates": s.gates.map(func(l): return l.filter(func(g): return _char_at(g) == "G")),
					"start": int(s.get("start", 0))}
			"O":
				if burrows.has(key) and _char_at(str(burrows[key].to)) == "O":
					out_burrows[key] = {"to": str(burrows[key].to)}
					if burrows[key].get("plugged", false):
						out_burrows[key]["plugged"] = true
			"x", "o", "l":
				if under.has(key) and under[key] != "grass":
					out_under[key] = under[key]
	m["saplings"] = out_saplings
	for pair in [["nests", out_nests], ["switches", out_switches], ["burrows", out_burrows], ["under", out_under]]:
		if not pair[1].is_empty():
			m[pair[0]] = pair[1]
	m["events"] = events.duplicate(true)
	if boss_nest != "" and _char_at(boss_nest) == "N":
		m["boss_nest"] = boss_nest
	return m


func _sorted_cells() -> Array:
	var out := cells.keys()
	out.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	return out


func _char_at(key: String) -> String:
	return cells.get(HexMap.cell_of(key), "")


## Puts `ch` on a hex, dropping what the old tile had set and setting up what the new one needs.
func paint(cell: Vector2i, ch: String) -> void:
	if not cells.has(cell) or cells[cell] == ch:
		return
	var key := HexMap.key_of(cell)
	_forget(key, ch)
	if ch == "Q":
		for other in cells:
			if cells[other] == "Q":
				cells[other] = "#"
	cells[cell] = ch
	match ch:
		"s":
			saplings[key] = int(saplings.get(key, 6))
		"S":
			switches[key] = {"gates": [[], []], "start": 0}
		"O":
			# Link to a hole that has no partner yet
			for other in _sorted_cells():
				var ok := HexMap.key_of(other)
				if other != cell and cells[other] == "O" and _burrow_of(ok) == "":
					burrows[ok] = {"to": key}
					break


func _forget(key: String, new_ch: String) -> void:
	saplings.erase(key)
	nests.erase(key)
	under.erase(key)
	if boss_nest == key:
		boss_nest = ""
	switches.erase(key)
	for s in switches.values():
		for l in s.gates:
			l.erase(key)
	var gone: Array = [key]
	for from in burrows.keys():
		if from == key or burrows[from].to == key:
			burrows.erase(from)
			gone.append(from)  # its plug price goes with it
	events = events.filter(func(ev): return not (ev.get("when", {}).has("pay") and ev.get("at", "") in gone))
	if HexMap.LEGEND[new_ch] in HexMap.WALKABLE or new_ch in ["T", "S", "s"]:
		# Hexes like these can't change during a game: drop wave actions on this one
		for ev in events:
			ev["do"] = ev.get("do", []).filter(func(a): return not _acts_on(a, key))
		events = events.filter(func(ev): return not ev.get("do", []).is_empty())


static func _acts_on(action: Dictionary, key: String) -> bool:
	for kind in ["clear", "set_tile", "plug", "unplug", "set_switch"]:
		if str(action.get(kind, "")) == key:
			return true
	return false


## The other end of the burrow at `key`, or "".
func _burrow_of(key: String) -> String:
	if burrows.has(key):
		return str(burrows[key].to)
	for from in burrows:
		if burrows[from].to == key:
			return from
	return ""


func fill(cell: Vector2i, ch: String) -> void:
	var was: String = cells.get(cell, "")
	if was == "" or was == ch:
		return
	var todo: Array = [cell]
	var seen := {cell: true}
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		paint(c, ch)
		for n in HexMap.neighbors(c):
			if not seen.has(n) and cells.get(n, "") == was:
				seen[n] = true
				todo.append(n)


## The hex on the other side of the map's middle, left to right.
func mirrored(cell: Vector2i) -> Vector2i:
	return Vector2i(cols - 1 - cell.x - (cell.y & 1), cell.y)


func _paid_event(key: String) -> int:
	for k in events.size():
		if events[k].get("when", {}).has("pay") and events[k].get("at", "") == key:
			return k
	return -1


## Sets what clearing an obstacle or plugging a burrow costs; 0 means it can't be paid for.
func set_price(key: String, wax: int) -> void:
	var k := _paid_event(key)
	if wax <= 0:
		if k >= 0:
			events.remove_at(k)
		return
	if k >= 0:
		events[k].when.pay = {"wax": wax}
		return
	var plug := _char_at(key) == "O"
	var name: String = "Plug the burrow" if plug else str(_letters[_char_at(key)]).capitalize()
	events.append({"id": _new_id(("plug_" if plug else "clear_") + key), "name": name, "at": key,
		"when": {"pay": {"wax": wax}}, "do": [{"plug" if plug else "clear": key}]})


func price_of(key: String) -> int:
	var k := _paid_event(key)
	return int(events[k].when.pay.get("wax", 0)) if k >= 0 else 0


## A wave event that turns the hex at `key` into `tile`.
func add_wave_change(key: String, wave: int, tile: String, warn: String = "") -> void:
	var ev := {"id": _new_id("wave%d_%s" % [wave, key]), "when": {"wave": wave}, "do": [{"set_tile": key, "to": tile}]}
	if warn != "":
		ev["warn"] = warn
	events.append(ev)


## [[event index, action index]] for wave events that act on the hex at `key`.
func wave_actions_at(key: String) -> Array:
	var out: Array = []
	for k in events.size():
		if not events[k].get("when", {}).has("wave"):
			continue
		for a in events[k].get("do", []).size():
			if _acts_on(events[k].do[a], key):
				out.append([k, a])
	return out


func remove_action(k: int, a: int) -> void:
	events[k].do.remove_at(a)
	if events[k].do.is_empty():
		events.remove_at(k)


func _new_id(base: String) -> String:
	var ids := events.map(func(ev): return str(ev.get("id", "")))
	var id := base.replace(",", "_")
	var n := 2
	while id in ids:
		id = "%s_%d" % [base.replace(",", "_"), n]
		n += 1
	return id


## Runs the check and works out the trails again; call after every change.
func _changed() -> void:
	var m := to_map()
	problems = MapCheck.check(m)
	compiled = {}
	if not problems.any(func(p): return p.level == "error"):
		compiled = GameData.trails_of(HexMap.compile(m.duplicate(true)))
	if report_state == "done":
		report_state = "stale"
	elif report_state == "running":
		_changed_while_running = true
	_refresh()


# --- Saving -------------------------------------------------------------------

func file_name() -> String:
	var slug := ""
	for ch in map_name.to_lower():
		slug += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	return (slug if slug.strip_edges() != "" else "map") + ".json"


func save() -> String:
	DirAccess.make_dir_recursive_absolute(save_dir)
	var path := save_dir.path_join(file_name())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(to_map(), "  ", false))
	return path


## Maps to open: [[label, path]], built-in hex maps first (as copies) and then saved ones.
func openable() -> Array:
	var out: Array = []
	for id in GameData.MAPS:
		var m: Variant = GameData.load_json(GameData.DATA_DIR + GameData.MAPS[id])
		if m is Dictionary and m.has("tiles"):
			out.append(["%s (built in)" % str(id).capitalize(), GameData.DATA_DIR + GameData.MAPS[id]])
	var dir := DirAccess.open(save_dir)
	if dir != null:
		var files := Array(dir.get_files()).filter(func(f): return f.ends_with(".json"))
		files.sort()
		for f in files:
			out.append([f.get_basename(), save_dir.path_join(f)])
	return out


func open_file(path: String) -> bool:
	var m: Variant = GameData.load_json(path)
	if not (m is Dictionary and m.has("tiles")):
		return false
	load_map(m)
	return true


# --- Balance report -----------------------------------------------------------

## Runs the report's bots on the map one after another on a thread. False if the map has errors.
func start_report(waves: int = -1) -> bool:
	if not compiled.size() or problems.any(func(p): return p.level == "error"):
		return false
	stop_report()
	var m := to_map()
	var cfg: Dictionary = GameData.load_json(GameData.DATA_DIR + "balance.json").editor
	var jobs: Array = []
	for r in cfg.report:
		var data := GameData.load_all("meadow", "normal", "", m)
		data["seed"] = 1
		jobs.append({"data": data, "strategy": str(r.strategy), "target": str(r.target)})
	_results = []
	_jobs = jobs.size()
	_stop = {"stop": false}
	report = []
	report_state = "running"
	_changed_while_running = false
	_thread = Thread.new()
	_thread.start(_run_report.bind(jobs, int(cfg.report_waves) if waves < 0 else waves, _stop))
	_refresh()
	return true


func _run_report(jobs: Array, waves: int, stop: Dictionary) -> void:
	for j in jobs:
		if stop.stop:
			return
		var r := MapCheck.play(j.data, j.strategy, waves, stop)
		_mutex.lock()
		_results.append({"strategy": j.strategy, "target": j.target, "lost_on": r.lost_on, "first_leak": r.first_leak, "waves": waves})
		_mutex.unlock()


func stop_report() -> void:
	if _thread != null:
		_stop["stop"] = true
		_thread.wait_to_finish()
		_thread = null


func _process(_delta: float) -> void:
	if report_state != "running" or _thread == null:
		return
	_mutex.lock()
	var fresh := _results.size() != report.size()
	report = _results.duplicate()
	_mutex.unlock()
	if report.size() == _jobs and not _thread.is_alive():
		_thread.wait_to_finish()
		_thread = null
		report_state = "stale" if _changed_while_running else "done"
		fresh = true
	if fresh:
		_refresh()


func _exit_tree() -> void:
	stop_report()


# --- Screen ---------------------------------------------------------------------

func _build_ui() -> void:
	var title := Label.new()
	title.text = "Map editor"
	title.position = Vector2(ORIGIN.x, 18)
	title.add_theme_font_size_override("font_size", 22)
	add_child(title)
	_ui.hover = Label.new()
	_ui.hover.position = Vector2(ORIGIN.x + 200, 24)
	add_child(_ui.hover)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(PANEL_X, 12)
	scroll.size = Vector2(1600 - PANEL_X - 12, 776)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(scroll.size.x - 16, 0)
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)

	var buttons := HFlowContainer.new()
	box.add_child(buttons)
	for b in [["New", _on_new], ["Save", _on_save], ["Playtest", _on_playtest], ["Balance report", _on_report], ["Close", _on_close]]:
		var btn := _button(b[0], b[1])
		buttons.add_child(btn)
		_ui[b[0]] = btn
	var open_row := HBoxContainer.new()
	box.add_child(open_row)
	_ui.open = OptionButton.new()
	_ui.open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_row.add_child(_ui.open)
	open_row.add_child(_button("Open", _on_open))
	_fill_open_list()
	var code_row := HBoxContainer.new()
	box.add_child(code_row)
	_ui.code = LineEdit.new()
	_ui.code.placeholder_text = "Paste a share code here"
	_ui.code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_row.add_child(_ui.code)
	_ui.share = _button("Share code", _on_share)
	_ui.share.tooltip_text = "Put this map in one line of text, and copy it"
	code_row.add_child(_ui.share)
	_ui.paste = _button("Use code", _on_paste)
	_ui.paste.tooltip_text = "Open the map in the code (or on the clipboard)"
	code_row.add_child(_ui.paste)

	var name_row := HBoxContainer.new()
	box.add_child(name_row)
	name_row.add_child(_text("Name"))
	_ui.name = LineEdit.new()
	_ui.name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ui.name.text_changed.connect(func(t): map_name = t)
	name_row.add_child(_ui.name)
	name_row.add_child(_text("Author"))
	_ui.author = LineEdit.new()
	_ui.author.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ui.author.text_changed.connect(func(t): author = t)
	name_row.add_child(_ui.author)

	var tool_row := HBoxContainer.new()
	box.add_child(tool_row)
	var tools := ButtonGroup.new()
	for t in [["paint", "Paint"], ["fill", "Fill"], ["select", "Select"]]:
		var btn := _button(t[1], _set_tool.bind(t[0]))
		btn.toggle_mode = true
		btn.button_group = tools
		btn.button_pressed = t[0] == tool
		btn.tooltip_text = {"paint": "Click or drag to paint hexes", "fill": "Click to fill the joined hexes of one tile",
			"select": "Click a hex to set what it does (right-click works with any tool)"}[t[0]]
		tool_row.add_child(btn)
	var mirror_box := CheckBox.new()
	mirror_box.text = "Mirror"
	mirror_box.tooltip_text = "Paint the matching hex on the other half too"
	mirror_box.toggled.connect(func(on): mirror = on)
	tool_row.add_child(mirror_box)

	var palette := GridContainer.new()
	palette.columns = 4
	box.add_child(palette)
	var group := ButtonGroup.new()
	for t in TILES:
		var btn := _button(t[1], _set_brush.bind(t[0]))
		btn.toggle_mode = true
		btn.button_group = group
		btn.button_pressed = t[0] == brush
		btn.add_theme_font_size_override("font_size", 12)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		palette.add_child(btn)

	var wave_row := HBoxContainer.new()
	box.add_child(wave_row)
	wave_row.add_child(_text("Show the map at wave"))
	_ui.wave = SpinBox.new()
	_ui.wave.max_value = 60
	_ui.wave.value_changed.connect(_set_preview)
	wave_row.add_child(_ui.wave)

	_inspector = VBoxContainer.new()
	box.add_child(_inspector)
	_ui.problems = _text("")
	_ui.problems.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ui.problems.custom_minimum_size = Vector2(box.custom_minimum_size.x, 0)
	box.add_child(_ui.problems)
	_ui.report = _text("")
	_ui.report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ui.report.custom_minimum_size = Vector2(box.custom_minimum_size.x, 0)
	box.add_child(_ui.report)
	_ui.status = _text("")
	box.add_child(_ui.status)


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func _text(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 13)
	return l


func _fill_open_list() -> void:
	_ui.open.clear()
	_ui.open_paths = []
	for item in openable():
		_ui.open.add_item(item[0])
		_ui.open_paths.append(item[1])


func _refresh() -> void:
	if not _ui.has("problems"):
		return
	var errors := problems.filter(func(p): return p.level == "error")
	var lines: Array = []
	if problems.is_empty():
		lines.append("Check: no problems found.")
	else:
		lines.append("Check: %d to fix, %d to look at" % [errors.size(), problems.size() - errors.size()])
		for p in problems.slice(0, 12):
			lines.append(("  ✗ " if p.level == "error" else "  • ") + p.text)
	_ui.problems.text = "\n".join(lines)
	_ui.Playtest.disabled = not errors.is_empty()
	_ui["Balance report"].disabled = not errors.is_empty()
	_ui.report.text = _report_text()
	_build_inspector()
	queue_redraw()


func _report_text() -> String:
	if report_state == "":
		return "Balance report: plays the simulator's bots on this map (takes a minute)."
	var lines: Array = ["Balance report (wave lost on, against the Meadow's target):"]
	for r in report:
		var held: String = "held all %d" % int(r.waves) if int(r.lost_on) == 0 else "wave %d" % int(r.lost_on)
		lines.append("  %s: %s (target %s)" % [r.strategy, held, r.target])
	if report_state == "running":
		lines.append("  running %d of %d..." % [mini(report.size() + 1, _jobs), _jobs])
	elif report_state == "stale":
		lines.append("  The map changed since; run it again.")
	return "\n".join(lines)


## The controls for the selected hex.
func _build_inspector() -> void:
	for c in _inspector.get_children():
		c.queue_free()
	if not cells.has(selected):
		_inspector.add_child(_text("Right-click a hex (or use Select) to set what it does."))
		return
	var key := HexMap.key_of(selected)
	var ch: String = cells[selected]
	var head := _text("Hex %s: %s" % [key, str(_letters[ch]).capitalize()])
	head.add_theme_font_size_override("font_size", 15)
	_inspector.add_child(head)
	match ch:
		"N":
			_spin_row("Opens on wave", int(nests.get(key, 0)), 0, 60, func(v): _set_in(nests, key, int(v)))
			var boss := CheckBox.new()
			boss.text = "Bosses come from this nest"
			boss.button_pressed = boss_nest == key
			boss.toggled.connect(func(on): _set_boss(key if on else ""))
			_inspector.add_child(boss)
		"s":
			_spin_row("Can hold a hive from wave", int(saplings.get(key, 6)), 1, 60, func(v): _set_in(saplings, key, int(v)))
		"x", "o", "l":
			var hides := OptionButton.new()
			var opts: Array = ["grass", "tree", "water", "flower:red", "flower:purple", "flower:green", "flower:blue", "flower:amber"]
			for o in opts:
				hides.add_item("Hides: " + o.replace("flower:", "") + (" flower" if o.begins_with("flower:") else ""))
			hides.select(maxi(0, opts.find(under.get(key, "grass"))))
			hides.item_selected.connect(func(i): _set_in(under, key, opts[i]))
			_inspector.add_child(hides)
			_spin_row("Clearing costs (wax, 0: never)", price_of(key), 0, 5000, func(v): _set_price(key, int(v)), 10)
		"O":
			var other := _burrow_of(key)
			_inspector.add_child(_text("Joined to the hole at %s" % other if other != "" else "Not joined to another hole yet"))
			_inspector.add_child(_button("Pick the other hole", _set_pick.bind("burrow")))
			if other != "":
				var entry: String = key if burrows.has(key) else other
				var plugged := CheckBox.new()
				plugged.text = "Starts plugged"
				plugged.button_pressed = burrows[entry].get("plugged", false)
				plugged.toggled.connect(func(on): _set_in(burrows[entry], "plugged", on))
				_inspector.add_child(plugged)
				_spin_row("Plugging costs (wax, 0: never)", price_of(entry), 0, 5000, func(v): _set_price(entry, int(v)), 10)
		"S":
			var s: Dictionary = switches.get(key, {"gates": [[], []], "start": 0})
			switches[key] = s
			for k in 2:
				var row := HBoxContainer.new()
				row.add_child(_text("Open in position %d: %s" % [k + 1, ", ".join(s.gates[k]) if not s.gates[k].is_empty() else "no gates"]))
				row.add_child(_button("Pick gates", _set_pick.bind("gates%d" % k)))
				_inspector.add_child(row)
			_spin_row("Starts in position", int(s.get("start", 0)) + 1, 1, 2, func(v): _set_in(s, "start", int(v) - 1))
	if picking != "":
		var what := "the other hole" if picking == "burrow" else "gates (click again to take one out)"
		var row := HBoxContainer.new()
		row.add_child(_text("Click %s on the map" % what))
		row.add_child(_button("Done", _set_pick.bind("")))
		_inspector.add_child(row)
	# Changes on a wave, for hexes that may change
	if HexMap.LEGEND[ch] in HexMap.WALKABLE or ch in ["T", "s", "S"]:
		return
	for pair in wave_actions_at(key):
		var ev: Dictionary = events[pair[0]]
		var a: Dictionary = ev.do[pair[1]]
		var row := HBoxContainer.new()
		var what := "becomes %s" % str(a.get("to", "grass")).replace("flower:", "") if a.has("set_tile") else str(a.keys()[0]).replace("_", " ")
		row.add_child(_text("Wave %d: %s" % [int(ev.when.wave), what]))
		row.add_child(_button("Remove", _remove_action.bind(pair[0], pair[1])))
		_inspector.add_child(row)
	var add := HBoxContainer.new()
	add.add_child(_text("On wave"))
	var wave := SpinBox.new()
	wave.min_value = 1
	wave.max_value = 60
	wave.value = 10
	add.add_child(wave)
	var to := OptionButton.new()
	for t in HexMap.SETTABLE:
		to.add_item("becomes " + t.replace("flower:", "") + (" flower" if t.begins_with("flower:") else ""))
	add.add_child(to)
	_inspector.add_child(add)
	var warn := LineEdit.new()
	warn.placeholder_text = "Forecast text, e.g. \"The stream floods the meadow\""
	_inspector.add_child(warn)
	_inspector.add_child(_button("Add this change", func(): _add_change(key, int(wave.value), HexMap.SETTABLE[to.selected], warn.text)))


func _spin_row(label: String, value: int, lo: int, hi: int, cb: Callable, step: int = 1) -> void:
	var row := HBoxContainer.new()
	row.add_child(_text(label))
	var spin := SpinBox.new()
	spin.min_value = lo
	spin.max_value = hi
	spin.step = step
	spin.value = value
	spin.value_changed.connect(cb)
	row.add_child(spin)
	_inspector.add_child(row)


# Small setters for the controls: each changes one thing and then checks the map again
func _set_tool(t: String) -> void:
	tool = t
	picking = ""
	_refresh()


func _set_brush(ch: String) -> void:
	brush = ch
	if tool == "select":
		tool = "paint"
	_refresh()


func _set_preview(v: float) -> void:
	preview_wave = int(v)
	queue_redraw()


func _set_in(d: Dictionary, k: Variant, v: Variant) -> void:
	d[k] = v
	_changed()


func _set_boss(key: String) -> void:
	boss_nest = key
	_changed()


func _set_price(key: String, wax: int) -> void:
	set_price(key, wax)
	_changed()


func _set_pick(mode: String) -> void:
	picking = mode
	_refresh()


func _remove_action(k: int, a: int) -> void:
	remove_action(k, a)
	_changed()


func _add_change(key: String, wave: int, tile: String, warn: String) -> void:
	add_wave_change(key, wave, tile, warn)
	_changed()


# --- Input ----------------------------------------------------------------------

func cell_at_px(p: Vector2) -> Vector2i:
	var c := HexMap.cell_at((p - ORIGIN) / PX)
	return c if cells.has(c) else Vector2i(-1, -1)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover = cell_at_px(event.position)
		_ui.hover.text = "%s: %s" % [HexMap.key_of(hover), str(_letters[cells[hover]]).capitalize()] if cells.has(hover) else ""
		if dragging and tool == "paint" and cells.has(hover):
			_paint_at(hover)
			queue_redraw()
	elif event is InputEventMouseButton:
		var cell := cell_at_px(event.position)
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and dragging:
			dragging = false
			_changed()
		if not event.pressed or not cells.has(cell):
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			select(cell)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			click(cell)
			if tool == "paint":
				dragging = true


## A left click on a hex, as the current tool and pick mode say.
func click(cell: Vector2i) -> void:
	if picking != "":
		_pick(cell)
	elif tool == "select":
		select(cell)
	elif tool == "fill":
		fill(cell, brush)
		if mirror:
			fill(mirrored(cell), brush)
		_changed()
	else:
		_paint_at(cell)
		_changed()


func select(cell: Vector2i) -> void:
	selected = cell
	picking = ""
	_refresh()


func _paint_at(cell: Vector2i) -> void:
	paint(cell, brush)
	if mirror and cells.has(mirrored(cell)):
		paint(mirrored(cell), brush)


func _pick(cell: Vector2i) -> void:
	var key := HexMap.key_of(cell)
	var at := HexMap.key_of(selected)
	if picking == "burrow":
		if cells[cell] == "O" and cell != selected:
			for k in [at, key]:
				var other := _burrow_of(k)
				burrows.erase(k)
				burrows.erase(other)
			burrows[at] = {"to": key}
			picking = ""
	elif picking.begins_with("gates") and cells[cell] == "G":
		var k := int(picking.substr(5))
		var lists: Array = switches[at].gates
		if key in lists[k]:
			lists[k].erase(key)
		else:
			lists[k].append(key)
			lists[1 - k].erase(key)
		for s in switches:
			if s != at:
				for l in switches[s].gates:
					l.erase(key)
	_changed()


func _on_new() -> void:
	stop_report()
	report_state = ""
	new_map()
	_ui.status.text = "New map"


func _on_save() -> void:
	var path := save()
	_ui.status.text = "Saved to %s" % path if path != "" else "Couldn't save"
	_fill_open_list()


func _on_open() -> void:
	if _ui.open.selected < 0:
		return
	stop_report()
	report_state = ""
	var path: String = _ui.open_paths[_ui.open.selected]
	if open_file(path):
		if path.begins_with(GameData.DATA_DIR):
			map_name = map_name + " copy"
			_ui.name.text = map_name
		_ui.status.text = "Opened %s" % path.get_file()


## The map's share code, also copied to the clipboard.
func share_code() -> String:
	var code := Share.encode(to_map())
	_ui.code.text = code
	DisplayServer.clipboard_set(code)
	_ui.status.text = "Share code copied (%d letters)" % code.length()
	return code


## Opens the map in `code`, or in the code box, or on the clipboard. False if none holds a map.
func use_code(code: String = "") -> bool:
	for text in [code, _ui.code.text, DisplayServer.clipboard_get()]:
		var m := Share.decode(text)
		if not m.is_empty():
			stop_report()
			report_state = ""
			load_map(m)
			_ui.status.text = "Opened %s from a share code" % map_name
			return true
	_ui.status.text = "That isn't a share code"
	return false


func _on_share() -> void:
	share_code()


func _on_paste() -> void:
	use_code()


func _on_playtest() -> void:
	stop_report()
	playtest.emit(to_map())


func _on_report() -> void:
	start_report()


func _on_close() -> void:
	stop_report()
	closed.emit()


# --- Drawing --------------------------------------------------------------------

func _px(p: Vector2) -> Vector2:
	return ORIGIN + p * PX


## The tile a hex shows at the preview wave, after the wave events up to it.
func _shown(cell: Vector2i) -> String:
	var ch: String = cells[cell]
	var key := HexMap.key_of(cell)
	var best := -1
	for ev in events:
		var w := int(ev.get("when", {}).get("wave", -1))
		if w < 0 or w > preview_wave or w < best:
			continue
		for a in ev.get("do", []):
			if str(a.get("set_tile", "")) == key:
				ch = _char_of(str(a.get("to", "grass")))
				best = w
	return ch


func _char_of(tile: String) -> String:
	for c in HexMap.LEGEND:
		if HexMap.LEGEND[c] == tile:
			return c
	return "."


func _draw() -> void:
	var font := get_theme_default_font()
	for cell in cells:
		var ch := _shown(cell)
		var tile: String = HexMap.LEGEND[ch]
		var c := HexMap.center(cell)
		var poly := PackedVector2Array()
		for p in HexMap.corners(c):
			poly.append(_px(p))
		var col := COL_GRASS.lightened(0.04 * ((cell.x * 2 + cell.y) % 3) - 0.02)
		if tile in HexMap.WALKABLE:
			col = COL_PATH.darkened(0.15) if tile == "nest" else COL_PATH.darkened(0.3) if tile == "tunnel" else COL_PATH
		elif tile == "water":
			col = COL_WATER
		var key := HexMap.key_of(cell)
		var closed := (tile == "nest" and int(nests.get(key, 0)) > preview_wave) or (tile == "sapling" and int(saplings.get(key, 6)) > preview_wave)
		if closed:
			col = col.darkened(0.35)
		draw_colored_polygon(poly, col)
		poly.append(poly[0])
		draw_polyline(poly, Color(0, 0, 0, 0.18), 1.0)
		var at := _px(c)
		match tile:
			"tree":
				draw_circle(at, PX * 0.38, COL_TREE)
			"sapling":
				draw_circle(at, PX * 0.22, COL_SAPLING.darkened(0.3) if closed else COL_SAPLING)
			"bramble", "rock", "log":
				draw_circle(at, PX * 0.3, {"bramble": Color("#5e3b2e"), "rock": Color("#8c8c8c"), "log": Color("#7a5230")}[tile])
				if under.has(key) and under[key] != "grass":
					draw_circle(at, PX * 0.1, Color.WHITE)
			_:
				if tile.begins_with("flower:"):
					var fc := {"red": Color("#e04a3a"), "purple": Color("#9b5de5"), "green": Color("#4caf50"), "blue": Color("#4aa3e0"), "amber": Color("#e8a33a")}
					draw_circle(at, PX * 0.18, fc[tile.substr(7)])
		var letter: String = {"nest": "N", "queen": "Q", "gate": "G", "switch": "S", "burrow": "O", "crossing": "+"}.get(tile, "")
		if letter != "":
			draw_string(font, at + Vector2(-5, 6), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.15, 0.1, 0.05))
		if tile == "nest" and int(nests.get(key, 0)) > 0:
			draw_string(font, at + Vector2(-8, -10), "w%d" % int(nests[key]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
		if tile == "sapling":
			draw_string(font, at + Vector2(-8, -10), "w%d" % int(saplings.get(key, 6)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
		if key == boss_nest:
			draw_string(font, at + Vector2(-12, 18), "boss", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
	# Trails as the game works them out, with toggles at their start
	if not compiled.is_empty():
		var shown := {}
		var starts: Array = []
		if compiled.has("routes"):
			var key := "".join(compiled.toggles.map(func(t): return str(t.start)))
			for r in compiled.routes:
				for lane in r[key]:
					shown[lane] = true
		else:
			for k in compiled.trails.size():
				shown[k] = true
		for lane in shown:
			var pts := PackedVector2Array()
			for p in compiled.trails[lane].points:
				pts.append(_px(Vector2(p[0], p[1])))
			draw_polyline(pts, TRAIL_COLORS[lane % TRAIL_COLORS.size()], 2.0)
	# Burrow links and switch gates
	for from in burrows:
		var to := HexMap.cell_of(str(burrows[from].to))
		draw_dashed_line(_px(HexMap.center(HexMap.cell_of(from))), _px(HexMap.center(to)), Color(0.2, 0.1, 0.05), 2.0, 6.0)
	for s in switches:
		for k in 2:
			for g in switches[s].gates[k]:
				draw_string(font, _px(HexMap.center(HexMap.cell_of(g))) + Vector2(6, -6), str(k + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	if cells.has(selected):
		var poly := PackedVector2Array()
		for p in HexMap.corners(HexMap.center(selected)):
			poly.append(_px(p))
		poly.append(poly[0])
		draw_polyline(poly, COL_PICK, 3.0)
	if cells.has(hover):
		var poly := PackedVector2Array()
		for p in HexMap.corners(HexMap.center(hover)):
			poly.append(_px(p))
		poly.append(poly[0])
		draw_polyline(poly, Color(1, 1, 1, 0.6), 2.0)
