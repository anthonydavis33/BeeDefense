## Status effects on a single enemy: armor, damage taken, burn, poison, Rot, slow and Hex.
## Pure functions over the enemy dictionary; battle.gd decides who gets what.
##
## `air`: Flying enemies ignore an effect unless it is marked air (Fog, Wildfire, Spores).
extends RefCounted


static func new_status() -> Dictionary:
	return {
		"slow": 0.0, "slows": {},
		"burn_dps": 0.0, "burn_t": 0.0,
		"poison_stacks": 0, "poison_dps": 0.0, "poison_t": 0.0,
		"poison_spread": false, "poison_spread_radius": 0.0,
		"rot_stacks": 0, "rot_dps": 0.0, "rot_t": 0.0, "rot_strip": 0.0,
		"vuln": 0.0, "vuln_t": 0.0,
		"root_t": 0.0, "grounded_t": 0.0, "reveal_t": 0.0,
	}


## Grounded flyers count as ground enemies while it lasts.
static func is_airborne(e: Dictionary) -> bool:
	return e.flying and e.grounded_t <= 0.0


static func reaches(e: Dictionary, air: bool) -> bool:
	return air or not is_airborne(e)


## Stealth: hives can't aim at a hidden enemy, but area effects still hit it.
static func is_hidden(e: Dictionary) -> bool:
	return e.stealth and e.reveal_t <= 0.0


static func reveal(e: Dictionary, duration: float, air: bool) -> bool:
	if not e.stealth or not reaches(e, air):
		return false
	e["reveal_t"] = maxf(e.reveal_t, duration)
	return true


## Snare: a ground enemy stops moving. Airborne flyers can't be snared.
static func root(e: Dictionary, duration: float) -> bool:
	if is_airborne(e):
		return false
	e["root_t"] = maxf(e.root_t, duration)
	return true


## Ground: pulls a flyer down so ground effects reach it.
static func ground(e: Dictionary, duration: float) -> bool:
	if not e.flying:
		return false
	e["grounded_t"] = maxf(e.grounded_t, duration)
	return true


## Fraction of normal speed this step (0 while rooted).
static func speed_factor(e: Dictionary) -> float:
	return 0.0 if e.root_t > 0.0 else 1.0 - e.slow


## Armor left after Rot strips some.
static func effective_armor(e: Dictionary) -> float:
	var stripped: float = e.rot_stacks * e.rot_strip if e.rot_t > 0.0 else 0.0
	return maxf(0.0, e.armor - stripped)


## Applies damage and returns what landed. Armor only reduces stings; burn and poison ignore it.
## Hex raises all damage taken.
static func deal(e: Dictionary, amount: float, is_sting: bool) -> float:
	if is_sting:
		amount = maxf(1.0, amount - effective_armor(e))
	if e.vuln_t > 0.0:
		amount *= 1.0 + e.vuln
	e["hp"] -= amount
	return amount


static func burn(e: Dictionary, dps: float, duration: float, air: bool) -> bool:
	if not reaches(e, air):
		return false
	if e.burn_t <= 0.0 or dps >= e.burn_dps:
		e["burn_dps"] = dps
	e["burn_t"] = maxf(e.burn_t, duration)
	return true


static func poison(e: Dictionary, dps_per_stack: float, max_stacks: int, duration: float, air: bool) -> bool:
	if not reaches(e, air):
		return false
	# A source only adds stacks up to its own cap, so a weak area effect can't pump
	# every enemy to a strong single-target poison's cap.
	if e.poison_stacks < max_stacks:
		e["poison_stacks"] += 1
	e["poison_dps"] = maxf(e.poison_dps if e.poison_t > 0.0 else 0.0, dps_per_stack)
	e["poison_t"] = maxf(e.poison_t, duration)
	return true


static func rot(e: Dictionary, dps_per_stack: float, max_stacks: int, duration: float, armor_per_stack: float, air: bool) -> bool:
	if not reaches(e, air):
		return false
	e["rot_stacks"] = mini(e.rot_stacks + 1, max_stacks)
	e["rot_dps"] = maxf(e.rot_dps, dps_per_stack)
	e["rot_strip"] = maxf(e.rot_strip, armor_per_stack)
	e["rot_t"] = duration
	return true


## Slows from different sources add up (to the cap); the same source refreshes.
static func slow(e: Dictionary, source: String, amount: float, duration: float, air: bool) -> bool:
	if not reaches(e, air):
		return false
	var cur: Array = e.slows.get(source, [0.0, 0.0])
	e.slows[source] = [maxf(cur[0], amount), maxf(cur[1], duration)]
	return true


static func hex(e: Dictionary, bonus: float, duration: float) -> void:
	e["vuln"] = maxf(e.vuln if e.vuln_t > 0.0 else 0.0, bonus)
	e["vuln_t"] = maxf(e.vuln_t, duration)


## Advance timers and apply damage over time.
static func tick(e: Dictionary, dt: float, slow_cap: float) -> void:
	if e.burn_t > 0.0:
		deal(e, e.burn_dps * minf(dt, e.burn_t), false)
		e["burn_t"] -= dt
	if e.poison_t > 0.0:
		deal(e, e.poison_stacks * e.poison_dps * minf(dt, e.poison_t), false)
		e["poison_t"] -= dt
		if e.poison_t <= 0.0:
			e["poison_stacks"] = 0
			e["poison_spread"] = false
	if e.rot_t > 0.0:
		deal(e, e.rot_stacks * e.rot_dps * minf(dt, e.rot_t), false)
		e["rot_t"] -= dt
		if e.rot_t <= 0.0:
			e["rot_stacks"] = 0
	if e.vuln_t > 0.0:
		e["vuln_t"] -= dt
	if e.root_t > 0.0:
		e["root_t"] -= dt
	if e.grounded_t > 0.0:
		e["grounded_t"] -= dt
	if e.reveal_t > 0.0:
		e["reveal_t"] -= dt
	var total := 0.0
	for src in e.slows.keys():
		var s: Array = e.slows[src]
		s[1] -= dt
		if s[1] <= 0.0:
			e.slows.erase(src)
		else:
			total += s[0]
	e["slow"] = minf(total, slow_cap)


## Which effect rings to draw: ids in a fixed order.
static func active(e: Dictionary) -> Array:
	var out: Array = []
	if e.burn_t > 0.0:
		out.append("burn")
	if e.slow > 0.0:
		out.append("slow")
	if e.poison_t > 0.0:
		out.append("poison")
	if e.rot_t > 0.0:
		out.append("rot")
	if e.vuln_t > 0.0:
		out.append("hex")
	if e.root_t > 0.0:
		out.append("root")
	if e.stealth and e.reveal_t > 0.0:
		out.append("reveal")
	return out
