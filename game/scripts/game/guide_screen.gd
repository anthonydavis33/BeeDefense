## The field guide overlay: every insect met so far, and the goals. Both are kept between
## games in main.gd's profile.
extends ColorRect

signal closed

const GameData = preload("res://scripts/core/game_data.gd")


func setup(data: Dictionary, profile: Dictionary) -> void:
	color = Color(0, 0, 0, 0.75)
	position = Vector2.ZERO
	size = Vector2(1600, 800)

	var panel := PanelContainer.new()
	panel.position = Vector2(60, 24)
	panel.custom_minimum_size = Vector2(1480, 740)
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	var met: int = data.enemies.keys().filter(func(t): return profile.kills.has(t)).size()
	var title := Label.new()
	title.text = "Field guide: %d of %d insects met, %d of %d goals reached" % [
		met, data.enemies.size(), profile.done.size(), data.goals.size()]
	title.add_theme_font_size_override("font_size", 24)
	box.add_child(title)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 24)
	box.add_child(columns)
	var ids: Array = data.enemies.keys()
	var half := ceili(ids.size() / 2.0)
	var homes := _homes()
	for text in [_insects(data, profile, homes, ids.slice(0, half)), _insects(data, profile, homes, ids.slice(half)), _goals(data, profile)]:
		var l := RichTextLabel.new()
		l.bbcode_enabled = true
		l.text = text
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_font_size_override("normal_font_size", 12)
		l.add_theme_font_size_override("bold_font_size", 13)
		columns.add_child(l)

	var close := Button.new()
	close.name = "Close"
	close.text = "Back (G)"
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func(): closed.emit())
	box.add_child(close)


func close_button() -> Button:
	return find_child("Close", true, false)


## Enemy type -> names of the maps it comes on.
static func _homes() -> Dictionary:
	var out := {}
	for map in GameData.MAPS:
		var waves: Dictionary = GameData.load_all(map).balance.waves
		var here := {}
		for rule in waves.mix:
			here.merge(rule.shares)
		for b in waves.bosses:
			here[b.type] = true
		for t in here:
			if not out.has(t):
				out[t] = []
			out[t].append(str(map).capitalize())
	return out


static func _insects(data: Dictionary, profile: Dictionary, homes: Dictionary, ids: Array) -> String:
	var t := "[color=#f2b632][b]Insects[/b][/color]\n"
	for id in ids:
		var e: Dictionary = data.enemies[id]
		var where := "comes out of another insect"
		if homes.has(id):
			where = "all maps" if homes[id].size() == GameData.MAPS.size() else ", ".join(homes[id])
		if not profile.kills.has(id):
			t += "[color=#777777]● [b]???[/b]: %s[/color]\n" % where
			continue
		t += "[color=#%s]●[/color] [b]%s[/b], %d stopped (%s). %d health%s" % [Color(e.color).lightened(0.15).to_html(false), e.name,
			int(profile.kills[id]), where, int(e.health), ", drops " + e.essence if e.essence != "" else ""]
		if e.has("hatches"):
			t += "; %s %s" % [e.hatches.verb, data.enemies[e.hatches.type].name + ("s" if int(e.hatches.count) > 1 else "")]
		if e.has("hint"):
			t += "; " + e.hint
		t += ".\n"
	return t


static func _goals(data: Dictionary, profile: Dictionary) -> String:
	var t := "[color=#f2b632][b]Goals[/b][/color]\n"
	for id in data.goals:
		var g: Dictionary = data.goals[id]
		if profile.done.has(id):
			t += "[color=#ffe066]★ [b]%s[/b][/color]: %s\n" % [g.name, g.desc]
		else:
			t += "[color=#aaaaaa]☆ [b]%s[/b]: %s[/color]\n" % [g.name, g.desc]
	t += "\n[color=#f2b632][b]Champions[/b][/color]\nSome waves bring one tougher insect with a gold ring. Stopping it earns extra wax and essence.\n"
	for id in data.champions:
		t += "[color=%s][b]%s[/b][/color]: %s.\n" % [data.champions[id].color, data.champions[id].name, data.champions[id].desc]
	return t
