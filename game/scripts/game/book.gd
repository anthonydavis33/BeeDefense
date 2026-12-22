## A full-window overlay of pages with a tab for each: the base of the help and the field guide.
extends ColorRect

signal closed

const Look = preload("res://scripts/game/look.gd")

var m  ## main.gd
var compact := false
var tabs: Dictionary = {}  ## page name -> its button
var pages: Dictionary = {}  ## page name -> its scroll area
var _tab_row: HBoxContainer
var _box: VBoxContainer
var _close: Button


func start(main_node, title: String) -> void:
	m = main_node
	compact = m.hud.compact
	theme = Look.theme(13 if compact else 15)
	color = Color(0.05, 0.03, 0.01, 0.75)
	set_anchors_preset(PRESET_FULL_RECT)
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var edge := MarginContainer.new()
	edge.set_anchors_preset(PRESET_FULL_RECT)
	for side in ["left", "right"]:
		edge.add_theme_constant_override("margin_" + side, 48 if compact else 90)
	for side in ["top", "bottom"]:
		edge.add_theme_constant_override("margin_" + side, 8 if compact else 36)
	add_child(edge)
	var panel := PanelContainer.new()
	edge.add_child(panel)
	_box = m.hud._column(panel, 8 if compact else 14)
	_tab_row = m.hud._row(6 if compact else 8)
	_box.add_child(_tab_row)
	if not compact:
		var l: Label = m.hud._label(24)
		l.text = title
		_tab_row.add_child(l)
		m.hud._spacer(_tab_row)


func add_page(name: String, page: Control) -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(page)
	_box.add_child(scroll)
	var b: Button = m.hud._button(name, show_page.bind(name))
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(76 if compact else 96, 44)
	_tab_row.add_child(b)
	tabs[name] = b
	pages[name] = scroll


func add_text(name: String, text: String) -> void:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.mouse_filter = MOUSE_FILTER_PASS
	l.add_theme_constant_override("line_separation", 3)
	l.text = text
	add_page(name, l)


## Rows of [title, text, paint(canvas, room), dim] in two columns, each with a picture
func add_entries(name: String, rows: Array) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 10)
	var px := 42.0 if compact else 56.0
	for r in rows:
		var row: HBoxContainer = m.hud._row(10)
		row.size_flags_horizontal = SIZE_EXPAND_FILL
		grid.add_child(row)
		var pic := Control.new()
		pic.custom_minimum_size = Vector2(px, px)
		pic.mouse_filter = MOUSE_FILTER_PASS
		var paint: Callable = r[2]
		pic.draw.connect(func(): paint.call(pic, Rect2(0, 0, px, px)))
		row.add_child(pic)
		var words: VBoxContainer = m.hud._column(row, 0)
		words.size_flags_horizontal = SIZE_EXPAND_FILL
		for k in 2:
			var l: Label = m.hud._label((14 if compact else 16) if k == 0 else (12 if compact else 14), 100)
			l.text = r[k]
			l.add_theme_color_override("font_color", Look.FAINT if r[3] or k == 1 else Look.GOLD)
			words.add_child(l)
	add_page(name, grid)


func finish(note := "") -> void:
	m.hud._spacer(_tab_row)
	_close = m.hud._close_button(func(): closed.emit())
	_close.custom_minimum_size = Vector2(44, 44)
	_tab_row.add_child(_close)
	if note != "":
		var l: Label = m.hud._label(11 if compact else 13, 100)
		l.text = note
		l.add_theme_color_override("font_color", Look.FAINT)
		_box.add_child(l)
	show_page(tabs.keys()[0])


func show_page(name: String) -> void:
	for id in tabs:
		tabs[id].set_pressed_no_signal(id == name)
		pages[id].visible = id == name


func close_button() -> Button:
	return _close


static func head(text: String) -> String:
	return "[color=#f2b632][b]%s[/b][/color]\n" % text
