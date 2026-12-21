## Loads the JSON data files. The game and the simulator both read balance from here.
extends RefCounted

const HexMap = preload("res://scripts/core/hex_map.gd")
const DATA_DIR := "res://data/"


const MAPS := {"meadow": "map.json", "orchard": "map_orchard.json", "pond": "map_pond.json", "garden": "map_garden.json", "thicket": "map_thicket.json"}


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
## `challenge` is one of challenges.json, or "". `custom` is a map file's contents to use instead
## of `map` (the editor's maps).
static func load_all(map: String = "meadow", difficulty: String = "normal", challenge: String = "", custom: Dictionary = {}) -> Dictionary:
	var data := {
		"balance": load_json(DATA_DIR + "balance.json"),
		"enemies": load_json(DATA_DIR + "enemies.json"),
		"map": HexMap.compile(custom.duplicate(true) if not custom.is_empty() else load_json(DATA_DIR + MAPS[map])),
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
		"challenges": load_json(DATA_DIR + "challenges.json"),
		"champions": load_json(DATA_DIR + "champions.json"),
		"goals": load_json(DATA_DIR + "goals.json"),
		"tips": load_json(DATA_DIR + "tips.json"),
	}
	data.map = trails_of(data.map)
	data.enemies = _without_notes(data.enemies)
	# A map may replace parts of the wave setup, such as its creature mix
	data.balance.waves.merge(data.map.get("waves", {}), true)
	data.gifts = _without_notes(data.gifts)
	data.masteries = _without_notes(data.masteries)
	data.weather = _without_notes(data.weather)
	data.difficulty = _without_notes(data.difficulty)
	data.challenges = _without_notes(data.challenges)
	data.champions = _without_notes(data.champions)
	data.goals = _without_notes(data.goals)
	var level: Dictionary = data.difficulty[difficulty]
	data.balance.waves.budget_base *= float(level.budget_mult)
	data.balance.start.lives = int(level.lives)
	if challenge != "":
		var twist: Dictionary = data.challenges[challenge]
		for path in twist.get("set", {}):
			_change(data, path, func(_old): return twist.set[path])
		for path in twist.get("mult", {}):
			_change(data, path, func(old): return old * float(twist.mult[path]))
	return data


## A map's trails as [{points, from_wave}]. Older map files give `path`, and maybe `path2`
## opening on wave `second_from`.
static func trails_of(m: Dictionary) -> Dictionary:
	if not m.has("trails"):
		m["trails"] = [{"points": m.path, "from_wave": 0}]
		if m.has("path2"):
			m.trails.append({"points": m.path2, "from_wave": int(m.get("second_from", 0))})
	return m


## Replace the value at a dotted path, such as balance.rules.max_hives.
static func _change(data: Dictionary, path: String, how: Callable) -> void:
	var keys := path.split(".")
	var node := data
	for k in keys.slice(0, -1):
		node = node[k]
	node[keys[-1]] = how.call(node[keys[-1]])


static func _without_notes(d: Dictionary) -> Dictionary:
	for k in d.keys():
		if str(k).begins_with("_"):
			d.erase(k)
	return d
