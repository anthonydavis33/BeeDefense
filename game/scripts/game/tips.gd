## Decides which first-game tip to show. Pure functions: the texts are in data/tips.json and
## main.gd keeps {tip id: true} in the profile once a tip is finished with.
extends RefCounted

const Honeycomb = preload("res://scripts/core/honeycomb.gd")


## Has the player already done what the tip teaches?
static func is_done(id: String, b) -> bool:
	match id:
		"build":
			return not b.hives.is_empty()
		"start":
			return b.wave > 0
		"honey":
			return b.hives.values().any(func(h): return h.honey.center != "")
		"ability":
			return b.ability_cd.values().any(func(t): return t > 0.0)
		"upgrade":
			return b.hives.values().any(func(h): return h.level > 0)
		"cluster":
			return b.hives.values().any(func(h): return h.honey.cluster >= 3)
		"infuse":
			return not b.infusions_made.is_empty()
		"captain":
			return not b.has_captain()  # sending it is noted by main.gd
		"mastery":
			return b.hives.values().any(func(h): return h.mastery >= 0)
	return true


## Is this the moment for it?
static func is_due(id: String, b) -> bool:
	match id:
		"build":
			return b.hives.is_empty()
		"start":
			return b.wave == 0 and not b.hives.is_empty()
		"honey":
			return b.hives.values().any(func(h): return h.pollen.values().max() >= b.cell_cost())
		"ability":
			return b.state == "wave" and b.abilities.keys().any(func(a): return b.is_ability_unlocked(a)) and bool(b.cfg.rules.abilities)
		"upgrade":
			return b.wave >= 2 and b.state == "build" and b.hives.keys().any(func(i): return b.can_upgrade(i))
		"cluster":
			return b.hives.values().any(func(h): return h.honey.center != "" and h.pollen[h.honey.center] >= b.cell_cost())
		"infuse":
			for i in b.hives:
				for group in Honeycomb.all_clusters(b.hives[i].cells):
					if b.essence_kinds().any(func(k): return b.infuse_problem(i, group[0], k) == ""):
						return true
			return false
		"captain":
			return b.wave >= 4 and not b.leaked.is_empty()
		"mastery":
			return b.hives.keys().any(func(i): return b.can_master(i, 0))
	return false


## The first tip that's due, or {}. Marks tips the player no longer needs.
static func pick(tips: Array, b, done: Dictionary) -> Dictionary:
	for t in tips:
		if done.has(t.id):
			continue
		if is_done(t.id, b):
			done[t.id] = true
		elif b.is_active() and is_due(t.id, b):
			return t
	return {}
