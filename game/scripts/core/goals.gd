## Goals that are kept between games. Pure functions: main.gd keeps the profile on disk.
## profile = {"kills": {enemy type: total}, "done": {goal id: true},
## "tips": {tip id: true once finished with}, "recipes": {combo key: true once made},
## "stats": totals over all games for the records page: numbers, or key -> number}
extends RefCounted

const GameData = preload("res://scripts/core/game_data.gd")


static func new_profile() -> Dictionary:
	return {"kills": {}, "done": {}, "tips": {}, "recipes": {}, "stats": {
		"games": 0, "won": 0, "waves": 0, "champions": 0, "gods": 0, "specials": 0, "planted": 0,
		"built": {}, "honey": {}, "damage": {}}}


## Every number a goal in goals.json can ask for. `records` are main.gd's best waves, with keys
## like "pond_hard+small".
static func stats(b, profile: Dictionary, records: Dictionary) -> Dictionary:
	var out := {
		"won": 1 if b.state == "won" or b.endless else 0,
		"waves": b.wave if b.state != "wave" and b.state != "lost" else b.wave - 1,
		"leaks": _sum(b.leaked),
		"most_hives": b.most_hives,
		"gods": b.hives.values().filter(func(h): return h.god != "").size(),
		"combos": b.combos_made.size(),
		"captain_top": 1 if b.has_captain() and b.captain_xp_needed() == INF else 0,
		"planted": b.planted,
		"champions": b.champions_stopped,
		"best_hive": 0.0,
		"kills": _sum(profile.kills),
		"insects_left": b.enemy_types.keys().filter(func(t): return not profile.kills.has(t)).size(),
	}
	for by in b.dealt:
		if by is int:
			out.best_hive = maxf(out.best_hive, b.dealt[by])
	var castes := {}
	for h in b.hives.values():
		castes[h.caste] = true
	out["castes"] = castes.size()
	var maps := {}
	var twists := {}
	out["hard_won"] = 0
	for key in records:
		var place: String = str(key).get_slice("+", 0)
		if int(records[key]) < GameData.stage_of(place.get_slice("_", 0)):
			continue
		maps[place.get_slice("_", 0)] = true
		if "+" in str(key):
			twists[str(key).get_slice("+", 1)] = true
		if place.ends_with("_hard"):
			out["hard_won"] = 1
	out["maps_won"] = maps.size()
	out["challenges_won"] = twists.size()
	return out


static func is_met(goal: Dictionary, s: Dictionary) -> bool:
	for k in goal.get("min", {}):
		if s[k] < goal.min[k]:
			return false
	for k in goal.get("max", {}):
		if s[k] > goal.max[k]:
			return false
	return true


## Marks goals reached just now in the profile and returns their ids.
static func check(goals: Dictionary, b, profile: Dictionary, records: Dictionary) -> Array:
	var s := stats(b, profile, records)
	var out: Array = []
	for id in goals:
		if not profile.done.has(id) and is_met(goals[id], s):
			profile.done[id] = true
			out.append(id)
	return out


static func _sum(counts: Dictionary) -> int:
	var n := 0
	for v in counts.values():
		n += int(v)
	return n
