## Data mods: a folder in user://mods with a mod.json, the same `set` and `mult` challenges use,
## and optionally data files (enemies.json, specials.json... see GameData.MOD_FILES) whose entries
## are added to or replace the game's, plus maps in a maps/ folder. Mods can't add code.
##
## mod.json: {"name": "Big wasps", "version": "1.0", "game": "0.12", "desc": "...",
##            "set": {"balance.rules.max_hives": 6}, "mult": {"enemies.wasp.health": 2.0}}
extends RefCounted

const GameData = preload("res://scripts/core/game_data.gd")

const DIR := "user://mods"
const ENEMY_FIELDS := ["name", "health", "speed", "cost", "wax", "lives", "color", "radius"]
const ESSENCES := ["Fang", "Shell", "Wing"]


## Every mod in `dir`: [{id, name, version, game, desc, path, set, mult, maps, problems}], by folder
## name. `problems` holds what's wrong with mod.json itself; `check` looks at the data.
static func find(dir: String = DIR) -> Array:
	var out: Array = []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	var folders := Array(d.get_directories())
	folders.sort()
	for folder in folders:
		var path := dir.path_join(folder)
		if not FileAccess.file_exists(path.path_join("mod.json")):
			continue
		var mod := {"id": folder, "name": folder, "version": "", "game": "", "desc": "", "path": path,
			"set": {}, "mult": {}, "maps": {}, "problems": []}
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(path.path_join("mod.json"))) != OK or not json.data is Dictionary:
			mod.problems.append("mod.json isn't valid JSON (line %d: %s)" % [json.get_error_line(), json.get_error_message()])
			out.append(mod)
			continue
		var info: Dictionary = json.data
		for k in ["name", "version", "game", "desc"]:
			mod[k] = str(info.get(k, mod[k]))
		mod.set = info.get("set", {})
		mod.mult = info.get("mult", {})
		var maps := DirAccess.open(path.path_join("maps"))
		if maps != null:
			for f in maps.get_files():
				if f.ends_with(".json"):
					mod.maps["%s/%s" % [folder, f.get_basename()]] = path.path_join("maps").path_join(f)
		var files := DirAccess.open(path)
		for f in files.get_files():
			if f.ends_with(".json") and f != "mod.json" and not f.get_basename() in GameData.MOD_FILES:
				mod.problems.append("%s isn't a file mods can change (they can change %s)" % [f, ", ".join(GameData.MOD_FILES.map(func(x): return x + ".json"))])
			elif f.ends_with(".json") and f != "mod.json" and not GameData.load_json(path.path_join(f)) is Dictionary:
				mod.problems.append("%s isn't valid JSON" % f)
		out.append(mod)
	return out


## Whether a mod says it was made for another version of the game (major and minor differ).
static func other_version(mod: Dictionary, version: String) -> bool:
	if mod.game == "":
		return false
	var a: PackedStringArray = str(mod.game).split(".")
	var b := version.split(".")
	return a.size() < 2 or b.size() < 2 or a[0] != b[0] or a[1] != b[1]


## What's wrong with the game's data once `mods` are applied: [sentence]. Empty means it's fine.
static func check(mods: Array, map: String = "meadow") -> Array:
	var out: Array = []
	for mod in mods:
		for p in mod.problems:
			out.append("%s: %s" % [mod.name, p])
		# Each value a mod changes must exist
		var base := GameData.load_all(map)
		for kind in ["set", "mult"]:
			for path in mod[kind]:
				if not GameData._change(base, path, func(old): return old):
					out.append("%s: %s changes %s, which doesn't exist" % [mod.name, kind, path])
				elif kind == "mult" and not _is_number(_value(base, path)):
					out.append("%s: mult needs a number at %s" % [mod.name, path])
	if not out.is_empty():
		return out
	return check_data(GameData.load_all(map, "normal", "", {}, mods))


## The links between data files: every insect a wave, a boss, a hatch or a drop names exists, every
## trait a wave gives exists, insects have the fields the rules read, and every honey color has its
## three specials, a god and a combo with each other color.
static func check_data(data: Dictionary) -> Array:
	var out: Array = []
	var enemies: Dictionary = data.enemies
	for id in enemies:
		var e: Dictionary = enemies[id]
		var missing := ENEMY_FIELDS.filter(func(f): return not e.has(f))
		if not missing.is_empty():
			out.append("Insect %s needs %s" % [id, ", ".join(missing)])
		for kind in ["hatches", "drops"]:
			if e.has(kind) and not enemies.has(str(e[kind].get("type", ""))):
				out.append("Insect %s %s '%s', which isn't an insect" % [id, kind, e[kind].get("type", "")])
		if e.has("essence") and e.essence != "" and e.essence != null and not str(e.essence) in ESSENCES:
			out.append("Insect %s drops essence '%s'; essences are %s" % [id, e.essence, ", ".join(ESSENCES)])
	var waves: Dictionary = data.balance.waves
	for step in waves.get("mix", []):
		for t in step.get("shares", {}):
			if not enemies.has(t):
				out.append("The wave mix from wave %d names '%s', which isn't an insect" % [int(step.get("from_wave", 0)), t])
	for b in waves.get("bosses", []):
		if not enemies.has(str(b.get("type", ""))):
			out.append("Boss '%s' isn't an insect" % b.get("type", ""))
		for tr in b.get("traits", []):
			if not data.traits.has(tr):
				out.append("Boss %s has trait '%s', which isn't a trait" % [b.get("type", ""), tr])
	for t in waves.get("traits", []):
		if not data.traits.has(str(t.get("trait", ""))):
			out.append("Wave traits name '%s', which isn't a trait" % t.get("trait", ""))
		if not enemies.has(str(t.get("type", ""))):
			out.append("Wave traits name '%s', which isn't an insect" % t.get("type", ""))
	var colors: Array = data.honey.keys().filter(func(c): return not str(c).begins_with("_"))
	for c in colors:
		for ess in ESSENCES:
			if not data.specials.has("%s_%s" % [c, ess]):
				out.append("Honey %s needs a special for %s (specials.json %s_%s)" % [c, ess, c, ess])
		if not data.honey[c].has_all(["job", "stat", "per_cell"]):
			out.append("Honey %s needs job, stat and per_cell" % c)
		if not data.centers.any.has(c):
			out.append("Honey %s needs a center behavior (centers.json any.%s)" % [c, c])
		if not data.gods.has(c):
			out.append("Honey %s needs a Bee God (gods.json %s)" % [c, c])
		for other in colors:
			if other != c and str(c) < str(other) and not data.combos.has("%s+%s" % [c, other]):
				out.append("Honey %s and %s need a combo (combos.json %s+%s)" % [c, other, c, other])
	for g in data.gifts:
		if not data.gifts[g].has("stat"):
			out.append("Gift %s needs a stat" % g)
	return out


static func _value(data: Dictionary, path: String) -> Variant:
	var node: Variant = data
	for k in path.split("."):
		node = node[k]
	return node


static func _is_number(v: Variant) -> bool:
	return v is int or v is float
