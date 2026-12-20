## Loads the JSON data files. The game and the simulator both read balance from here.
extends RefCounted

const DATA_DIR := "res://data/"


const MAPS := {"meadow": "map.json", "orchard": "map_orchard.json", "pond": "map_pond.json"}


static func load_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Cannot open %s" % path)
		return null
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed == null:
		push_error("Invalid JSON in %s" % path)
	return parsed


## Returns a fresh copy each call, so callers may change values (e.g. simulator overrides).
## `map` is a key of MAPS, `difficulty` one of difficulty.json.
static func load_all(map: String = "meadow", difficulty: String = "normal") -> Dictionary:
	var data := {
		"balance": load_json(DATA_DIR + "balance.json"),
		"enemies": load_json(DATA_DIR + "enemies.json"),
		"map": load_json(DATA_DIR + MAPS[map]),
		"honey": load_json(DATA_DIR + "honey.json"),
		"specials": load_json(DATA_DIR + "specials.json"),
		"traits": load_json(DATA_DIR + "traits.json"),
		"combos": load_json(DATA_DIR + "combos.json"),
		"castes": load_json(DATA_DIR + "castes.json"),
		"masteries": load_json(DATA_DIR + "masteries.json"),
		"weather": load_json(DATA_DIR + "weather.json"),
		"colony": load_json(DATA_DIR + "colony.json"),
		"gods": load_json(DATA_DIR + "gods.json"),
		"abilities": load_json(DATA_DIR + "abilities.json"),
		"gifts": load_json(DATA_DIR + "gifts.json"),
		"captain": load_json(DATA_DIR + "captain.json"),
		"difficulty": load_json(DATA_DIR + "difficulty.json"),
	}
	data.enemies = _without_notes(data.enemies)
	# A map may replace parts of the wave setup, such as its creature mix
	data.balance.waves.merge(data.map.get("waves", {}), true)
	data.gifts = _without_notes(data.gifts)
	data.masteries = _without_notes(data.masteries)
	data.weather = _without_notes(data.weather)
	data.difficulty = _without_notes(data.difficulty)
	var level: Dictionary = data.difficulty[difficulty]
	data.balance.waves.budget_base *= float(level.budget_mult)
	data.balance.start.lives = int(level.lives)
	return data


static func _without_notes(d: Dictionary) -> Dictionary:
	for k in d.keys():
		if str(k).begins_with("_"):
			d.erase(k)
	return d
