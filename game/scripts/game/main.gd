## Greybox game: draws the battle core and turns input into battle commands.
## All rules live in scripts/core; this file only renders and reads input.
extends Node2D

const GameData = preload("res://scripts/core/game_data.gd")
const Battle = preload("res://scripts/core/battle.gd")
const Effects = preload("res://scripts/core/effects.gd")
const HexMap = preload("res://scripts/core/hex_map.gd")
const Honeycomb = preload("res://scripts/core/honeycomb.gd")
const HelpScreen = preload("res://scripts/game/help_screen.gd")
const GuideScreen = preload("res://scripts/game/guide_screen.gd")
const MapEditor = preload("res://scripts/game/map_editor.gd")
const Mods = preload("res://scripts/core/mods.gd")
const Share = preload("res://scripts/core/share.gd")
const Tips = preload("res://scripts/game/tips.gd")
const Goals = preload("res://scripts/core/goals.gd")
const Sound = preload("res://scripts/game/sound.gd")
const PlaytestLog = preload("res://scripts/game/playtest_log.gd")

const FIXED_DT := 0.05
const ORIGIN := Vector2(40, 100)
const SPEEDS: Array[int] = [1, 2, 3]

const COL_GRASS := Color("#5b8f45")
const COL_WATER := Color("#4a86b8")
const COL_PATH := Color("#c9a86a")
const COL_PATH_EDGE := Color("#9c7f4b")
const COL_TREE := Color("#2f5a2a")
const COL_YOUNG_TREE := Color("#3f7a35")
const COL_SAPLING := Color("#8fcf6a")
const COL_WAX_BALL := Color("#e8b04a")
const COL_TRUNK := Color("#6b4a2b")
const COL_HIVE := Color("#f2b632")
const COL_HIVE_EDGE := Color("#8a5a12")
const COL_RANGE := Color(1, 1, 0.6, 0.12)
const COL_RANGE_EDGE := Color(1, 1, 0.6, 0.6)
const COL_STING := Color(1, 0.95, 0.4)
const STATUS_COLORS := {
	"burn": Color("#d9452b"), "slow": Color("#8a4fd1"), "poison": Color("#4fb54a"),
	"rot": Color("#8a8f2a"), "hex": Color("#e85fd8"), "root": Color("#ffffff"),
	"reveal": Color("#7fe3e0"), "freeze": Color("#d5f3ff"), "chill": Color("#58c4f0"),
	"crack": Color("#ff9d7a"), "turn": Color("#bdbdbd"),
	"haste": Color("#ffb03a"), "coat": Color("#f0a030"), "hush": Color("#c9a2ff"), "bounty": Color("#d7e34a"),
}
const COL_GOD := Color("#ffe066")

var data: Dictionary
var battle
var unit := 40.0
var speed := 1
var paused := false
var accum := 0.0
var selected_tree := -1
var hover_tree := -1
var selected_enemy := -1  ## id of the insect being inspected
var picked_event := ""  ## a map event clicked once; a second click on it pays
var flashes: Array = []
var message := ""
var message_time := 0.0

var lbl_status: Label
var lbl_phase: Label
var lbl_preview: Label
var lbl_selection: Label
var btn_start: Button
var btn_pause: Button
var speed_buttons: Array[Button] = []
var btn_build: Button  ## builds a Sting hive (key B)
var build_buttons: Dictionary = {}  ## caste -> Button
var btn_upgrade: Button
var btn_sell: Button
var opt_target: OptionButton

## Honeycomb panel (shown when a hive is selected)
const HEX_R := 20.0
var honey_panel: PanelContainer
## Colony upgrades and the map choice (shown when no hive is selected)
var colony_panel: PanelContainer
var colony_buttons: Dictionary = {}
var map_row: HFlowContainer  ## wraps when records make the buttons wider
var map_buttons: Dictionary = {}
var map_id := "meadow"
var difficulty := "normal"
var difficulty_buttons: Dictionary = {}
var challenge := ""  ## a key of challenges.json, or ""
var opt_challenge: OptionButton
var lbl_challenge: Label
## How the game went, shown when it ends; Close or Esc hides it
var summary_panel: PanelContainer
var lbl_summary: RichTextLabel
var btn_again: Button
## Royal gift choice: covers the map until one is picked
var gift_panel: PanelContainer
var gift_buttons: Array[Button] = []
var lbl_gifts: Label
## Captain mode: the next click sends the Captain (right-click does it any time)
var sending := false
## Best wave cleared on each map and difficulty, kept between sessions
var record_path := "user://records.json"
var records: Dictionary = {}
## A game kept between sessions: {version, map, difficulty, battle}. It's the state at the start
## of the wave being played, or between waves if the game closes then. Deleted on a loss.
var save_path := "user://save.dat"
var saved: Dictionary = {}
var btn_continue: Button
## Sound effects; null in tool runs
var sound: Sound
var settings_path := "user://settings.cfg"
## Insects stopped over all games and goals reached (goals.gd)
var profile_path := "user://profile.json"
var profile: Dictionary = Goals.new_profile()
var goals_now: Array = []  ## goals reached in this game
var lbl_goal: Label  ## announces a goal
var goal_time := 0.0
var btn_sound: Button
var btn_guide: Button
var btn_editor: Button  ## back to the editor, while playtesting its map
var custom_map: Dictionary = {}  ## the editor's map being played; map_id is then "custom"
var editor_map: Dictionary = {}  ## the editor's work, kept while it's closed
var mods_dir := Mods.DIR  ## where data mods are looked for
var mods_found: Array = []  ## Mods.find: every mod there, used or not
var mod_problems: Dictionary = {}  ## mod id -> what's wrong with it; a mod with problems can't be turned on
var enabled_mods: Array = []  ## ids of the mods in use, kept in the settings
var mod_row: HFlowContainer
var mod_map_buttons: Dictionary = {}
## First-game tips; finished ones are kept in the profile
var tip_panel: PanelContainer
var lbl_tip: Label
var btn_no_tips: Button
var tip: Dictionary = {}
var tip_clock := 0.0  ## time to the next look for a tip
var tip_shown: Dictionary = {}  ## tip id -> seconds it has been up
## Auto: the next wave starts by itself a few seconds after the last one
const AUTO_SECONDS := 4.0
var auto_next := false
var auto_t := 0.0
var btn_auto: Button
var hex_ctl: Control
var lbl_pollen: Label
var lbl_attack: Label
var attack_scroll: ScrollContainer  ## scrolls the attack text once it reaches the bottom of the window
var brush := ""
var brush_buttons: Dictionary = {}
var hover_cell := -1

## Plant mode: click grass to plant a sapling with essence
var planting := false
var plant_hover := Vector2(-1, -1)
var btn_plant: Button
## Aim mode: click the map to set the selected Mortar hive's target spot
var aiming := false
var btn_aim: Button
var master_buttons: Array[Button] = []  ## the selected hive's two masteries, until it picks one
## Cast mode: click the map to use this player ability
var casting := ""
var ability_buttons: Dictionary = {}
var preview_for: Array = []  ## which battle and wave the preview text is for
var lbl_new: Label  ## what's new in the next wave
var beams: Array = []  ## Bee God strikes: {from, at, t, color}
var combo_rings: Array = []  ## {pos, t, color}

## Tools that drive this scene set tool_run before adding it: no help screen and no log.
var tool_run := false
var ui_layer: CanvasLayer
var help: ColorRect  ## the open overlay: a HelpScreen or GuideScreen
var overlay := "help"  ## which of the two it is, for the log
var playtest_log: PlaytestLog
var log_dirs: Array = PlaytestLog.default_dirs()
var wave_combos := {}  ## combo triggers this wave, for the log
var wave_leaks := {}  ## enemy type -> leaks this wave, for the log
var end_logged := false
var hex_cache: Dictionary = {}  ## hex tile shapes in pixels for the current map
var map_layer: Node2D  ## draws hex tiles behind the rest of the map


func _ready() -> void:
	if not tool_run:
		_load_mods()
	data = _load_data()
	unit = float(data.map.unit_px)
	_build_ui()
	if not tool_run:
		_load_records()
		_load_profile()
		_load_save()
		_load_sound()
		playtest_log = PlaytestLog.new(log_dirs)
		_log("session_start", {"version": ProjectSettings.get_setting("application/config/version", "?"),
			"date": Time.get_datetime_string_from_system()})
	_new_battle()
	if not tool_run:
		_show_help()


## Starts a fresh game, or carries on from a saved battle.
func _new_battle(from: Dictionary = {}) -> void:
	var fresh := _load_data(difficulty, challenge)
	summary_panel.visible = false
	fresh["seed"] = 1 if tool_run else randi()
	battle = Battle.new(fresh)
	if not from.is_empty():
		battle.load_state(from)
	selected_tree = -1
	selected_enemy = -1
	auto_t = 0.0
	paused = false
	accum = 0.0
	flashes.clear()
	beams.clear()
	planting = false
	aiming = false
	casting = ""
	sending = false
	wave_combos.clear()
	wave_leaks.clear()
	end_logged = false
	goals_now = []
	_log("game_start", {"map": map_id, "difficulty": difficulty, "challenge": challenge, "mods": enabled_mods.duplicate(), "lives": battle.lives, "wax": battle.wax,
		"resumed": battle.wave})


func _process(delta: float) -> void:
	if battle.state == "wave" and not paused and help == null:
		accum += delta * speed
		while accum >= FIXED_DT and battle.state == "wave":
			battle.step(FIXED_DT)
			accum -= FIXED_DT
	else:
		accum = 0.0

	for ev in battle.events:
		_event_sound(ev)
		match ev.kind:
			"sting":
				var col: Color = COL_STING if ev.color == "" else Color(battle.honey_types[ev.color].color)
				var caste: String = ev.get("caste", "sting")
				var ft: float = float(ev.get("flight", 0.3 if caste == "bomb" else (0.25 if caste == "fan" else 0.12)))
				flashes.append({"from": ev.from, "to": ev.to + _lane_offset(ev.target) if ev.has("target") else ev.to, "t": ft, "max_t": ft,
					"color": col, "caste": caste, "splash": float(ev.get("splash", 0.0)),
					"jumps": ev.get("jumps", []), "cone": float(ev.get("cone", 0.0)), "reach": float(ev.get("reach", 0.0)), "power": float(ev.get("power", 1.0))})
			"wave_cleared":
				_say("Wave %d cleared  +%d wax" % [ev.wave, ev.bonus])
				_log_wave_end()
				_save_record(ev.wave)
				_save_game()
				_check_goals()
			"kill":
				profile.kills[ev.type] = profile.kills.get(ev.type, 0) + 1
			"champion_down":
				combo_rings.append({"pos": ev.pos, "t": 0.35, "color": COL_GOD, "r": 1.2})
				_say("%s stopped  +%d wax, +%d %s" % [ev.name, ev.wax, ev.count, ev.essence])
			"web":
				flashes.append({"from": ev.from, "to": ev.to, "t": 0.4, "max_t": 0.4, "color": Color.WHITE, "caste": "sting", "splash": 0.0})
			"drain":
				flashes.append({"from": ev.from, "to": ev.to, "t": 0.3, "max_t": 0.3, "color": Color("#ff5a6f"), "caste": "sting", "splash": 0.0})
			"blast":
				combo_rings.append({"pos": ev.pos, "t": 0.4, "color": Color("#ff8a1f"), "r": ev.radius})
			"leak":
				wave_leaks[ev.type] = wave_leaks.get(ev.type, 0) + 1
			"weather":
				_say("%s: %s" % [battle.weather_types[ev.weather].name, battle.weather_types[ev.weather].desc])
			"map":
				_say(ev.text)
			"shell":
				var sc: Color = COL_WAX_BALL if ev.color == "" else Color(battle.honey_types[ev.color].color)
				combo_rings.append({"pos": ev.pos, "t": 0.35, "color": sc, "r": float(ev.radius)})
			"hatch":
				combo_rings.append({"pos": ev.pos, "t": 0.35, "color": Color(battle.enemy_types[ev.type].color).lightened(0.4), "r": 0.7})
			"combo":
				wave_combos[ev.combo] = wave_combos.get(ev.combo, 0) + 1
				combo_rings.append({"pos": ev.pos, "t": 0.35, "color": Color(battle.combos[ev.combo].color),
					"r": float(battle.combos[ev.combo].get("radius", 0.5))})
			"ability":
				combo_rings.append({"pos": ev.pos, "t": 0.5, "color": Color(battle.abilities[ev.ability].color), "r": ev.radius})
			"captain":
				flashes.append({"from": ev.from, "to": ev.to, "t": 0.12, "max_t": 0.12, "color": COL_GOD, "caste": "sting", "splash": 0.0})
			"captain_level":
				combo_rings.append({"pos": ev.pos, "t": 0.35, "color": COL_GOD, "r": 1.0})
				_say("The Captain reached level %d" % ev.level)
			"raid":
				flashes.append({"from": ev.from, "to": ev.to, "t": 0.4, "max_t": 0.4, "color": Color("#ff5a1f"), "caste": "sting", "splash": 0.0})
				combo_rings.append({"pos": ev.to, "t": 0.35, "color": Color("#ff5a1f"), "r": 0.7})
			"leap":
				flashes.append({"from": ev.from, "to": ev.to, "t": 0.3, "max_t": 0.3, "color": Color("#9fd14b"), "caste": "swarm", "splash": 0.0})
			"god":
				beams.append({"from": ev.from, "at": ev.at, "t": 0.5, "color": Color(battle.honey_types[ev.god].color)})
			"crowned":
				combo_rings.append({"pos": ev.pos, "t": 0.35, "color": COL_GOD, "r": 1.5})
				_say("A Bee God is crowned: %s!" % battle.gods[ev.god].name)
				_log("god", {"god": ev.god})
				_check_goals()
	battle.events.clear()
	if not battle.is_active() and not end_logged:
		end_logged = true
		if battle.state == "lost":
			_log_wave_end()
			_delete_save()
			_sfx("lost")
			_check_goals()
		_log("game_end", {"result": battle.state, "damage": _damage_list(), "champions": battle.champions_stopped})
		_show_summary()

	for f in flashes:
		f["t"] -= delta
	flashes = flashes.filter(func(f): return f.t > 0.0)
	for r in combo_rings:
		r["t"] -= delta
	combo_rings = combo_rings.filter(func(r): return r.t > 0.0)
	for b in beams:
		b["t"] -= delta
	beams = beams.filter(func(b): return b.t > 0.0)
	message_time = maxf(0.0, message_time - delta)
	_auto_start(delta)
	_update_tip(delta)
	goal_time = maxf(0.0, goal_time - delta)
	lbl_goal.visible = goal_time > 0.0

	_refresh_ui()
	queue_redraw()


# --- Input -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if help != null:
		if help is MapEditor:
			return  # it closes with its own button, so a stray key can't lose work
		if event is InputEventKey and event.pressed and not event.echo \
				and event.keycode in [KEY_H, KEY_G, KEY_ESCAPE, KEY_SPACE, KEY_ENTER]:
			_close_help()
		return
	if not battle.offer.is_empty():
		# Nothing else until a gift is picked
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_1, KEY_2, KEY_3]:
			_on_gift(event.keycode - KEY_1)
		return
	if event is InputEventMouseMotion:
		hover_tree = _tree_at(event.position)
		plant_hover = (event.position - ORIGIN) / unit
	elif event is InputEventMouseButton and event.pressed:
		plant_hover = (event.position - ORIGIN) / unit
		if aiming:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if battle.set_aim(selected_tree, plant_hover):
					aiming = false
					_say("Mortar aimed")
					_log("aim", {"tree": selected_tree, "x": snappedf(plant_hover.x, 0.1), "y": snappedf(plant_hover.y, 0.1)})
				else:
					_say("Out of this mortar's range")
			else:
				aiming = false
			return
		if sending:
			sending = false
			_send_captain(plant_hover)
			return
		if casting != "":
			if event.button_index == MOUSE_BUTTON_LEFT:
				var why: String = battle.ability_problem(casting, plant_hover)
				if why != "":
					_say(why)
					return
				battle.use_ability(casting, plant_hover)
				_log("ability", {"ability": casting, "x": snappedf(plant_hover.x, 0.1), "y": snappedf(plant_hover.y, 0.1)})
			casting = ""
			return
		if planting:
			if event.button_index == MOUSE_BUTTON_LEFT:
				var problem: String = battle.plant_problem(plant_hover)
				if problem != "":
					_say(problem)
				else:
					selected_tree = battle.plant(plant_hover)
					planting = false
					_log("plant", {"tree": selected_tree})
					_sfx("build")
					_say("Planted: holds a hive from wave %d" % battle.tree_ready[selected_tree])
			else:
				planting = false
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if _tree_at(event.position) < 0 and _click_map(HexMap.cell_at(plant_hover)):
				return
			picked_event = ""
			selected_tree = _tree_at(event.position)
			selected_enemy = _enemy_at(event.position) if selected_tree < 0 else -1
			if not _inspected().is_empty():
				_log("inspect", {"type": _inspected().type})
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_send_captain(plant_hover)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				if battle.state in ["build", "won"]:
					_on_start()
				else:
					_on_pause()
			KEY_P:
				_on_pause()
			KEY_1, KEY_2, KEY_3:
				_set_speed(SPEEDS[event.keycode - KEY_1])
			KEY_B:
				_on_build()
			KEY_U:
				_on_upgrade()
			KEY_S:
				_on_sell()
			KEY_R when not battle.is_active():
				_new_battle()
			KEY_T:
				_on_plant()
			KEY_A:
				_on_aim()
			KEY_F:
				sending = not sending and battle.is_active() and battle.has_captain()
				planting = false
				aiming = false
				casting = ""
				if sending:
					_say("Click where the Captain should go")
			KEY_H:
				_show_help()
			KEY_G:
				_show_guide()
			KEY_N:
				_on_auto()
			KEY_M:
				_on_sound()
			KEY_ESCAPE:
				summary_panel.visible = false
				selected_tree = -1
				selected_enemy = -1
				planting = false
				aiming = false
				casting = ""
				sending = false
			_:
				for id in battle.abilities:
					if event.keycode == OS.find_keycode_from_string(battle.abilities[id].key):
						_on_ability(id)


## A click on a switch flips it; a click on something to pay for asks, and a second click pays.
func _click_map(cell: Vector2i) -> bool:
	if not data.map.has("hex"):
		return false
	var s: int = battle.switch_at(cell)
	if s >= 0:
		var why: String = battle.flip_problem(s)
		if why != "":
			_say(why)
		else:
			battle.flip(s)
			_sfx("build")
			_say("Switch flipped: insects that come out from now on take the other way")
			_log("flip", {"switch": HexMap.key_of(cell), "to": battle.toggle_state[s]})
		return true
	var ev: Dictionary = battle.event_at(cell)
	if ev.is_empty():
		return false
	var cost := _cost_text(battle.pay_cost(ev))
	if picked_event != ev.id:
		picked_event = ev.id
		_say("%s: %s for %s. Click it again to pay" % [ev.name, _event_effect(ev), cost])
		return true
	picked_event = ""
	var why: String = battle.pay_problem(ev)
	if why != "":
		_say(why)
	elif battle.pay(ev):
		_sfx("build")
		_say("%s: done" % ev.name)
		_log("pay", {"event": ev.id})
	return true


func _cost_text(cost: Dictionary) -> String:
	var parts: Array = []
	for k in cost:
		parts.append("%d %s" % [cost[k], k if k == "wax" else k + " essence"])
	return " and ".join(parts)


## What paying for a map event does, in a few words.
func _event_effect(ev: Dictionary) -> String:
	var parts: Array = []
	for a in ev.do:
		match a.kind:
			"clear":
				var under: String = battle.under.get(a.at, "grass")
				parts.append("clear it" + (" to find a tree" if under == "tree" else (" to find a %s flower" % under.substr(7) if under.begins_with("flower:") else "")))
			"plug":
				parts.append("plug the burrow")
			"unplug":
				parts.append("open the burrow")
			"set_switch":
				parts.append("set the switch")
			"set_tile":
				parts.append("change the ground")
	return ", ".join(parts) if parts else "do it"


func _tree_at(px: Vector2) -> int:
	for i in battle.trees.size():
		if _to_px(battle.trees[i]).distance_to(px) <= unit * 0.6:
			return i
	return -1


## The insect drawn nearest to px, or -1.
func _enemy_at(px: Vector2) -> int:
	var best := -1
	var best_d := unit * 0.6
	for e in battle.enemies:
		var d := _to_px(e.pos + _lane_offset(e)).distance_to(px)
		if not e.tunnel and d < best_d:
			best_d = d
			best = e.id
	return best


func _from_px(px: Vector2) -> Vector2:
	return (px - ORIGIN) / unit


func _to_px(u: Vector2) -> Vector2:
	return ORIGIN + u * unit


# --- Drawing -----------------------------------------------------------------

func _draw() -> void:
	var map_size := Vector2(data.map.size[0], data.map.size[1]) * unit
	var hex: bool = data.map.has("hex")
	if hex:
		_update_map_layer()
	else:
		draw_rect(Rect2(ORIGIN, map_size), COL_GRASS)
		if not hex_cache.is_empty():
			hex_cache = {}
			map_layer.queue_redraw()

	for w in battle.water:
		if not hex:
			_draw_area(_to_px(w.pos), w.r * unit, COL_WATER, Color.TRANSPARENT)

	# The second trail goes first, so the one that's open from the start lies on top
	var pts := PackedVector2Array()
	for lane in range(battle.path.lanes.size() - 1, -1, -1):
		pts = PackedVector2Array()
		for p in battle.path.lanes[lane].points:
			pts.append(_to_px(p))
		var open: bool = battle.is_trail_open(lane, battle.wave + (0 if battle.state == "wave" else 1))
		if not hex:
			draw_polyline(pts, COL_PATH_EDGE if open else COL_GRASS.darkened(0.2), unit * 0.9)
			draw_polyline(pts, COL_PATH if open else COL_GRASS.lerp(COL_PATH, 0.35), unit * 0.75)
		if lane < battle.nest_routes.size():  # one label per nest
			_draw_label(pts[0] + Vector2(4, -unit * 0.55), "enter" if open else "opens on wave %d" % battle.trail_from[lane], Color.WHITE)
	for t in battle.path.tunnels:
		var lane: int = int(t[2]) if t.size() > 2 else 0
		# On a hex map a tunnel is a burrow's way underground, unless it runs under tunnel tiles
		var mid: Vector2 = battle.path.position_at((t[0] + t[1]) * 0.5, lane)
		if hex and battle.hex_cells.get(HexMap.cell_at(mid), "") != "tunnel":
			_draw_burrow_way(t[0], t[1], lane)
		else:
			_draw_tunnel(t[0], t[1], lane)
	if hex:
		_draw_map_hover()
	draw_circle(pts[pts.size() - 1], unit * 0.5, Color("#7a4a1e"))
	_draw_label(pts[pts.size() - 1] + Vector2(-unit * 0.6, -unit * 0.6), "queen", Color.WHITE)

	var focus := selected_tree if selected_tree >= 0 else hover_tree
	if focus >= 0:
		_draw_range(focus)
		for link in battle.tree_links[focus]:
			_draw_dashed(_to_px(battle.trees[focus]), _to_px(battle.flowers[link.flower].pos), Color(1, 1, 1, 0.55))

	for f in battle.flowers:
		_draw_flower(_to_px(f.pos), Color(battle.honey_types[f.color].color))

	# Pools and spore clouds on the path
	for z in battle.zones:
		var col := _special_color(z.special)
		col.a = 0.35 if battle.specials[z.special].kind == "pool" else 0.25
		var d: float = z.dist - z.half
		while d <= z.dist + z.half:
			draw_circle(_to_px(battle.path.position_at(d, z.lane)), unit * 0.42, col)
			d += 0.2

	# Auras around hives: Scout's stealth reveal, then Fog
	for i in battle.hives:
		var caste: Dictionary = battle.caste_of(i)
		if caste.has("reveal_radius"):
			var rc: Color = STATUS_COLORS["reveal"]
			rc.a = 0.8 if i == selected_tree else 0.35
			_draw_area(_to_px(battle.trees[i]), float(caste.reveal_radius) * unit, Color.TRANSPARENT, rc)
		if caste.has("boost_radius") and i == selected_tree:
			_draw_area(_to_px(battle.trees[i]), float(caste.boost_radius) * unit, Color.TRANSPARENT, Color(1, 0.8, 0.9, 0.8))
		for inf in battle.hives[i].infusions:
			if battle.specials[inf.special].kind == "aura":
				var col := _special_color(inf.special)
				col.a = 0.12
				_draw_area(_to_px(battle.trees[i]), battle.hive_range() * unit, col, Color.TRANSPARENT)

	for t in battle.traps:
		var c := _to_px(t.pos)
		for k in 5:
			var q := c + Vector2.from_angle(TAU * k / 5.0 + 0.4) * unit * 0.22
			draw_line(q - Vector2(4, 3), q + Vector2(4, 3), COL_HIVE_EDGE, 2.5)
			draw_line(q - Vector2(4, -3), q + Vector2(4, -3), COL_HIVE, 2.0)
		_draw_label(c + Vector2(-6, 5), str(t.charges), Color.WHITE)

	for l in battle.lures:
		var la: Dictionary = battle.abilities[l.ability]
		var lc := Color(la.color)
		for k in 3:
			var grow := fposmod(l.t + k / 3.0, 1.0)  # rings closing in on the spot
			draw_arc(_to_px(l.pos), grow * float(la.radius) * unit, 0, TAU, 32, Color(lc, 0.8 * (1.0 - grow)), 2.5)
		draw_circle(_to_px(l.pos), 7.0, lc)

	for g in battle.guards:
		var c := _to_px(g.pos)
		for k in 6:
			var q := c + Vector2.from_angle(TAU * k / 6.0) * unit * 0.3
			draw_circle(q, 5.0, Color("#ffd84a"))
			draw_line(q - Vector2(0, 4), q + Vector2(0, 4), Color.BLACK, 2.0)
		var full: float = float(battle.abilities[g.ability].stamina)
		draw_arc(c, unit * 0.5, -PI / 2, -PI / 2 + TAU * g.stamina / full, 24, Color(battle.abilities[g.ability].color), 3.0)

	# Slug slime on the path, unless it's burning
	for e in battle.enemies:
		var st: Dictionary = battle.enemy_types[e.type]
		if st.has("slimes") and e.burn_t <= 0.0:
			var d: float = maxf(0.0, e.dist - float(st.slimes.length))
			while d < e.dist:
				draw_circle(_to_px(battle.path.position_at(d, e.lane)), unit * 0.24, Color(0.85, 0.95, 0.5, 0.3))
				d += 0.25

	for i in battle.trees.size():
		var c := _to_px(battle.trees[i])
		if battle.hives.has(i):
			_draw_hive(c, battle.hives[i])
		elif not battle.is_tree_ready(i):
			# Sapling: small, pale, with the waves left until it can hold a hive
			draw_circle(c + Vector2(0, unit * 0.1), unit * 0.07, COL_TRUNK)
			draw_circle(c, unit * 0.22, COL_SAPLING)
			draw_arc(c, unit * 0.4, 0, TAU, 24, Color(1, 1, 1, 0.35), 1.0)
			_draw_label(c + Vector2(-6, unit * 0.62), "%dw" % battle.waves_to_grow(i), Color(1, 1, 1, 0.85))
		else:
			draw_circle(c + Vector2(0, unit * 0.15), unit * 0.12, COL_TRUNK)
			draw_circle(c, unit * 0.4, COL_TREE if battle.tree_kind[i] == "tree" else COL_YOUNG_TREE)
		if i == selected_tree:
			draw_arc(c, unit * 0.55, 0, TAU, 32, Color.WHITE, 2.0)

	for i in battle.hives:
		for k in battle.hives[i].links.size():
			var wp := _to_px(battle.worker_position(i, k))
			draw_circle(wp, 3.0, Color("#ffd84a"))
			draw_circle(wp, 1.2, Color.BLACK)

	for e in _draw_order():
		var et: Dictionary = battle.enemy_types[e.type]
		var p := _to_px(e.pos + _lane_offset(e))
		var r := float(et.radius) * unit * (1.5 if e.champion != "" else 1.0)
		if e.tunnel or Effects.is_hidden(e):
			continue  # in a tunnel, or drawn last, on top of the crowd
		if Effects.is_airborne(e):
			# Shadow on the ground, wings, and the body lifted above it
			draw_circle(p + Vector2(3, 6), r * 0.8, Color(0, 0, 0, 0.25))
			var wing := Color(battle.trait_types.flying.color)
			wing.a = 0.8
			draw_circle(p + Vector2(-r * 0.9, -2), r * 0.6, wing)
			draw_circle(p + Vector2(r * 0.9, -2), r * 0.6, wing)
		if e.curl_t > 0.0:
			for k in 16:  # a ball of spikes
				var spike := Vector2.from_angle(TAU * k / 16.0)
				draw_line(p + spike * r * 0.8, p + spike * r * 1.45, Color("#4a3826"), 3.0)
		draw_circle(p, r, Color(et.color).lerp(STATUS_COLORS.freeze, 0.75 if e.freeze_t > 0.0 else 0.0))
		_draw_creature_mark(e, et, p, r)
		if et.has("hatches"):
			# Show what's inside: a nymph under a cracked shell, or a clutch of eggs
			var inner: Dictionary = battle.enemy_types[et.hatches.type]
			if int(et.hatches.count) == 1:
				draw_circle(p, r * 0.5, Color(inner.color))
				draw_polyline(PackedVector2Array([p + Vector2(0, -r), p + Vector2(-r * 0.25, -r * 0.4),
					p + Vector2(r * 0.25, r * 0.4), p + Vector2(0, r)]), Color(0, 0, 0, 0.6), 1.5)
			else:
				var eggs := mini(6, int(et.hatches.count))
				for k in eggs:
					draw_circle(p + Vector2.from_angle(TAU * k / eggs) * r * 0.5, r * (0.2 if eggs > 2 else 0.35), Color(inner.color))
		if e.armor > 0.0:
			var plate := Color(battle.trait_types.armored.color)
			draw_arc(p, r, 0, TAU, 16, plate, 4.0 if Effects.effective_armor(e) > 0.0 else 1.5)
		else:
			draw_arc(p, r, 0, TAU, 16, Color(0, 0, 0, 0.6), 1.5)
		# Traits without a look of their own get a small colored diamond
		var mark := p + Vector2(r * 0.8, r * 0.8)
		for tr in e.traits:
			if tr in ["regrowing", "fireproof", "toxinproof"]:
				draw_colored_polygon(PackedVector2Array([mark + Vector2(0, -6), mark + Vector2(6, 0),
					mark + Vector2(0, 6), mark + Vector2(-6, 0)]), Color.WHITE)
				draw_circle(mark, 3.0, Color(battle.trait_types[tr].color))
				mark.x += 10.0
		var ring := r + 3.0
		if e.shield > 0.0:
			draw_arc(p, ring, -PI / 2, -PI / 2 + TAU * e.shield / e.shield_max, 24, Color("#9ad8ff"), 3.5)
			ring += 4.0
		# Status rings, one per active effect
		for status in Effects.active(e):
			draw_arc(p, ring, 0, TAU, 20, STATUS_COLORS[status], 2.0)
			ring += 3.0
		if e.champion != "":
			var champ_col := Color(battle.champion_types[e.champion].color)
			draw_arc(p, ring + 1.0, 0, TAU, 24, COL_GOD, 3.0)
			for k in 6:
				draw_circle(p + Vector2.from_angle(TAU * k / 6.0 - PI / 2) * (ring + 5.0), 3.0, champ_col)
			_draw_label(p + Vector2(-34, ring + 20), battle.champion_name(e), champ_col.lightened(0.4))
		var w := r * 2.0
		var frac: float = clampf(e.hp / e.max_hp, 0.0, 1.0)
		draw_rect(Rect2(p + Vector2(-r, -r - 7), Vector2(w, 4)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(p + Vector2(-r, -r - 7), Vector2(w * frac, 4)), Color("#6fdc5a"))

	# Hidden stealth enemies: a pale see-through body and a broken outline, with no health bar
	for e in battle.enemies:
		if not e.tunnel and Effects.is_hidden(e):
			var p := _to_px(e.pos + _lane_offset(e))
			var r := float(battle.enemy_types[e.type].radius) * unit
			if Effects.is_under(e):
				# Burrowed: a mound of dirt
				draw_circle(p, r * 0.9, COL_PATH_EDGE.darkened(0.25))
				draw_circle(p + Vector2(-2, -2), r * 0.55, COL_PATH_EDGE)
				continue
			var ghost: Color = STATUS_COLORS["reveal"]
			ghost.a = 0.3
			draw_circle(p, r, ghost)
			for k in 4:
				draw_arc(p, r + 2.0, TAU * k / 4.0, TAU * (k + 0.6) / 4.0, 6, STATUS_COLORS["reveal"], 2.5)

	var seen := _inspected()
	if not seen.is_empty() and not seen.tunnel:
		var sp := _to_px(seen.pos + _lane_offset(seen))
		for k in 4:
			draw_arc(sp, unit * 0.65, TAU * k / 4.0 + 0.3, TAU * (k + 1) / 4.0 - 0.3, 8, Color.WHITE, 3.0)

	for f in flashes:
		var a := _to_px(f.from)
		var b := _to_px(f.to)
		match str(f.get("caste", "sting")):
			"bomb":
				# A lobbed wax ball on an arc, then the burst ring where it lands
				var k: float = 1.0 - f.t / f.max_t
				var ball := a.lerp(b, minf(k * 2.0, 1.0)) - Vector2(0, sin(minf(k * 2.0, 1.0) * PI) * unit * 0.8)
				if k < 0.5:
					draw_circle(ball, 4.0, COL_WAX_BALL)
				else:
					var col: Color = f.color if f.color != COL_STING else COL_WAX_BALL
					col.a = 1.0 - (k - 0.5) * 2.0
					draw_arc(b, f.splash * unit * (k + 0.2), 0, TAU, 24, col, 3.0)
			"scout":
				draw_line(a, b, Color(1, 1, 1, 0.85), 1.0)
				draw_circle(b, 3.0, f.color)
			"mortar":
				# A high shell on its way to the aim point
				var k: float = 1.0 - f.t / f.max_t
				var shell := a.lerp(b, k) - Vector2(0, sin(k * PI) * unit * 2.0)
				draw_circle(shell, 4.5, Color("#3a2a1a"))
				draw_circle(shell, 2.5, f.color if f.color != COL_STING else COL_WAX_BALL)
			"swarm":
				draw_line(a, b, f.color, 1.0)
			"burst":
				var k: float = 1.0 - f.t / f.max_t
				var col: Color = f.color
				col.a = 0.7 * (1.0 - k)
				draw_arc(a, f.splash * unit * (0.3 + 0.7 * k), 0, TAU, 32, col, 3.0)
			"lance":
				draw_line(a, b, Color(0, 0, 0, 0.4), 5.0)
				draw_line(a, b, f.color, 3.0)
			"static":
				var from := a
				for to in [b] + f.jumps.map(func(p): return _to_px(p)):
					var mid: Vector2 = (from + to) / 2.0 + (to - from).orthogonal() * 0.18
					draw_polyline(PackedVector2Array([from, mid, to]), f.color, 2.5)
					draw_circle(to, 3.0, Color.WHITE)
					from = to
			"focus":
				# The beam thickens as the damage ramps up
				draw_line(a, b, Color(f.color, 0.4), 2.0 + 2.0 * f.power)
				draw_line(a, b, Color.WHITE, 1.5)
			"fan":
				var k: float = 1.0 - f.t / f.max_t
				var col := Color(f.color, 0.8 * (1.0 - k))
				var half := deg_to_rad(f.cone) / 2.0
				var way := (b - a).angle()
				for part in [0.5, 0.75, 1.0]:
					draw_arc(a, f.reach * unit * part * (0.6 + 0.4 * k), way - half, way + half, 16, col, 2.5)
			_:
				draw_line(a, b, f.color, 2.0)
				for j in f.get("jumps", []):
					draw_line(b, _to_px(j), f.color, 1.5)

	if battle.weather != "":
		_draw_weather(map_size)
	_draw_captain()

	for g in beams:
		var col: Color = g.color.lightened(0.2)
		col.a = g.t / 0.5
		for at in g.at:
			draw_line(_to_px(g.from), _to_px(at), col, 2.0)
			draw_circle(_to_px(at), unit * 0.4 * (1.2 - g.t), Color(col, col.a * 0.6))

	for r in combo_rings:
		var col: Color = r.color
		col.a = clampf(r.t / 0.35, 0.0, 1.0)
		draw_arc(_to_px(r.pos), maxf(r.r, 0.3) * unit, 0, TAU, 32, col, 3.0)

	# Mortar aim points: a crosshair and the blast area
	for i in battle.hives:
		if battle.is_aimed(i):
			var col := Color(1, 0.85, 0.4, 0.9 if i == selected_tree else 0.45)
			_draw_crosshair(battle.hives[i].aim, float(battle.caste_of(i).blast_radius), col)

	_draw_boss_bars()

	if casting != "":
		var a: Dictionary = battle.abilities[casting]
		var spot := plant_hover
		if a.kind in ["trap", "guard"] and battle.path.distance_to(spot) <= 0.6:
			var at: Dictionary = battle.path.nearest(spot)
			spot = battle.path.position_at(at.dist, at.lane)
		_draw_crosshair(spot, float(a.get("radius", a.get("half_length", 0.5))),
			Color(a.color) if battle.ability_problem(casting, plant_hover) == "" else Color(1, 0.4, 0.4))

	if planting:
		_draw_plant_ghost()
	if aiming and battle.is_aimed(selected_tree):
		var ok: bool = battle.can_aim(selected_tree, plant_hover)
		var c := _to_px(battle.trees[selected_tree])
		_draw_area(c, battle.hive_range(selected_tree) * unit, Color.TRANSPARENT, Color(1, 0.85, 0.4, 0.6))
		_draw_crosshair(plant_hover, float(battle.caste_of(selected_tree).blast_radius),
			Color(0.6, 1, 0.6) if ok else Color(1, 0.4, 0.4))


## A light tint and a few moving marks, so the weather shows without hiding the path.
## Hex tiles sit on a layer of their own behind everything else, drawn again only when the map
## changes. Sending hundreds of hexes every frame cost about a fifth of the frame rate.
func _update_map_layer() -> void:
	if map_layer == null:
		map_layer = Node2D.new()
		map_layer.show_behind_parent = true
		map_layer.draw.connect(_draw_map_layer)
		add_child(map_layer)
	if not is_same(hex_cache.get("battle"), battle) or hex_cache.get("version") != battle.map_version:
		_build_hex_cache()
		map_layer.queue_redraw()


func _draw_map_layer() -> void:
	if hex_cache.is_empty():
		return
	map_layer.draw_rect(Rect2(ORIGIN, Vector2(data.map.size[0], data.map.size[1]) * unit), COL_GRASS)
	for t in hex_cache.tiles:
		map_layer.draw_colored_polygon(t.poly, t.color)
	map_layer.draw_multiline(hex_cache.edges, Color(0, 0, 0, 0.10), 1.0)
	map_layer.draw_multiline(hex_cache.path_edges, COL_PATH_EDGE, 2.0)
	for m in hex_cache.marks:
		_draw_mark(m)


## Obstacles, gates, switches and burrows on the map layer.
func _draw_mark(m: Dictionary) -> void:
	var c: Vector2 = m.c
	var u := unit
	match str(m.tile):
		"bramble":
			for k in 5:
				var a := TAU * k / 5.0
				map_layer.draw_circle(c + Vector2(cos(a), sin(a)) * u * 0.2, u * 0.14, Color("#2c4a22"))
				map_layer.draw_line(c + Vector2(cos(a), sin(a)) * u * 0.25, c + Vector2(cos(a + 0.3), sin(a + 0.3)) * u * 0.42, Color("#5a3b22"), 1.5)
			map_layer.draw_circle(c, u * 0.12, Color("#3d6330"))
		"rock":
			map_layer.draw_circle(c + Vector2(0, u * 0.04), u * 0.36, Color("#5f5a52"))
			map_layer.draw_circle(c, u * 0.33, Color("#8f8a80"))
			map_layer.draw_circle(c + Vector2(-u * 0.1, -u * 0.1), u * 0.1, Color("#b3aea3"))
		"log":
			var side := Vector2(u * 0.38, -u * 0.12)
			map_layer.draw_line(c - side, c + side, COL_TRUNK.darkened(0.3), u * 0.34)
			map_layer.draw_line(c - side, c + side, COL_TRUNK, u * 0.28)
			map_layer.draw_circle(c + side, u * 0.15, Color("#c9a26b"))
		"gate":
			var post := Vector2(u * 0.36, 0)
			map_layer.draw_circle(c - post, u * 0.07, COL_TRUNK)
			map_layer.draw_circle(c + post, u * 0.07, COL_TRUNK)
			if m.shut:
				for dy in [-0.1, 0.1]:
					map_layer.draw_line(c - post + Vector2(0, u * dy), c + post + Vector2(0, u * dy), COL_TRUNK.darkened(0.2), 4.0)
		"switch":
			map_layer.draw_circle(c, u * 0.3, Color("#6b5a3a"))
			var tip := Vector2(-u * 0.28 if m.pos == 0 else u * 0.28, -u * 0.32)
			map_layer.draw_line(c, c + tip, Color("#f2d06b"), 4.0)
			map_layer.draw_circle(c + tip, u * 0.08, Color("#f2b632"))
		"burrow":
			map_layer.draw_circle(c, u * 0.3, Color("#2a1c10") if not m.shut else COL_TRUNK)
			if m.shut:
				map_layer.draw_line(c - Vector2(u * 0.2, u * 0.2), c + Vector2(u * 0.2, u * 0.2), Color("#2a1c10"), 2.0)
				map_layer.draw_line(c - Vector2(u * 0.2, -u * 0.2), c + Vector2(u * 0.2, -u * 0.2), Color("#2a1c10"), 2.0)


func _build_hex_cache() -> void:
	var cells: Dictionary = battle.hex_cells
	var marks: Array = []
	var box := PackedVector2Array([ORIGIN, ORIGIN + Vector2(data.map.size[0] * unit, 0),
		ORIGIN + Vector2(data.map.size[0], data.map.size[1]) * unit, ORIGIN + Vector2(0, data.map.size[1] * unit)])
	var tiles: Array = []
	var edges := PackedVector2Array()
	var path_edges := PackedVector2Array()
	for cell in cells:
		var tile: String = cells[cell]
		var col: Color
		match tile:
			"path", "queen", "crossing", "tunnel":
				col = COL_PATH
			"nest":
				col = COL_PATH.darkened(0.15)
			"water":
				col = COL_WATER
			"gate", "burrow":
				col = COL_PATH
				marks.append({"tile": tile, "c": _to_px(HexMap.center(cell)),
					"shut": battle.is_gate_shut(cell) if tile == "gate" else battle.is_plugged(cell)})
			"bramble", "rock", "log", "switch":
				col = COL_GRASS.darkened(0.08)
				var s: int = battle.switch_at(cell)
				marks.append({"tile": tile, "c": _to_px(HexMap.center(cell)), "pos": battle.toggle_state[s] if s >= 0 else 0})
			_:
				# A faint pattern so the grass reads as tiles
				col = COL_GRASS.lightened(0.04 * ((cell.x * 2 + cell.y) % 3) - 0.02)
		var corners := PackedVector2Array()
		for p in HexMap.corners(HexMap.center(cell)):
			corners.append(_to_px(p))
		for part in Geometry2D.intersect_polygons(corners, box):
			tiles.append({"poly": part, "color": col})
		var walk: bool = tile in HexMap.WALKABLE
		for k in 6:
			var a := corners[k]
			var b := corners[(k + 1) % 6]
			if not Rect2(box[0], box[2] - box[0]).grow(1.0).has_point((a + b) * 0.5):
				continue
			# Each edge once; a path tile's edge next to a non-path tile is the path's border
			var other: Vector2i = HexMap.cell_at((_from_px(a) + _from_px(b)) * 0.5 * 2.0 - HexMap.center(cell))
			var other_walk: bool = cells.get(other, "") in HexMap.WALKABLE
			if walk and not other_walk:
				path_edges.append_array([a, b])
			elif cell < other or not cells.has(other):
				edges.append_array([a, b])
	hex_cache = {"battle": battle, "version": battle.map_version, "tiles": tiles, "edges": edges, "path_edges": path_edges, "marks": marks}


func _draw_weather(map_size: Vector2) -> void:
	var col := Color(battle.weather_types[battle.weather].color)
	draw_rect(Rect2(ORIGIN, map_size), Color(col, 0.22 if battle.weather == "fog" else 0.1))
	var now := Time.get_ticks_msec() / 1000.0
	var drift := Vector2.ZERO
	match str(battle.weather):
		"rain":
			drift = Vector2(-60, 420)
		"wind":
			drift = Vector2(320, 20)
		"cold":
			drift = Vector2(-25, 60)
		"bloom":
			drift = Vector2(40, 35)
		_:
			return
	for k in 60:
		var at := Vector2(fposmod(k * 197.0 + drift.x * now, map_size.x), fposmod(k * 113.0 + drift.y * now, map_size.y)) + ORIGIN
		if battle.weather in ["rain", "wind"]:
			var tail := (at - drift * 0.04).clamp(ORIGIN, ORIGIN + map_size)
			draw_line(tail, at, Color(col.lightened(0.3), 0.45), 1.5)
		else:
			draw_circle(at, 2.5, Color(col.lightened(0.3), 0.7))


## A hollow log lying over the path.
## A burrow's way underground: a dotted line between the holes, on the trails that use it now.
func _draw_burrow_way(from: float, to: float, lane: int) -> void:
	if not lane in battle.active_lanes():
		return
	var a := _to_px(battle.path.position_at(from, lane))
	var b := _to_px(battle.path.position_at(to, lane))
	var n := maxi(2, int(a.distance_to(b) / (unit * 0.35)))
	for k in n + 1:
		draw_circle(a.lerp(b, float(k) / n), 2.5, Color(0.15, 0.1, 0.05, 0.6))


## The name and price of a switch or a paid map event under the mouse.
func _draw_map_hover() -> void:
	var cell := HexMap.cell_at(plant_hover)
	var c := _to_px(HexMap.center(cell))
	var text := ""
	var s: int = battle.switch_at(cell)
	if s >= 0:
		text = "Switch: click to flip"
		if battle.state == "wave" and battle.toggle_cd[s] > 0.0:
			text = "Switch: ready in %d s" % ceili(battle.toggle_cd[s])
	var ev: Dictionary = battle.event_at(cell)
	if not ev.is_empty():
		text = "%s: %s" % [ev.name, _cost_text(battle.pay_cost(ev))]
		if picked_event == ev.id:
			text += " (click again to pay)"
	if text != "":
		draw_arc(c, unit * 0.55, 0, TAU, 24, Color(1, 1, 0.6, 0.9), 2.0)
		_draw_label(c + Vector2(unit * 0.6, -unit * 0.4), text, Color(1, 1, 0.7))


func _draw_tunnel(from: float, to: float, lane: int = 0) -> void:
	var log_pts := PackedVector2Array()
	var d := from
	while d < to:
		log_pts.append(_to_px(battle.path.position_at(d, lane)))
		d += 0.25
	log_pts.append(_to_px(battle.path.position_at(to, lane)))
	draw_polyline(log_pts, COL_TRUNK.darkened(0.35), unit * 1.1)
	draw_polyline(log_pts, COL_TRUNK, unit * 0.95)
	var side := (log_pts[-1] - log_pts[0]).normalized().orthogonal() * unit
	for k in [-0.25, 0.05, 0.3]:
		draw_line(log_pts[0] + side * k, log_pts[-1] + side * k, COL_TRUNK.darkened(0.2), 1.5)
	for mouth in [log_pts[0], log_pts[-1]]:
		draw_line(mouth - side * 0.42, mouth + side * 0.42, Color("#1e140c"), 8.0)


func _draw_captain() -> void:
	if not battle.has_captain():
		return
	var cap: Dictionary = battle.captain
	var c := _to_px(cap.pos)
	var r := float(battle.captain_type.range) * unit
	if cap.goal != cap.pos:
		_draw_dashed(c, _to_px(cap.goal), COL_GOD)
		draw_arc(_to_px(cap.goal), 6.0, 0, TAU, 16, COL_GOD, 2.0)
	_draw_area(c, r, Color.TRANSPARENT, Color(COL_GOD, 0.45))
	if sending:
		_draw_area(_to_px(plant_hover), r, Color(COL_GOD, 0.1), COL_GOD)
	# A fat striped bee with wings, and its level
	draw_circle(c + Vector2(3, 8), 13.0, Color(0, 0, 0, 0.25))
	for side in [-1, 1]:
		draw_circle(c + Vector2(side * 12, -9), 8.0, Color(1, 1, 1, 0.75))
	draw_circle(c, 15.0, Color.BLACK)
	draw_circle(c, 13.0, Color("#ffd84a"))
	for y in [-5.0, 3.0]:
		var half := sqrt(169.0 - y * y) - 1.0
		draw_line(c + Vector2(-half, y), c + Vector2(half, y), Color.BLACK, 4.0)
	draw_circle(c + Vector2(14, 12), 8.0, Color(0, 0, 0, 0.8))
	draw_string(ThemeDB.fallback_font, c + Vector2(10, 17), str(cap.level + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COL_GOD)


## What sets each newer creature apart at a glance.
func _draw_creature_mark(e: Dictionary, et: Dictionary, p: Vector2, r: float) -> void:
	if et.has("heals"):
		draw_arc(p, float(et.heals.radius) * unit, 0, TAU, 32, Color(0.5, 1, 0.5, 0.3), 1.5)
		draw_line(p - Vector2(r * 0.5, 0), p + Vector2(r * 0.5, 0), Color("#8dff8d"), 3.0)
		draw_line(p - Vector2(0, r * 0.5), p + Vector2(0, r * 0.5), Color("#8dff8d"), 3.0)
	elif et.has("raids"):
		for k in [-0.35, 0.1, 0.55]:
			draw_line(p + Vector2(-r * 0.75, r * k), p + Vector2(r * 0.75, r * k), Color(0, 0, 0, 0.75), 2.5)
	elif et.has("leaps"):
		for side in [-1, 1]:
			draw_polyline(PackedVector2Array([p + Vector2(side * r * 0.6, r * 0.2), p + Vector2(side * r * 1.3, -r * 0.7),
				p + Vector2(side * r * 1.5, r * 0.8)]), Color(et.color).darkened(0.4), 2.0)
	elif et.has("webs"):
		for k in 8:
			var leg := Vector2.from_angle(TAU * (k + 0.5) / 8.0)
			draw_line(p + leg * r, p + leg * r * 1.5, Color(et.color).darkened(0.3), 2.0)
		draw_circle(p, r * 0.3, Color.WHITE)
	elif et.has("drains"):
		draw_line(p, p + Vector2(0, r * 1.9), Color("#ff5a6f"), 2.0)
	elif et.has("frenzy"):
		for k in [-0.5, 0.0, 0.5]:  # legs, and redder the more it's hurt
			draw_line(p + Vector2(-r * 1.3, r * k), p + Vector2(r * 1.3, r * k), Color(et.color).darkened(0.4), 2.0)
		draw_circle(p, r * 0.6, Color("#ffe066").lerp(Color("#ff2a1a"), 1.0 - clampf(e.hp / e.max_hp, 0.0, 1.0)))
	elif et.has("adapts"):
		var shine := Color.WHITE
		for id in battle.honey_types:
			if battle.honey_types[id].effect == e.resist:
				shine = Color(battle.honey_types[id].color)  # the color it now shrugs off
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r * 0.7), p + Vector2(r * 0.55, 0),
			p + Vector2(0, r * 0.7), p + Vector2(-r * 0.55, 0)]), shine)
	elif et.has("rallies"):
		if e.unhurt_t < float(et.rallies.seconds):
			draw_arc(p, float(et.rallies.radius) * unit, 0, TAU, 32, Color(1, 0.35, 0.2, 0.5), 2.0)
		for side in [-1, 1]:
			draw_line(p + Vector2(side * r * 0.3, -r * 0.8), p + Vector2(side * r * 0.7, -r * 1.5), Color(et.color).darkened(0.4), 2.5)
	elif et.has("charges"):
		var ahead: Vector2 = _heading(e)
		draw_line(p + ahead * r * 0.6, p + ahead * r * 1.6, Color("#e8dcc0"), 4.0)
	elif et.has("slimes"):
		draw_arc(p, r * 0.6, 0, TAU * 0.8, 20, Color(et.color).darkened(0.45), 2.5)
	elif et.has("blast"):
		draw_circle(p, r * 0.55, Color("#ff5a1f"))
		draw_circle(p, r * 0.25, Color("#ffe066"))
	elif et.has("drops") and e.drops_left > 0:
		draw_circle(p + Vector2(0, r * 0.4), r * 0.35, Color(battle.enemy_types[et.drops.type].color))
	if et.get("boss", false):
		draw_arc(p, r * 0.75, 0, TAU, 24, COL_GOD, 2.0)


func _draw_boss_bars() -> void:
	var y := ORIGIN.y + 10.0
	for e in battle.enemies:
		var et: Dictionary = battle.enemy_types[e.type]
		if not et.get("boss", false) and e.champion == "":
			continue
		var box := Rect2(ORIGIN.x + 360, y, 400, 16)
		draw_rect(box, Color(0, 0, 0, 0.7))
		draw_rect(Rect2(box.position, Vector2(box.size.x * clampf(e.hp / e.max_hp, 0.0, 1.0), box.size.y)), Color("#d9452b"))
		draw_rect(box, COL_GOD, false, 1.5)
		_draw_label(box.position + Vector2(8, 13), "%s  %d / %d" % [et.name if e.champion == "" else battle.champion_name(e), ceili(e.hp), int(e.max_hp)], Color.WHITE)
		y += 22.0


func _draw_crosshair(u: Vector2, radius: float, col: Color) -> void:
	var c := _to_px(u)
	var fill := col
	fill.a *= 0.15
	draw_circle(c, radius * unit, fill)
	draw_arc(c, radius * unit, 0, TAU, 32, col, 1.5)
	draw_line(c - Vector2(8, 0), c + Vector2(8, 0), col, 1.5)
	draw_line(c - Vector2(0, 8), c + Vector2(0, 8), col, 1.5)


func _draw_plant_ghost() -> void:
	var c := _to_px(battle.plant_spot(plant_hover))
	var ok: bool = battle.plant_problem(plant_hover) == ""
	var r: float = battle.hive_range() * unit
	_draw_area(c, r, Color(0.6, 1, 0.6, 0.10) if ok else Color(1, 0.4, 0.4, 0.10),
		Color(0.6, 1, 0.6, 0.7) if ok else Color(1, 0.4, 0.4, 0.7))
	draw_circle(c, unit * 0.22, COL_SAPLING if ok else Color(1, 0.4, 0.4))
	_draw_label(c + Vector2(14, -10), "covers %.1f" % battle.path_coverage_at(battle.plant_spot(plant_hover)), Color.WHITE)


## Color of a special: its honey color (key is "<color>_<Essence>").
func _special_color(id: String) -> Color:
	return Color(battle.honey_types[id.get_slice("_", 0)].color)


func _draw_flower(c: Vector2, col: Color) -> void:
	for k in 5:
		var a := TAU * k / 5.0
		draw_circle(c + Vector2(cos(a), sin(a)) * 6.0, 4.5, col)
	draw_circle(c, 3.5, Color("#ffe066"))


func _draw_dashed(a: Vector2, b: Vector2, col: Color) -> void:
	var length := a.distance_to(b)
	var dir := (b - a) / length
	var s := 0.0
	while s < length:
		draw_line(a + dir * s, a + dir * minf(s + 6.0, length), col, 1.5)
		s += 12.0


## A filled circle with an edge, cut off at the edge of the map so it never covers the panels.
func _draw_area(c: Vector2, r: float, fill: Color, edge: Color) -> void:
	var circle := PackedVector2Array()
	for k in 64:
		circle.append(c + Vector2.from_angle(TAU * k / 64.0) * r)
	var m := Vector2(data.map.size[0], data.map.size[1]) * unit
	var bounds := PackedVector2Array([ORIGIN, ORIGIN + Vector2(m.x, 0), ORIGIN + m, ORIGIN + Vector2(0, m.y)])
	if fill.a > 0.0:
		for poly in Geometry2D.intersect_polygons(circle, bounds):
			draw_colored_polygon(poly, fill)
	if edge.a > 0.0:
		circle.append(circle[0])
		for line in Geometry2D.intersect_polyline_with_polygon(circle, bounds):
			draw_polyline(line, edge, 1.5)


## Small enemies first, then big ones, then those that hatch others, then flyers, so a
## crowd doesn't bury a Cicada or Brood Mantis.
func _draw_order() -> Array:
	var small := []
	var big := []
	var hatching := []
	var air := []
	for e in battle.enemies:
		if Effects.is_airborne(e):
			air.append(e)
		elif battle.enemy_types[e.type].has("hatches"):
			hatching.append(e)
		elif _is_big(e.type):
			big.append(e)
		else:
			small.append(e)
	return small + big + hatching + air


func _is_big(type: String) -> bool:
	return float(battle.enemy_types[type].radius) >= 0.3


## Drawing only: small enemies walk along the sides of the path and big ones down the middle,
## so they overlap less. The rules still treat every enemy as being on the path's center line.
func _lane_offset(e: Dictionary) -> Vector2:
	if _is_big(e.type):
		return Vector2.ZERO
	return _heading(e).orthogonal() * (0.2 if int(e.id) % 2 == 0 else -0.2)


## Which way an enemy is walking.
func _heading(e: Dictionary) -> Vector2:
	return (battle.path.position_at(e.dist + 0.3, e.lane) - battle.path.position_at(e.dist - 0.3, e.lane)).normalized()


func _draw_range(i: int) -> void:
	var c := _to_px(battle.trees[i])
	var range_u: float = battle.hive_range(i)
	var r: float = range_u * unit
	if range_u < 20.0:
		_draw_area(c, r, COL_RANGE, COL_RANGE_EDGE)
	else:
		_draw_label(c + Vector2(16, -14), "reaches the whole map", Color(1, 1, 0.7))
	var lanes: Array = battle.active_lanes()
	var spans: Array = []
	for n in lanes.size():
		spans.append(battle.path.own_span(lanes[n], lanes.slice(0, n)))
	var d := 0.0
	while d < battle.path.length:
		for n in lanes.size():
			var p: Vector2 = battle.path.position_at(d, lanes[n])
			if d >= spans[n].x and d < spans[n].y and not battle.path.in_tunnel(d, lanes[n]) and p.distance_to(battle.trees[i]) <= range_u:
				draw_circle(_to_px(p), 3.0, Color(1, 1, 0.5, 0.8))
		d += 0.25


func _draw_hive(c: Vector2, h: Dictionary) -> void:
	var hex := PackedVector2Array()
	for k in 6:
		var a := TAU * k / 6.0 + PI / 6.0
		hex.append(c + Vector2(cos(a), sin(a)) * unit * 0.45)
	draw_colored_polygon(hex, COL_HIVE)
	hex.append(hex[0])
	draw_polyline(hex, COL_HIVE_EDGE, 2.0)
	if h.honey.center != "":
		draw_circle(c, unit * 0.23, COL_HIVE_EDGE.darkened(0.4))
		draw_circle(c, unit * 0.18, Color(battle.honey_types[h.honey.center].color))
	# Caste mark: a wax ball for Bomb, a lookout ring for Scout
	match str(h.caste):
		"bomb":
			draw_circle(c + Vector2(unit * 0.42, unit * 0.3), unit * 0.14, COL_WAX_BALL)
			draw_arc(c + Vector2(unit * 0.42, unit * 0.3), unit * 0.14, 0, TAU, 16, Color(0, 0, 0, 0.7), 1.5)
		"scout":
			var sc := c + Vector2(unit * 0.42, -unit * 0.3)
			draw_circle(sc, unit * 0.14, Color(0, 0, 0, 0.7))
			draw_arc(sc, unit * 0.1, 0, TAU, 16, Color.WHITE, 1.5)
			draw_line(sc - Vector2(unit * 0.16, 0), sc + Vector2(unit * 0.16, 0), Color.WHITE, 1.0)
			draw_line(sc - Vector2(0, unit * 0.16), sc + Vector2(0, unit * 0.16), Color.WHITE, 1.0)
		"mortar":
			var mc := c + Vector2(unit * 0.42, -unit * 0.3)
			draw_line(mc + Vector2(-4, 5), mc + Vector2(4, -6), Color("#3a2a1a"), 6.0)
			draw_circle(mc + Vector2(-4, 6), 4.0, Color("#3a2a1a"))
		"swarm":
			var wc := c + Vector2(unit * 0.42, -unit * 0.3)
			for k in 3:
				var bp := wc + Vector2(cos(TAU * k / 3.0), sin(TAU * k / 3.0)) * 5.0
				draw_circle(bp, 2.8, Color("#ffd84a"))
				draw_circle(bp, 1.2, Color.BLACK)
		"burst":
			for k in 6:
				var dir := Vector2.from_angle(TAU * k / 6.0)
				draw_line(c + dir * unit * 0.45, c + dir * unit * 0.62, Color("#3a2a1a"), 3.0)
		"lance":
			var lc := c + Vector2(unit * 0.42, -unit * 0.3)
			draw_line(lc + Vector2(-6, 8), lc + Vector2(7, -9), Color.WHITE, 3.0)
		"static":
			var sx := c + Vector2(unit * 0.42, -unit * 0.3)
			draw_polyline(PackedVector2Array([sx + Vector2(3, -9), sx + Vector2(-4, 1), sx + Vector2(4, 0), sx + Vector2(-3, 9)]),
				Color("#fff27a"), 3.0)
		"focus":
			var fc := c + Vector2(unit * 0.42, -unit * 0.3)
			draw_circle(fc, unit * 0.15, Color(0, 0, 0, 0.7))
			draw_circle(fc, unit * 0.08, Color("#ff5a5a"))
		"nurse":
			var nc := c + Vector2(unit * 0.42, -unit * 0.3)
			draw_circle(nc, unit * 0.15, Color("#ffc9dc"))
			draw_line(nc - Vector2(4, 0), nc + Vector2(4, 0), Color("#c2185b"), 2.5)
			draw_line(nc - Vector2(0, 4), nc + Vector2(0, 4), Color("#c2185b"), 2.5)
		"fan":
			var fan := c + Vector2(unit * 0.42, -unit * 0.3)
			for k in 3:
				draw_arc(fan + Vector2(-5, 5), 4.0 + k * 4.0, -PI / 2, 0, 8, Color.WHITE, 2.0)
		"martyr":
			var dr := c + Vector2(unit * 0.42, -unit * 0.3)
			draw_circle(dr + Vector2(0, 3), 5.0, Color("#d9452b"))
			draw_colored_polygon(PackedVector2Array([dr + Vector2(-4.5, 1), dr + Vector2(0, -9), dr + Vector2(4.5, 1)]), Color("#d9452b"))
		"lookout":
			var eye := c + Vector2(unit * 0.42, -unit * 0.3)
			draw_colored_polygon(PackedVector2Array([eye + Vector2(-9, 0), eye + Vector2(0, -6), eye + Vector2(9, 0), eye + Vector2(0, 6)]), Color.WHITE)
			draw_circle(eye, 3.5, Color.BLACK)
		"waxworks":
			var wx := c + Vector2(unit * 0.42, -unit * 0.3)
			draw_rect(Rect2(wx - Vector2(6, 5), Vector2(12, 10)), COL_WAX_BALL)
			draw_rect(Rect2(wx - Vector2(6, 5), Vector2(12, 10)), Color(0, 0, 0, 0.7), false, 1.5)
	if h.mastery >= 0:
		# A gold star, on the left or right by which mastery it is
		var star := c + Vector2(unit * (-0.42 if h.mastery == 0 else 0.42), unit * 0.34)
		var tips := PackedVector2Array()
		for k in 10:
			tips.append(star + Vector2.from_angle(TAU * k / 10.0 - PI / 2) * (7.0 if k % 2 == 0 else 3.2))
		draw_colored_polygon(tips, COL_GOD)
	if h.god != "":
		var top := c + Vector2(0, -unit * 0.36)
		draw_colored_polygon(PackedVector2Array([top + Vector2(-12, 4), top + Vector2(-13, -9), top + Vector2(-6, -2),
			top + Vector2(0, -12), top + Vector2(6, -2), top + Vector2(13, -9), top + Vector2(12, 4)]), COL_GOD)
		draw_arc(c, unit * 0.52, 0, TAU, 32, COL_GOD, 2.5)
	if h.stun_t > 0.0:
		draw_circle(c, unit * 0.45, Color(0, 0, 0, 0.5))
		draw_line(c + Vector2(-9, -9), c + Vector2(9, 9), Color("#ff5a1f"), 4.0)
		draw_line(c + Vector2(-9, 9), c + Vector2(9, -9), Color("#ff5a1f"), 4.0)
	if h.web_t > 0.0 and h.honey.center != "red":
		for k in 4:
			var arm := Vector2.from_angle(PI * k / 4.0) * unit * 0.55
			draw_line(c - arm, c + arm, Color(1, 1, 1, 0.8), 1.5)
		for r in [0.25, 0.45]:
			draw_arc(c, unit * r, 0, TAU, 8, Color(1, 1, 1, 0.8), 1.5)
	for k in int(h.level):
		draw_circle(c + Vector2((k - (battle.max_level() - 1) / 2.0) * 7.0, unit * 0.62), 2.5, Color.WHITE)
	# Infused specials: essence initial in the special's honey color, above the hive
	var x: float = -(h.infusions.size() - 1) * 7.0
	for inf in h.infusions:
		var kind: String = inf.special.get_slice("_", 1)
		var badge := c + Vector2(x, -unit * (0.85 if h.god != "" else 0.62))
		draw_circle(badge, 6.5, Color(0, 0, 0, 0.7))
		draw_string(ThemeDB.fallback_font, badge + Vector2(-4, 4), kind.substr(0, 1),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, _special_color(inf.special).lightened(0.35))
		x += 14.0


func _draw_label(pos: Vector2, text: String, col: Color) -> void:
	draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)


# --- UI ----------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var top := HBoxContainer.new()
	top.position = Vector2(16, 10)
	top.size = Vector2(1568, 36)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 10)
	layer.add_child(top)

	lbl_status = _label(18)
	lbl_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(lbl_status)
	top.add_child(_button("Help", _show_help))
	btn_guide = _button("Guide", _show_guide)
	btn_guide.tooltip_text = "Insects you've met and goals to reach (G)"
	top.add_child(btn_guide)
	btn_sound = _button("Sound", _on_sound)
	btn_sound.tooltip_text = "Sound on, quiet or off (M)"
	top.add_child(btn_sound)
	btn_editor = _button("Editor", _show_editor)
	btn_editor.tooltip_text = "Back to the map editor"
	btn_editor.visible = false
	top.add_child(btn_editor)
	btn_start = _button("Start wave", _on_start)
	top.add_child(btn_start)
	btn_auto = _button("Auto", _on_auto)
	btn_auto.toggle_mode = true
	btn_auto.tooltip_text = "Start each next wave by itself after %d seconds (N)" % int(AUTO_SECONDS)
	top.add_child(btn_auto)
	btn_plant = _button("Plant tree", _on_plant)
	btn_plant.toggle_mode = true
	btn_plant.tooltip_text = "Plant a sapling with essence (T). It can hold a hive a few waves later."
	top.add_child(btn_plant)
	btn_pause = _button("Pause", _on_pause)
	top.add_child(btn_pause)
	for s in SPEEDS:
		var b := _button("%dx" % s, _set_speed.bind(s))
		b.toggle_mode = true
		speed_buttons.append(b)
		top.add_child(b)

	lbl_phase = _label(14)
	lbl_phase.position = Vector2(16, 48)
	layer.add_child(lbl_phase)
	lbl_preview = _wrapped_label(12, Vector2(16, 66), 1140)
	layer.add_child(lbl_preview)

	var powers := GridContainer.new()
	powers.columns = 3
	powers.position = Vector2(1176, 48)
	powers.add_theme_constant_override("h_separation", 5)
	powers.add_theme_constant_override("v_separation", 3)
	layer.add_child(powers)
	for id in data.abilities:
		if str(id).begins_with("_"):
			continue
		var b := _button("", _on_ability.bind(id))
		b.toggle_mode = true
		b.tooltip_text = data.abilities[id].desc
		b.add_theme_font_size_override("font_size", 11)
		powers.add_child(b)
		ability_buttons[id] = b

	lbl_selection = _wrapped_label(14, Vector2(16, 628), 1140)
	layer.add_child(lbl_selection)
	lbl_new = _wrapped_label(14, Vector2(16, 734), 1140)
	lbl_new.add_theme_color_override("font_color", COL_GOD)
	layer.add_child(lbl_new)

	var bottom := HBoxContainer.new()
	bottom.position = Vector2(16, 690)
	bottom.size = Vector2(1140, 36)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override("separation", 6)
	layer.add_child(bottom)

	for caste in data.castes:
		if str(caste).begins_with("_"):
			continue
		var b := _button(data.castes[caste].name, _on_build.bind(caste))
		b.tooltip_text = data.castes[caste].desc
		b.add_theme_font_size_override("font_size", 11)
		bottom.add_child(b)
		build_buttons[caste] = b
	btn_build = build_buttons["sting"]
	btn_upgrade = _button("Upgrade", _on_upgrade)
	bottom.add_child(btn_upgrade)
	for k in 2:
		var b := _button("", _on_master.bind(k))
		b.add_theme_color_override("font_color", COL_GOD)
		master_buttons.append(b)
		bottom.add_child(b)
	btn_aim = _button("Aim", _on_aim)
	btn_aim.toggle_mode = true
	btn_aim.tooltip_text = "Click the map to choose where this Mortar shells (A)"
	bottom.add_child(btn_aim)
	btn_sell = _button("Sell", _on_sell)
	bottom.add_child(btn_sell)
	opt_target = OptionButton.new()
	for mode in Battle.TARGETING:
		opt_target.add_item("Target: " + mode)
	opt_target.item_selected.connect(_on_target)
	opt_target.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(opt_target)

	_build_honey_panel(layer)
	_build_colony_panel(layer)
	_build_gift_panel(layer)
	_build_summary_panel(layer)
	lbl_goal = _wrapped_label(18, ORIGIN + Vector2(160, 60), 800)
	lbl_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_goal.add_theme_color_override("font_color", COL_GOD)
	lbl_goal.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl_goal.add_theme_constant_override("outline_size", 8)
	layer.add_child(lbl_goal)
	_build_tip_panel(layer)
	ui_layer = layer


func _build_gift_panel(layer: CanvasLayer) -> void:
	gift_panel = PanelContainer.new()
	gift_panel.position = Vector2(240, 250)
	gift_panel.custom_minimum_size = Vector2(720, 0)
	var solid := StyleBoxFlat.new()
	solid.bg_color = Color("#2b2417")
	solid.border_color = COL_GOD
	solid.set_border_width_all(2)
	solid.set_content_margin_all(12)
	gift_panel.add_theme_stylebox_override("panel", solid)
	layer.add_child(gift_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	gift_panel.add_child(box)
	var title := _label(18)
	title.text = "The queen sends a gift. Pick one (keys 1 2 3):"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	for k in int(data.balance.gifts.choices):
		var b := _button("", _on_gift.bind(k))
		b.custom_minimum_size = Vector2(230, 110)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gift_buttons.append(b)
		row.add_child(b)


func _build_tip_panel(layer: CanvasLayer) -> void:
	tip_panel = PanelContainer.new()
	tip_panel.position = Vector2(1176, 706)
	tip_panel.custom_minimum_size = Vector2(408, 0)
	var solid := StyleBoxFlat.new()
	solid.bg_color = Color("#2b2417")
	solid.border_color = COL_HIVE
	solid.set_border_width_all(1)
	solid.set_content_margin_all(8)
	tip_panel.add_theme_stylebox_override("panel", solid)
	tip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_panel.visible = false
	layer.add_child(tip_panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_panel.add_child(row)
	lbl_tip = _label(13)
	lbl_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl_tip)
	btn_no_tips = _button("No more tips", _on_no_tips)
	btn_no_tips.add_theme_font_size_override("font_size", 11)
	row.add_child(btn_no_tips)


func _build_summary_panel(layer: CanvasLayer) -> void:
	summary_panel = PanelContainer.new()
	summary_panel.position = Vector2(280, 130)
	summary_panel.custom_minimum_size = Vector2(640, 0)
	var solid := StyleBoxFlat.new()
	solid.bg_color = Color("#2b2417")
	solid.border_color = COL_GOD
	solid.set_border_width_all(2)
	solid.set_content_margin_all(14)
	summary_panel.add_theme_stylebox_override("panel", solid)
	summary_panel.visible = false
	layer.add_child(summary_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	summary_panel.add_child(box)
	lbl_summary = RichTextLabel.new()
	lbl_summary.bbcode_enabled = true
	lbl_summary.fit_content = true
	lbl_summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_summary.add_theme_font_size_override("normal_font_size", 14)
	lbl_summary.add_theme_font_size_override("bold_font_size", 14)
	box.add_child(lbl_summary)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	btn_again = _button("New game", _new_battle)
	row.add_child(btn_again)
	row.add_child(_button("Close", func(): summary_panel.visible = false))


func _build_colony_panel(layer: CanvasLayer) -> void:
	colony_panel = PanelContainer.new()
	colony_panel.position = Vector2(1176, 116)
	colony_panel.custom_minimum_size = Vector2(408, 0)
	layer.add_child(colony_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	colony_panel.add_child(box)

	var level_row := HBoxContainer.new()
	map_row = HFlowContainer.new()
	box.add_child(map_row)
	box.add_child(level_row)
	map_row.visibility_changed.connect(func(): level_row.visible = map_row.visible)
	var level_lbl := _label(14)
	level_lbl.text = "Difficulty:"
	level_row.add_child(level_lbl)
	for id in data.difficulty:
		var b := _button(data.difficulty[id].name, _on_difficulty.bind(id))
		b.toggle_mode = true
		b.tooltip_text = "%d lives, %d%% of the normal wave size" % [int(data.difficulty[id].lives), roundi(float(data.difficulty[id].budget_mult) * 100)]
		difficulty_buttons[id] = b
		level_row.add_child(b)
	var map_lbl := _label(14)
	map_lbl.text = "Map:"
	map_row.add_child(map_lbl)
	for id in GameData.MAPS:
		var b := _button(str(id).capitalize(), _on_map.bind(id))
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", 13)
		map_buttons[id] = b
		map_row.add_child(b)
	var make := _button("Map editor", _show_editor)
	make.add_theme_font_size_override("font_size", 13)
	make.tooltip_text = "Draw your own map, check it and play it"
	map_row.add_child(make)

	var twist_row := HBoxContainer.new()
	box.add_child(twist_row)
	map_row.visibility_changed.connect(func(): twist_row.visible = map_row.visible)
	var twist_lbl := _label(14)
	twist_lbl.text = "Challenge:"
	twist_row.add_child(twist_lbl)
	opt_challenge = OptionButton.new()
	opt_challenge.focus_mode = Control.FOCUS_NONE
	opt_challenge.add_item("None")
	for id in data.challenges:
		opt_challenge.add_item(data.challenges[id].name)
	opt_challenge.item_selected.connect(_on_challenge)
	twist_row.add_child(opt_challenge)
	mod_row = HFlowContainer.new()
	box.add_child(mod_row)
	map_row.visibility_changed.connect(func(): mod_row.visible = map_row.visible and not mods_found.is_empty())
	_fill_mod_row()
	lbl_challenge = _label(12)
	lbl_challenge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_challenge.custom_minimum_size = Vector2(400, 0)
	box.add_child(lbl_challenge)

	btn_continue = _button("", _on_continue)
	btn_continue.tooltip_text = "Starting a wave in a new game replaces this saved one"
	box.add_child(btn_continue)
	box.move_child(btn_continue, 0)

	var title := _label(14)
	title.text = "Colony: spend wax to help every hive"
	box.add_child(title)
	for id in data.colony:
		if str(id).begins_with("_"):
			continue
		var b := _button("", _on_colony.bind(id))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(b)
		colony_buttons[id] = b
		var desc := _label(12)
		desc.text = "    " + data.colony[id].desc
		box.add_child(desc)
	lbl_gifts = _label(13)
	lbl_gifts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_gifts.custom_minimum_size = Vector2(400, 0)
	box.add_child(lbl_gifts)


func _build_honey_panel(layer: CanvasLayer) -> void:
	honey_panel = PanelContainer.new()
	honey_panel.position = Vector2(1176, 116)
	honey_panel.custom_minimum_size = Vector2(408, 0)
	layer.add_child(honey_panel)
	var box := VBoxContainer.new()
	honey_panel.add_child(box)

	var title := _label(14)
	title.text = "Honeycomb (right-click clears a cell, Esc goes back)"
	box.add_child(title)

	var row := HBoxContainer.new()
	box.add_child(row)
	hex_ctl = Control.new()
	hex_ctl.custom_minimum_size = Vector2(190, 168)
	hex_ctl.draw.connect(_draw_honeycomb)
	hex_ctl.gui_input.connect(_on_hex_input)
	hex_ctl.mouse_exited.connect(func(): hover_cell = -1)
	row.add_child(hex_ctl)

	var brushes := GridContainer.new()
	brushes.columns = 2
	brushes.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(brushes)
	for id in battle_honey_ids():
		var b := _button(str(data.honey[id].name), _set_brush.bind(id))
		b.toggle_mode = true
		b.add_theme_color_override("font_color", Color(data.honey[id].color).lightened(0.3))
		b.add_theme_color_override("font_pressed_color", Color(data.honey[id].color).lightened(0.5))
		brush_buttons[id] = b
		brushes.add_child(b)
	var clear := _button("Clear", _set_brush.bind(""))
	clear.toggle_mode = true
	brush_buttons[""] = clear
	brushes.add_child(clear)

	# Essence brushes: click a cell to infuse its whole cluster
	var infuse_row := HBoxContainer.new()
	box.add_child(infuse_row)
	var infuse_lbl := _label(13)
	infuse_lbl.text = "Infuse:"
	infuse_row.add_child(infuse_lbl)
	for kind in data.balance.honeycomb.infuse_cost:
		var b := _button("%s %d" % [kind, int(data.balance.honeycomb.infuse_cost[kind])], _set_brush.bind(kind))
		b.toggle_mode = true
		b.tooltip_text = "Click a cell to turn its cluster (3+ same-color cells) into a special"
		brush_buttons[kind] = b
		infuse_row.add_child(b)

	lbl_pollen = _label(13)
	lbl_pollen.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_pollen.custom_minimum_size = Vector2(400, 0)
	box.add_child(lbl_pollen)
	lbl_attack = _label(13)
	lbl_attack.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_attack.custom_minimum_size = Vector2(390, 0)
	attack_scroll = ScrollContainer.new()
	attack_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	attack_scroll.add_child(lbl_attack)
	box.add_child(attack_scroll)
	brush = battle_honey_ids()[0]


func battle_honey_ids() -> Array:
	return data.honey.keys()


func _cell_center(cell: int) -> Vector2:
	return hex_ctl.size / 2.0 + Honeycomb.POSITIONS[cell] * HEX_R * sqrt(3.0)


func _draw_honeycomb() -> void:
	if selected_tree < 0 or not battle.hives.has(selected_tree):
		return
	var h: Dictionary = battle.hives[selected_tree]
	for cell in h.cells.size():
		var c := _cell_center(cell)
		var pts := PackedVector2Array()
		for k in 6:
			var a := deg_to_rad(30.0 + 60.0 * k)
			pts.append(c + Vector2(cos(a), sin(a)) * (HEX_R - 1.5))
		var color: String = h.cells[cell]
		var fill := Color("#5a4a2a") if color == "" else Color(battle.honey_types[color].color)
		hex_ctl.draw_colored_polygon(pts, fill)
		pts.append(pts[0])
		var edge := Color("#f2b632") if cell == 0 else Color("#8a5a12")
		var k: int = battle.infusion_at(selected_tree, cell)
		if k >= 0:
			edge = Color.WHITE.darkened(0.15)
		if cell == hover_cell:
			edge = Color.WHITE
		hex_ctl.draw_polyline(pts, edge, 2.0 if cell == 0 or cell == hover_cell or k >= 0 else 1.0)
		if k >= 0:
			var kind: String = h.infusions[k].special.get_slice("_", 1)
			hex_ctl.draw_string(ThemeDB.fallback_font, c + Vector2(-4, 5), kind.substr(0, 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	# Shared edges: gold where two specials fuse, the combo's color where two honeys react
	for cell in h.cells.size():
		for n in Honeycomb.NEIGHBORS[cell]:
			if n <= cell or n >= h.cells.size():
				continue
			var a: String = h.cells[cell]
			var b: String = h.cells[n]
			if a == "" or b == "" or a == b:
				continue
			var key := (a + "+" + b) if a < b else (b + "+" + a)
			var fused: bool = battle.infusion_at(selected_tree, cell) >= 0 and battle.infusion_at(selected_tree, n) >= 0
			if not battle.combos.has(key) and not fused:
				continue
			var ca := _cell_center(cell)
			var cb := _cell_center(n)
			var mid := (ca + cb) / 2.0
			var perp := (cb - ca).normalized().orthogonal() * (HEX_R * 0.5)
			if fused:
				hex_ctl.draw_line(mid - perp * 1.2, mid + perp * 1.2, COL_GOD, 8.0)
			if battle.combos.has(key):
				hex_ctl.draw_line(mid - perp, mid + perp, Color(battle.combos[key].color), 4.0)


func _on_hex_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover_cell = _cell_at(event.position)
	elif event is InputEventMouseButton and event.pressed:
		var cell := _cell_at(event.position)
		if cell < 0 or selected_tree < 0:
			return
		var color := "" if event.button_index == MOUSE_BUTTON_RIGHT else brush
		if color in battle.essence_kinds():
			var problem: String = battle.infuse_problem(selected_tree, cell, color)
			if problem != "":
				_say(problem)
			else:
				battle.infuse(selected_tree, cell, color)
				_log("infuse", {"tree": selected_tree, "special": battle.hives[selected_tree].infusions[-1].special})
				_sfx("infuse")
			return
		var old: String = battle.hives[selected_tree].cells[cell]
		if battle.paint(selected_tree, cell, color):
			_log("paint", {"tree": selected_tree, "cell": cell, "color": color, "was": old, "combos": _combos_on(selected_tree)})
			_sfx("paint")
		else:
			_sfx("no")
			if battle.state == "wave" and not bool(data.balance.honeycomb.paint_during_wave):
				_say("Cells can only change between waves")
			elif color != "" and battle.hives[selected_tree].cells[cell] != color:
				_say("Need %d %s pollen" % [battle.cell_cost(), data.honey[color].name])


func _cell_at(p: Vector2) -> int:
	if not battle.hives.has(selected_tree):
		return -1
	for cell in battle.hives[selected_tree].cells.size():
		if _cell_center(cell).distance_to(p) <= HEX_R:
			return cell
	return -1


func _set_brush(id: String) -> void:
	brush = id


func _label(font_size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _wrapped_label(font_size: int, pos: Vector2, width: float) -> Label:
	var l := _label(font_size)
	l.position = pos
	l.size = Vector2(width, 0)
	l.custom_minimum_size = Vector2(width, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing", 0)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	return b


func _refresh_ui() -> void:
	var ess := []
	for k in battle.essence:
		ess.append("%s %d" % [k, battle.essence[k]])
	lbl_status.text = "Wave %s    Lives %d    Wax %d    %s" % [
		"%d (endless)" % battle.wave if battle.endless else "%d/%d" % [battle.wave, battle.stage_waves()], battle.lives, battle.wax, "  ".join(ess)]

	match battle.state:
		"build":
			lbl_phase.text = "Build phase: click a tree to build or inspect. Space starts the wave."
			if auto_next and battle.wave > 0:
				lbl_phase.text += "      Auto: next wave in %d s" % ceili(AUTO_SECONDS - auto_t)
		"wave":
			lbl_phase.text = "Wave %d: %d still to spawn, %d on the path%s" % [
				battle.wave, battle.spawn_queue.size(), battle.enemies.size(), "   (PAUSED)" if paused else ""]
			if battle.weather != "":
				lbl_phase.text += "      " + battle.weather_types[battle.weather].name
		"lost":
			lbl_phase.text = "The hive was overrun on wave %d%s. Press R to restart." % [battle.wave,
				", after holding the whole stage" if battle.endless else ""]
		"won":
			lbl_phase.text = "All %d waves held! Keep going to see how long your hives last, or press R for a new game." % battle.stage_waves()
	if message_time > 0.0:
		lbl_phase.text += "      " + message

	var n: int = battle.wave + 1
	if battle.is_active() and (battle.endless or n <= battle.stage_waves()):
		# Building the whole next wave is slow, so only do it when the wave changes
		if preview_for != [battle.get_instance_id(), n]:
			preview_for = [battle.get_instance_id(), n]
			lbl_preview.text = "Next: wave %d  %s" % [n, _describe_wave(n)]
			lbl_new.text = _describe_new(n)
	else:
		preview_for = []
		lbl_preview.text = ""
		lbl_new.text = ""

	btn_start.disabled = not battle.state in ["build", "won"] or not battle.offer.is_empty()
	gift_panel.visible = not battle.offer.is_empty() and help == null
	for k in gift_buttons.size():
		gift_buttons[k].visible = k < battle.offer.size()
		if k < battle.offer.size():
			var g: Dictionary = battle.gift_types[battle.offer[k]]
			gift_buttons[k].text = "%s\n\n%s" % [g.name, g.desc]
	btn_start.text = "Keep going" if battle.state == "won" else "Start wave"
	var pc: Dictionary = battle.plant_cost()
	var pc_text := []
	for k in pc:
		pc_text.append("%d %s" % [pc[k], k])
	btn_plant.text = "Plant tree (%s)" % ", ".join(pc_text)
	btn_plant.set_pressed_no_signal(planting)
	for id in ability_buttons:
		var a: Dictionary = battle.abilities[id]
		var note := ""
		if not battle.is_ability_unlocked(id):
			note = " (wave %d)" % int(a.unlock_wave)
		elif battle.ability_cd[id] > 0.0:
			note = " (%d s)" % ceili(battle.ability_cd[id])
		ability_buttons[id].text = "%s: %s%s" % [a.key, a.name, note]
		ability_buttons[id].disabled = note != "" or not battle.is_active()
		ability_buttons[id].set_pressed_no_signal(casting == id)
	btn_pause.text = "Resume" if paused else "Pause"
	btn_auto.set_pressed_no_signal(auto_next)
	for k in speed_buttons.size():
		speed_buttons[k].set_pressed_no_signal(SPEEDS[k] == speed)

	_refresh_selection()


func _describe_wave(n: int) -> String:
	var parts := []
	var counts: Dictionary = battle.wave_counts(n)
	for t in counts:
		parts.append("%d %s" % [counts[t], battle.enemy_types[t].name])
	var text := ", ".join(parts)
	var traited := []
	var tc: Dictionary = battle.wave_trait_counts(n)
	for key in tc:
		var tr: String = key.get_slice(" ", 0)
		var ty: String = key.get_slice(" ", 1)
		traited.append("%d %s" % [tc[key], battle.trait_types[tr].name.to_lower()])
		traited[-1] += " " + battle.enemy_types[ty].name.to_lower()
	if traited:
		text += "  (" + ", ".join(traited) + ")"
	return text


## What the next wave brings for the first time, one wave early.
func _describe_new(n: int) -> String:
	var lines := []
	var sky: String = battle.weather_for(n)
	if sky != "":
		lines.append("FORECAST: %s: %s" % [battle.weather_types[sky].name, battle.weather_types[sky].desc])
	var opening: int = battle.nest_routes.filter(func(r): return int(r.from_wave) == n).size()
	if n > 0 and opening > 0:
		lines.append("NEW: %s, and insects split up between the %d open trails" % ["a new trail opens" if opening == 1 else "%d new trails open" % opening,
			battle.open_nests(n).size()])
	for news in battle.map_news(n):
		lines.append("MAP: " + news)
	var champ: Dictionary = battle.champion_for(n)
	if not champ.is_empty():
		var base: Dictionary = battle.enemy_types[champ.type]
		lines.append("CHAMPION: %s (%d hp, costs %d lives): %s. Stop it for %d wax and %d %s" % [battle.champion_name(champ), int(champ.health),
			int(base.lives) + int(battle.cfg.champions.lives), battle.champion_types[champ.champion].desc,
			int(battle.cfg.champions.wax), int(battle.cfg.champions.essence), base.essence])
	for t in battle.new_types_in(n):
		var et: Dictionary = battle.enemy_types[t]
		var line := "%s: %s (%d hp, speed %.1f, costs %d %s)" % ["BOSS" if et.get("boss", false) else "NEW", et.name,
			int(et.health), float(et.speed), int(et.lives), "life" if int(et.lives) == 1 else "lives"]
		if et.has("hatches"):
			line = line.trim_suffix(")") + "; %s %d %s)" % [et.hatches.verb, int(et.hatches.count),
				battle.enemy_types[et.hatches.type].name + ("s" if int(et.hatches.count) > 1 else "")]
		if et.has("hint"):
			line += ": " + et.hint
		lines.append(line)
	for tr in battle.new_traits_in(n):
		var td: Dictionary = battle.trait_types[tr]
		lines.append("NEW: %s: %s" % [td.name, td.hint])
	return "\n".join(lines)


func _refresh_selection() -> void:
	var i := selected_tree
	for b in build_buttons.values():
		b.visible = false
	btn_upgrade.visible = false
	btn_sell.visible = false
	btn_aim.visible = false
	for b in master_buttons:
		b.visible = false
	opt_target.visible = false
	honey_panel.visible = i >= 0 and battle.hives.has(i)
	colony_panel.visible = not honey_panel.visible
	# Changing map starts over, so only offer it before the first wave or after the last
	map_row.visible = battle.wave == 0 or not battle.is_active()
	btn_editor.visible = not custom_map.is_empty()
	for id in map_buttons:
		map_buttons[id].set_pressed_no_signal(id == map_id)
		map_buttons[id].text = str(id).capitalize() + (" (%d)" % int(records[_record_key(id)]) if records.has(_record_key(id)) else "")
		map_buttons[id].tooltip_text = "Best wave held: %d" % int(records.get(_record_key(id), 0))
	for id in mod_map_buttons:
		mod_map_buttons[id].set_pressed_no_signal(id == map_id)
	var twists: Array = data.challenges.keys()
	if opt_challenge.selected != twists.find(challenge) + 1:
		opt_challenge.select(twists.find(challenge) + 1)
	for k in twists.size():
		# A star for each challenge won on this map and difficulty
		var won: bool = int(records.get(_record_key(map_id, twists[k]), 0)) >= battle.stage_waves()
		var label: String = data.challenges[twists[k]].name + (" ★" if won else "")
		if opt_challenge.get_item_text(k + 1) != label:
			opt_challenge.set_item_text(k + 1, label)
	lbl_challenge.visible = challenge != ""
	if challenge != "":
		lbl_challenge.text = "%s: %s" % [data.challenges[challenge].name, data.challenges[challenge].desc]
	btn_continue.visible = battle.wave == 0 and not saved.is_empty()
	if btn_continue.visible:
		btn_continue.text = "Continue: %s, %s%s, wave %d next" % [str(saved.map).capitalize(),
			str(data.difficulty[saved.difficulty].name),
			", " + str(data.challenges[saved.challenge].name) if saved.challenge != "" else "", int(saved.battle.wave) + 1]
	btn_sound.visible = sound != null
	if sound != null:
		btn_sound.text = "Sound: " + sound.level_name()
	for id in difficulty_buttons:
		difficulty_buttons[id].set_pressed_no_signal(id == difficulty)
	var cap: Dictionary = battle.captain
	lbl_gifts.text = "Captain: level %d, %.0f damage, range %.1f%s. Right-click the map to send it somewhere." % [
		cap.level + 1, battle.captain_damage(), float(battle.captain_type.range),
		", next level %d%%" % floori(100.0 * cap.xp / battle.captain_xp_needed()) if battle.captain_xp_needed() < INF else ", top level"]
	if not battle.has_captain():
		lbl_gifts.text = "No Captain in this challenge."
	if not battle.gifts.is_empty():
		lbl_gifts.text += "\nGifts: " + ", ".join(battle.gifts.map(func(id): return battle.gift_types[id].name))
	for id in colony_buttons:
		var ct: Dictionary = battle.colony_types[id]
		var cost: int = battle.colony_cost(id)
		var level := str(battle.colony[id]) + ("/%d" % int(ct.max_level) if int(ct.max_level) > 0 else "")
		colony_buttons[id].text = "%s  %s  (%s)" % [ct.name, level, "%d wax" % cost if cost >= 0 else "done"]
		colony_buttons[id].disabled = not battle.can_buy_colony(id)
	if i < 0 and not _inspected().is_empty():
		lbl_selection.text = _describe_enemy(_inspected())
		return
	if i < 0:
		var costs := []
		for caste in battle.castes:
			costs.append("%s %d" % [battle.castes[caste].name, battle.hive_cost(caste)])
		lbl_selection.text = "Click a tree to build a hive (%s wax). Keys: Space start/pause, 1-3 speed, B build Sting, U upgrade, S sell, T plant, A aim a Mortar, Q W E R D abilities, right-click or F send the Captain, M sound, G guide, N auto waves, H help. Click an insect to inspect it." % ", ".join(costs)
		return
	var cover: float = battle.tree_coverage[i]
	if not battle.hives.has(i) and not battle.is_tree_ready(i):
		lbl_selection.text = "Sapling: can hold a hive from wave %d (%d more waves). It will cover %.1f units of path. Forages: %s." % [
			battle.tree_ready[i], battle.waves_to_grow(i), cover, _forage_text(i)]
		return
	if not battle.hives.has(i):
		lbl_selection.text = "Empty tree: a hive here covers %.1f units of path. Forages: %s." % [cover, _forage_text(i)]
		for caste in build_buttons:
			var b: Button = build_buttons[caste]
			b.visible = true
			b.text = "%s (%d)" % [battle.castes[caste].name, battle.hive_cost(caste)]
			b.disabled = not battle.can_build(i, caste)
		return
	var h: Dictionary = battle.hives[i]
	cover = battle.cover(battle.trees[i], battle.hive_range(i))
	if battle.is_aimed(i):
		cover = battle.cover(h.aim, float(battle.caste_of(i).blast_radius), 0.1)
	var next_rate := ""
	if h.level < battle.max_level():
		next_rate = " (next level: %.2f/s)" % (battle.hive_rate(i) * float(data.balance.hive.level_rate_mult))
	lbl_selection.text = "Hive level %d/%d: %.2f stings/s%s, %.1f damage each, %.1f DPS, range %.1f, covers %.1f units of path." % [
		h.level, battle.max_level(), battle.hive_rate(i), next_rate, battle.hive_damage(i), battle.hive_dps(i), battle.hive_range(i), cover]
	var done: Array = battle.damage_share(i)
	if done[0] > 0.0:
		lbl_selection.text += " Damage so far: %s, %d%% of all." % [_big_number(done[0]), roundi(done[1] * 100)]
	if h.stun_t > 0.0:
		lbl_selection.text += " STOPPED for %.1f s." % h.stun_t
	elif battle.web_mult(i) < 1.0:
		lbl_selection.text += " WEBBED for %.1f s: slower attacks." % h.web_t
	elif battle.nurse_boost(i) > 1.0:
		lbl_selection.text += " A Nurse is speeding it up."
	if battle.nurse_boost(i, "boost_range") > 1.0:
		lbl_selection.text += " A Lookout gives it more reach."
	if battle.caste_of(i).has("pollen_cost") and h.pollen.values().max() < float(battle.caste_of(i).pollen_cost):
		lbl_selection.text += " OUT OF POLLEN: weak stings."
	if h.cells.size() < Honeycomb.FULL_CELLS:
		lbl_selection.text += " At level %d its honeycomb grows to %d cells." % [
			int(data.balance.honeycomb.full_comb_level), Honeycomb.FULL_CELLS]
	var choices: Array = battle.mastery_choices(i)
	for k in choices.size():
		master_buttons[k].visible = true
		master_buttons[k].text = "%s (%d)" % [choices[k].name, battle.mastery_cost()]
		master_buttons[k].tooltip_text = choices[k].desc
		master_buttons[k].disabled = not battle.can_master(i, k)
	if not choices.is_empty():
		lbl_selection.text += " MASTERY: pick one for good. %s: %s. %s: %s." % [choices[0].name, choices[0].desc, choices[1].name, choices[1].desc]
	elif h.mastery < 0:
		lbl_selection.text += " At level %d it can pick a mastery." % int(data.balance.hive.mastery_level)
	btn_upgrade.visible = true
	btn_sell.visible = true
	btn_aim.visible = battle.is_aimed(i)
	btn_aim.set_pressed_no_signal(aiming)
	opt_target.visible = true
	var uc: int = battle.upgrade_cost(i)
	btn_upgrade.text = "Upgrade (%d)" % uc if uc >= 0 else "Max level"
	btn_upgrade.disabled = not battle.can_upgrade(i)
	btn_sell.text = "Sell (+%d)" % battle.sell_value(i)
	btn_sell.disabled = not battle.is_active()
	var idx := Battle.TARGETING.find(h.targeting)
	if opt_target.selected != idx:
		opt_target.select(idx)

	var pollen := []
	for id in h.pollen:
		pollen.append("%s %d" % [data.honey[id].name, int(h.pollen[id])])
	lbl_pollen.text = "Pollen: %s (a cell costs %d)\nForages: %s" % [", ".join(pollen), battle.cell_cost(), _forage_text(i)]
	var attack: String = "Attack: " + battle.describe_attack(i)
	if lbl_attack.text != attack:
		lbl_attack.text = attack
		# A grown hive with many reactions has a lot to say
		lbl_attack.add_theme_font_size_override("font_size", 13 if attack.length() < 500 else 11)
	var room := 790.0 - attack_scroll.global_position.y
	attack_scroll.custom_minimum_size.y = minf(lbl_attack.get_combined_minimum_size().y, maxf(100.0, room))
	for id in brush_buttons:
		brush_buttons[id].set_pressed_no_signal(id == brush)
		if id in battle.essence_kinds():
			brush_buttons[id].text = "%s %d" % [id, battle.infuse_cost(id)]
	hex_ctl.queue_redraw()


func _forage_text(tree: int) -> String:
	var parts := []
	for link in battle.tree_links[tree]:
		var f: Dictionary = battle.flowers[link.flower]
		parts.append("%s %.1fu (%.1fs trip)" % [data.honey[f.color].name, link.dist, battle.trip_seconds(link.dist)])
	return ", ".join(parts) if parts else "no flowers in reach"


func _say(text: String) -> void:
	message = text
	message_time = 2.5


# --- Inspecting an insect ------------------------------------------------------

func _inspected() -> Dictionary:
	if selected_enemy >= 0:
		for e in battle.enemies:
			if e.id == selected_enemy:
				return e
	return {}


const STATUS_WORDS := {
	"burn": "burning", "slow": "slowed", "poison": "poisoned", "rot": "rotting", "hex": "hexed (takes more damage)",
	"root": "held", "reveal": "revealed", "freeze": "frozen", "chill": "chilled", "crack": "armor broken",
	"turn": "turned around", "haste": "hurried", "coat": "sticky (stings hurt more)", "hush": "hushed (can't use its power)",
	"bounty": "worth more wax",
}


func _describe_enemy(e: Dictionary) -> String:
	var et: Dictionary = battle.enemy_types[e.type]
	var t := "%s: %d of %d health" % [et.name if e.champion == "" else battle.champion_name(e), ceili(e.hp), ceili(e.max_hp)]
	if e.shield_max > 0.0:
		t += ", shield %d of %d" % [ceili(e.shield), int(e.shield_max)]
	t += ", speed %.1f, costs %d %s." % [e.speed, e.lives, "life" if e.lives == 1 else "lives"]
	if e.armor > 0.0:
		t += " Armor %d: each sting does that much less." % roundi(Effects.effective_armor(e))
	if e.champion != "":
		t += " Champion: %s." % battle.champion_types[e.champion].desc
	if et.has("hint"):
		t += " %s%s." % [str(et.hint).left(1).to_upper(), str(et.hint).substr(1)]
	for tr in e.traits:
		t += " %s: %s." % [battle.trait_types[tr].name, battle.trait_types[tr].hint]
	var now := Effects.active(e).map(func(s): return STATUS_WORDS[s])
	if not now.is_empty():
		t += " Now: %s." % ", ".join(now)
	return t


# --- Tips and auto-start ---------------------------------------------------------

func _update_tip(delta: float) -> void:
	if tool_run or profile.tips.has("off"):
		tip_panel.visible = false
		return
	tip_clock -= delta
	if tip_clock <= 0.0:
		tip_clock = 0.3
		tip = Tips.pick(data.tips.tips, battle, profile.tips)
		lbl_tip.text = "TIP: " + tip.text if not tip.is_empty() else ""
	tip_panel.visible = not tip.is_empty() and help == null and not gift_panel.visible and not summary_panel.visible
	if tip_panel.visible:
		tip_shown[tip.id] = tip_shown.get(tip.id, 0.0) + delta
		if tip_shown[tip.id] > float(data.tips.seconds):
			profile.tips[tip.id] = true
			tip_clock = 0.0


func _on_no_tips() -> void:
	profile.tips["off"] = true
	_log("tips_off")
	_save_profile()


func _on_auto() -> void:
	auto_next = not auto_next
	auto_t = 0.0
	_log("auto", {"on": auto_next})
	_say("Waves now start by themselves" if auto_next else "Waves wait for you")


## Waits while the player is busy with something that needs a click.
func _auto_start(delta: float) -> void:
	var busy: bool = help != null or planting or aiming or sending or casting != "" or not battle.offer.is_empty()
	if not auto_next or battle.state != "build" or battle.wave == 0:
		auto_t = 0.0
	elif not busy:
		auto_t += delta
		if auto_t >= AUTO_SECONDS:
			_on_start()


# --- Actions -----------------------------------------------------------------

func _on_gift(k: int) -> void:
	if k >= battle.offer.size():
		return
	var offered: Array = battle.offer.duplicate()
	if battle.take_gift(offered[k]):
		_log("gift", {"gift": offered[k], "offered": offered})
		_sfx("upgrade")


func _send_captain(p: Vector2) -> void:
	if battle.send_captain(p):
		profile.tips["captain"] = true
		_log("captain", {"x": snappedf(p.x, 0.1), "y": snappedf(p.y, 0.1), "level": battle.captain.level + 1})


func _on_difficulty(id: String) -> void:
	if id != difficulty:
		difficulty = id
		_new_battle()


func _on_challenge(k: int) -> void:
	challenge = "" if k == 0 else data.challenges.keys()[k - 1]
	_new_battle()


func _on_start() -> void:
	if not battle.offer.is_empty():
		return
	if battle.keep_going():
		summary_panel.visible = false
		end_logged = false
		_log("endless")
		return
	_save_game()
	if battle.start_wave():
		_sfx("wave")
		paused = false
		wave_combos.clear()
		wave_leaks.clear()
		_log("wave_start", {"wax": battle.wax, "weather": battle.weather,
			"champion": battle.champion_name(battle.champion_for(battle.wave)) if not battle.champion_for(battle.wave).is_empty() else "", "hives": _hive_summary()})


func _on_plant() -> void:
	sending = false
	planting = not planting and battle.is_active()
	aiming = false
	casting = ""
	if planting:
		selected_tree = -1
		_say("Click open grass to plant; right-click cancels")


func _on_ability(id: String) -> void:
	sending = false
	if casting == id:
		casting = ""
		return
	# Where it lands is checked on the click; everything else is checked now
	var why: String = battle.ability_problem(id, battle.path.lanes[0].points[1])
	if why != "":
		_say(why)
		return
	casting = id
	planting = false
	aiming = false
	_say("%s: click a spot; right-click cancels" % battle.abilities[id].name)


func _on_colony(id: String) -> void:
	if battle.buy_colony(id):
		_log("colony", {"upgrade": id, "level": battle.colony[id]})
		_sfx("upgrade")


func _on_map(id: String) -> void:
	if id == map_id and custom_map.is_empty():
		return
	map_id = id
	custom_map = {}
	data = _load_data()
	_new_battle()


func _on_pause() -> void:
	if battle.state == "wave":
		paused = not paused


func _set_speed(s: int) -> void:
	speed = s


func _on_build(caste: String = "sting") -> void:
	if selected_tree < 0 or battle.hives.has(selected_tree):
		return
	if battle.build_hive(selected_tree, caste):
		_log("build", {"tree": selected_tree, "caste": caste})
		_sfx("build")
	else:
		_sfx("no")
		if not battle.is_caste_open(caste):
			_say("You can only have %d of these" % int(battle.castes[caste].limit) if battle.castes[caste].has("limit") else "This challenge doesn't allow it")
		else:
			_say("This sapling is still growing" if not battle.is_tree_ready(selected_tree) else "Not enough wax")


func _on_upgrade() -> void:
	if selected_tree < 0 or not battle.hives.has(selected_tree):
		return
	if battle.upgrade(selected_tree):
		_log("upgrade", {"tree": selected_tree, "level": battle.hives[selected_tree].level})
		_sfx("upgrade")
	else:
		_sfx("no")
		_say("Can't upgrade")


func _on_master(k: int) -> void:
	if battle.master(selected_tree, k):
		var h: Dictionary = battle.hives[selected_tree]
		_log("mastery", {"tree": selected_tree, "caste": h.caste, "mastery": battle.masteries[h.caste][k].name})
		_sfx("crown")
	else:
		_sfx("no")


func _on_aim() -> void:
	sending = false
	aiming = not aiming and battle.is_aimed(selected_tree) and battle.is_active()
	casting = ""
	if aiming:
		planting = false
		_say("Click a spot in range to shell; right-click cancels")


func _on_sell() -> void:
	if selected_tree >= 0 and battle.hives.has(selected_tree):
		var caste: String = battle.hives[selected_tree].caste
		if battle.sell(selected_tree):
			_log("sell", {"tree": selected_tree, "caste": caste})
			_sfx("sell")


func _on_target(idx: int) -> void:
	battle.set_targeting(selected_tree, Battle.TARGETING[idx])
	_log("target", {"tree": selected_tree, "mode": Battle.TARGETING[idx]})


func _load_records() -> void:
	if FileAccess.file_exists(record_path):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(record_path))
		if d is Dictionary:
			records = d


## Records are kept apart per map, difficulty, challenge and set of mods. An editor map is known by
## a hash of its contents, so changing it starts its records over.
func _record_key(map: String, twist: String = challenge) -> String:
	if map == "custom":
		map = "custom:" + Share.map_hash(custom_map)
	var mods := _active_mods().map(func(m): return m.id + ("@" + m.version if m.version != "" else ""))
	mods.sort()
	return map + ("" if difficulty == "normal" else "_" + difficulty) + ("" if twist == "" else "+" + twist) \
		+ ("" if mods.is_empty() else "+mods:" + ",".join(mods))


func _save_record(wave: int) -> void:
	var key := _record_key(map_id)
	if tool_run or wave <= int(records.get(key, 0)):
		return
	records[key] = wave
	var f := FileAccess.open(record_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(records))


# --- Summary -------------------------------------------------------------------

## Who did how much damage, most first: [{name, damage}].
func _damage_list() -> Array:
	var out := []
	for by in battle.dealt:
		if battle.dealt[by] < 1.0:
			continue
		var who := str(by).capitalize()
		if by is int and not battle.hives.has(by):
			who = "A hive you sold"  # its poison was still working
		elif by is int:
			var h: Dictionary = battle.hives[by]
			who = "%s hive, level %d" % [battle.castes[h.caste].name, h.level]
		elif str(by) == "sold":
			who = "Hives you sold"
		out.append({"name": who, "damage": roundi(battle.dealt[by])})
	out.sort_custom(func(a, b): return a.damage > b.damage)
	return out


func _big_number(x: float) -> String:
	return "%d" % roundi(x) if x < 10000.0 else "%.1fk" % (x / 1000.0)


func _show_summary() -> void:
	if tool_run:
		return
	var won: bool = battle.state == "won"
	var t := "[font_size=20][color=#f2b632]%s[/color][/font_size]\n" % (
		"You held all %d waves!" % battle.stage_waves() if won else "The hive was overrun on wave %d" % battle.wave)
	t += "%s, %s%s\n\n" % [map_id.capitalize(), data.difficulty[difficulty].name,
		", %s%s" % [data.challenges[challenge].name, " ★" if won else ""] if challenge != "" else ""]
	var list := _damage_list()
	var total := 0.0
	for d in list:
		total += d.damage
	t += "[b]Who did the damage[/b]\n"
	for d in list.slice(0, 8):
		var share: float = d.damage / maxf(1.0, total)
		t += "[color=#f2b632]%s[/color] %s: %s (%d%%)\n" % ["█".repeat(maxi(1, roundi(share * 30))), d.name, _big_number(d.damage), roundi(share * 100)]
	if list.size() > 8:
		t += "and %d more\n" % (list.size() - 8)
	var kills := 0
	for n in battle.killed.values():
		kills += n
	t += "\n[b]Insects stopped:[/b] %d" % kills
	if battle.champions_stopped > 0:
		t += "\n[b]Champions stopped:[/b] %d" % battle.champions_stopped
	t += "\n[b]Got through:[/b] %s" % _count_text(battle.leaked)
	if not goals_now.is_empty():
		t += "\n[b]Goals reached:[/b] [color=#ffe066]%s[/color]" % ", ".join(goals_now.map(func(id): return "★ " + data.goals[id].name))
	lbl_summary.text = t
	summary_panel.visible = true


func _count_text(counts: Dictionary) -> String:
	var types := counts.keys()
	types.sort_custom(func(a, b): return counts[a] > counts[b])
	var parts := types.slice(0, 6).map(func(k): return "%d %s" % [counts[k], battle.enemy_types[k].name])
	if types.size() > 6:
		parts.append("%d other kinds" % (types.size() - 6))
	return ", ".join(parts) if parts else "none"


# --- Goals ---------------------------------------------------------------------

func _load_profile() -> void:
	if FileAccess.file_exists(profile_path):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(profile_path))
		if d is Dictionary and d.get("kills") is Dictionary and d.get("done") is Dictionary:
			profile = d
			profile.merge(Goals.new_profile())  # anything a file from an older version lacks


## Called after each wave and when a game ends, so the profile is saved here too.
func _check_goals() -> void:
	if tool_run or not _active_mods().is_empty():  # modded games don't count toward goals
		return
	var reached := Goals.check(data.goals, battle, profile, records)
	for id in reached:
		goals_now.append(id)
		_log("goal", {"goal": id})
	if not reached.is_empty():
		lbl_goal.text = "\n".join(reached.map(func(id): return "★ Goal reached: %s" % data.goals[id].name))
		goal_time = 5.0
		_sfx("crown")
	_save_profile()


func _save_profile() -> void:
	if tool_run:
		return
	var f := FileAccess.open(profile_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(profile))


# --- Saved game ---------------------------------------------------------------

func _save_game() -> void:
	if tool_run or battle.wave == 0:
		return
	var state: Dictionary = battle.save_state()
	if state.is_empty():
		return
	saved = {"version": _version(), "map": map_id, "difficulty": difficulty, "challenge": challenge, "battle": state,
		"custom": custom_map, "mods": enabled_mods.duplicate()}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f != null:
		f.store_var(saved)


## Saves from another version are ignored: the rules and numbers may have changed.
func _load_save() -> void:
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return
	var d: Variant = f.get_var()
	if not (d is Dictionary and d.get("version") == _version()):
		return
	# Only if the mods it used are all still here, and its map can still be found
	var mods: Array = d.get("mods", [])
	if not mods.all(func(id): return mods_found.any(func(m): return m.id == id) and not _mod_blocked(id)):
		return
	var map: String = str(d.get("map"))
	var mod_map := mods_found.any(func(m): return m.id in mods and m.maps.has(map))
	if GameData.MAPS.has(map) or mod_map or (map == "custom" and not d.get("custom", {}).is_empty()):
		saved = d


func _delete_save() -> void:
	saved = {}
	if not tool_run and FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)


func _on_continue() -> void:
	map_id = saved.map
	difficulty = saved.difficulty
	challenge = saved.challenge
	custom_map = saved.get("custom", {})
	enabled_mods = saved.get("mods", []).duplicate()
	_fill_mod_row()
	data = _load_data()
	_new_battle(saved.battle)
	_say("Welcome back")


func _version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "?"))


# --- Sound ---------------------------------------------------------------------

func _load_sound() -> void:
	sound = Sound.new()
	add_child(sound)
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) == OK:
		sound.level = clampi(int(cfg.get_value("sound", "level", 0)), 0, Sound.LEVELS.size() - 1)


func _on_sound() -> void:
	if sound == null:
		return
	sound.level = (sound.level + 1) % Sound.LEVELS.size()
	sound.play("level")
	var cfg := ConfigFile.new()
	cfg.load(settings_path)  # keep the other settings
	cfg.set_value("sound", "level", sound.level)
	cfg.save(settings_path)


func _sfx(id: String) -> void:
	if sound != null:
		sound.play(id)


func _event_sound(ev: Dictionary) -> void:
	match str(ev.kind):
		"sting":
			_sfx({"bomb": "thump", "static": "zap", "mortar": "pop"}.get(ev.get("caste", ""), "sting"))
		"captain":
			_sfx("sting")
		"shell", "blast", "ability":
			_sfx("thump")
		"kill", "hatch":
			_sfx("pop")
		"wave_cleared":
			_sfx("crown" if battle.state == "won" else "clear")
		"raid", "web":
			_sfx("buzz")
		"captain_level":
			_sfx("level")
		"crowned":
			_sfx("crown")
		"leak", "combo", "drain":
			_sfx(ev.kind)


# --- Help and playtest log ---------------------------------------------------

func _show_help() -> void:
	if help != null:
		return
	var costs := {}
	for caste in battle.castes:
		costs[caste] = battle.hive_cost(caste)
	help = HelpScreen.new()
	help.setup(data, costs, playtest_log.path if playtest_log != null else "")
	_open_overlay("help")


func _show_editor() -> void:
	if help != null:
		return
	help = MapEditor.new()
	help.setup(custom_map if not custom_map.is_empty() else editor_map)
	help.playtest.connect(_on_playtest)
	_open_overlay("editor")


## Plays the editor's map from wave 1. Records and saved games are left alone.
func _on_playtest(m: Dictionary) -> void:
	editor_map = m
	custom_map = m
	map_id = "custom"
	_close_help()
	data = _load_data()
	_new_battle()
	_say("Playtesting %s" % str(m.get("name", "your map")))
	_log("playtest", {"name": str(m.get("name", ""))})


func _load_data(diff: String = "normal", twist: String = "") -> Dictionary:
	return GameData.load_all("meadow" if not custom_map.is_empty() else map_id, diff, twist, custom_map, _active_mods())


# --- Data mods -------------------------------------------------------------------

func _active_mods() -> Array:
	return mods_found.filter(func(m): return m.id in enabled_mods)


## Finds the mods, checks each one on its own, and turns back on the ones used last time.
func _load_mods() -> void:
	mods_found = Mods.find(mods_dir)
	mod_problems = {}
	for mod in mods_found:
		var p: Array = Mods.check([mod])
		if Mods.other_version(mod, _version()):
			p.append("made for version %s of the game, not %s" % [mod.game, _version()])
		if not p.is_empty():
			mod_problems[mod.id] = p
	var cfg := ConfigFile.new()
	if not tool_run and cfg.load(settings_path) == OK:
		enabled_mods = Array(cfg.get_value("mods", "enabled", []))
	enabled_mods = enabled_mods.filter(func(id): return mods_found.any(func(m): return m.id == id) and not _mod_blocked(id))
	if mod_row != null:
		_fill_mod_row()


## Problems that stop a mod being used (another version only warns).
func _mod_blocked(id: String) -> bool:
	return mod_problems.get(id, []).any(func(p): return not p.begins_with("made for version"))


func _fill_mod_row() -> void:
	for c in mod_row.get_children():
		c.queue_free()
	for id in mod_map_buttons:
		mod_map_buttons[id].queue_free()
	mod_map_buttons = {}
	mod_row.visible = not mods_found.is_empty() and map_row.visible
	if mods_found.is_empty():
		return
	var lbl := _label(14)
	lbl.text = "Mods:"
	mod_row.add_child(lbl)
	for mod in mods_found:
		var box := CheckBox.new()
		box.text = mod.name + (" " + mod.version if mod.version != "" else "")
		box.focus_mode = Control.FOCUS_NONE
		box.add_theme_font_size_override("font_size", 13)
		box.button_pressed = mod.id in enabled_mods
		box.disabled = _mod_blocked(mod.id)
		var tip: Array = [mod.desc] if mod.desc != "" else []
		tip.append_array(mod_problems.get(mod.id, []))
		box.tooltip_text = "\n".join(tip)
		box.toggled.connect(_on_mod.bind(mod.id))
		mod_row.add_child(box)
		if mod.id in enabled_mods:
			for map in mod.maps:
				var b := _button(str(GameData.load_json(mod.maps[map]).get("name", map)), _on_map.bind(map))
				b.toggle_mode = true
				b.add_theme_font_size_override("font_size", 13)
				b.tooltip_text = "A map from %s" % mod.name
				mod_map_buttons[map] = b
				map_row.add_child(b)


func _on_mod(on: bool, id: String) -> void:
	if on and not id in enabled_mods:
		enabled_mods.append(id)
	elif not on:
		enabled_mods.erase(id)
		if map_id.begins_with(id + "/"):
			map_id = "meadow"
	if not tool_run:
		var cfg := ConfigFile.new()
		cfg.load(settings_path)
		cfg.set_value("mods", "enabled", enabled_mods)
		cfg.save(settings_path)
	_fill_mod_row.call_deferred()
	data = _load_data()
	_new_battle()
	_say("%s %s" % [mods_found.filter(func(m): return m.id == id)[0].name, "on" if on else "off"])
	_log("mod", {"mod": id, "on": on})


func _show_guide() -> void:
	if help != null:
		return
	help = GuideScreen.new()
	help.setup(data, profile)
	_open_overlay("guide")


func _open_overlay(kind: String) -> void:
	overlay = kind
	help.closed.connect(_close_help)
	ui_layer.add_child(help)
	_log(kind + "_open")


func _close_help() -> void:
	if help is MapEditor:
		editor_map = help.to_map()  # kept for next time
	if help != null:
		help.queue_free()
		help = null
		_log(overlay + "_close")


func _log(event: String, fields: Dictionary = {}) -> void:
	if playtest_log == null:
		return
	var line := {"wave": battle.wave, "state": battle.state} if battle != null else {}
	line.merge(fields)
	playtest_log.add(event, line)


func _log_wave_end() -> void:
	_log("wave_end", {"lives": battle.lives, "wax": battle.wax, "essence": battle.essence.duplicate(),
		"leaks": wave_leaks.duplicate(), "combo_triggers": wave_combos.duplicate()})


## The border combos a hive's honeycomb currently has.
func _combos_on(tree: int) -> Array:
	return battle.hives[tree].honey.borders.keys().filter(func(k): return battle.combos.has(k))


func _hive_summary() -> Array:
	var out := []
	for i in battle.hives:
		var h: Dictionary = battle.hives[i]
		out.append({"tree": i, "caste": h.caste, "level": h.level, "mastery": h.mastery, "cells": h.cells.duplicate(),
			"specials": h.infusions.map(func(inf): return inf.special), "combos": _combos_on(i)})
	return out


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and battle != null:
		_save_game()  # during a wave, the save from its start stays
		_log("quit")
