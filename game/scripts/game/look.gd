## The game's look for buttons, panels and small icons. hud.gd builds everything from these.
extends RefCounted

const BAR := Color("#2a1d12")
const PANEL := Color("#3a2817")
const WOOD := Color("#6b4a28")
const LIGHT := Color("#8f673b")
const DEEP := Color("#4a3219")
const WELL := Color("#20150c")
const EDGE := Color("#1c120a")
const CREAM := Color("#fff1d0")
const FAINT := Color("#c9b48c")
const GOLD := Color("#f2b632")
const INK := Color("#2a1a08")  ## text on gold
const BAD := Color("#ff7a5c")

const ICON_PX := 96  ## icons are drawn this big once and shown smaller
## 20 x 20 drawings
const ICONS := {
	"lives": '<path fill="#e5484d" stroke="#1c120a" stroke-width="1.2" d="M10 17.5 2.5 10a4.4 4.4 0 0 1 7.5-5 4.4 4.4 0 0 1 7.5 5z"/>',
	"wax": '<path fill="#f2b632" stroke="#1c120a" stroke-width="1.2" d="m10 2 7 4v8l-7 4-7-4V6z"/>',
	"wax_light": '<path fill="#fff1d0" stroke="#1c120a" stroke-width="1.2" d="m10 2 7 4v8l-7 4-7-4V6z"/>',
	"Fang": '<path fill="#ffe9c7" stroke="#1c120a" stroke-width="1.2" d="M5 2h10c0 7-2 12-5 16C7 14 5 9 5 2z"/>',
	"Shell": '<g stroke="#1c120a" stroke-width="1.2"><path fill="#7fb2c9" d="M2 15a8 9 0 0 1 16 0z"/><path fill="none" d="M10 6v9M6 8l1 7M14 8l-1 7"/></g>',
	"Wing": '<path fill="#d9ecff" stroke="#1c120a" stroke-width="1.2" d="M2 16C2 7 9 3 18 3c0 4-2 6-4 7 0 2-2 3-4 4-1 2-5 2-8 2z"/>',
	"menu": '<path fill="#fff1d0" d="M3 4h14v2.6H3zM3 8.7h14v2.6H3zM3 13.4h14V16H3z"/>',
	"pause": '<path fill="#fff1d0" d="M5 3h4v14H5zM11 3h4v14h-4z"/>',
	"play": '<path fill="#fff1d0" d="m5 3 12 7-12 7z"/>',
	"start": '<path fill="#2a1a08" d="m5 3 12 7-12 7z"/>',
	"up": '<path fill="#2a1a08" d="m10 3 7 8h-4v6H7v-6H3z"/>',
	"close": '<path fill="none" stroke="#fff1d0" stroke-width="3" stroke-linecap="round" d="m5 5 10 10M15 5 5 15"/>',
	"erase": '<path fill="#e9b7a5" stroke="#1c120a" stroke-width="1.2" d="m8 3 9 7-6 7H7l-4-4z"/>',
	"info": '<g fill="#fff1d0"><circle cx="10" cy="4.5" r="2"/><path d="M7 8h5v7h2v2.5H6V15h2v-4.500H7z"/></g>',
	"star": '<path fill="#ffe066" stroke="#1c120a" stroke-width="1" d="m10 1.500 2.600 5.500 6 .8-4.400 4.200 1.100 6-5.300-2.900L4.700 18l1.100-6L1.400 7.800l6-.8z"/>',
}

static var _icons: Dictionary = {}


static func icon(name: String) -> Texture2D:
	if not _icons.has(name):
		var img := Image.new()
		img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20">%s</svg>' % ICONS[name], ICON_PX / 20.0)
		img.generate_mipmaps()
		_icons[name] = ImageTexture.create_from_image(img)
	return _icons[name]


static func box(fill: Color, edge := EDGE, radius := 9, side := 10.0, top := 4.0, border := 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.content_margin_left = side
	s.content_margin_right = side
	s.content_margin_top = top
	s.content_margin_bottom = top
	return s


static func theme(font_size: int) -> Theme:
	var t := Theme.new()
	t.default_font_size = font_size
	t.set_color("font_color", "Label", CREAM)
	t.set_color("default_color", "RichTextLabel", CREAM)
	t.set_font_size("normal_font_size", "RichTextLabel", font_size)
	t.set_font_size("bold_font_size", "RichTextLabel", font_size)
	var panel := box(PANEL, WOOD, 10, 12.0, 10.0)
	panel.shadow_color = Color(EDGE, 0.7)
	panel.shadow_size = 3
	t.set_stylebox("panel", "PanelContainer", panel)
	_buttons(t, "Button", WOOD, CREAM, 9)
	_buttons(t, "OptionButton", WOOD, CREAM, 9)
	for kind in [["Go", GOLD, INK, 9], ["Round", WOOD, CREAM, 40], ["Tile", BAR, CREAM, 8], ["Dark", DEEP, CREAM, 9]]:
		t.set_type_variation(kind[0], "Button")
		_buttons(t, kind[0], kind[1], kind[2], kind[3])
	t.set_type_variation("Chip", "Button")
	for state in ["normal", "hover", "pressed", "disabled"]:
		t.set_stylebox(state, "Chip", box(Color(WELL, 0.88) if state != "hover" else Color(DEEP, 0.95), EDGE, 18, 11.0, 2.0, 0))
	t.set_type_variation("ChipBox", "PanelContainer")
	t.set_stylebox("panel", "ChipBox", box(Color(WELL, 0.88), EDGE, 18, 11.0, 2.0, 0))
	t.set_type_variation("Bare", "Button")
	for state in ["normal", "pressed", "disabled"]:
		t.set_stylebox(state, "Bare", StyleBoxEmpty.new())
	t.set_stylebox("hover", "Bare", box(Color(WOOD, 0.5), EDGE, 9, 0.0, 0.0, 0))
	return t


static func _buttons(t: Theme, type: String, fill: Color, text: Color, radius: int) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var s := box(fill, EDGE, radius)
		match state:
			"hover":
				s.bg_color = fill.lightened(0.12)
			"pressed", "hover_pressed":
				s.bg_color = fill.lightened(0.08)
				s.border_color = CREAM
			"disabled":
				s.bg_color = fill.darkened(0.5).lerp(WOOD, 0.25)
		t.set_stylebox(state, type, s)
	for name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(name, type, text)
	t.set_color("font_disabled_color", type, Color(CREAM, 0.6))
	t.set_color("icon_disabled_color", type, Color(1, 1, 1, 0.45))
	t.set_constant("h_separation", type, 5)
	t.set_constant("icon_max_width", type, 20)
