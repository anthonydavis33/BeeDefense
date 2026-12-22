## Everything on screen that isn't the map: the top bar, the strip along the bottom, the small card beside
## the picked tree, and the pop-ups. It shows the battle and calls main.gd's actions; no rules here.
##
## The map comes first: with nothing picked only the two bars show, and picking a tree swaps the bottom
## strip's contents instead of opening a panel over the map. Every action needs only a click or a tap;
## right-clicks and keys are shortcuts. `compact` is the phone layout: the map fills the screen, the bars
## float over it and everything is at least a fingertip wide where it fits.
extends Control

const GameData = preload("res://scripts/core/game_data.gd")
const Battle = preload("res://scripts/core/battle.gd")
const Honeycomb = preload("res://scripts/core/honeycomb.gd")
const Look = preload("res://scripts/game/look.gd")

const DESKTOP := Vector2i(1280, 720)
const PHONE := Vector2i(844, 390)  ## a phone held sideways, in points
const TOP := 58.0
const BOTTOM := 68.0
const NOTCH := 48.0  ## a phone's camera and round corners
## Pictures for the abilities, by kind
const ABILITY_ART := {"trap": "caltrops", "smoke": "fx_puff_2", "strike": "fx_bee_1", "guard": "guard_bee", "lure": "flower_purple"}
const EFFECT_WORDS := {"burn": "Burn", "slow": "Slow", "poison": "Poison", "freeze": "Freeze", "coat": "Sticky"}
## The order hive types are offered in; ones not listed (from mods) come last
const CASTE_GROUPS := [["sting", "scout", "focus", "martyr"], ["bomb", "mortar", "swarm", "burst", "lance", "static", "fan"], ["nurse", "lookout", "waxworks"]]

var m  ## main.gd
var compact := false
var built_for: Array = []

var strips: Dictionary = {}  ## "main", "build", "hive", "colony", "act" -> the row in the bottom strip
var strip_box: PanelContainer
var bars: Array[Panel] = []
var top_rows: Array[HBoxContainer] = []

var lbl_lives: Label
var lbl_wax: Label
var essence_labels: Dictionary = {}
var btn_wave: Button
var btn_next: Button
var btn_pause: Button
var btn_speed: Button
var btn_menu: Button

var btn_captain: Button
var ability_buttons: Dictionary = {}
var btn_plant: Button
var btn_editor: Button
var btn_colony: Button
var btn_start: Button

var build_buttons: Dictionary = {}  ## caste -> its tile
var pick := "sting"  ## the hive type about to be built
var build_card: PanelContainer
var lbl_build: Label
var lbl_build_text: Label
var btn_build: Button

var hive_card: PanelContainer
var card_page := "comb"  ## "comb", "info" or "mastery"
var lbl_hive: Label
var pips: Control
var btn_info: Button
var btn_master: Button
var hex_ctl: Control
var hex_r := 32.0
var hover_cell := -1
var beat_t := 0.0
var asked: Array = []  ## on a phone the first tap with essence shows what it would change: [tree, essence, cells]
var lbl_effects: Label
var info_scroll: ScrollContainer
var lbl_info: Label
var master_box: VBoxContainer
var master_buttons: Array[Button] = []
var brush := ""
var brush_buttons: Dictionary = {}
var btn_upgrade: Button
var btn_target: Button
var btn_aim: Button
var btn_sell: Button
var selling := false  ## Sell was clicked once

var colony_open := false
var colony_buttons: Dictionary = {}
var colony_pick := ""
var colony_card: PanelContainer
var lbl_colony: Label
var btn_buy: Button
var lbl_perks: Label

var lbl_act: Label

var shade: ColorRect  ## behind the menu, the setup and gifts
var menu_panel: PanelContainer
var menu_buttons: Dictionary = {}
var leaving := false  ## New game was clicked once in the middle of one
var setup_panel: PanelContainer
var map_row: HFlowContainer
var map_buttons: Dictionary = {}
var mod_row: HFlowContainer
var mod_map_buttons: Dictionary = {}
var difficulty_buttons: Dictionary = {}
var opt_challenge: OptionButton
var lbl_challenge: Label
var btn_continue: Button
var btn_play: Button
var gift_panel: PanelContainer
var gift_buttons: Array[Button] = []
var summary_panel: PanelContainer
var lbl_summary: RichTextLabel
var btn_again: Button
var tip_panel: PanelContainer
var lbl_tip: Label
var side_panel: PanelContainer  ## about the next wave, or the insect being inspected
var lbl_side: Label
var news_open := false
var news := {}  ## the next wave: {for, counts, text, badge}
var toast: PanelContainer
var lbl_toast: Label
var lbl_goal: Label


func setup(main_node) -> void:
	m = main_node
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Builds the controls again when what they offer has changed (a mod, or the phone layout).
func new_battle() -> void:
	var key := [compact, m.data.castes.keys(), m.data.colony.keys(), m.data.honey.keys(), m.data.abilities.keys(), m.data.difficulty.keys()]
	if key != built_for:
		built_for = key
		_build()
	hover_cell = -1
	asked = []
	news = {}
	news_open = false
	colony_open = false
	selling = false
	leaving = false
	card_page = "comb"
	summary_panel.visible = false


# --- Where things are ----------------------------------------------------------

## The part of the window the map can use.
func map_area() -> Rect2:
	var s := get_viewport_rect().size
	return Rect2(Vector2.ZERO, s) if compact else Rect2(0, TOP, s.x, s.y - TOP - BOTTOM)


## The part of the window cards can use, clear of the bars.
func free_area() -> Rect2:
	var s := get_viewport_rect().size
	if not compact:
		return map_area().grow(-8.0)
	return Rect2(NOTCH, 54, s.x - NOTCH * 2.0, s.y - 54.0 - 76.0)


## Whether the menu or the setup is open. The battle waits.
func is_paused() -> bool:
	return menu_panel.visible or setup_panel.visible


func mode() -> String:
	if m.casting != "" or m.planting or m.aiming or m.sending:
		return "act"
	if m.selected_tree >= 0 and m.battle.hives.has(m.selected_tree):
		return "hive"
	if m.selected_tree >= 0 and m.battle.is_active() and m.battle.is_tree_ready(m.selected_tree):
		return "build"
	return "colony" if colony_open and m.battle.is_active() else "main"


# --- Building it -----------------------------------------------------------------

func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	theme = Look.theme(13 if compact else 14)
	for d in [strips, essence_labels, ability_buttons, build_buttons, brush_buttons, colony_buttons, menu_buttons, map_buttons, mod_map_buttons, difficulty_buttons]:
		d.clear()
	bars.clear()
	top_rows.clear()
	master_buttons.clear()
	gift_buttons.clear()
	if not pick in m.data.castes:
		pick = "sting"
	brush = m.data.honey.keys()[0]
	_build_top()
	_build_bottom()
	_build_build_card()
	_build_hive_card()
	_build_colony_card()
	_build_side()
	_build_popups()


func _build_top() -> void:
	if not compact:
		for k in 2:
			var bar := Panel.new()
			bar.add_theme_stylebox_override("panel", Look.box(Look.BAR, Look.EDGE, 0, 0, 0, 0))
			add_child(bar)
			bars.append(bar)
	for k in 3:
		var row := _row(6 if compact else 8)
		add_child(row)
		top_rows.append(row)
	lbl_lives = _chip(top_rows[0], "lives", "Lives")
	lbl_wax = _chip(top_rows[0], "wax", "Wax: buys hives and upgrades")
	if not compact:
		for kind in _essences():
			essence_labels[kind] = _chip(top_rows[0], kind, "%s essence, dropped by insects" % kind)
	btn_wave = _button("", func(): news_open = not news_open, "Chip")
	btn_wave.draw.connect(_draw_wave_progress)
	top_rows[1].add_child(btn_wave)
	btn_next = _button("", func(): news_open = not news_open, "Chip")
	btn_next.tooltip_text = "The next wave. Click for more"
	btn_next.draw.connect(_draw_next)
	top_rows[1].add_child(btn_next)
	btn_pause = _icon_button("pause", m._on_pause, "Pause (Space)")
	btn_speed = _button("1x", m._next_speed)
	btn_speed.tooltip_text = "Speed (1 2 3)"
	btn_speed.custom_minimum_size = Vector2(44, 44)
	btn_menu = _icon_button("menu", open_menu, "Menu (Esc)")
	for b in [btn_pause, btn_speed, btn_menu]:
		top_rows[2].add_child(b)


func _build_bottom() -> void:
	strip_box = PanelContainer.new()
	add_child(strip_box)
	for id in ["main", "build", "hive", "colony", "act"]:
		var row := _row((3 if compact else 6) if id != "main" else 8)
		strip_box.add_child(row)
		strips[id] = row

	# Nothing picked: the Captain and your abilities on the left, the colony and the next wave on the right
	btn_captain = _round(m._on_captain, "Send the Captain somewhere (F, or right-click the map)", _draw_captain)
	strips.main.add_child(btn_captain)
	for id in m.data.abilities:
		if str(id).begins_with("_"):
			continue
		var b := _round(m._on_ability.bind(id), "%s: %s" % [m.data.abilities[id].name, m.data.abilities[id].desc], _draw_ability.bind(id))
		ability_buttons[id] = b
		strips.main.add_child(b)
	_spacer(strips.main)
	btn_editor = _button("Editor", m._show_editor)
	btn_editor.tooltip_text = "Back to the map editor"
	strips.main.add_child(btn_editor)
	btn_plant = _button("", m._on_plant)
	btn_plant.tooltip_text = "Plant a tree with essence (T). It can hold a hive a few waves later"
	btn_plant.draw.connect(_draw_plant)
	btn_plant.custom_minimum_size = Vector2(62, 44)
	strips.main.add_child(btn_plant)
	btn_colony = _button("Colony", func(): colony_open = true)
	btn_colony.tooltip_text = "Upgrades for every hive"
	btn_colony.custom_minimum_size = Vector2(76, 44)
	strips.main.add_child(btn_colony)
	btn_start = _button("Next wave", m._on_start_button, "Go")
	btn_start.icon = Look.icon("start")
	btn_start.add_theme_font_size_override("font_size", 14 if compact else 17)
	btn_start.custom_minimum_size = Vector2(118 if compact else 160, 44)
	strips.main.add_child(btn_start)

	# An empty tree is picked: every hive type
	var left: Array = m.data.castes.keys().filter(func(id): return not str(id).begins_with("_"))
	var groups: Array = CASTE_GROUPS.map(func(g): return g.filter(func(id): return id in left))
	for g in groups:
		left = left.filter(func(id): return not id in g)
	groups.append(left)
	for g in groups:
		if g.is_empty():
			continue
		if not build_buttons.is_empty():
			_divider(strips.build)
		for caste in g:
			var b := _button("", _on_pick.bind(caste), "Tile")
			b.toggle_mode = true
			b.tooltip_text = "%s: %s" % [m.data.castes[caste].name, m.data.castes[caste].desc]
			b.custom_minimum_size = Vector2(44 if compact else 66, 48 if compact else 58)
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			b.draw.connect(_draw_caste.bind(b, caste))
			build_buttons[caste] = b
			strips.build.add_child(b)

	# A hive is picked: honey, essence and its upgrades
	var size_px := 40 if compact else 46
	for id in m.data.honey:
		var b := _button("", _set_brush.bind(id))
		b.toggle_mode = true
		b.tooltip_text = "Paint cells %s. The number is this hive's pollen" % str(m.data.honey[id].name).to_lower()
		b.custom_minimum_size = Vector2(size_px, size_px)
		var col := Color(m.data.honey[id].color)
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var on: bool = "pressed" in state
			b.add_theme_stylebox_override(state, Look.box(col.lightened(0.1) if state != "normal" else col, Look.CREAM if on else Look.EDGE, 9, 2, 2, 3 if on else 2))
		for name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(name, Color.WHITE)
		b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
		b.add_theme_constant_override("outline_size", 5)
		brush_buttons[id] = b
		strips.hive.add_child(b)
	var clear := _icon_button("erase", _set_brush.bind(""), "Empty a cell (or right-click it)", "Dark")
	clear.toggle_mode = true
	clear.custom_minimum_size = Vector2(size_px, size_px)
	brush_buttons[""] = clear
	strips.hive.add_child(clear)
	_divider(strips.hive)
	for kind in _essences():
		var b := _button("", _set_brush.bind(kind), "Dark")
		b.toggle_mode = true
		b.icon = Look.icon(kind)
		b.tooltip_text = "%s essence: turns a group of joined same-color cells into a special" % kind
		b.custom_minimum_size = Vector2(50 if compact else 70, 44)
		if compact:
			b.add_theme_constant_override("icon_max_width", 15)
			b.add_theme_constant_override("h_separation", 2)
			for state in ["normal", "hover", "pressed", "hover_pressed"]:
				var s: StyleBoxFlat = theme.get_stylebox(state, "Dark").duplicate()
				s.content_margin_left = 4
				s.content_margin_right = 4
				b.add_theme_stylebox_override(state, s)
		brush_buttons[kind] = b
		strips.hive.add_child(b)
	_divider(strips.hive)
	btn_upgrade = _button("Upgrade", m._on_upgrade, "Go")
	btn_upgrade.icon = Look.icon("up")
	btn_upgrade.tooltip_text = "Upgrade this hive (U)"
	btn_upgrade.add_theme_font_size_override("font_size", 14 if compact else 17)
	btn_upgrade.custom_minimum_size = Vector2(84 if compact else 160, 44)
	btn_target = _button("First", m._next_target)
	btn_target.tooltip_text = "Which insect this hive goes for. Click to change"
	btn_target.custom_minimum_size = Vector2(58 if compact else 90, 44)
	btn_aim = _button("Aim", m._on_aim)
	btn_aim.tooltip_text = "Choose where this Mortar shells (A)"
	btn_aim.custom_minimum_size = btn_target.custom_minimum_size
	btn_sell = _button("Sell", _on_sell)
	btn_sell.tooltip_text = "Sell this hive (S). Click twice"
	btn_sell.custom_minimum_size = Vector2(56 if compact else 70, 44)
	for b in [btn_upgrade, btn_target, btn_aim, btn_sell]:
		strips.hive.add_child(b)

	# Colony upgrades
	for id in m.data.colony:
		if str(id).begins_with("_"):
			continue
		var b := _button("", _on_colony_pick.bind(id), "Tile")
		b.toggle_mode = true
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(120, 48 if compact else 54)
		b.tooltip_text = m.data.colony[id].desc
		b.draw.connect(_draw_colony.bind(b, id))
		colony_buttons[id] = b
		strips.colony.add_child(b)
	strips.colony.add_child(_icon_button("close", func(): colony_open = false, "Close (Esc)", "Bare"))

	# Choosing a spot on the map
	lbl_act = _label(15 if compact else 17)
	lbl_act.size_flags_horizontal = SIZE_EXPAND_FILL
	strips.act.add_child(lbl_act)
	var cancel := _button("Cancel", m._cancel_act)
	cancel.custom_minimum_size = Vector2(100, 44)
	strips.act.add_child(cancel)


func _build_build_card() -> void:
	build_card = _panel()
	var box := _column(build_card, 4)
	var head := _row(6)
	box.add_child(head)
	lbl_build = _label(14 if compact else 16)
	lbl_build.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(lbl_build)
	head.add_child(_close_button(m._deselect))
	lbl_build_text = _label(12 if compact else 13, 190 if compact else 220)
	box.add_child(lbl_build_text)
	btn_build = _button("Build", func(): m._on_build(pick), "Go")
	btn_build.icon = Look.icon("wax_light")
	btn_build.custom_minimum_size = Vector2(0, 44)
	btn_build.add_theme_font_size_override("font_size", 16)
	box.add_child(btn_build)


func _build_hive_card() -> void:
	hive_card = _panel()
	var box := _column(hive_card, 3)
	var head := _row(5)
	box.add_child(head)
	lbl_hive = _label(14 if compact else 15)
	head.add_child(lbl_hive)
	pips = Control.new()
	pips.custom_minimum_size = Vector2(44, 16)
	pips.size_flags_horizontal = SIZE_EXPAND_FILL
	pips.mouse_filter = MOUSE_FILTER_IGNORE
	pips.draw.connect(_draw_pips)
	head.add_child(pips)
	btn_master = _icon_button("star", _toggle_page.bind("mastery"), "Pick a mastery, for good", "Go")
	btn_info = _icon_button("info", _toggle_page.bind("info"), "What this hive does", "Bare")
	for b in [btn_master, btn_info]:
		b.custom_minimum_size = Vector2(32, 32)
		head.add_child(b)
	head.add_child(_close_button(m._deselect))
	hex_ctl = Control.new()
	hex_ctl.size_flags_horizontal = SIZE_SHRINK_CENTER
	hex_ctl.draw.connect(_draw_honeycomb)
	hex_ctl.gui_input.connect(_on_hex_input)
	hex_ctl.mouse_exited.connect(func(): hover_cell = -1)
	box.add_child(hex_ctl)
	lbl_effects = _label(12 if compact else 13, 170 if compact else 205)
	lbl_effects.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_effects.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_effects.custom_minimum_size.y = 32 if compact else 36  # two lines, so the card keeps its size
	box.add_child(lbl_effects)
	info_scroll = ScrollContainer.new()
	info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	info_scroll.custom_minimum_size = Vector2(250, 180) if compact else Vector2(300, 250)
	box.add_child(info_scroll)
	lbl_info = _label(12 if compact else 13, 236 if compact else 286)
	info_scroll.add_child(lbl_info)
	master_box = _column(box, 6)
	for k in 2:
		var b := _button("", m._on_master.bind(k))
		b.custom_minimum_size = Vector2(230, 70)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", 12 if compact else 13)
		master_buttons.append(b)
		master_box.add_child(b)


func _build_colony_card() -> void:
	colony_card = _panel()
	var box := _column(colony_card, 6)
	var row := _row(12)
	box.add_child(row)
	lbl_colony = _label(13 if compact else 14, 250)
	lbl_colony.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(lbl_colony)
	btn_buy = _button("Buy", func(): m._on_colony(colony_pick), "Go")
	btn_buy.icon = Look.icon("wax_light")
	btn_buy.custom_minimum_size = Vector2(110, 44)
	btn_buy.add_theme_font_size_override("font_size", 16)
	row.add_child(btn_buy)
	lbl_perks = _label(12, 370)
	lbl_perks.add_theme_color_override("font_color", Look.FAINT)
	box.add_child(lbl_perks)


func _build_side() -> void:
	side_panel = _panel()
	var row := _row(6)
	side_panel.add_child(row)
	lbl_side = _label(12 if compact else 13, 280 if compact else 340)
	row.add_child(lbl_side)
	var close := _close_button(func():
		news_open = false
		m.selected_enemy = -1)
	close.size_flags_vertical = SIZE_SHRINK_BEGIN
	row.add_child(close)

	tip_panel = _panel()
	tip_panel.visible = false
	var tip_row := _row(6)
	tip_panel.add_child(tip_row)
	lbl_tip = _label(12 if compact else 13, 240 if compact else 300)
	tip_row.add_child(lbl_tip)
	var got := _close_button(m._on_tip_done)
	got.tooltip_text = "Got it. The menu turns tips off"
	got.size_flags_vertical = SIZE_SHRINK_BEGIN
	tip_row.add_child(got)

	toast = PanelContainer.new()
	toast.theme_type_variation = "ChipBox"
	toast.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(toast)
	lbl_toast = _label(13 if compact else 15)
	toast.add_child(lbl_toast)
	lbl_goal = _label(16 if compact else 20)
	lbl_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_goal.add_theme_color_override("font_color", Color("#ffe066"))
	lbl_goal.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl_goal.add_theme_constant_override("outline_size", 8)
	add_child(lbl_goal)


func _build_popups() -> void:
	# The end of a game
	summary_panel = _panel()
	summary_panel.visible = false
	var box := _column(summary_panel, 8)
	lbl_summary = RichTextLabel.new()
	lbl_summary.bbcode_enabled = true
	lbl_summary.fit_content = true
	lbl_summary.custom_minimum_size = Vector2(480 if compact else 600, 0)
	lbl_summary.mouse_filter = MOUSE_FILTER_IGNORE
	if compact:
		for s in ["normal_font_size", "bold_font_size"]:
			lbl_summary.add_theme_font_size_override(s, 10)
	box.add_child(lbl_summary)
	var row := _row(8)
	box.add_child(row)
	btn_again = _button("New game", m._new_battle, "Go")
	row.add_child(btn_again)
	row.add_child(_button("Change map", open_setup))
	_spacer(row)
	row.add_child(_button("Close", func(): summary_panel.visible = false))

	shade = ColorRect.new()
	shade.color = Color(0.05, 0.03, 0.01, 0.6)
	shade.set_anchors_preset(PRESET_FULL_RECT)
	add_child(shade)

	gift_panel = _panel()
	gift_panel.visible = false
	box = _column(gift_panel, 10)
	var title := _label(15 if compact else 18)
	title.text = "The queen sends a gift. Pick one"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	row = _row(10)
	box.add_child(row)
	for k in int(m.data.balance.gifts.choices):
		var b := _button("", m._on_gift.bind(k))
		b.custom_minimum_size = Vector2(180 if compact else 220, 110)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gift_buttons.append(b)
		row.add_child(b)

	menu_panel = _panel()
	menu_panel.visible = false
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	menu_panel.add_child(grid)
	var entries := [["resume", "Resume", close_popups], ["help", "How to play", m._show_help], ["guide", "Field guide", m._show_guide],
		["sound", "Sound", m._on_sound], ["auto", "Auto waves", m._on_auto], ["tips", "Tips", m._toggle_tips],
		["size", "Large buttons", m._toggle_compact], ["new", "New game", _on_new_game]]
	if not OS.has_feature("mobile"):
		entries.append(["quit", "Quit", m._quit])
	for e in entries:
		var b := _button(e[1], e[2], "Go" if e[0] == "resume" else "")
		b.custom_minimum_size = Vector2(200, 46)
		menu_buttons[e[0]] = b
		grid.add_child(b)

	_build_setup()


## Map, difficulty and challenge. They start a new game, so it's only offered between games.
func _build_setup() -> void:
	setup_panel = _panel()
	setup_panel.visible = false
	var box := _column(setup_panel, 10)
	box.custom_minimum_size = Vector2(600, 0)
	var title := _label(18)
	title.text = "New game"
	box.add_child(title)
	map_row = HFlowContainer.new()
	map_row.add_theme_constant_override("h_separation", 6)
	map_row.add_theme_constant_override("v_separation", 6)
	box.add_child(map_row)
	for id in GameData.MAPS:
		var b := _button(str(id).capitalize(), m._on_map.bind(id))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 44)
		map_buttons[id] = b
		map_row.add_child(b)
	var row := _row(6)
	box.add_child(row)
	for id in m.data.difficulty:
		var b := _button(m.data.difficulty[id].name, m._on_difficulty.bind(id))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(70, 44)
		b.tooltip_text = "%d lives, %d%% of the normal wave size" % [int(m.data.difficulty[id].lives), roundi(float(m.data.difficulty[id].budget_mult) * 100)]
		difficulty_buttons[id] = b
		row.add_child(b)
	_spacer(row)
	var twist_lbl := _label(14)
	twist_lbl.text = "Challenge"
	row.add_child(twist_lbl)
	opt_challenge = OptionButton.new()
	opt_challenge.focus_mode = FOCUS_NONE
	opt_challenge.custom_minimum_size = Vector2(170, 44)
	opt_challenge.add_item("None")
	for id in m.data.challenges:
		opt_challenge.add_item(m.data.challenges[id].name)
	opt_challenge.item_selected.connect(m._on_challenge)
	row.add_child(opt_challenge)
	lbl_challenge = _label(12, 600)
	box.add_child(lbl_challenge)
	mod_row = HFlowContainer.new()
	box.add_child(mod_row)
	fill_mods()
	row = _row(8)
	box.add_child(row)
	var make := _button("Map editor", m._show_editor)
	make.tooltip_text = "Draw your own map, check it and play it"
	make.custom_minimum_size = Vector2(0, 48)
	row.add_child(make)
	_spacer(row)
	btn_continue = _button("", m._on_continue)
	btn_continue.tooltip_text = "Starting a wave in a new game replaces this saved one"
	btn_continue.custom_minimum_size = Vector2(0, 48)
	row.add_child(btn_continue)
	btn_play = _button("Play", close_popups, "Go")
	btn_play.icon = Look.icon("start")
	btn_play.custom_minimum_size = Vector2(130, 48)
	btn_play.add_theme_font_size_override("font_size", 18)
	row.add_child(btn_play)


func fill_mods() -> void:
	for c in mod_row.get_children():
		c.queue_free()
	for id in mod_map_buttons:
		mod_map_buttons[id].queue_free()
	mod_map_buttons.clear()
	mod_row.visible = not m.mods_found.is_empty()
	if m.mods_found.is_empty():
		return
	var lbl := _label(14)
	lbl.text = "Mods:"
	mod_row.add_child(lbl)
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
		if mod.id in m.enabled_mods:
			for map in mod.maps:
				var b := _button(str(GameData.load_json(mod.maps[map]).get("name", map)), m._on_map.bind(map))
				b.toggle_mode = true
				b.custom_minimum_size = Vector2(0, 44)
				b.tooltip_text = "A map from %s" % mod.name
				mod_map_buttons[map] = b
				map_row.add_child(b)


# --- Pieces ----------------------------------------------------------------------

func _essences() -> Array:
	return m.data.balance.honeycomb.infuse_cost.keys()


## `width`: wraps at this width.
func _label(font_size: int, width := 0.0) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	if width > 0.0:
		l.custom_minimum_size.x = width
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_constant_override("line_spacing", 0)
	return l


func _button(text: String, cb: Callable, look := "") -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = look
	b.focus_mode = FOCUS_NONE
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	return b


func _icon_button(icon: String, cb: Callable, tip: String, look := "") -> Button:
	var b := _button("", cb, look)
	b.icon = Look.icon(icon)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", 20)
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(44, 44)
	return b


func _close_button(cb: Callable) -> Button:
	var b := _icon_button("close", cb, "Close (Esc)", "Bare")
	b.add_theme_constant_override("icon_max_width", 15)
	b.custom_minimum_size = Vector2(32, 32)
	return b


func _round(cb: Callable, tip: String, paint: Callable) -> Button:
	var b := _button("", cb, "Round")
	b.toggle_mode = true
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(50, 50)
	b.draw.connect(func(): paint.call(b))
	return b


func _chip(row: HBoxContainer, icon: String, tip: String) -> Label:
	var chip := PanelContainer.new()
	chip.theme_type_variation = "ChipBox"
	chip.tooltip_text = tip
	chip.custom_minimum_size = Vector2(0, 36)
	chip.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(chip)
	var inside := _row(5)
	chip.add_child(inside)
	var pic := TextureRect.new()
	pic.texture = Look.icon(icon) if Look.ICONS.has(icon) else Look.icon("star")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.custom_minimum_size = Vector2(19, 19)
	pic.size_flags_vertical = SIZE_SHRINK_CENTER
	pic.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_child(pic)
	var l := _label(16)
	inside.add_child(l)
	return l


func _row(gap: int) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.mouse_filter = MOUSE_FILTER_IGNORE
	r.add_theme_constant_override("separation", gap)
	return r


func _column(parent: Control, gap: int) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.add_theme_constant_override("separation", gap)
	parent.add_child(c)
	return c


func _spacer(row: HBoxContainer) -> void:
	var c := Control.new()
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(c)


func _divider(row: HBoxContainer) -> void:
	var line := ColorRect.new()
	line.color = Look.WOOD
	line.custom_minimum_size = Vector2(2, 34)
	line.size_flags_vertical = SIZE_SHRINK_CENTER
	line.size_flags_horizontal = SIZE_SHRINK_CENTER | SIZE_EXPAND if row == strips.hive else SIZE_SHRINK_CENTER
	line.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(line)


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	add_child(p)
	return p


func _text(canvas: Control, text: String, mid: Vector2, px: int, col := Look.CREAM) -> void:
	var font := get_theme_default_font()
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	canvas.draw_string(font, Vector2(mid.x - w * 0.5, mid.y + px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)


## A picture from the map's sheet, as big as fits in `room` but never enlarged more than `most` times.
func _sprite(canvas: Control, name: String, room: Rect2, most := 1.0, tint := Color.WHITE) -> void:
	if not m.world.has(name):
		canvas.draw_circle(room.get_center(), minf(room.size.x, room.size.y) * 0.35, Look.GOLD * tint)
		return
	_fit(canvas, m.world.sheet, m.world.places[name], room, most, tint)


func _fit(canvas: Control, sheet: Texture2D, src: Rect2, room: Rect2, most: float, tint := Color.WHITE) -> void:
	var s := minf(most, minf(room.size.x / src.size.x, room.size.y / src.size.y))
	canvas.draw_texture_rect_region(sheet, Rect2(room.get_center() - src.size * s * 0.5, src.size * s), src, tint)


func _insect(canvas: Control, type: String, room: Rect2) -> void:
	var p: Dictionary = m.insects.places.get(type, {})
	if p.is_empty():
		canvas.draw_circle(room.get_center(), 7.0, Color(m.battle.enemy_types[type].color))
		return
	var b: Array = p.box
	_fit(canvas, m.insects.sheet, Rect2(p.at[0] + b[0], p.at[1] + b[1], b[2] - b[0], b[3] - b[1]), room, 1.0)


# --- Drawn parts --------------------------------------------------------------------

## The chip fills up as the wave is dealt with.
func _draw_wave_progress() -> void:
	var b = m.battle
	if b.state != "wave":
		return
	var left: float = float(b.spawn_queue.size() + b.enemies.size()) / maxf(1.0, m.wave_size)
	var w := btn_wave.size.x - 24.0
	btn_wave.draw_rect(Rect2(12, btn_wave.size.y - 6, w, 3), Look.WOOD)
	btn_wave.draw_rect(Rect2(12, btn_wave.size.y - 6, w * clampf(1.0 - left, 0.0, 1.0), 3), Look.GOLD)


func _next_list() -> Array:
	var types: Array = news.get("counts", {}).keys()
	types.sort_custom(func(a, b): return news.counts[a] > news.counts[b])
	return types


func _draw_next() -> void:
	if not news.has("counts"):
		return
	var x := 10.0
	var h := btn_next.size.y
	var types := _next_list()
	for t in types.slice(0, _next_shown(types.size())):
		_insect(btn_next, t, Rect2(x, 3, 24, h - 6))
		var text := str(news.counts[t])
		_text(btn_next, text, Vector2(x + 28 + text.length() * 4, h * 0.5), 14)
		x += 34.0 + text.length() * 8.0
	if types.size() > _next_shown(types.size()):
		_text(btn_next, "+%d" % (types.size() - _next_shown(types.size())), Vector2(x + 10, h * 0.5), 13, Look.FAINT)
		x += 24.0
	if news.badge != "":
		var w: float = 12.0 + news.badge.length() * 8.0
		btn_next.draw_style_box(Look.box(Color("#e5484d"), Look.EDGE, 6, 0, 0, 0), Rect2(x + 2, h * 0.5 - 9, w, 18))
		_text(btn_next, news.badge, Vector2(x + 2 + w * 0.5, h * 0.5), 11, Color.WHITE)


func _next_shown(n: int) -> int:
	var most := 3 if compact else 5
	return n if n <= most + 1 and not compact else mini(n, most)


func _next_width() -> float:
	var types := _next_list()
	var w := 20.0
	for t in types.slice(0, _next_shown(types.size())):
		w += 34.0 + str(news.counts[t]).length() * 8.0
	if types.size() > _next_shown(types.size()):
		w += 24.0
	return w + (14.0 + news.badge.length() * 8.0 if news.badge != "" else 0.0)


func _key_badge(b: Button, key: String) -> void:
	if compact:
		return
	var at := Vector2(b.size.x - 7, b.size.y - 7)
	b.draw_style_box(Look.box(Look.EDGE, Look.EDGE, 5, 0, 0, 0), Rect2(at - Vector2(8, 8), Vector2(16, 16)))
	_text(b, key, at, 11)


func _draw_captain(b: Button) -> void:
	_sprite(b, "captain", Rect2(4, 4, b.size.x - 8, b.size.y - 8), 0.95, Color.WHITE if not b.disabled else Color(0.5, 0.5, 0.5))
	if m.battle.has_captain():
		# How close the Captain is to its next level
		var need: float = m.battle.captain_xp_needed()
		var part := 1.0 if need == INF else clampf(m.battle.captain.xp / need, 0.0, 1.0)
		b.draw_arc(b.size * 0.5, b.size.x * 0.5 - 2.0, -PI / 2.0, -PI / 2.0 + TAU * part, 32, Color("#ffe066"), 3.0)
	_key_badge(b, "F")


func _draw_ability(b: Button, id: String) -> void:
	var a: Dictionary = m.battle.abilities[id]
	var mid := b.size * 0.5
	if not m.battle.is_ability_unlocked(id):
		_text(b, "wave", mid - Vector2(0, 7), 10, Look.FAINT)
		_text(b, str(int(a.unlock_wave)), mid + Vector2(0, 6), 14, Look.FAINT)
		return
	var wait: float = m.battle.ability_cd[id]
	var dim := Color.WHITE if wait <= 0.0 else Color(0.45, 0.45, 0.45)
	_sprite(b, ABILITY_ART.get(a.kind, ""), Rect2(8, 8, b.size.x - 16, b.size.y - 16), 3.0, dim)
	if wait > 0.0:
		b.draw_arc(mid, b.size.x * 0.5 - 2.0, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - clampf(wait / maxf(0.1, float(a.cooldown)), 0.0, 1.0)), 32, Look.GOLD, 3.0)
		_text(b, str(ceili(wait)), mid, 17)
	_key_badge(b, a.key)


func _draw_plant() -> void:
	var cost: Dictionary = m.battle.plant_cost()
	_sprite(btn_plant, "sapling", Rect2(4, 5, 24, btn_plant.size.y - 10), 1.2)
	var x := 40.0
	for k in cost:
		btn_plant.draw_texture_rect(Look.icon(k if Look.ICONS.has(k) else "star"), Rect2(x - 8, 5, 16, 16), false)
		_text(btn_plant, str(cost[k]), Vector2(x, 31), 13, Look.CREAM if m.battle.essence.get(k, 0) >= cost[k] else Look.BAD)
		x += 26.0


func _price(b: Button, cost: int, y: float, px: int) -> void:
	var text := str(cost)
	var w := px * 0.62 * text.length() + px + 2.0
	var x := (b.size.x - w) * 0.5
	b.draw_texture_rect(Look.icon("wax"), Rect2(x, y - px * 0.5, px, px), false)
	_text(b, text, Vector2(x + px + 2.0 + (w - px - 2.0) * 0.5, y), px, Look.CREAM if m.battle.wax >= cost else Look.BAD)


func _draw_caste(b: Button, caste: String) -> void:
	var can: bool = m.battle.is_caste_open(caste)
	_sprite(b, caste, Rect2(2, 1, b.size.x - 4, b.size.y - 17), 1.0, Color.WHITE if can else Color(0.3, 0.3, 0.3))
	_price(b, m.battle.hive_cost(caste), b.size.y - 10, 11 if compact else 13)


func _draw_colony(b: Button, id: String) -> void:
	var ct: Dictionary = m.battle.colony_types[id]
	var cost: int = m.battle.colony_cost(id)
	_text(b, ct.name, Vector2(b.size.x * 0.5, b.size.y * 0.27), 12 if compact else 14)
	var most := int(ct.max_level)
	if cost >= 0:
		_price(b, cost, b.size.y * 0.7, 13)
	var have := int(m.battle.colony[id])
	var text := ("%d/%d" % [have, most]) if most > 0 else str(have)
	_text(b, text if cost >= 0 else text + " done", Vector2(b.size.x * (0.82 if cost >= 0 else 0.5), b.size.y * 0.7), 11, Look.FAINT)


func _draw_pips() -> void:
	if mode() != "hive":
		return
	var h: Dictionary = m.battle.hives[m.selected_tree]
	for k in int(m.battle.max_level()):
		pips.draw_circle(Vector2(6 + k * 10, pips.size.y * 0.5 + 1.0), 3.5, Color("#ffe066") if k < h.level else Look.WOOD)


# --- The honeycomb --------------------------------------------------------------------

func cell_center(cell: int) -> Vector2:
	return hex_ctl.size / 2.0 + Honeycomb.POSITIONS[cell] * hex_r * sqrt(3.0)


## The cell at p, or the nearest one to a near miss.
func _cell_at(p: Vector2) -> int:
	if mode() != "hive":
		return -1
	var best := -1
	var best_d := hex_r * 1.35
	for cell in m.battle.hives[m.selected_tree].cells.size():
		var d := cell_center(cell).distance_to(p)
		if d < best_d:
			best_d = d
			best = cell
	return best


## The groups of cells essence `kind` could turn into a special now, whether or not there's enough of it.
func open_groups(tree: int, kind: String) -> Array:
	var b = m.battle
	return Honeycomb.all_clusters(b.hives[tree].cells).filter(func(g):
		return g.size() >= int(b.cfg.honeycomb.infuse_min_cluster) and b.specials.has(b.hives[tree].cells[g[0]] + "_" + kind) \
			and not g.any(func(c): return b.infusion_at(tree, c) >= 0))


## What a click on `cell` with `with` (a honey color, an essence, or "" to empty it) would do:
## {cells: those it changes, text, ok: whether it can be done, breaks: whether a special is lost}
func affected(tree: int, cell: int, with: String) -> Dictionary:
	var b = m.battle
	var h: Dictionary = b.hives[tree]
	var now: String = h.cells[cell]
	if with in b.essence_kinds():
		var group := Honeycomb.cluster_cells(h.cells, cell)
		var why: String = b.infuse_problem(tree, cell, with)
		if why != "":
			return {"cells": group if not group.is_empty() else [cell], "text": why, "ok": false, "breaks": false}
		var id := now + "_" + with
		return {"cells": group, "text": b.describe_special(id), "ok": true, "breaks": false}
	var special: int = b.infusion_at(tree, cell)
	if now == with:
		return {"cells": Honeycomb.cluster_cells(h.cells, cell), "text": "" if now == "" else "Already %s" % str(b.honey_types[now].name).to_lower(), "ok": false, "breaks": false}
	if with != "" and h.pollen[with] < b.cell_cost():
		return {"cells": [cell], "text": "Needs %d %s pollen" % [b.cell_cost(), str(b.honey_types[with].name).to_lower()], "ok": false, "breaks": false}
	if special >= 0:
		return {"cells": h.infusions[special].cells.duplicate(), "text": "This breaks %s" % b.specials[h.infusions[special].special].name, "ok": true, "breaks": true}
	if with == "":
		return {"cells": [cell], "text": "Empties this cell", "ok": true, "breaks": false}
	var after: Array = h.cells.duplicate()
	after[cell] = with
	var joined := Honeycomb.cluster_cells(after, cell)
	var honey := Honeycomb.analyze(after, b.cfg.honeycomb.cluster_tiers)
	var word: String = EFFECT_WORDS.get(b.honey_types[with].effect, b.honey_types[with].name)
	var text := "%d pollen" % b.cell_cost()
	if honey.center != h.honey.center:
		text = "Attack becomes %s" % word
	elif 0 in joined and honey.tier > h.honey.tier:
		text = "Stronger %s: %d joined" % [word, joined.size()]
	elif joined.size() > 1:
		text = "Joins %d %s cells" % [joined.size() - 1, str(b.honey_types[with].name).to_lower()]
	return {"cells": joined, "text": text, "ok": true, "breaks": false}


func _hex_points(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 6:
		pts.append(c + Vector2.from_angle(deg_to_rad(30.0 + 60.0 * k)) * r)
	return pts


## A line around a group of cells, leaving out the sides they share.
func _outline(cells: Array, col: Color, width: float) -> void:
	for cell in cells:
		var c := cell_center(cell)
		for k in 6:
			var way := Vector2.from_angle(deg_to_rad(60.0 * k))
			var there: Vector2 = Honeycomb.POSITIONS[cell] + way
			if cells.any(func(o): return Honeycomb.POSITIONS[o].distance_to(there) < 0.1):
				continue
			var a := c + Vector2.from_angle(deg_to_rad(60.0 * k - 30.0)) * hex_r
			var b := c + Vector2.from_angle(deg_to_rad(60.0 * k + 30.0)) * hex_r
			hex_ctl.draw_line(a, b, col, width)
			hex_ctl.draw_circle(a, width * 0.5, col)
			hex_ctl.draw_circle(b, width * 0.5, col)


func _draw_honeycomb() -> void:
	if mode() != "hive":
		return
	var tree: int = m.selected_tree
	var b = m.battle
	var h: Dictionary = b.hives[tree]
	var infusing: bool = brush in b.essence_kinds()
	var groups: Array = open_groups(tree, brush) if infusing else []
	var lit := {}
	for g in groups:
		for c in g:
			lit[c] = true
	for cell in h.cells.size():
		var c := cell_center(cell)
		var color: String = h.cells[cell]
		var fill := Look.DEEP if color == "" else Color(b.honey_types[color].color)
		if infusing and not lit.has(cell):
			fill = fill.darkened(0.55)  # essence can't do anything here
		hex_ctl.draw_colored_polygon(_hex_points(c, hex_r - 0.5), Look.GOLD if cell == 0 else Look.EDGE)
		hex_ctl.draw_colored_polygon(_hex_points(c, hex_r - (3.0 if cell == 0 else 2.0)), fill)
		if color != "":
			hex_ctl.draw_colored_polygon(_hex_points(c - Vector2(0, hex_r * 0.1), hex_r * 0.6), Color(1, 1, 1, 0.13))
	for inf in h.infusions:
		_outline(inf.cells, Color(1, 1, 1, 0.85), 2.0)
		var kind: String = inf.special.get_slice("_", 1)
		for cell in inf.cells:
			if Look.ICONS.has(kind):
				var s := hex_r * 0.75
				hex_ctl.draw_texture_rect(Look.icon(kind), Rect2(cell_center(cell) - Vector2(s, s) * 0.5, Vector2(s, s)), false)
			else:
				_text(hex_ctl, kind.left(1), cell_center(cell), 13)
	# Shared edges: gold where two specials fuse, the combo's color where two honeys react
	for cell in h.cells.size():
		for n in Honeycomb.NEIGHBORS[cell]:
			if n <= cell or n >= h.cells.size():
				continue
			var a: String = h.cells[cell]
			var o: String = h.cells[n]
			if a == "" or o == "" or a == o:
				continue
			var key := (a + "+" + o) if a < o else (o + "+" + a)
			var fused: bool = b.infusion_at(tree, cell) >= 0 and b.infusion_at(tree, n) >= 0
			var mid := (cell_center(cell) + cell_center(n)) / 2.0
			var perp := (cell_center(n) - cell_center(cell)).normalized().orthogonal() * (hex_r * 0.5)
			if fused:
				hex_ctl.draw_line(mid - perp * 1.1, mid + perp * 1.1, Color("#ffe066"), 8.0)
			if b.combos.has(key):
				hex_ctl.draw_line(mid - perp, mid + perp, Color(b.combos[key].color), 4.0)
	# What a click would change
	var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 220.0)
	for g in groups:
		_outline(g, Color(1.0, 0.93, 0.6, 0.35 + 0.45 * beat), 3.0)
	var at := hover_cell
	if at < 0 and not asked.is_empty() and asked[0] == tree and asked[1] == brush:
		at = asked[2][0]
	if at >= 0 and at < h.cells.size():
		var what := affected(tree, at, brush)
		var col := Look.BAD if what.breaks or not what.ok else Color.WHITE
		if what.ok:
			var tint := Color.WHITE if brush == "" or infusing or what.breaks else Color(b.honey_types[brush].color).lightened(0.35)
			for cell in what.cells:
				hex_ctl.draw_colored_polygon(_hex_points(cell_center(cell), hex_r - 1.5), Color(col if what.breaks else tint, 0.2 + 0.2 * beat))
		_outline(what.cells, col, 3.5)


## The glow is animated, so while there is one the honeycomb is drawn 20 times a second.
func pulse(delta: float) -> void:
	beat_t -= delta
	if beat_t <= 0.0 and hive_card.visible and hex_ctl.visible and (hover_cell >= 0 or brush in m.battle.essence_kinds()):
		beat_t = 0.05
		hex_ctl.queue_redraw()


func _on_hex_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover_cell = _cell_at(event.position)
	elif event is InputEventMouseButton and event.pressed:
		var cell := _cell_at(event.position)
		if cell < 0 or mode() != "hive" or not event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			return
		var with := "" if event.button_index == MOUSE_BUTTON_RIGHT else brush
		hover_cell = cell
		if compact and with in m.battle.essence_kinds():
			# No pointer to show it first, so the first tap does
			var what := affected(m.selected_tree, cell, with)
			var ask := [m.selected_tree, with, what.cells]
			if what.ok and asked != ask:
				asked = ask
				return
		asked = []
		m._on_cell(cell, with)
		if compact:
			hover_cell = -1


# --- Clicks ------------------------------------------------------------------------------

func _set_brush(id: String) -> void:
	brush = id
	asked = []
	card_page = "comb"


func _on_pick(caste: String) -> void:
	pick = caste


func _on_colony_pick(id: String) -> void:
	colony_pick = id


func _toggle_page(page: String) -> void:
	card_page = "comb" if card_page == page else page


## Selling can't be undone, so it takes two clicks.
func _on_sell() -> void:
	if selling:
		m._on_sell()
	selling = not selling


func _on_new_game() -> void:
	if m.battle.wave > 0 and m.battle.is_active() and not leaving:
		leaving = true
		return
	if m.battle.wave > 0:
		m._new_battle()
	open_setup()


func open_menu() -> void:
	leaving = false
	setup_panel.visible = false
	menu_panel.visible = true


func open_setup() -> void:
	if m.battle.wave > 0:
		m._new_battle()
	menu_panel.visible = false
	setup_panel.visible = true


func close_popups() -> void:
	menu_panel.visible = false
	setup_panel.visible = false
	leaving = false


## Closes the topmost thing that's open. False if there was nothing.
func go_back() -> bool:
	if is_paused():
		close_popups()
	elif summary_panel.visible:
		summary_panel.visible = false
	elif news_open:
		news_open = false
	elif mode() == "colony":
		colony_open = false
	else:
		return false
	return true


## Called when another tree is picked, or none.
func picked() -> void:
	selling = false
	asked = []
	hover_cell = -1
	card_page = "comb"
	colony_open = false
	news_open = false


# --- Showing the battle -------------------------------------------------------------------

func refresh() -> void:
	var b = m.battle
	lbl_lives.text = str(b.lives)
	lbl_wax.text = str(b.wax)
	for k in essence_labels:
		essence_labels[k].text = str(b.essence.get(k, 0))
	btn_wave.text = "Wave %d" % b.wave if b.endless else "%d/%d" % [b.wave, b.stage_waves()]
	btn_wave.tooltip_text = "Wave %d of %d" % [b.wave, b.stage_waves()]
	if b.state == "wave":
		btn_wave.tooltip_text += ": %d still to come, %d on the path" % [b.spawn_queue.size(), b.enemies.size()]
	btn_wave.custom_minimum_size = Vector2(76, 36)
	btn_wave.queue_redraw()
	_refresh_next()
	btn_pause.icon = Look.icon("play" if m.paused else "pause")
	btn_pause.disabled = b.state != "wave"
	btn_speed.text = "%dx" % m.speed

	var now := mode()
	for id in strips:
		strips[id].visible = id == now
	match now:
		"main":
			_refresh_main()
		"build":
			_refresh_build()
		"hive":
			_refresh_hive()
		"colony":
			_refresh_colony()
		"act":
			lbl_act.text = m.act_text()
	_refresh_popups()
	place()


func _refresh_next() -> void:
	var b = m.battle
	var n: int = b.wave + 1
	btn_next.visible = b.is_active() and (b.endless or n <= b.stage_waves())
	if not btn_next.visible:
		news_open = false
		return
	# Building the whole next wave is slow, so only do it when the wave changes
	if news.get("for") == n:
		return
	var fresh: String = m._describe_new(n)
	news = {"for": n, "counts": b.wave_counts(n), "text": m._describe_wave(n) + ("\n\n" + fresh if fresh != "" else ""), "badge": ""}
	for word in ["BOSS", "CHAMPION", "NEW", "MAP"]:
		if word + ":" in fresh:
			news.badge = {"CHAMPION": "CHAMP"}.get(word, word)
			break
	btn_next.custom_minimum_size = Vector2(_next_width(), 36)
	btn_next.queue_redraw()


func _refresh_main() -> void:
	var b = m.battle
	btn_captain.visible = b.has_captain()
	btn_captain.disabled = not b.is_active()
	btn_captain.set_pressed_no_signal(false)
	btn_captain.queue_redraw()
	for id in ability_buttons:
		var btn: Button = ability_buttons[id]
		btn.visible = bool(b.cfg.rules.abilities)
		btn.disabled = not b.is_active() or not b.is_ability_unlocked(id) or b.ability_cd[id] > 0.0
		btn.set_pressed_no_signal(false)
		btn.queue_redraw()
	btn_editor.visible = not m.custom_map.is_empty()
	btn_plant.disabled = not b.is_active()
	btn_plant.queue_redraw()
	btn_colony.disabled = not b.is_active()
	btn_start.visible = b.state != "wave"
	btn_start.disabled = not b.offer.is_empty()
	match b.state:
		"won":
			btn_start.text = "Keep going"
		"lost":
			btn_start.text = "New game"
		_:
			btn_start.text = "Next wave" if b.wave > 0 else "Start"
			if m.auto_next and b.wave > 0:
				btn_start.text = "Next in %d" % ceili(m.AUTO_SECONDS - m.auto_t)


func _refresh_build() -> void:
	var b = m.battle
	for caste in build_buttons:
		build_buttons[caste].set_pressed_no_signal(caste == pick)
		build_buttons[caste].queue_redraw()
	lbl_build.text = b.castes[pick].name
	lbl_build_text.text = b.castes[pick].desc
	btn_build.text = str(b.hive_cost(pick)) if compact else "Build  %d" % b.hive_cost(pick)
	if compact:
		btn_build.text = "Build %d" % b.hive_cost(pick)
	btn_build.disabled = not b.can_build(m.selected_tree, pick)


func _refresh_hive() -> void:
	var b = m.battle
	var i: int = m.selected_tree
	var h: Dictionary = b.hives[i]
	var full: bool = h.cells.size() > Honeycomb.CELLS
	hex_r = (22.0 if compact else 26.0) if full else (26.0 if compact else 32.0)
	var span := Vector2(5, 3) if full else Vector2(3, 1.5)
	hex_ctl.custom_minimum_size = Vector2(span.x * sqrt(3.0) * hex_r, (8.0 if full else 5.0) * hex_r) + Vector2(8, 6)
	lbl_hive.text = b.gods[h.god].name if h.god != "" else b.castes[h.caste].name
	pips.queue_redraw()
	var choices: Array = b.mastery_choices(i)
	btn_master.visible = not choices.is_empty()
	if choices.is_empty() and card_page == "mastery":
		card_page = "comb"
	hex_ctl.visible = card_page == "comb"
	lbl_effects.visible = card_page == "comb"
	info_scroll.visible = card_page == "info"
	master_box.visible = card_page == "mastery"
	if card_page == "info":
		lbl_info.text = m._describe_hive(i)
	for k in choices.size():
		master_buttons[k].text = "%s (%d wax)\n%s" % [choices[k].name, b.mastery_cost(), choices[k].desc]
		master_buttons[k].disabled = not b.can_master(i, k)
	_refresh_caption(i)
	hex_ctl.queue_redraw()

	for id in brush_buttons:
		var btn: Button = brush_buttons[id]
		btn.set_pressed_no_signal(id == brush)
		if id in b.essence_kinds():
			var cost: int = b.infuse_cost(id)
			btn.text = str(cost)
			btn.modulate.a = 1.0 if b.essence.get(id, 0) >= cost else 0.45
			btn.tooltip_text = "%s essence: you have %d. Turns a group of joined same-color cells into a special for %d" % [id, b.essence.get(id, 0), cost]
		elif id != "":
			btn.text = str(int(h.pollen[id]))
			btn.modulate.a = 1.0 if h.pollen[id] >= b.cell_cost() else 0.45
	var uc: int = b.upgrade_cost(i)
	btn_upgrade.text = ("%d" if compact else "Upgrade  %d") % uc if uc >= 0 else "Max"
	btn_upgrade.disabled = not b.can_upgrade(i)
	btn_target.visible = not b.is_aimed(i)
	btn_target.text = str(h.targeting).capitalize()
	btn_aim.visible = b.is_aimed(i)
	btn_sell.text = "+%d?" % b.sell_value(i) if selling else "Sell"
	btn_sell.disabled = not b.is_active()


## The line under the honeycomb: what the pointed-at cells would become, or what the hive does.
func _refresh_caption(i: int) -> void:
	var b = m.battle
	var h: Dictionary = b.hives[i]
	var col := Look.CREAM
	var text := ""
	var at := hover_cell
	var asking: bool = not asked.is_empty() and asked[0] == i and asked[1] == brush
	if at < 0 and asking:
		at = asked[2][0]
	if at >= 0 and at < h.cells.size():
		var what := affected(i, at, brush)
		text = what.text + (". Tap again" if asking else "")
		if what.breaks or not what.ok:
			col = Look.BAD
	elif brush in b.essence_kinds():
		text = "Pick a glowing group" if not open_groups(i, brush).is_empty() else \
			"%s needs %d joined cells of one color" % [brush, int(b.cfg.honeycomb.infuse_min_cluster)]
	if text == "":
		text = _effects_text(i)
		col = Look.CREAM
		if h.stun_t > 0.0 or b.web_mult(i) < 1.0 or _is_starved(i):
			col = Look.BAD
	lbl_effects.text = text
	lbl_effects.self_modulate = col


func _is_starved(i: int) -> bool:
	var c: Dictionary = m.battle.caste_of(i)
	return c.has("pollen_cost") and m.battle.hives[i].pollen.values().max() < float(c.pollen_cost)


func _effects_text(i: int) -> String:
	var b = m.battle
	var h: Dictionary = b.hives[i]
	if h.stun_t > 0.0:
		return "Stopped for %d s" % ceili(h.stun_t)
	if b.web_mult(i) < 1.0:
		return "Webbed for %d s" % ceili(h.web_t)
	if _is_starved(i):
		return "Out of pollen: weak stings"
	if h.honey.center == "":
		return "Fill the center cell to choose an attack"
	var parts: Array = [EFFECT_WORDS.get(b.honey_types[h.honey.center].effect, "")]
	for inf in h.infusions:
		parts.append(b.specials[inf.special].name)
	for key in h.honey.borders:
		if b.combos.has(key):
			parts.append(b.combos[key].name)
	return "  •  ".join(parts)


func _refresh_colony() -> void:
	var b = m.battle
	if not colony_buttons.has(colony_pick):
		colony_pick = colony_buttons.keys()[0]
	for id in colony_buttons:
		colony_buttons[id].set_pressed_no_signal(id == colony_pick)
		colony_buttons[id].queue_redraw()
	var cost: int = b.colony_cost(colony_pick)
	lbl_colony.text = b.colony_types[colony_pick].desc
	btn_buy.text = str(cost) if cost >= 0 else "Done"
	btn_buy.disabled = not b.can_buy_colony(colony_pick)
	var perks: Array = []
	if b.has_captain():
		perks.append("Captain: level %d, %.0f damage" % [b.captain.level + 1, b.captain_damage()])
	if not b.gifts.is_empty():
		perks.append("Gifts: " + ", ".join(b.gifts.map(func(id): return b.gift_types[id].name)))
	lbl_perks.text = "\n".join(perks)
	lbl_perks.visible = not perks.is_empty()


func _refresh_popups() -> void:
	var b = m.battle
	var now := mode()
	var i: int = m.selected_tree
	build_card.visible = now == "build"
	hive_card.visible = now == "hive"
	colony_card.visible = now == "colony"
	gift_panel.visible = not b.offer.is_empty() and m.help == null and not is_paused()
	shade.visible = gift_panel.visible or is_paused()
	for k in gift_buttons.size():
		gift_buttons[k].visible = k < b.offer.size()
		if k < b.offer.size():
			var g: Dictionary = b.gift_types[b.offer[k]]
			gift_buttons[k].text = "%s\n\n%s" % [g.name, g.desc]

	var side := ""
	if not m._inspected().is_empty():
		side = m._describe_enemy(m._inspected())
	elif i >= 0 and not b.hives.has(i) and not b.is_tree_ready(i):
		side = "This sapling can hold a hive from wave %d." % b.tree_ready[i]
	elif news_open and news.has("text"):
		side = "Wave %d: %s" % [news.for, news.text]
	side_panel.visible = side != ""
	if lbl_side.text != side:
		lbl_side.text = side

	toast.visible = m.message_time > 0.0 and m.message != ""
	lbl_toast.text = m.message

	if menu_panel.visible:
		menu_buttons.sound.visible = m.sound != null
		if m.sound != null:
			menu_buttons.sound.text = "Sound: " + m.sound.level_name()
		menu_buttons.auto.text = "Auto waves: " + ("on" if m.auto_next else "off")
		menu_buttons.tips.text = "Tips: " + ("off" if m.profile.tips.has("off") else "on")
		menu_buttons.size.text = "Large buttons: " + ("on" if compact else "off")
		menu_buttons["new"].text = "End this game?" if leaving else "New game"
	if setup_panel.visible:
		_refresh_setup()


func _refresh_setup() -> void:
	var b = m.battle
	for id in map_buttons:
		var best := int(m.records.get(m._record_key(id), 0))
		map_buttons[id].set_pressed_no_signal(id == m.map_id)
		map_buttons[id].text = str(id).capitalize() + (" (%d)" % best if best > 0 else "")
		map_buttons[id].tooltip_text = "Best wave held: %d" % best
	for id in mod_map_buttons:
		mod_map_buttons[id].set_pressed_no_signal(id == m.map_id)
	for id in difficulty_buttons:
		difficulty_buttons[id].set_pressed_no_signal(id == m.difficulty)
	var twists: Array = m.data.challenges.keys()
	if opt_challenge.selected != twists.find(m.challenge) + 1:
		opt_challenge.select(twists.find(m.challenge) + 1)
	for k in twists.size():
		# A star for each challenge won on this map and difficulty
		var won: bool = int(m.records.get(m._record_key(m.map_id, twists[k]), 0)) >= b.stage_waves()
		var label: String = m.data.challenges[twists[k]].name + (" ★" if won else "")
		if opt_challenge.get_item_text(k + 1) != label:
			opt_challenge.set_item_text(k + 1, label)
	lbl_challenge.visible = m.challenge != ""
	if m.challenge != "":
		lbl_challenge.text = m.data.challenges[m.challenge].desc
	btn_continue.visible = b.wave == 0 and not m.saved.is_empty()
	if btn_continue.visible:
		btn_continue.text = "Continue: %s, wave %d" % [str(m.saved.map).capitalize(), int(m.saved.battle.wave) + 1]


## Puts everything where it belongs in the window.
func place() -> void:
	var s := get_viewport_rect().size
	var edge := NOTCH if compact else 14.0
	for k in bars.size():
		bars[k].position = Vector2(0, 0 if k == 0 else s.y - BOTTOM)
		bars[k].size = Vector2(s.x, TOP if k == 0 else BOTTOM)
	var widths: Array = top_rows.map(func(r): return r.get_combined_minimum_size().x)
	var top_y := 5.0 if compact else 7.0
	for k in 3:
		top_rows[k].size = Vector2(widths[k], 44)
	top_rows[0].position = Vector2(edge, top_y)
	top_rows[2].position = Vector2(s.x - edge - widths[2], top_y)
	# In the middle if there's room, or else between the other two
	top_rows[1].position = Vector2(clampf((s.x - widths[1]) * 0.5, edge + widths[0] + 8.0, maxf(edge + widths[0] + 8.0, s.x - edge - widths[2] - widths[1] - 8.0)), top_y)

	var now := mode()
	var bare := not compact or now == "main"
	if strip_box.get_meta("bare", null) != bare:  # a new style lays everything out again
		strip_box.set_meta("bare", bare)
		strip_box.add_theme_stylebox_override("panel", StyleBoxEmpty.new() if bare else Look.box(Look.PANEL, Look.WOOD, 10, 6, 5))
	if compact:
		strip_box.position = Vector2(edge - (0.0 if bare else 4.0), s.y - 70.0)
		strip_box.size = Vector2(s.x - edge * 2.0 + (0.0 if bare else 8.0), 62)
	else:
		strip_box.position = Vector2(edge, s.y - BOTTOM + 4.0)
		strip_box.size = Vector2(s.x - edge * 2.0, BOTTOM - 8.0)

	var room := free_area()
	for card in [build_card, hive_card]:
		if card.visible:
			_beside(card, m.to_screen(m.battle.trees[m.selected_tree]), room)
	if colony_card.visible:
		colony_card.size = Vector2.ZERO
		var c := colony_card.get_combined_minimum_size()
		colony_card.position = Vector2(room.get_center().x - c.x * 0.5, room.end.y - c.y)
	side_panel.size = Vector2.ZERO
	var side := side_panel.get_combined_minimum_size()
	side_panel.position = Vector2(room.end.x - side.x, room.position.y)
	tip_panel.size = Vector2.ZERO
	tip_panel.position = room.position
	toast.size = Vector2.ZERO
	var t := toast.get_combined_minimum_size()
	toast.position = Vector2((s.x - t.x) * 0.5, room.position.y + m.boss_bars * 22.0 * m.view.scale.x)
	for card in [build_card, hive_card, side_panel, tip_panel]:
		if card.visible and Rect2(card.position, card.size).intersects(Rect2(toast.position, t)):  # to the roomier side
			toast.position.x = room.position.x if card.position.x + card.size.x * 0.5 > s.x * 0.5 else room.end.x - t.x
	lbl_goal.size = Vector2(s.x * 0.6, 0)
	lbl_goal.position = Vector2(s.x * 0.2, room.position.y + 70.0)
	for p in [summary_panel, gift_panel, menu_panel, setup_panel]:
		if p.visible:
			p.size = Vector2.ZERO
			var want: Vector2 = p.get_combined_minimum_size()
			p.position = ((s - want) * 0.5).max(Vector2(4, 4))


## Puts a card on the side of the tree with more room, without covering it.
func _beside(card: Control, at: Vector2, room: Rect2) -> void:
	card.size = Vector2.ZERO
	var want := card.get_combined_minimum_size()
	var gap: float = 36.0 * m.view.scale.x
	var x := at.x + gap if at.x < room.get_center().x else at.x - gap - want.x
	card.position = Vector2(clampf(x, room.position.x, maxf(room.position.x, room.end.x - want.x)),
		clampf(at.y - want.y * 0.5, room.position.y, maxf(room.position.y, room.end.y - want.y)))
