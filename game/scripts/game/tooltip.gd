## The hint beside the pointer. Godot's own tooltips are drawn small and stretched to the window,
## which spoils the letters, so project.godot delays them forever and this shows the same texts.
extends CanvasLayer

const Look = preload("res://scripts/game/look.gd")
const DELAY := 0.4

var panel: PanelContainer
var label: Label
var over: Control
var wait := 0.0


func _init() -> void:
	layer = 3
	panel = PanelContainer.new()
	panel.theme = Look.theme(14)
	panel.add_theme_stylebox_override("panel", Look.box(Color(Look.WELL, 0.97), Look.WOOD, 6, 9.0, 5.0, 1))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	add_child(panel)


func _process(delta: float) -> void:
	var c := get_viewport().gui_get_hovered_control()
	if c != over:
		over = c
		wait = 0.0
	wait += delta
	var text := _text_of(c) if wait > DELAY and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else ""
	if text != "" and (not panel.visible or label.text != text):
		label.text = text
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.custom_minimum_size.x = 0.0
		if label.get_minimum_size().x > 360.0:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.custom_minimum_size.x = 360.0
		panel.size = Vector2.ZERO
	panel.visible = text != ""
	if panel.visible:
		var room := get_viewport().get_visible_rect().size
		var size := panel.get_combined_minimum_size()
		panel.size = size
		var at := get_viewport().get_mouse_position()
		var y := at.y + 20.0 if at.y + 20.0 + size.y < room.y else at.y - size.y - 8.0
		panel.position = Vector2(clampf(at.x + 8.0, 4.0, maxf(4.0, room.x - size.x - 4.0)), maxf(4.0, y)).round()


## A control without a hint of its own shows its parent's
func _text_of(c: Control) -> String:
	while c != null:
		if c.tooltip_text != "":
			return c.tooltip_text
		c = c.get_parent() as Control
	return ""
