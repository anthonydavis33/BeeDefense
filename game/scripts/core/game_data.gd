## Loads the JSON data files. The game and the simulator both read balance from here.
extends RefCounted

const DATA_DIR := "res://data/"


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
static func load_all() -> Dictionary:
	return {
		"balance": load_json(DATA_DIR + "balance.json"),
		"enemies": load_json(DATA_DIR + "enemies.json"),
		"map": load_json(DATA_DIR + "map.json"),
		"honey": load_json(DATA_DIR + "honey.json"),
		"specials": load_json(DATA_DIR + "specials.json"),
		"traits": load_json(DATA_DIR + "traits.json"),
		"combos": load_json(DATA_DIR + "combos.json"),
		"castes": load_json(DATA_DIR + "castes.json"),
		"gods": load_json(DATA_DIR + "gods.json"),
		"abilities": load_json(DATA_DIR + "abilities.json"),
	}
