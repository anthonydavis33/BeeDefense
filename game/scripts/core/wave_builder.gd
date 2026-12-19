## Turns the wave budget into a spawn list. Pure functions over the data files.
extends RefCounted


static func budget(wcfg: Dictionary, n: int) -> float:
	var b: float = float(wcfg.budget_base) * pow(float(wcfg.growth), n - 1)
	var every := int(wcfg.spike_every)
	if every > 0:
		if n % every == 0:
			b *= float(wcfg.spike_mult)
		elif n > every and n % every == 1:
			b *= float(wcfg.breather_mult)
	return b


static func shares(wcfg: Dictionary, n: int) -> Dictionary:
	var result: Dictionary = {}
	for entry in wcfg.mix:
		if n >= int(entry.from_wave):
			result = entry.shares
	return result


## Enemy type -> count for wave n.
static func counts(wcfg: Dictionary, enemies: Dictionary, n: int) -> Dictionary:
	var b := budget(wcfg, n)
	var sh := shares(wcfg, n)
	var out: Dictionary = {}
	for t in sh:
		var c := floori(b * float(sh[t]) / float(enemies[t].cost))
		if c > 0:
			out[t] = c
	for boss in bosses(wcfg, n):
		out[boss.type] = out.get(boss.type, 0) + 1
	return out


## Bosses come on top of the budget, on a fixed wave and then every `repeat` waves. Repeat
## visits (endless play only) have health scaled by the wave growth.
static func bosses(wcfg: Dictionary, n: int) -> Array:
	var out: Array = []
	for b in wcfg.get("bosses", []):
		var since := n - int(b.wave)
		if since >= 0 and since % int(b.repeat) == 0:
			out.append({"type": b.type, "traits": b.get("traits", []), "hp_mult": pow(float(wcfg.growth), since)})
	return out


## trait -> share of `type` that carries it in wave n (later rules replace earlier ones).
static func trait_shares(wcfg: Dictionary, type: String, n: int) -> Dictionary:
	var out: Dictionary = {}
	for rule in wcfg.get("traits", []):
		if rule.type == type and n >= int(rule.from_wave):
			out[rule.trait] = float(rule.share)
	return out


## Whether the k-th enemy (0-based) of a type gets a trait with this share: spread evenly.
static func has_trait(k: int, share: float) -> bool:
	return floori((k + 1) * share + 1e-6) > floori(k * share + 1e-6)


## Deterministic spawn order: each type is spread evenly through the wave.
## Each entry is {type, traits: Array of trait ids}.
static func spawn_order(wcfg: Dictionary, enemies: Dictionary, n: int) -> Array:
	var c := counts(wcfg, enemies, n)
	var keyed: Array = []
	var type_index := 0
	for boss in bosses(wcfg, n):
		c[boss.type] -= 1  # placed separately below
	for t in c:
		var total: int = c[t]
		var shares := trait_shares(wcfg, t, n)
		for i in total:
			var traits: Array = []
			for tr in shares:
				if has_trait(i, shares[tr]):
					traits.append(tr)
			keyed.append([(i + 0.5) / total, type_index, {"type": t, "traits": traits}])
		type_index += 1
	for boss in bosses(wcfg, n):
		keyed.append([0.5, -1, boss])
	keyed.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return keyed.map(func(k): return k[2])


## "trait type" -> count, e.g. {"armored beetle": 3}, for previews.
static func trait_counts(wcfg: Dictionary, enemies: Dictionary, n: int) -> Dictionary:
	var out: Dictionary = {}
	for s in spawn_order(wcfg, enemies, n):
		for tr in s.traits:
			var key: String = tr + " " + s.type
			out[key] = out.get(key, 0) + 1
	return out


static func spawn_interval(wcfg: Dictionary, total: int) -> float:
	var base := float(wcfg.spawn_interval)
	if total <= 0:
		return base
	return minf(base, float(wcfg.max_spawn_seconds) / total)


static func wave_bonus(wcfg: Dictionary, n: int) -> int:
	return int(wcfg.wave_bonus_base) + int(wcfg.wave_bonus_per_wave) * n
