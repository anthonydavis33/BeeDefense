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
	columns.add_theme_constant_override("separation", 24)
	box.add_child(columns)
	for text in [_basics(data), _hives(data, costs), _honey(data), _enemies(data)]:
		var l := RichTextLabel.new()
		l.bbcode_enabled = true
		l.text = text
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_font_size_override("normal_font_size", 11)
		l.add_theme_font_size_override("bold_font_size", 12)
		if columns.get_child_count() == 1:
			l.size_flags_stretch_ratio = 1.4  # the hive column has the most to say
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
	t += "Stop the insects from reaching your queen. Hold all %d waves, then keep going if you like.\n\n" % int(data.balance.stage_waves)
	t += _head("Hives")
	t += "Click a tree, pick a hive type at the bottom, then Build. Killing insects and clearing waves earns wax for more hives and upgrades. Pale saplings grow into usable trees.\n\n"
	t += _head("Honeycomb")
	t += "Each hive's bees bring pollen from nearby flowers. Select a hive, pick a color and click its cells to fill them (%d pollen each).\n" % int(hc.cell_cost)
	t += "• The [b]center[/b] cell decides what the hive's attacks do.\n"
	t += "• More same-color cells joined to the center make it stronger.\n"
	t += "• Different colors react where they touch. Look for a bright border.\n"
	t += "• At level %d a hive grows from 7 cells to 19.\n" % int(hc.full_comb_level)
	t += "• At level %d a hive can pick one of two [b]masteries[/b], for good.\n\n" % int(data.balance.hive.mastery_level)
	t += _head("Essence")
	t += "Insects drop essence. Pick one next to the honey colors and click a group of %d or more joined same-color cells to give the hive a special power. Groups that can take it glow. Essence can also plant new trees.\n" % int(hc.infuse_min_cluster)
	t += "Specials that touch [b]fuse[/b] and get stronger. Fuse %d in one hive and a Bee God takes it over.\n\n" % int(hc.fusion.god_needs)
	t += _head("Keys")
	t += "Space: start wave or pause    1 2 3: speed\nB: build Sting    U: upgrade    S: sell\nT: plant a tree    A: aim    Q W E R D: abilities\nF: send the Captain    Esc: cancel or menu    M: sound    N: auto waves\nClick an insect: inspect it    G: guide    H: help\nThe game saves at the start of each wave."
	return t


static func _hives(data: Dictionary, costs: Dictionary) -> String:
	var t := _head("Hive types")
	for id in costs:
		var c: Dictionary = data.castes[id]
		t += "[b]%s[/b] (%d wax): %s\n" % [c.name, costs[id], c.desc]
	t += "\n" + _head("Your abilities")
	for id in data.abilities:
		if str(id).begins_with("_"):
			continue
		var a: Dictionary = data.abilities[id]
		t += "[b]%s: %s[/b] (from wave %d) %s.\n" % [a.key, a.name, int(a.unlock_wave), a.short]
	return t


static func _honey(data: Dictionary) -> String:
	var t := _head("Honey colors")
	var does := {"burn": "burns over time and ignores armor", "slow": "slows insects down",
		"poison": "poison that stacks up with every hit", "freeze": "chills; enough hits freeze an insect solid",
		"coat": "a sticky coat; insects are slower and stings hurt them more"}
	for id in data.honey:
		var h: Dictionary = data.honey[id]
		t += "[color=%s][b]%s[/b][/color]: %s.\n" % ["#" + Color(h.color).lightened(0.3).to_html(false), h.name, does[h.effect]]
	t += "\n" + _head("Essence types")
	t += "[b]Fang[/b]: stronger stings.\n[b]Shell[/b]: pools on the path.\n[b]Wing[/b]: more reach, and hits flyers.\nEach one works differently with each color.\n\n"
	t += _head("Colony")
	t += "The Colony button sells upgrades for every hive. New game in the menu lets you pick a map, a difficulty and a challenge.\n"
	t += "Every %d waves the queen offers %d gifts. Pick one; it lasts all game.\n\n" % [int(data.balance.gifts.every), int(data.balance.gifts.choices)]
	t += _head("Special insects")
	for id in data.traits:
		var tr: Dictionary = data.traits[id]
		t += "[b]%s[/b]: %s.\n" % [tr.name, tr.hint]
	return t


static func _enemies(data: Dictionary) -> String:
	var t := _head("Insects on this map")
	var here := {}  # each map has its own mix of creatures
	for rule in data.balance.waves.mix:
		here.merge(rule.shares)
	for b in data.balance.waves.bosses:
		here[b.type] = true
	for id in data.enemies:
		var e: Dictionary = data.enemies[id]
		if not here.has(id):
			continue
		var boss: bool = e.get("boss", false)
		if int(e.cost) == 0 and not boss:
			continue  # hatchlings are described by their parent
		t += "[color=%s]●[/color] [b]%s[/b]: %s%d health" % [Color(e.color).lightened(0.15).to_html(false).insert(0, "#"), e.name, "boss, " if boss else "", int(e.health)]
		if e.essence != "":
			t += ", drops %s" % e.essence
		if e.has("hatches"):
			var n := int(e.hatches.count)
			t += ". When killed, %s %d %s" % [e.hatches.verb, n, data.enemies[e.hatches.type].name + ("s" if n > 1 else "")]
		if e.has("hint"):
			t += "; " + e.hint
		t += ".\n"
	t += "\n"
	t += _head("The Captain")
	t += "Right-click the map (or F, then click) to send your Bumblebee Captain there. It stings nearby insects and levels up from kills around it.\n\n"
	t += _head("Weather and champions")
	t += "Some waves bring weather, or a champion: one tough insect with a gold ring and a reward. The next wave at the top shows a red mark one wave early; click it to read more."
	return t
