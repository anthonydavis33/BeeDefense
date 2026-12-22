## Loads the JSON data files. The game and the simulator both read balance from here.
extends RefCounted

const HexMap = preload("res://scripts/core/hex_map.gd")
const DATA_DIR := "res://data/"


## Data files a mod may add to or replace entries in, by putting a file of the same name in its folder.
const MOD_FILES := ["enemies", "traits", "honey", "centers", "specials", "combos", "gods", "castes", "masteries",
	"gifts", "champions", "weather", "abilities", "colony", "challenges"]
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
## of `map` (the editor's maps). `mods` are data mods from scripts/core/mods.gd `find`, applied in
## order: their files first, then their `set` and `mult`. A mod's maps are keyed "<mod>/<file>".
static func load_all(map: String = "meadow", difficulty: String = "normal", challenge: String = "", custom: Dictionary = {}, mods: Array = []) -> Dictionary:
	var data := {
		"balance": load_json(DATA_DIR + "balance.json"),
		"enemies": load_json(DATA_DIR + "enemies.json"),
		"map": HexMap.compile(custom.duplicate(true) if not custom.is_empty() else load_json(map_path(map, mods))),
		"honey": _without_notes(load_json(DATA_DIR + "honey.json")),
		"centers": _without_notes(load_json(DATA_DIR + "centers.json")),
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
		"threats": load_json(DATA_DIR + "threats.json"),
	}
	for mod in mods:
		for f in MOD_FILES:
			var extra: Variant = load_json(mod.path.path_join(f + ".json")) if FileAccess.file_exists(mod.path.path_join(f + ".json")) else null
			if extra is Dictionary:
				data[f].merge(extra, true)
	data.map = trails_of(data.map)
	data.enemies = _without_notes(data.enemies)
	# A map may replace parts of the wave setup, such as its creature mix
	data.balance.waves.merge(data.map.get("waves", {}), true)
	data.balance.stage_waves = int(data.map.get("stage_waves", data.balance.stage_waves))
	data.gifts = _without_notes(data.gifts)
	data.masteries = _without_notes(data.masteries)
	data.weather = _without_notes(data.weather)
	data.difficulty = _without_notes(data.difficulty)
	data.challenges = _without_notes(data.challenges)
	data.champions = _without_notes(data.champions)
	data.goals = _without_notes(data.goals)
	data.threats = _without_notes(data.threats)
	var level: Dictionary = data.difficulty[difficulty]
	data.balance.waves.budget_base *= float(level.budget_mult)
	data.balance.start.lives = int(level.lives)
	_twist(data, level)
	for mod in mods:
		for path in mod.get("set", {}):
			_change(data, path, func(_old): return mod.set[path])
		for path in mod.get("mult", {}):
			_change(data, path, func(old): return old * float(mod.mult[path]))
	if challenge != "":
		_twist(data, data.challenges[challenge])
	return data


## Apply the `set` and `mult` of a difficulty or a challenge.
static func _twist(data: Dictionary, twist: Dictionary) -> void:
	for path in twist.get("set", {}):
		_change(data, path, func(_old): return twist.set[path])
	for path in twist.get("mult", {}):
		_change(data, path, func(old): return old * float(twist.mult[path]))


## A map's trails as [{points, from_wave}]. Older map files give `path`, and maybe `path2`
## opening on wave `second_from`.
static func trails_of(m: Dictionary) -> Dictionary:
	if not m.has("trails"):
		m["trails"] = [{"points": m.path, "from_wave": 0}]
		if m.has("path2"):
			m.trails.append({"points": m.path2, "from_wave": int(m.get("second_from", 0))})
	return m


## Replace the value at a dotted path, such as balance.rules.max_hives. False (and nothing
## changed) if there's no value there.
static func _change(data: Dictionary, path: String, how: Callable) -> bool:
	var node: Variant = data
	var keys := path.split(".")
	for k in keys.slice(0, -1):
		if not (node is Dictionary and node.has(k)):
			return false
		node = node[k]
	if not (node is Dictionary and node.has(keys[-1])):
		return false
	node[keys[-1]] = how.call(node[keys[-1]])
	return true


static var _stages := {}  ## map -> how many waves win it


## How many waves win a map. Maps that aren't built in use the usual number.
static func stage_of(map: String) -> int:
	if not _stages.has(map):
		var usual := int(load_json(DATA_DIR + "balance.json").stage_waves)
		_stages[map] = int(load_json(map_path(map)).get("stage_waves", usual)) if MAPS.has(map) else usual
	return _stages[map]


## Where a map's file is: a built-in map, or one a mod adds ("<mod>/<file>").
static func map_path(map: String, mods: Array = []) -> String:
	if MAPS.has(map):
		return DATA_DIR + MAPS[map]
	for mod in mods:
		if mod.get("maps", {}).has(map):
			return mod.maps[map]
	return DATA_DIR + MAPS.meadow


static func _without_notes(d: Dictionary) -> Dictionary:
	for k in d.keys():
		if str(k).begins_with("_"):
			d.erase(k)
	return d
