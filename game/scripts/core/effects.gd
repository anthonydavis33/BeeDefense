## Status effects on a single enemy: armor, shields, damage taken, burn, poison, Rot, slow,
## Hex, chill and freeze, and what hides an enemy (stealth, burrowing).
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
		"chill": 0, "chill_t": 0.0, "freeze_t": 0.0, "thaw_t": 0.0,
		"crack_t": 0.0, "turn_t": 0.0, "pin_t": 0.0,
		"haste": 0.0, "haste_t": 0.0,
		"resist": "", "regen": 0.0, "cc": 1.0,
		"shield": 0.0, "shield_max": 0.0, "shield_rate": 0.0, "shield_delay": 0.0, "unhurt_t": 0.0,
		"burrows": false, "burrow_up": 0.0, "burrow_down": 0.0, "burrow_clock": 0.0, "surface_t": 0.0,
		"tunnel": false, "frenzy": 0.0, "adapts": false,
		"curl_t": 0.0, "curl_block": 0.0,
		"coat_t": 0.0, "coat_slow": 0.0, "coat_vuln": 0.0,
		"hush_t": 0.0, "bounty_t": 0.0, "bounty": 0,
		"shell": 0, "hide": 0.0, "hide_rest": 1.0,
		"burn_by": "", "poison_by": "", "rot_by": "",  # who to credit: a tree index, "captain" or "abilities"
	}


## Grounded flyers count as ground enemies while it lasts.
static func is_airborne(e: Dictionary) -> bool:
	return e.flying and e.grounded_t <= 0.0


static func reaches(e: Dictionary, air: bool) -> bool:
	return (air or not is_airborne(e)) and not is_under(e)


## Burrowing: underground part of the time. Nothing reaches it there, but pools on the path
## and anything that reveals it force it up. A tunnel on the map hides everyone in it.
static func is_under(e: Dictionary) -> bool:
	return e.tunnel or e.burrows and e.burrow_clock >= e.burrow_up and e.surface_t <= 0.0 and e.reveal_t <= 0.0


static func surface(e: Dictionary, duration: float) -> void:
	if e.burrows:
		e["surface_t"] = maxf(e.surface_t, duration)


## Stealth: hives can't aim at a hidden enemy, but area effects still hit it.
static func is_hidden(e: Dictionary) -> bool:
	return (e.stealth and e.reveal_t <= 0.0) or is_under(e)


static func reveal(e: Dictionary, duration: float, air: bool) -> bool:
	if not (e.stealth or e.burrows) or (is_airborne(e) and not air):
		return false
	e["reveal_t"] = maxf(e.reveal_t, duration)
	return true


## Snare: a ground enemy stops moving. Airborne flyers can't be snared.
static func root(e: Dictionary, duration: float) -> bool:
	if not reaches(e, false):
		return false
	e["root_t"] = maxf(e.root_t, duration * e.cc)
	return true


## Pin: a root that can't be repeated for `immune` seconds after, or it would hold one forever.
static func pin(e: Dictionary, duration: float, immune: float) -> bool:
	if e.pin_t > 0.0 or not root(e, duration):
		return false
	e["pin_t"] = duration + immune
	return true


## Ground: pulls a flyer down so ground effects reach it.
static func ground(e: Dictionary, duration: float) -> bool:
	if not e.flying:
		return false
	e["grounded_t"] = maxf(e.grounded_t, duration)
	return true


static func is_held(e: Dictionary) -> bool:
	return e.root_t > 0.0 or e.freeze_t > 0.0


## Fraction of normal speed this step: 0 while held, negative while smoke turns it around.
## `cc` is below 1 for bosses, which shrug off most crowd control.
static func speed_factor(e: Dictionary) -> float:
	if is_held(e) or e.curl_t > 0.0:
		return 0.0
	var f: float = 1.0 - e.slow * e.cc
	if e.frenzy > 0.0:
		f *= 1.0 + e.frenzy * (1.0 - clampf(e.hp / e.max_hp, 0.0, 1.0))
	if e.haste_t > 0.0:
		f *= 1.0 + e.haste
	return -f if e.turn_t > 0.0 else f


## Chill: `stacks` chills freeze an enemy solid; then it can't be chilled for `immune` seconds.
static func chill(e: Dictionary, stacks: int, duration: float, immune: float, air: bool) -> bool:
	if not reaches(e, air) or e.resist == "freeze" or e.freeze_t > 0.0 or e.thaw_t > 0.0:
		return false
	_adapt(e, "freeze")
	e["chill"] += 1
	e["chill_t"] = 4.0
	if e.chill >= stacks:
		freeze(e, duration, immune)
	return true


static func freeze(e: Dictionary, duration: float, immune: float) -> void:
	if e.resist == "freeze":
		return
	e["chill"] = 0
	e["freeze_t"] = maxf(e.freeze_t, duration * e.cc)
	e["thaw_t"] = e.freeze_t + immune


## Crack: armor and shield are gone while it lasts.
static func crack(e: Dictionary, duration: float) -> bool:
	if (e.armor <= 0.0 and e.shield_max <= 0.0) or is_under(e):
		return false
	e["crack_t"] = maxf(e.crack_t, duration)
	e["shield"] = 0.0
	return true


## Amber: a sticky coating. The insect is slower and stings hurt it more while it lasts. The
## strongest coating counts; they don't add up.
static func coat(e: Dictionary, slowed: float, bonus: float, duration: float, air: bool) -> bool:
	if not reaches(e, air) or e.resist == "coat":
		return false
	_adapt(e, "coat")
	e["coat_slow"] = maxf(e.coat_slow if e.coat_t > 0.0 else 0.0, slowed)
	e["coat_vuln"] = maxf(e.coat_vuln if e.coat_t > 0.0 else 0.0, bonus)
	e["coat_t"] = maxf(e.coat_t, duration)
	return true


## Hush: an insect with a power can't use it.
static func hush(e: Dictionary, duration: float) -> bool:
	if not (e.has("act_cd") or e.champion != "") or is_under(e):
		return false
	e["hush_t"] = maxf(e.hush_t, duration * e.cc)
	return true


## A Jewel Beetle shrugs off whichever honey touched it last, until another one does.
static func _adapt(e: Dictionary, effect: String) -> void:
	if e.adapts:
		e["resist"] = effect


## Smoke: walks back the way it came.
static func turn(e: Dictionary, duration: float) -> void:
	e["turn_t"] = maxf(e.turn_t, duration * e.cc)


## Slug slime and Rhino Beetle charges. The strongest counts; they don't add up.
static func hasten(e: Dictionary, amount: float, duration: float) -> void:
	e["haste"] = maxf(e.haste if e.haste_t > 0.0 else 0.0, amount)
	e["haste_t"] = maxf(e.haste_t, duration)


## Armor left after Crack or Rot strips some.
static func effective_armor(e: Dictionary) -> float:
	if e.crack_t > 0.0:
		return 0.0
	var stripped: float = e.rot_stacks * e.rot_strip if e.rot_t > 0.0 else 0.0
	return maxf(0.0, e.armor - stripped)


## Applies damage (shield first) and returns what it took off, without overkill. Armor only reduces stings; burn and poison ignore it.
## Hex raises all damage taken. Nothing gets through an Ironclad's shell (battle.gd `_crack_shell`
## breaks it), and a thick hide takes its
## share off every sting (`hide`) and everything else (`hide_rest`).
static func deal(e: Dictionary, amount: float, is_sting: bool) -> float:
	if e.shell > 0:
		return 0.0
	if is_sting:
		amount = maxf(1.0, amount - effective_armor(e) - e.hide)
		if e.curl_t > 0.0:
			amount *= 1.0 - e.curl_block
		if e.coat_t > 0.0:
			amount *= 1.0 + e.coat_vuln
	else:
		amount *= e.hide_rest
	if e.vuln_t > 0.0:
		amount *= 1.0 + e.vuln
	e["unhurt_t"] = 0.0
	var soaked := minf(e.shield, amount)
	var left: float = maxf(0.0, e.hp)
	e["shield"] -= soaked
	e["hp"] -= amount - soaked
	return soaked + minf(left, amount - soaked)


static func burn(e: Dictionary, dps: float, duration: float, air: bool, by: Variant = "") -> bool:
	if not reaches(e, air) or e.resist == "burn":
		return false
	if e.burn_t <= 0.0 or dps >= e.burn_dps:
		e["burn_dps"] = dps
		e["burn_by"] = by
	_adapt(e, "burn")
	e["burn_t"] = maxf(e.burn_t, duration)
	return true


static func poison(e: Dictionary, dps_per_stack: float, max_stacks: int, duration: float, air: bool, by: Variant = "") -> bool:
	if not reaches(e, air) or e.resist == "poison":
		return false
	_adapt(e, "poison")
	e["poison_by"] = by
	# A source only adds stacks up to its own cap, so a weak area effect can't pump
	# every enemy to a strong single-target poison's cap.
	if e.poison_stacks < max_stacks:
		e["poison_stacks"] += 1
	e["poison_dps"] = maxf(e.poison_dps if e.poison_t > 0.0 else 0.0, dps_per_stack)
	e["poison_t"] = maxf(e.poison_t, duration)
	return true


static func rot(e: Dictionary, dps_per_stack: float, max_stacks: int, duration: float, armor_per_stack: float, air: bool, by: Variant = "") -> bool:
	if not reaches(e, air) or e.resist == "poison":
		return false
	_adapt(e, "poison")
	e["rot_by"] = by
	e["rot_stacks"] = mini(e.rot_stacks + 1, max_stacks)
	e["rot_dps"] = maxf(e.rot_dps, dps_per_stack)
	e["rot_strip"] = maxf(e.rot_strip, armor_per_stack)
	e["rot_t"] = duration
	return true


## Slows from different sources add up (to the cap); the same source refreshes.
static func slow(e: Dictionary, source: String, amount: float, duration: float, air: bool) -> bool:
	if not reaches(e, air) or e.resist == "slow":
		return false
	_adapt(e, "slow")
	var cur: Array = e.slows.get(source, [0.0, 0.0])
	e.slows[source] = [maxf(cur[0], amount), maxf(cur[1], duration)]
	return true


static func hex(e: Dictionary, bonus: float, duration: float) -> void:
	e["vuln"] = maxf(e.vuln if e.vuln_t > 0.0 else 0.0, bonus)
	e["vuln_t"] = maxf(e.vuln_t, duration)


## Regrowing enemies heal unless something is eating at them.
static func is_festering(e: Dictionary) -> bool:
	return e.burn_t > 0.0 or e.poison_t > 0.0 or e.rot_t > 0.0


## Advance timers and apply damage over time, adding it to `dealt` under whoever caused it.
static func tick(e: Dictionary, dt: float, slow_cap: float, dealt: Dictionary) -> void:
	e["unhurt_t"] += dt
	if e.regen > 0.0 and e.hp > 0.0 and not is_festering(e):
		e["hp"] = minf(e.max_hp, e.hp + e.regen * dt)
	if e.shield_max > 0.0 and e.unhurt_t >= e.shield_delay and e.crack_t <= 0.0:
		e["shield"] = minf(e.shield_max, e.shield + e.shield_rate * dt)
	if e.burrows and not is_held(e):
		e["burrow_clock"] = fmod(e.burrow_clock + dt, e.burrow_up + e.burrow_down)
	# Written out, because every enemy runs this at every step and a loop over the names is much slower
	if e.chill_t > 0.0:
		e.chill_t -= dt
	if e.freeze_t > 0.0:
		e.freeze_t -= dt
	if e.thaw_t > 0.0:
		e.thaw_t -= dt
	if e.crack_t > 0.0:
		e.crack_t -= dt
	if e.pin_t > 0.0:
		e.pin_t -= dt
	if e.turn_t > 0.0:
		e.turn_t -= dt
	if e.surface_t > 0.0:
		e.surface_t -= dt
	if e.haste_t > 0.0:
		e.haste_t -= dt
	if e.curl_t > 0.0:
		e.curl_t -= dt
	if e.coat_t > 0.0:
		e.coat_t -= dt
	if e.hush_t > 0.0:
		e.hush_t -= dt
	if e.bounty_t > 0.0:
		e.bounty_t -= dt
	if e.chill_t <= 0.0:
		e["chill"] = 0
	if e.burn_t > 0.0:
		dealt[e.burn_by] = dealt.get(e.burn_by, 0.0) + deal(e, e.burn_dps * minf(dt, e.burn_t), false)
		e["burn_t"] -= dt
	if e.poison_t > 0.0:
		dealt[e.poison_by] = dealt.get(e.poison_by, 0.0) + deal(e, e.poison_stacks * e.poison_dps * minf(dt, e.poison_t), false)
		e["poison_t"] -= dt
		if e.poison_t <= 0.0:
			e["poison_stacks"] = 0
			e["poison_spread"] = false
	if e.rot_t > 0.0:
		dealt[e.rot_by] = dealt.get(e.rot_by, 0.0) + deal(e, e.rot_stacks * e.rot_dps * minf(dt, e.rot_t), false)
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
	var total: float = e.coat_slow if e.coat_t > 0.0 else 0.0
	if not e.slows.is_empty():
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
	if (e.stealth or e.burrows) and e.reveal_t > 0.0:
		out.append("reveal")
	if e.freeze_t > 0.0:
		out.append("freeze")
	elif e.chill > 0:
		out.append("chill")
	if e.crack_t > 0.0:
		out.append("crack")
	if e.turn_t > 0.0:
		out.append("turn")
	if e.haste_t > 0.0:
		out.append("haste")
	if e.coat_t > 0.0:
		out.append("coat")
	if e.hush_t > 0.0:
		out.append("hush")
	if e.bounty_t > 0.0:
		out.append("bounty")
	return out
