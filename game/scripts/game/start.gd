## The screens around a battle: the opening menu, choosing a map, records and settings.
## They cover the window, with the chosen map dimmed behind them. Like hud.gd, this only
## shows things; main.gd holds the actions. A page is built again whenever something on it changes.
extends Control

const GameData = preload("res://scripts/core/game_data.gd")
const HexMap = preload("res://scripts/core/hex_map.gd")
const Look = preload("res://scripts/game/look.gd")

const COL_GRASS := Color("#3f8f34")
const COL_PATH := Color("#8f5c3a")
const COL_PATH_EDGE := Color("#5d5a35")
const COL_LOG := Color("#4f4128")
const COL_WATER := Color("#3f86c6")
const COL_TREE := Color("#1f5a2c")
const COL_TREE_TOP := Color("#2f7a3a")

var m  ## main.gd
var page := "home"  ## "home", "maps", "records" or "settings"
var body: MarginContainer
var home_buttons: Dictionary = {}
var btn_continue: Button
var btn_back: Button
var btn_play: Button
var map_buttons: Dictionary = {}  ## map id -> its card, maps from mods too
var difficulty_buttons: Dictionary = {}
var opt_challenge: OptionButton
var mod_row: HFlowContainer
var setting_buttons: Dictionary = {}
var map_data: Dictionary = {}  ## map id -> its compiled map, kept for the pictures


func setup(main_node) -> void:
	m = main_node
	visible = false
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.03, 0.01, 0.62)
	shade.set_anchors_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)


func open(which: String) -> void:
	page = which
	m.hud.close_popups()
	m.hud.visible = false
	visible = true
	if page == "maps" and m.has_game():
		m._new_battle()  # the pages show a fresh map; the saved game can still be continued
	m._fit_view()
	rebuild()


func close() -> void:
	if not visible:
		return
	visible = false
	m.hud.visible = true
	m._fit_view()


## Esc: back to the opening menu. False if already there.
func go_back() -> bool:
	if page == "home":
		return false
	open("home")
	return true


## Enter or Space: the page's main button.
func go() -> void:
	if page == "maps":
		m._on_play()
	elif page == "home" and btn_continue.visible:
		m._on_continue()
	elif page == "home":
		open("maps")


func rebuild() -> void:
	if not visible:
		return
	if body != null:
		body.queue_free()
	var compact: bool = m.hud.compact
	theme = Look.theme(13 if compact else 15)
	body = MarginContainer.new()
	body.set_anchors_preset(PRESET_FULL_RECT)
	body.mouse_filter = MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		body.add_theme_constant_override("margin_" + side, 48 if compact else 60)
	for side in ["top", "bottom"]:
		body.add_theme_constant_override("margin_" + side, 10 if compact else 36)
	add_child(body)
	var box: VBoxContainer = m.hud._column(body, 8 if compact else 16)
	match page:
		"home":
			_home(box, compact)
		"maps":
			_maps(box, compact)
		"records":
			_records(box, compact)
		"settings":
			_settings(box, compact)


func _button(text: String, cb: Callable, room: Vector2, look := "") -> Button:
	var b: Button = m.hud._button(text, cb, look)
	b.custom_minimum_size = room
	return b


func _gap(parent: Control) -> void:
	var gap := Control.new()
	gap.mouse_filter = MOUSE_FILTER_IGNORE
	gap.size_flags_vertical = SIZE_EXPAND_FILL
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(gap)


func _words(parent: Control, text: String, px: int, col := Look.CREAM, width := 0.0) -> Label:
	var l: Label = m.hud._label(px, width)
	l.text = text
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


## The top of every page but the first
func _header(box: VBoxContainer, title: String) -> HBoxContainer:
	var row: HBoxContainer = m.hud._row(12)
	box.add_child(row)
	btn_back = _button("Back", open.bind("home"), Vector2(80, 44))
	btn_back.tooltip_text = "Back to the menu (Esc)"
	row.add_child(btn_back)
	_words(row, title, 20 if m.hud.compact else 28)
	_gap(row)
	return row


func _home(box: VBoxContainer, compact: bool) -> void:
	home_buttons.clear()
	_gap(box)
	var top: HBoxContainer = m.hud._row(18)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(top)
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(64, 72) if compact else Vector2(110, 124)
	pic.texture_filter = TEXTURE_FILTER_NEAREST
	pic.draw.connect(func(): m.hud._sprite(pic, "queen_hive", Rect2(Vector2.ZERO, pic.size), 4.0))
	top.add_child(pic)
	_words(top, "Bee Defense", 40 if compact else 68).size_flags_vertical = SIZE_SHRINK_CENTER
	_gap(box)

	var row: HBoxContainer = m.hud._row(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var big := Vector2(200, 60) if compact else Vector2(260, 76)
	var game: Dictionary = m.kept_game()
	btn_continue = _button("", m._on_continue, big, "Go")
	btn_continue.visible = not game.is_empty()
	if btn_continue.visible:
		btn_continue.text = "Continue\n%s, wave %d" % [map_name(game.map), game.wave]
	row.add_child(btn_continue)
	var play := _button("Play" if game.is_empty() else "New game", open.bind("maps"), big, "Go" if game.is_empty() else "")
	home_buttons["play"] = play
	row.add_child(play)
	for b in [btn_continue, play]:
		b.add_theme_font_size_override("font_size", 17 if compact else 22)

	row = m.hud._row(8 if compact else 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var entries := [["guide", "Field guide", m._show_guide], ["records", "Records", open.bind("records")],
		["help", "How to play", m._show_help], ["settings", "Settings", open.bind("settings")]]
	if not OS.has_feature("mobile"):
		entries.append(["quit", "Quit", m._quit])
	for e in entries:
		home_buttons[e[0]] = _button(e[1], e[2], Vector2(108, 46) if compact else Vector2(140, 52))
		row.add_child(home_buttons[e[0]])
	_gap(box)
	_words(box, "Version %s" % m._version(), 11 if compact else 13, Look.FAINT).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _maps(box: VBoxContainer, compact: bool) -> void:
	map_buttons.clear()
	difficulty_buttons.clear()
	var top := _header(box, "Choose a map")
	var make := _button("Map editor", m._show_editor, Vector2(110, 44))
	make.tooltip_text = "Draw your own map, check it and play it"
	top.add_child(make)

	var ids: Array = GameData.MAPS.keys()
	for mod in m._active_mods():
		ids.append_array(mod.maps.keys())
	if not m.custom_map.is_empty():
		ids.append("custom")
	var cards: HBoxContainer = m.hud._row(8 if compact else 14)
	if ids.size() > GameData.MAPS.size():  # more than fit: they scroll sideways
		var scroll := ScrollContainer.new()
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		box.add_child(scroll)
		scroll.add_child(cards)
		scroll.ensure_control_visible.call_deferred(cards)
	else:
		cards.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_child(cards)
	for id in ids:
		var card := _button("", _choose_map.bind(id), Vector2(143, 98) if compact else Vector2(220, 142), "Tile")
		card.toggle_mode = true
		card.set_pressed_no_signal(id == m.map_id)
		card.draw.connect(_draw_card.bind(card, id))
		var map := map_of(id)
		var wide := card.custom_minimum_size.x - 12.0
		var pic := Control.new()  # cuts off what sticks out of the map
		pic.clip_contents = true
		pic.mouse_filter = MOUSE_FILTER_IGNORE
		pic.position = Vector2(6, 6)
		pic.size = Vector2(wide, wide * float(map.size[1]) / float(map.size[0]))
		pic.draw.connect(func(): _draw_map(pic, map, Rect2(Vector2.ZERO, pic.size)))
		card.add_child(pic)
		map_buttons[id] = card
		cards.add_child(card)

	var row: HBoxContainer = m.hud._row(6)
	box.add_child(row)
	for id in m.data.difficulty:
		var level: Dictionary = m.data.difficulty[id]
		var b := _button(level.name, func():
			m._on_difficulty(id)
			rebuild(), Vector2(76, 44))
		b.toggle_mode = true
		b.set_pressed_no_signal(id == m.difficulty)
		b.tooltip_text = "%s %d lives" % [level.get("desc", ""), int(level.lives)]
		difficulty_buttons[id] = b
		row.add_child(b)
	_gap(row)
	_words(row, "Challenge", 14, Look.FAINT).size_flags_vertical = SIZE_SHRINK_CENTER
	opt_challenge = OptionButton.new()
	opt_challenge.focus_mode = FOCUS_NONE
	opt_challenge.custom_minimum_size = Vector2(200, 44)
	opt_challenge.add_item("None")
	for id in m.data.challenges:  # a star for each one won on this map and difficulty
		var won: bool = int(m.records.get(m._record_key(m.map_id, id), 0)) >= m.battle.stage_waves()
		opt_challenge.add_item(m.data.challenges[id].name + (" ★" if won else ""))
	opt_challenge.select(m.data.challenges.keys().find(m.challenge) + 1)
	opt_challenge.item_selected.connect(func(k: int):
		m._on_challenge(k)
		rebuild())
	row.add_child(opt_challenge)
	var about := _words(box, m.data.challenges[m.challenge].desc if m.challenge != "" else "%s %d lives." % [m.data.difficulty[m.difficulty].get("desc", ""), int(m.data.difficulty[m.difficulty].lives)], 13 if compact else 15, Look.FAINT, 100)
	about.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_gap(box)

	row = m.hud._row(12)
	box.add_child(row)
	mod_row = HFlowContainer.new()
	mod_row.size_flags_horizontal = SIZE_EXPAND_FILL
	mod_row.size_flags_vertical = SIZE_SHRINK_END
	mod_row.visible = not m.mods_found.is_empty()
	row.add_child(mod_row)
	if mod_row.visible:
		_fill_mods()
	else:
		_gap(row)
	btn_play = _button("Play", m._on_play, Vector2(150, 54) if compact else Vector2(200, 68), "Go")
	btn_play.icon = Look.icon("start")
	btn_play.add_theme_font_size_override("font_size", 20 if compact else 26)
	row.add_child(btn_play)


func _choose_map(id: String) -> void:
	if id != "custom":
		m._on_map(id)
	rebuild()


func _fill_mods() -> void:
	_words(mod_row, "Mods:", 14, Look.FAINT)
	for mod in m.mods_found:
		var box := CheckBox.new()
		box.text = mod.name + (" " + mod.version if mod.version != "" else "")
		box.focus_mode = FOCUS_NONE
		box.button_pressed = mod.id in m.enabled_mods
		box.disabled = m._mod_blocked(mod.id)
		var about: Array = [mod.desc] if mod.desc != "" else []
		about.append_array(m.mod_problems.get(mod.id, []))
		box.tooltip_text = "\n".join(about)
		box.toggled.connect(m._on_mod.bind(mod.id))
		mod_row.add_child(box)


func map_name(id: String) -> String:
	if id == "custom":
		return str(m.custom_map.get("name", "Your map"))
	if GameData.MAPS.has(id):
		return id.capitalize()
	return str(map_of(id).get("name", id))


## A map's contents, compiled once
func map_of(id: String) -> Dictionary:
	if id == "custom":
		return m.data.map
	if not map_data.has(id):
		map_data[id] = GameData.trails_of(HexMap.compile(GameData.load_json(GameData.map_path(id, m._active_mods()))))
	return map_data[id]


func _draw_card(card: Button, id: String) -> void:
	var best := int(m.records.get(m._record_key(id), 0))
	var won: bool = best >= GameData.stage_of(id)
	var px := 13 if m.hud.compact else 16
	var base := card.size.y - (9.0 if m.hud.compact else 14.0)
	var font := card.get_theme_default_font()
	var score := "New" if best == 0 else ("★ %d" % best if won else "Wave %d" % best)
	var score_w := font.get_string_size(score, HORIZONTAL_ALIGNMENT_LEFT, -1, px - 2).x
	card.draw_string(font, Vector2(9, base), map_name(id), HORIZONTAL_ALIGNMENT_LEFT, card.size.x - score_w - 24.0, px, Look.CREAM)
	card.draw_string(font, Vector2(card.size.x - 9.0 - score_w, base), score, HORIZONTAL_ALIGNMENT_LEFT, -1, px - 2, Look.GOLD if won else Look.FAINT)


## A small picture of a map, drawn from its data, so it always matches the map
func _draw_map(canvas: Control, map: Dictionary, room: Rect2) -> void:
	var zoom := room.size.x / float(map.size[0])
	var spot := func(p) -> Vector2: return room.position + Vector2(p[0], p[1]) * zoom
	canvas.draw_rect(room, COL_GRASS)
	for w in map.get("water", []):
		canvas.draw_circle(spot.call(w), maxf(float(w[2]), 0.62) * zoom, COL_WATER)
	var logs: Array = []
	var lines: Array = []
	for lane in map.trails.size():
		var pts: Array = map.trails[lane].points
		var under := {}  # stretches between two burrows
		for t in map.get("tunnels", []):
			if t is Dictionary and int(t.lane) == lane and t.has("segment"):
				under[int(t.segment)] = true
		for k in pts.size() - 1:
			if not under.has(k):
				lines.append([spot.call(pts[k]), spot.call(pts[k + 1])])
		for t in map.get("tunnels", []):
			if t is Dictionary and int(t.lane) == lane and t.has("from"):
				logs.append_array(_stretch(pts, float(t.from), float(t.to)).map(func(s): return [spot.call(s[0]), spot.call(s[1])]))
	for pass_n in 2:
		for l in lines:
			_draw_way(canvas, l, (1.15 if pass_n == 0 else 0.85) * zoom, COL_PATH_EDGE if pass_n == 0 else COL_PATH)
	for l in logs:
		canvas.draw_line(l[0], l[1], COL_LOG, 1.2 * zoom)
	for f in map.flowers:
		canvas.draw_circle(spot.call(f), 0.3 * zoom, Color(m.data.honey[f[2]].color).lightened(0.15) if m.data.honey.has(f[2]) else Color.WHITE)
	for t in map.trees:
		canvas.draw_circle(spot.call(t), 0.85 * zoom, COL_TREE)
		canvas.draw_circle(spot.call(t) - Vector2(0.15, 0.25) * zoom, 0.5 * zoom, COL_TREE_TOP)
	var last: Vector2 = spot.call(map.trails[0].points[-1])
	var hive := Vector2(1.9, 2.1) * zoom
	m.hud._sprite(canvas, "queen_hive", Rect2((last - hive * 0.5).clamp(room.position, room.end - hive), hive))


func _draw_way(canvas: Control, line: Array, width: float, col: Color) -> void:
	canvas.draw_line(line[0], line[1], col, width)
	for end in line:
		canvas.draw_circle(end, width * 0.5, col)


## The pieces of a trail between two distances along it
func _stretch(pts: Array, from: float, to: float) -> Array:
	var out := []
	var at := 0.0
	for k in pts.size() - 1:
		var a := Vector2(pts[k][0], pts[k][1])
		var b := Vector2(pts[k + 1][0], pts[k + 1][1])
		var length := a.distance_to(b)
		var s := clampf((from - at) / length, 0.0, 1.0)
		var e := clampf((to - at) / length, 0.0, 1.0)
		if e > s:
			out.append([a.lerp(b, s), a.lerp(b, e)])
		at += length
	return out


func _records(box: VBoxContainer, compact: bool) -> void:
	_header(box, "Records")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var columns: HBoxContainer = m.hud._row(12 if compact else 20)
	columns.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(columns)
	var parts: Array = []
	for title in ["All your games", "Best waves", "Damage by hive type"]:
		var card := PanelContainer.new()
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		card.mouse_filter = MOUSE_FILTER_PASS
		columns.add_child(card)
		var col: VBoxContainer = m.hud._column(card, 6 if compact else 10)
		_words(col, title, 14 if compact else 18, Look.GOLD)
		parts.append(col)

	var s: Dictionary = m.profile.stats
	var grid := _table(parts[0], 2)
	for line in [["Games played", s.games], ["Games won", s.won], ["Waves held", s.waves], ["Insects stopped", _sum(m.profile.kills)],
			["Champions stopped", s.champions], ["Hives built", _sum(s.built)], ["Honey cells filled", _sum(s.honey)],
			["Specials made", s.specials], ["Trees planted", s.planted], ["Bee Gods crowned", s.gods],
			["Goals reached", "%d of %d" % [m.profile.done.size(), m.data.goals.size()]]]:
		_words(grid, line[0], 13 if compact else 15, Look.FAINT).size_flags_horizontal = SIZE_EXPAND_FILL
		_words(grid, line[1] if line[1] is String else short(float(line[1])), 13 if compact else 15).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	grid = _table(parts[1], 1 + m.data.difficulty.size())
	_words(grid, "", 13)
	for d in m.data.difficulty:
		_words(grid, m.data.difficulty[d].name, 13, Look.FAINT).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for id in GameData.MAPS:
		_words(grid, map_name(id), 13 if compact else 15).size_flags_horizontal = SIZE_EXPAND_FILL
		for d in m.data.difficulty:
			var best := int(m.records.get(id + ("" if d == "normal" else "_" + d), 0))
			var won: bool = best >= GameData.stage_of(id)
			_words(grid, "-" if best == 0 else ("★ " if won else "") + str(best), 13 if compact else 15,
				Look.GOLD if won else Look.CREAM if best > 0 else Look.FAINT).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_words(parts[1], "Challenges have stars of their own on the map screen.", 12 if compact else 13, Look.FAINT, 150)

	var dealt: Array = s.damage.keys()
	dealt.sort_custom(func(a, b): return s.damage[a] > s.damage[b])
	if dealt.is_empty():
		_words(parts[2], "Finish a wave to see which hives do the work.", 13 if compact else 15, Look.FAINT, 150)
	for id in dealt:
		var bar := Control.new()
		bar.custom_minimum_size = Vector2(190 if compact else 280, 24 if compact else 28)
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.mouse_filter = MOUSE_FILTER_PASS
		bar.draw.connect(_draw_damage.bind(bar, id, float(s.damage[id]), float(s.damage[dealt[0]])))
		parts[2].add_child(bar)


func _table(parent: Control, columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.mouse_filter = MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 5 if m.hud.compact else 9)
	parent.add_child(grid)
	return grid


func _draw_damage(bar: Control, id: String, amount: float, most: float) -> void:
	var tall := bar.size.y
	m.hud._sprite(bar, id if id != "abilities" else "caltrops", Rect2(0, 0, tall, tall))
	var px := 12 if m.hud.compact else 14
	var font := bar.get_theme_default_font()
	var base := tall - 9.0
	var wide := bar.size.x - tall - 60.0
	bar.draw_rect(Rect2(tall + 6.0, tall - 6.0, maxf(2.0, wide * amount / maxf(1.0, most)), 4.0), Look.GOLD)
	var name: String = m.data.castes[id].name if m.data.castes.has(id) else id.capitalize()
	bar.draw_string(font, Vector2(tall + 6.0, base), name, HORIZONTAL_ALIGNMENT_LEFT, wide, px, Look.CREAM)
	bar.draw_string(font, Vector2(bar.size.x - 54.0, base), short(amount), HORIZONTAL_ALIGNMENT_RIGHT, 52, px, Look.CREAM)


static func _sum(counts: Dictionary) -> int:
	var n := 0
	for v in counts.values():
		n += int(v)
	return n


## 950, 12,300, 1.2 M
static func short(x: float) -> String:
	if x >= 1e6:
		return "%.1f M" % (x / 1e6)
	return "%d,%03d" % [int(x) / 1000, int(x) % 1000] if x >= 1000.0 else str(int(x))


func _settings(box: VBoxContainer, compact: bool) -> void:
	setting_buttons.clear()
	_header(box, "Settings")
	_gap(box)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	var entries := [["sound", "Sound: " + (m.sound.level_name() if m.sound != null else "off"), m._on_sound],
		["tips", "Tips: " + ("off" if m.profile.tips.has("off") else "on"), m._toggle_tips],
		["auto", "Auto waves: " + ("on" if m.auto_next else "off"), m._on_auto],
		["size", "Large buttons: " + ("on" if compact else "off"), m._toggle_compact]]
	if not OS.has_feature("mobile"):
		entries.append(["full", "Full screen: " + ("on" if m.full_screen else "off"), m._toggle_full])
	for e in entries:
		var act: Callable = e[2]
		var b := _button(e[1], func():
			act.call()
			rebuild(), Vector2(230, 52))
		setting_buttons[e[0]] = b
		grid.add_child(b)
	_gap(box)
