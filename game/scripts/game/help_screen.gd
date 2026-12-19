## The one-page help overlay. Text comes from the data files where it can, so it can't go stale.
## It says that some colors react where they touch, but not which: the playtest checks whether
## people discover and understand combos (see docs/playtest-guide.md).
extends ColorRect

signal closed


func setup(data: Dictionary, costs: Dictionary, log_path: String) -> void:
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

	var title := Label.new()
	title.text = "Bee Defense: how to play"
	title.add_theme_font_size_override("font_size", 24)
	box.add_child(title)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 32)
	box.add_child(columns)
	for text in [_basics(data), _hives(data, costs), _enemies(data)]:
		var l := RichTextLabel.new()
		l.bbcode_enabled = true
		l.text = text
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_font_size_override("normal_font_size", 15)
		l.add_theme_font_size_override("bold_font_size", 16)
		columns.add_child(l)

	var footer := HBoxContainer.new()
	box.add_child(footer)
	var note := Label.new()
	note.add_theme_font_size_override("font_size", 13)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.text = "Playtest version %s." % ProjectSettings.get_setting("application/config/version", "?")
	if log_path != "":
		note.text += " Your moves are saved on this computer only, in %s" % log_path.get_base_dir()
	footer.add_child(note)
	var close := Button.new()
	close.name = "Close"
	close.text = "Play (H shows this again)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func(): closed.emit())
	footer.add_child(close)


func close_button() -> Button:
	return find_child("Close", true, false)


static func _head(text: String) -> String:
	return "[color=#f2b632][b]%s[/b][/color]\n" % text


static func _basics(data: Dictionary) -> String:
	var hc: Dictionary = data.balance.honeycomb
	var t := _head("Goal")
	t += "Stop the insects from reaching your queen. Hold all %d waves.\n\n" % int(data.balance.stage_waves)
	t += _head("Hives")
	t += "Click a tree, then pick a hive to build. Killing insects and clearing waves earns wax for more hives and upgrades. Pale saplings grow into usable trees.\n\n"
	t += _head("Honeycomb")
	t += "Each hive's bees bring pollen from nearby flowers. Select a hive, pick a color and click its cells to fill them (%d pollen each).\n" % int(hc.cell_cost)
	t += "• The [b]center[/b] cell decides what the hive's attacks do.\n"
	t += "• More same-color cells joined to the center make it stronger.\n"
	t += "• Some colors react where they touch. Look for a bright border.\n\n"
	t += _head("Essence")
	t += "Insects drop essence. Pick one under Infuse and click a group of %d or more joined same-color cells to give the hive a special power. Essence can also plant new trees.\n\n" % int(hc.infuse_min_cluster)
	t += _head("Keys")
	t += "Space: start wave or pause    1 2 3: speed\nB: build Sting    U: upgrade    S: sell\nT: plant a tree    A: aim a Mortar\nEsc or right-click: cancel    H: this help"
	return t


static func _hives(data: Dictionary, costs: Dictionary) -> String:
	var t := _head("Hive types")
	for id in costs:
		var c: Dictionary = data.castes[id]
		t += "[b]%s[/b] (%d wax): %s\n" % [c.name, costs[id], c.desc]
	t += "\n" + _head("Honey colors")
	var does := {"burn": "burns over time and ignores armor", "slow": "slows insects down",
		"poison": "poison that stacks up with every hit"}
	for id in data.honey:
		var h: Dictionary = data.honey[id]
		t += "[color=%s][b]%s[/b][/color]: %s.\n" % ["#" + Color(h.color).lightened(0.3).to_html(false), h.name, does[h.effect]]
	t += "\n" + _head("Essence types")
	t += "[b]Fang[/b]: stronger stings.\n[b]Shell[/b]: pools on the path.\n[b]Wing[/b]: more reach, and hits flyers.\nEach one works differently with each color."
	return t


static func _enemies(data: Dictionary) -> String:
	var t := _head("Insects")
	for id in data.enemies:
		var e: Dictionary = data.enemies[id]
		if int(e.cost) == 0:
			continue  # hatchlings are described by their parent
		t += "[color=%s]●[/color] [b]%s[/b]: %d health" % [e.color, e.name, int(e.health)]
		if e.essence != "":
			t += ", drops %s" % e.essence
		if e.has("hatches"):
			var n := int(e.hatches.count)
			t += ". When killed, %s %d %s" % [e.hatches.verb, n, data.enemies[e.hatches.type].name + ("s" if n > 1 else "")]
		t += ".\n"
	t += "\n" + _head("Special insects")
	for id in data.traits:
		var tr: Dictionary = data.traits[id]
		t += "[b]%s[/b]: %s.\n" % [tr.name, tr.hint]
	t += "\nThe line above the map warns you about the next wave."
	return t
