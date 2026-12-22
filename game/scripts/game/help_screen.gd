## The one-page help overlay. Text comes from the data files where it can, so it can't go stale.
## It says that some colors react where they touch, but not which: the playtest checks whether
## people discover and understand combos (see docs/playtest-guide.md).
extends "res://scripts/game/book.gd"

const WaveBuilder = preload("res://scripts/core/wave_builder.gd")


func setup(main_node, data: Dictionary, costs: Dictionary, log_path: String) -> void:
	start(main_node, "How to play")
	add_text("Basics", _basics(data))
	add_text("Hives", _hives(data, costs))
	add_text("Honey", _honey(data))
	add_text("Insects", _enemies(data))
	if not compact:
		add_text("Keys", _keys())
	finish("Playtest version %s. Your moves are saved on this computer only, in %s" % [
		ProjectSettings.get_setting("application/config/version", "?"), log_path.get_base_dir()] if log_path != "" else "")


static func _basics(data: Dictionary) -> String:
	var hc: Dictionary = data.balance.honeycomb
	var t := head("Goal")
	t += "Stop the insects from reaching your queen. Hold all %d waves, then keep going if you like.\n\n" % int(data.balance.stage_waves)
	t += head("Hives")
	t += "Click a tree, pick a hive type at the bottom, then Build. Killing insects and clearing waves earns wax for more hives and upgrades. Pale saplings grow into usable trees.\n\n"
	t += head("Honeycomb")
	t += "Each hive's bees bring pollen from nearby flowers. Select a hive, pick a color and click its cells to fill them (%d pollen each).\n" % int(hc.cell_cost)
	t += "• The [b]center[/b] cell decides what the hive's attacks do.\n"
	t += "• More same-color cells joined to the center make it stronger.\n"
	t += "• Different colors react where they touch. Look for a bright border.\n"
	t += "• At level %d a hive grows from 7 cells to 19.\n" % int(hc.full_comb_level)
	t += "• At level %d a hive can pick one of two [b]masteries[/b], for good.\n\n" % int(data.balance.hive.mastery_level)
	t += head("Essence")
	t += "Insects drop essence. Pick one next to the honey colors and click a group of %d or more joined same-color cells to give the hive a special power. Groups that can take it glow. Essence can also plant new trees.\n" % int(hc.infuse_min_cluster)
	t += "Specials that touch [b]fuse[/b] and get stronger. Fuse %d in one hive and a Bee God takes it over.\n\nThe game saves at the start of each wave." % int(hc.fusion.god_needs)
	return t


static func _keys() -> String:
	return head("Keys") + "Space: start wave or pause\n1 2 3: speed\nB: build Sting\nU: upgrade\nS: sell\nA: aim a Mortar\nT: plant a tree\nQ W E R D: abilities\nF: send the Captain (or right-click)\nN: waves start by themselves, or wait\nP: pause, between waves too\nM: sound\nG: field guide\nH: help\nEsc: cancel or menu"


static func _hives(data: Dictionary, costs: Dictionary) -> String:
	var t := head("Hive types")
	for id in costs:
		var c: Dictionary = data.castes[id]
		t += "[b]%s[/b] (%d wax): %s\n" % [c.name, costs[id], c.desc]
	t += "\n" + head("Your abilities")
	for id in data.abilities:
		if str(id).begins_with("_"):
			continue
		var a: Dictionary = data.abilities[id]
		t += "[b]%s: %s[/b] (from wave %d) %s.\n" % [a.key, a.name, int(a.unlock_wave), a.short]
	return t


static func _honey(data: Dictionary) -> String:
	var t := head("Honey colors")
	var does := {"burn": "burns over time and ignores armor", "slow": "slows insects down",
		"poison": "poison that stacks up with every hit", "freeze": "chills; enough hits freeze an insect solid",
		"coat": "a sticky coat; insects are slower and stings hurt them more"}
	for id in data.honey:
		var h: Dictionary = data.honey[id]
		t += "[color=%s][b]%s[/b][/color]: %s.\n" % ["#" + Color(h.color).lightened(0.3).to_html(false), h.name, does[h.effect]]
	t += "\n" + head("Essence types")
	t += "[b]Fang[/b]: stronger stings.\n[b]Shell[/b]: pools on the path.\n[b]Wing[/b]: more reach, and hits flyers.\nEach one works differently with each color.\n\n"
	t += head("Colony")
	t += "The Colony button sells upgrades for every hive. The map screen also has difficulties and challenges.\n"
	t += "Every %d waves the queen offers %d gifts. Pick one; it lasts all game.\n\n" % [int(data.balance.gifts.every), int(data.balance.gifts.choices)]
	t += head("Special insects")
	for id in data.traits:
		var tr: Dictionary = data.traits[id]
		t += "[b]%s[/b]: %s.\n" % [tr.name, tr.hint]
	return t


static func _enemies(data: Dictionary) -> String:
	var t := head("Insects on this map")
	var here: Dictionary = WaveBuilder.types(data.balance.waves)  # each map has its own mix of creatures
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
	t += head("The Captain")
	t += "Upgrade %d different types of hive to level %d and the Bumblebee Captain will join you. Right-click the map (or F, then click) to send it there. It flies slowly, stings nearby insects and levels up from kills around it.\n\n" % [int(data.captain.summon.types), int(data.captain.summon.level)]
	t += head("Weather and champions")
	t += "Some waves bring weather, or a champion: one tough insect with a gold ring and a reward. The next wave at the top shows a red mark one wave early; click it to read more."
	return t
