## The field guide overlay: every insect met so far, and the goals. Both are kept between
## games in main.gd's profile.
extends "res://scripts/game/book.gd"

const GameData = preload("res://scripts/core/game_data.gd")
const WaveBuilder = preload("res://scripts/core/wave_builder.gd")
const Start = preload("res://scripts/game/start.gd")


func setup(main_node, data: Dictionary, profile: Dictionary) -> void:
	start(main_node, "Field guide")
	var met: int = data.enemies.keys().filter(func(t): return profile.kills.has(t)).size()
	add_entries("Insects %d/%d" % [met, data.enemies.size()], _insects(data, profile))
	var combos: Array = data.combos.keys().filter(func(k): return not str(k).begins_with("_"))
	add_entries("Recipes %d/%d" % [combos.filter(func(k): return profile.recipes.has(k)).size(), combos.size()], _recipes(data, profile, combos))
	add_entries("Goals %d/%d" % [profile.done.size(), data.goals.size()], data.goals.keys().map(func(id): return [
		data.goals[id].name, data.goals[id].desc, _star.bind(profile.done.has(id)), not profile.done.has(id)]))
	add_entries("Champions", data.champions.keys().map(func(id): return [
		data.champions[id].name, str(data.champions[id].desc) + ".", _ring.bind(Color(data.champions[id].color)), false]))
	finish()


## The ten honeys two touching colors make. Ones not made yet don't say which colors they need.
func _recipes(data: Dictionary, profile: Dictionary, combos: Array) -> Array:
	return combos.map(func(key):
		var known: bool = profile.recipes.has(key)
		var pair: Array = str(key).split("+")
		var text := "Two colors that touch in a honeycomb. Which ones?"
		if known:
			var does: String = data.combos[key].desc
			text = "%s and %s. %s." % [data.honey[pair[0]].name, str(data.honey[pair[1]].name).to_lower(), does.left(1).to_upper() + does.substr(1)]
		return [data.combos[key].name + " honey" if known else "???", text, func(canvas: Control, room: Rect2):
			var s := room.size.x * 0.6
			for n in 2:
				var at := room.position + Vector2(n * (room.size.x - s), (room.size.y - s) * 0.5 + (n - 0.5) * s * 0.25)
				if known:
					canvas.draw_texture_rect(Look.honey_icon(data.honey[pair[n]]), Rect2(at, Vector2(s, s)), false)
				else:
					canvas.draw_texture_rect(Look.icon("wax"), Rect2(at, Vector2(s, s)), false, Color(0, 0, 0, 0.45)), not known])


func _star(canvas: Control, room: Rect2, reached: bool) -> void:
	canvas.draw_texture_rect(Look.icon("star"), room.grow(-room.size.x * 0.2), false, Color.WHITE if reached else Color(0, 0, 0, 0.45))


func _ring(canvas: Control, room: Rect2, col: Color) -> void:
	m.hud._insect(canvas, "beetle", room.grow(-room.size.x * 0.22))
	canvas.draw_arc(room.get_center(), room.size.x * 0.42, 0.0, TAU, 40, col, 3.0, true)


## Enemy type -> names of the maps it comes on.
static func _homes() -> Dictionary:
	var out := {}
	for map in GameData.MAPS:
		var waves: Dictionary = GameData.load_all(map).balance.waves
		for t in WaveBuilder.types(waves):
			if not out.has(t):
				out[t] = []
			out[t].append(str(map).capitalize())
	return out


func _insects(data: Dictionary, profile: Dictionary) -> Array:
	var homes := _homes()
	var out := []
	for id in data.enemies:
		var e: Dictionary = data.enemies[id]
		var known: bool = profile.kills.has(id)
		var where := "Comes out of another insect"
		if homes.has(id):
			where = "All maps" if homes[id].size() == GameData.MAPS.size() else ", ".join(homes[id])
		var text := where
		if known:
			text = "%s stopped. %s. %d health%s" % [Start.short(float(profile.kills[id])), where, int(e.health), ", drops " + e.essence if e.essence != "" else ""]
			if e.has("hatches"):
				text += "; %s %s" % [e.hatches.verb, data.enemies[e.hatches.type].name + ("s" if int(e.hatches.count) > 1 else "")]
			if e.has("hint"):
				text += "; " + e.hint
		out.append([e.name if known else "???", text + ".", func(canvas: Control, room: Rect2):
			m.hud._insect(canvas, id, room, Color.WHITE if known else Color(0, 0, 0, 0.55)), not known])
	return out
