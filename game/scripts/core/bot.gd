## The simple buyer from the design doc's simulation: build hives first (2, plus 1 more
## allowed every N waves) on the trees that cover the most path, then buy the cheapest level.
## When a hive slot is open but unaffordable, it saves for the hive.
##
## Honey strategies (how it fills each hive's 7 cells with pollen):
##   plain     never fills cells
##   dominant  fills every cell with the color the hive gathers fastest
##   red / purple / green / blue / amber   fills only with that color, where the hive can gather it
##   mixed     center and two ring cells in the fastest color, the rest in the others
##   split     two clusters: center + cells 1-3 in the fastest color, cells 4-6 in the
##             second color (if the hive has one), so the hive can hold two specials
## A full 19-cell comb adds a third touching cluster to "split", so three specials can fuse
## into a Bee God; the other layouts just carry on their pattern.
##
## Add "+<essence>" to infuse every cluster of 3+ cells once affordable:
##   +Fang, +Shell, +Wing, or +auto (whichever essence the bot holds most of).
## Add "+plant" to plant a sapling (with essence) wherever it would cover clearly more
## path than any free tree. Flags combine: "split+auto+plant".
## Caste flags: "+bomb" makes every second hive a Bomb hive; "+scout" makes every third
## hive a Scout hive, on the worst free tree (its sting reaches everywhere; only
## its stealth reveal depends on the tree).
## "+mortar" makes every third hive (the 2nd, 5th...) a Mortar aimed at the best bend in
## reach; "+swarm", "+burst" and "+lance" make every second hive that caste; "+nurse" makes
## the third hive a Nurse; "+static" and "+focus" also make every second hive that caste.
## Precedence: scout, nurse, mortar, bomb, swarm, burst, lance, static, focus.
## "+fan" makes every second hive a Fanning hive and "+martyr" a Martyr; "+lookout" makes the
## third hive a Lookout; "+waxworks" makes the second hive one.
## "+master1" and "+master2" buy each hive's first or second mastery as soon as it can.
## "+colony" buys the cheapest colony upgrade once no hive or level is left to buy.
## "+ability" uses the player abilities during waves (act_wave).
##
## On maps that change, every strategy sets each switch toward the route its hives cover best
## (weighted by their damage), and pays for map events that plug a burrow or reveal a tree or a
## flower, when one costs no more than the cheapest hive level.
##
## "+ready" reads the map's calendar of named waves and builds an answer to each before it comes.
## "+no_stealth", "+no_ironclad" and "+no_carrier" leave that one out, to check that the threat bites.
##
## Every strategy picks royal gifts in the order of GIFT_ORDER and posts the Captain three
## quarters of the way along the path. "+nogift" and "+nocaptain" turn those off.
##
## Every strategy except "plain" answers stealth: if it is coming and the bot has no Scout
## and fewer than two Toxic Pools, the next hive is a Scout. One pool leaves gaps.
extends RefCounted

const Honeycomb = preload("res://scripts/core/honeycomb.gd")

const STRATEGIES: Array[String] = [
	"plain", "dominant", "red", "purple", "green", "mixed", "split",
	"dominant+auto", "split+auto", "split+Fang", "split+Shell", "split+Wing", "split+auto+plant",
	"plain+bomb", "plain+scout", "split+bomb", "split+scout", "split+auto+bomb+scout",
	"split+auto+plant+bomb+scout",
	"plain+mortar", "plain+swarm", "split+mortar", "split+swarm", "split+auto+plant+mortar+swarm",
	"blue", "amber", "plain+burst", "split+burst", "plain+lance", "split+lance", "split+nurse", "plain+ability",
	"plain+static", "split+static", "plain+focus", "split+focus",
	"plain+fan", "split+fan", "split+waxworks", "plain+martyr", "split+martyr", "plain+lookout", "split+lookout", "plain+master1", "plain+master2", "split+master1", "split+master2",
	"split+auto+master1", "split+auto+plant+master1",
	"plain+colony", "split+colony", "split+auto+colony", "split+auto+plant+colony", "split+auto+ability", "split+auto+plant+mortar+lance+nurse+ability",
]
const NON_ESSENCE_FLAGS := ["plant", "bomb", "scout", "mortar", "swarm", "burst", "lance", "static", "focus", "nurse", "fan", "waxworks", "martyr", "lookout", "master1", "master2", "ability", "colony", "nogift", "nocaptain", "ready", "alt", "no_stealth", "no_ironclad", "no_carrier"]
## Plain power first; gifts not listed come last.
const GIFT_ORDER := ["barbs", "wings", "sight", "embers", "venom", "frost", "resin", "alchemy", "nectar", "gold", "feast", "training"]
## Plant only where a spot covers at least this much more path than the best free tree.
const PLANT_MARGIN := 2.0
## "+ready" builds the first (or with "+alt" the second) of these before a named wave needs it.
const ANSWERS := {"stealth": ["scout", "lookout"], "ironclad": ["lance", "bomb"], "carrier": ["martyr", "focus"]}
const READY_AHEAD := 3
const LOOKAHEAD := 1  ## waves ahead the bot builds for a nest that opens later (3 did worse)


static func allowed_hives(b) -> int:
	var sim: Dictionary = b.cfg.sim
	var next: int = b.wave + 1
	var allowed := int(sim.bot_start_hives) + floori(float(next - 1) / float(sim.bot_extra_hive_every))
	if int(b.cfg.rules.max_hives) > 0:
		allowed = mini(allowed, int(b.cfg.rules.max_hives))
	return mini(allowed, b.trees.size())


static func next_caste(b, parts: Array) -> String:
	var n: int = b.hives.size()
	if "ready" in parts:
		var need := missing_answer(b, parts)
		if need != "":
			return ANSWERS[need][1 if "alt" in parts else 0]
	elif parts[0] != "plain" and needs_detection(b):
		return "scout"
	if "scout" in parts and n % 3 == 2:
		return "scout"
	if "nurse" in parts and n == 2:
		return "nurse"
	if "lookout" in parts and n == 2:
		return "lookout"
	if "waxworks" in parts and n == 1:
		return "waxworks"
	if "mortar" in parts and n % 3 == 1:
		return "mortar"
	if "bomb" in parts and n % 2 == 1:
		return "bomb"
	for caste in ["swarm", "burst", "lance", "static", "focus", "fan", "martyr"]:
		if caste in parts and n % 2 == 1:
			return caste
	return "sting"


## The first need of the named waves ahead that too few hives answer, or "".
static func missing_answer(b, parts: Array) -> String:
	for n in range(b.wave + 1, b.wave + 1 + READY_AHEAD):
		var needs: Array = b.WaveBuilder.threat(b.cfg.waves, n).get("needs", []).duplicate()
		for rule in b.cfg.waves.get("extra_traits", []):  # a challenge's own
			if n >= int(rule.from_wave) and not rule.trait in needs:
				needs.append(rule.trait)
		for need in needs:
			if ANSWERS.has(need) and not "no_" + need in parts and b.answers(need) < (1 if n < 20 else 2):
				return need
	return ""


## Whether the next wave brings stealth and the hives can't reliably reveal it yet.
static func needs_detection(b) -> bool:
	var coming := false
	var pools := 0
	for key in b.wave_trait_counts(b.wave + 1):
		coming = coming or str(key).begins_with("stealth ")
	if not coming:
		return false
	for i in b.hives:
		if b.caste_of(i).has("reveal_radius"):
			return false
		for inf in b.hives[i].infusions:
			if b.specials[inf.special].has("reveal_seconds"):
				pools += 1
	return pools < 2


static func act(b, strategy: String = "plain") -> void:
	var parts := strategy.split("+")
	if not b.offer.is_empty() and not "nogift" in parts:
		b.take_gift(best_gift(b))
	b.send_captain(Vector2(0.1, b.map_size.y - 0.1) if "nocaptain" in parts else b.path.position_at(b.path.length * 0.75))
	for k in 2:
		if "master%d" % (k + 1) in parts:
			for i in b.hives:
				b.master(i, k)
	set_switches(b)
	while true:
		var caste := next_caste(b, parts)
		if not b.is_caste_open(caste):  # a challenge rules it out
			caste = "sting"
		var free := worst_free_tree(b) if caste == "scout" and not "ready" in parts else best_free_tree(b)
		if b.hives.size() < allowed_hives(b) and free >= 0:
			if not b.build_hive(free, caste):
				break  # save wax for the hive
			continue
		var cheapest := -1
		var cost := 1 << 30
		for i in b.hives:
			var c: int = b.upgrade_cost(i)
			if c >= 0 and c < cost:
				cost = c
				cheapest = i
		var deal := useful_event(b)
		if not deal.is_empty() and (cheapest < 0 or int(b.pay_cost(deal).get("wax", 0)) <= cost) and b.pay(deal):
			continue
		# Every level bought: a player who looks ahead fills the other trees too
		if cheapest < 0 and "ready" in parts and free >= 0 and b.build_hive(free, caste):
			continue
		if cheapest < 0 and "colony" in parts and buy_colony(b):
			continue
		if cheapest < 0 or not b.upgrade(cheapest):
			break
	paint(b, parts[0])
	if "plant" in parts:
		plant(b)
	for p in parts.slice(1):
		if not p in NON_ESSENCE_FLAGS:
			infuse(b, p)


## Point each switch at the route the hives cover best, weighted by each hive's damage. With no
## hives yet, the route the best trees cover.
static func set_switches(b) -> void:
	for t in b.toggles.size():
		if b.toggles[t].kind != "switch":
			continue
		var best := -1.0
		var pick := 0
		for pos in 2:
			var state: Array = b.toggle_state.duplicate()
			state[t] = pos
			var lanes: Array = b.walk_lanes_with(state, b.wave + 1)
			var score := 0.0
			if b.hives.is_empty():
				var covers: Array = []
				for i in b.trees.size():
					covers.append(b.path.coverage(b.trees[i], b.hive_range(), 0.2, lanes))
				covers.sort()
				covers.reverse()
				for c in covers.slice(0, allowed_hives(b)):
					score += c
			else:
				for i in b.hives:
					score += b.hive_dps(i) * b.path.coverage(b.trees[i], b.hive_range(i), 0.2, lanes)
			if score > best + 0.001:
				best = score
				pick = pos
		if pick != int(b.toggle_state[t]):
			b.flip(t)


## The cheapest event to pay for that plugs a burrow or brings a tree or a flower, or {}.
static func useful_event(b) -> Dictionary:
	var pick := {}
	for ev in b.map_events:
		if not ev.has("pay") or b.fired.has(ev.id) or b.pay_problem(ev) != "":
			continue
		var useful := false
		for a in ev.do:
			var tile: String = str(a.get("to", "")) if a.kind == "set_tile" else (str(b.under.get(a.at, "grass")) if a.kind == "clear" else "")
			useful = useful or a.kind == "plug" or tile == "tree" or tile.begins_with("flower:")
		if useful and (pick.is_empty() or int(b.pay_cost(ev).get("wax", 0)) < int(b.pay_cost(pick).get("wax", 0))):
			pick = ev
	return pick


static func best_gift(b) -> String:
	for id in GIFT_ORDER:
		if id in b.offer:
			return id
	return b.offer[0]


static func buy_colony(b) -> bool:
	var pick := ""
	for id in b.colony_types:
		var cost: int = b.colony_cost(id)
		if cost >= 0 and (pick == "" or cost < b.colony_cost(pick)):
			pick = id
	return pick != "" and b.buy_colony(pick)


## Called a few times a second during a wave: spends abilities the way a careful player might.
static func act_wave(b) -> void:
	var front = null
	for e in b.enemies:
		if front == null or e.dist > front.dist:
			front = e
	if front == null:
		return
	for id in b.abilities:
		var late: float = front.dist / b.path.length
		match str(b.abilities[id].kind):
			"trap":
				b.use_ability(id, b.path.position_at(b.path.length - 4.0))
			"lure":
				if late > 0.7:
					b.use_ability(id, b.path.position_at(front.dist - 1.0, front.lane))
			"guard":
				if late > 0.6 and late < 0.9:
					b.use_ability(id, b.path.position_at(front.dist + 0.5))
			"smoke":
				if late > 0.8:
					b.use_ability(id, front.pos)
			"strike":
				if late > 0.6:
					b.use_ability(id, front.pos)


static func best_free_tree(b) -> int:
	var cover := tree_values(b)
	var best := -1
	for i in b.trees.size():
		if b.hives.has(i) or not b.is_tree_ready(i):
			continue
		if best < 0 or cover[i] > cover[best]:
			best = i
	return best


static func worst_free_tree(b) -> int:
	var cover := tree_values(b)
	var worst := -1
	for i in b.trees.size():
		if b.hives.has(i) or not b.is_tree_ready(i):
			continue
		if worst < 0 or cover[i] < cover[worst]:
			worst = i
	return worst


## Each tree's coverage of the trails insects take in the next LOOKAHEAD waves. Trees by a nest that opens later
## count for nothing until it's about to open.
static func tree_values(b) -> Array:
	var lanes: Array = b.open_trails(b.wave + LOOKAHEAD)
	if lanes == b.active_lanes():
		return b.tree_coverage
	return range(b.trees.size()).map(func(i): return b.path.coverage(b.trees[i], b.hive_range(), 0.05, lanes))


## The color each cell should end up with for this hive, or "" to leave it empty. Cells are
## filled in order: center first, then around, so clusters grow from the center.
static func plan_cells(b, i: int, strategy: String) -> Array:
	var rates: Dictionary = b.pollen_rates(i)
	var ranked: Array = rates.keys()
	ranked.sort_custom(func(x, y): return rates[x] > rates[y])
	var size: int = b.hives[i].cells.size()
	var out: Array = []
	out.resize(size)
	out.fill("")
	if ranked.is_empty() or strategy == "plain":
		return out
	match strategy:
		"dominant":
			out.fill(ranked[0])
		"mixed":
			for k in size:
				out[k] = ranked[0] if k <= 2 else ranked[(k - 2) % ranked.size()]
		"split":
			var second: String = ranked[1] if ranked.size() > 1 else ranked[0]
			for k in size:
				out[k] = ranked[0] if k <= 3 else second
			if size > 7:
				# First color fills 7-10. The third cluster is 11-13, touching both others; with
				# only two colors it's 14-16 in the first color, walled off by the second.
				for k in [7, 8, 9, 10]:
					out[k] = ranked[0]
				if ranked.size() > 2:
					for k in [11, 12, 13]:
						out[k] = ranked[2]
				else:
					for k in [14, 15, 16]:
						out[k] = ranked[0]
		_:
			if rates.has(strategy):
				out.fill(strategy)
	return out


static func plant(b) -> void:
	var cost: Dictionary = b.plant_cost()
	for k in cost:
		if b.essence.get(k, 0) < cost[k]:
			return
	# Don't plant while another tree is still growing.
	for i in b.trees.size():
		if not b.is_tree_ready(i):
			return
	var best_free := 0.0
	for i in b.trees.size():
		if not b.hives.has(i):
			best_free = maxf(best_free, b.tree_coverage[i])
	var spot := best_plant_spot(b)
	if spot.x >= 0.0 and b.path_coverage_at(spot) >= best_free + PLANT_MARGIN:
		b.plant(spot)


## Grid search for the valid spot covering the most path; (-1, -1) if none.
static func best_plant_spot(b) -> Vector2:
	var best := Vector2(-1, -1)
	var best_cov := -1.0
	var y := 0.5
	while y < b.map_size.y:
		var x := 0.5
		while x < b.map_size.x:
			var p := Vector2(x, y)
			if b.plant_problem(p) == "":
				var cov: float = b.cover(p, b.hive_range(), 0.2)
				if cov > best_cov:
					best_cov = cov
					best = p
			x += 0.5
		y += 0.5
	return best


## Infuse each un-infused cluster of 3+ cells, if the bot can afford it.
static func infuse(b, policy: String) -> void:
	for i in b.hives:
		for group in Honeycomb.all_clusters(b.hives[i].cells):
			var kind := policy
			if policy == "auto":
				kind = ""
				for k in b.essence_kinds():
					if kind == "" or b.essence[k] > b.essence[kind]:
						kind = k
			b.infuse(i, group[0], kind)


static func paint(b, strategy: String) -> void:
	for i in b.hives:
		var want := plan_cells(b, i, strategy)
		for cell in want.size():
			if want[cell] != "" and b.hives[i].cells[cell] != want[cell]:
				if not b.paint(i, cell, want[cell]):
					break
