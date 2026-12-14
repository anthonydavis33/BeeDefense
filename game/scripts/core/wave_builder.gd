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
	return out


## Deterministic spawn order: each type is spread evenly through the wave.
static func spawn_order(wcfg: Dictionary, enemies: Dictionary, n: int) -> Array:
	var c := counts(wcfg, enemies, n)
	var keyed: Array = []
	var type_index := 0
	for t in c:
		var total: int = c[t]
		for i in total:
			keyed.append([(i + 0.5) / total, type_index, t])
		type_index += 1
	keyed.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return keyed.map(func(k): return k[2])


static func spawn_interval(wcfg: Dictionary, total: int) -> float:
	var base := float(wcfg.spawn_interval)
	if total <= 0:
		return base
	return minf(base, float(wcfg.max_spawn_seconds) / total)


static func wave_bonus(wcfg: Dictionary, n: int) -> int:
	return int(wcfg.wave_bonus_base) + int(wcfg.wave_bonus_per_wave) * n
