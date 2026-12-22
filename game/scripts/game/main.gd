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
const World = preload("res://scripts/game/world.gd")
const AttackArt = preload("res://scripts/game/attack_art.gd")
const ComboArt = preload("res://scripts/game/combo_art.gd")
const Look = preload("res://scripts/game/look.gd")
const Hud = preload("res://scripts/game/hud.gd")
const Start = preload("res://scripts/game/start.gd")
const Tooltip = preload("res://scripts/game/tooltip.gd")
const Insects = preload("res://scripts/game/insects.gd")
const Tips = preload("res://scripts/game/tips.gd")
const Goals = preload("res://scripts/core/goals.gd")
const Sound = preload("res://scripts/game/sound.gd")
const PlaytestLog = preload("res://scripts/game/playtest_log.gd")

const FIXED_DT := 0.05
const ORIGIN := Vector2.ZERO  ## the map's corner inside `view`
const SPEEDS: Array[int] = [1, 2, 3]

const COL_WAX_BALL := Color("#e8b04a")
const COL_HIVE := Color("#f2b632")
const COL_HIVE_EDGE := Color("#8a5a12")
const COL_RANGE := Color(1, 1, 0.6, 0.12)
const COL_RANGE_EDGE := Color(1, 1, 0.6, 0.6)
const COL_STING := Color("#ffd95a")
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
var pops: Array = []  ## short effects in one spot (attack_art.gd)
var message := ""
var message_time := 0.0

var map_id := "meadow"
var difficulty := "normal"
var challenge := ""  ## a key of challenges.json, or ""
## Choosing where to send the Captain
var sending := false
## Best wave cleared on each map and difficulty, kept between sessions
var record_path := "user://records.json"
var records: Dictionary = {}
## A game kept between sessions: {version, map, difficulty, battle}. It's the state at the start
## of the wave being played, or between waves if the game closes then. Deleted on a loss.
var save_path := "user://save.dat"
var saved: Dictionary = {}
## Sound effects; null in tool runs
var sound: Sound
var settings_path := "user://settings.cfg"
## Insects stopped over all games and goals reached (goals.gd)
var profile_path := "user://profile.json"
var profile: Dictionary = Goals.new_profile()
var goals_now: Array = []  ## goals reached in this game
var goal_time := 0.0
var custom_map: Dictionary = {}  ## the editor's map being played; map_id is then "custom"
var editor_map: Dictionary = {}  ## the editor's work, kept while it's closed
var mods_dir := Mods.DIR  ## where data mods are looked for
var mods_found: Array = []  ## Mods.find: every mod there, used or not
var mod_problems: Dictionary = {}  ## mod id -> what's wrong with it; a mod with problems can't be turned on
var enabled_mods: Array = []  ## ids of the mods in use, kept in the settings
## First-game tips; finished ones are kept in the profile
var tip: Dictionary = {}
var tip_clock := 0.0  ## time to the next look for a tip
var tip_shown: Dictionary = {}  ## tip id -> seconds it has been up
## Auto: the next wave starts by itself a few seconds after the last one
const AUTO_SECONDS := 4.0
var auto_next := true
var auto_t := 0.0

## Plant mode: click grass to plant a sapling with essence
var planting := false
var plant_hover := Vector2(-1, -1)
## Aim mode: click the map to set the selected Mortar hive's target spot
var aiming := false
## Cast mode: click the map to use this player ability
var casting := ""
var beams: Array = []  ## Bee God strikes: {from, at, t, color}
var combo_rings: Array = []  ## {pos, t, color}

## Tools that drive this scene set tool_run before adding it: no help screen and no log.
var tool_run := false
var hud: Hud  ## every control on the screen
var start: Start  ## the opening menu, map choice, records and settings
var full_screen := false
var counted: Dictionary = {}  ## damage in this game already added to the profile's totals
var view: Node2D  ## holds the map's layers and scales them to the window
var view_at := Vector2.ZERO  ## where the map is when nothing pushes it aside
var slide := 0.0  ## how far a phone's map is moved up to keep the picked tree in sight
var boss_bars := 0  ## health bars at the top of the map
var wave_size := 1.0  ## insects in this wave, for the progress bar
var overlay_layer: CanvasLayer  ## help, the guide and the editor; the editor is made for 1600 x 800 and scaled to fit
var overlay_shade: ColorRect
var help: ColorRect  ## the open overlay: a HelpScreen or GuideScreen
var overlay := "help"  ## which of the two it is, for the log
var playtest_log: PlaytestLog
var log_dirs: Array = PlaytestLog.default_dirs()
var wave_combos := {}  ## combo triggers this wave, for the log
var wave_leaks := {}  ## enemy type -> leaks this wave, for the log
var end_logged := false
var hex_cache: Dictionary = {}  ## hex tile shapes in pixels for the current map
var insects := Insects.new()  ## draws the enemies
var world := World.new()  ## draws the ground, trees and flowers
var attacks := AttackArt.new()  ## draws shots, pools and bursts
var ground_layer: Node2D  ## the ground's shader
var map_layer: Node2D  ## obstacles, gates, switches and burrows
var layers: Dictionary = {}  ## the rest of the map, bottom to top: ground, effects, trees, live
var layer_keys: Dictionary = {}  ## what the ground and trees layers showed when last drawn
var ink: CanvasItem  ## the layer being drawn
var area_cache: Dictionary = {}  ## circles cut off at the map's edge
var captain_at := Vector2.ZERO  ## where the Captain is drawn, in pixels
var captain_way := Vector2.UP
var ui_clock := 0.0  ## time to the next refresh of the panels
var ui_state: Array = []  ## what refreshes them at once when it changes
var ui_dirty := true


func _ready() -> void:
	if not tool_run:
		_load_mods()
	data = _load_data()
	unit = float(data.map.unit_px)
	_build_layers()
	_build_hud()
	auto_next = not tool_run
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
		start.open("home")


## Starts a fresh game, or carries on from a saved battle.
func _new_battle(from: Dictionary = {}) -> void:
	var fresh := _load_data(difficulty, challenge)
	fresh["seed"] = 1 if tool_run else randi()
	battle = Battle.new(fresh)
	if not from.is_empty():
		battle.load_state(from)
	counted = battle.dealt.duplicate()
	insects.reset(battle, ORIGIN, unit)
	hud.new_battle()
	_fit_view()
	area_cache.clear()
	layer_keys.clear()
	ui_dirty = true
	selected_tree = -1
	selected_enemy = -1
	auto_t = 0.0
	paused = false
	accum = 0.0
	flashes.clear()
	pops.clear()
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
	var stepped := false
	if battle.state == "wave" and not is_halted():
		accum += delta * speed
		while accum >= FIXED_DT and battle.state == "wave":
			battle.step(FIXED_DT)
			accum -= FIXED_DT
			stepped = true
		if stepped:
			insects.sync()
		insects.advance(delta * speed)
	else:
		accum = 0.0
		if not is_halted():
			battle.idle(delta * speed)

	for ev in battle.events:
		_event_sound(ev)
		match ev.kind:
			"sting":
				var col: Color = COL_STING if ev.color == "" else Color(battle.honey_types[ev.color].color)
				var caste: String = ev.get("caste", "sting")
				var ft: float = float(ev.get("flight", AttackArt.SECONDS.get(caste, 0.2)))
				flashes.append({"from": ev.from, "to": _from_px(insects.last_spot(ev.target.id, _to_px(ev.to))) if ev.has("target") and not ev.get("line", false) else ev.to, "t": ft, "max_t": ft,
					"color": col, "trail": Color(battle.honey_types[ev.honeys[1]].color) if ev.get("honeys", []).size() > 1 else col, "caste": caste, "splash": float(ev.get("splash", 0.0)),
					"jumps": ev.get("jumps", []), "cone": float(ev.get("cone", 0.0)), "reach": float(ev.get("reach", 0.0)), "power": float(ev.get("power", 1.0))})
			"wave_cleared":
				_say("Wave %d cleared  +%d wax" % [ev.wave, ev.bonus])
				var warning := threat_warning()
				if warning != "":
					_say(message + "\n" + warning)
					message_time = 6.0
				_log_wave_end()
				_save_record(ev.wave)
				_count("waves")
				if ev.wave == battle.stage_waves():
					_count("won")
				_count_damage()
				_save_game()
				_check_goals()
			"kill":
				profile.kills[ev.type] = profile.kills.get(ev.type, 0) + 1
				_pop("poof", ev.pos, clampf(float(battle.enemy_types[ev.type].radius) * 4.0, 0.8, 2.5), 0.3, Color(0.95, 0.9, 0.8))
			"center":
				_pop("burst", ev.pos, float(ev.radius), 0.4, Color(battle.honey_types[ev.color].color).lightened(0.2))
			"shell_broken":
				_pop("burst", ev.pos, 0.5, 0.35, Color("#c9d3de"))
			"champion_down":
				_count("champions")
				_pop("shine", ev.pos, 1.2, 0.7, COL_GOD)
				_say("%s stopped  +%d wax, +%d %s" % [ev.name, ev.wax, ev.count, ev.essence])
			"web":
				_shoot("web", ev, Color.WHITE)
			"drain":
				_shoot("drain", ev, Color("#ff5a6f"))
			"blast":
				_pop("blast", ev.pos, ev.radius, 0.6, Color("#ff8a1f"))
			"leak":
				wave_leaks[ev.type] = wave_leaks.get(ev.type, 0) + 1
			"weather":
				_say("%s: %s" % [battle.weather_types[ev.weather].name, battle.weather_types[ev.weather].desc])
			"map":
				_say(ev.text)
			"shell":
				var sc: Color = COL_WAX_BALL if ev.color == "" else Color(battle.honey_types[ev.color].color)
				_pop("burst", ev.pos, float(ev.radius), 0.4, sc)
			"hatch":
				_pop("poof", ev.pos, 1.5, 0.4, Color(battle.enemy_types[ev.type].color).lightened(0.4))
			"combo":
				wave_combos[ev.combo] = wave_combos.get(ev.combo, 0) + 1
				combo_rings.append({"pos": ev.pos, "t": 0.5, "max_t": 0.5, "kind": str(battle.combos[ev.combo].kind), "color": Color(battle.combos[ev.combo].color),
					"r": float(battle.combos[ev.combo].get("radius", 0.5))})
			"ability":
				var act: String = battle.abilities[ev.ability].kind
				_pop(act, ev.pos, ev.radius, {"smoke": 1.3, "strike": 0.9}.get(act, 0.5), Color(battle.abilities[ev.ability].color))
			"captain":
				_shoot("captain", ev, COL_GOD)
			"summoned":
				_pop("shine", ev.pos, 1.8, 1.0, COL_GOD)
				_sfx("crown")
				_say("The Bumblebee Captain joins you!")
			"captain_level":
				_pop("shine", ev.pos, 1.0, 0.7, COL_GOD)
				_say("The Captain reached level %d" % ev.level)
			"raid":
				_shoot("raid", ev, Color("#ff5a1f"))
				_pop("burst", ev.to, 0.7, 0.45, Color("#ff5a1f"))
			"leap":
				insects.leap(ev.id, ev.distance)
			"god":
				beams.append({"from": ev.from, "at": ev.at, "t": 0.8, "honey": ev.god, "color": Color(battle.honey_types[ev.god].color)})
			"crowned":
				_pop("shine", ev.pos, 1.5, 0.9, COL_GOD)
				_say("A Bee God is crowned: %s!" % battle.gods[ev.god].name)
				_log("god", {"god": ev.god})
				_count("gods")
				_check_goals()
	battle.events.clear()
	if not battle.is_active() and not end_logged:
		end_logged = true
		if battle.state == "lost":
			_log_wave_end()
			_delete_save()
			_sfx("lost")
			_count_damage()
			_check_goals()
		_log("game_end", {"result": battle.state, "damage": _damage_list(), "champions": battle.champions_stopped})
		_show_summary()

	for f in flashes:
		# A shell lands when the rules say so, whatever the game's speed
		f["t"] -= delta if f.caste != "mortar" else (0.0 if is_halted() else delta * speed)
	flashes = flashes.filter(func(f): return f.t > 0.0)
	for r in combo_rings:
		r["t"] -= delta
	combo_rings = combo_rings.filter(func(r): return r.t > 0.0)
	for b in beams:
		b["t"] -= delta
	beams = beams.filter(func(b): return b.t > 0.0)
	for p in pops:
		p["t"] -= delta
	pops = pops.filter(func(p): return p.t > 0.0)
	message_time = maxf(0.0, message_time - delta)
	_auto_start(delta)
	_update_tip(delta)
	goal_time = maxf(0.0, goal_time - delta)
	hud.lbl_goal.visible = goal_time > 0.0

	# The panels are slow to lay out, so they only follow the battle ten times a second
	var state := [battle.get_instance_id(), battle.state, battle.wave, battle.offer.size(), battle.hives.size(), selected_tree, selected_enemy,
		hud.hover_cell, hud.brush, hud.pick, planting, aiming, casting, paused, speed, help != null]
	ui_clock -= delta
	var fresh := ui_dirty or ui_clock <= 0.0 or state != ui_state
	if fresh:
		ui_dirty = false
		ui_clock = 0.1
		ui_state = state
		hud.refresh()
		if not stepped:
			insects.sync()
			insects.advance(0.0)
	hud.pulse(delta)
	_slide_view(delta)
	_redraw(stepped or fresh)


func _shoot(kind: String, ev: Dictionary, col: Color) -> void:
	var t: float = AttackArt.SECONDS.get(kind, 0.2)
	flashes.append({"from": ev.from, "to": ev.to, "t": t, "max_t": t, "color": col, "caste": kind, "splash": 0.0, "jumps": [], "power": 1.0})


func _pop(kind: String, pos: Vector2, r: float, seconds: float, col: Color) -> void:
	if kind != "poof" or pops.size() < AttackArt.MAX_POPS:
		pops.append({"kind": kind, "pos": pos, "r": r, "t": seconds, "max_t": seconds, "color": col})


## A click or key may change anything, so show it at once.
func _input(event: InputEvent) -> void:
	if not event is InputEventMouseMotion:
		ui_dirty = true


func _build_layers() -> void:
	attacks.world = world
	RenderingServer.set_default_clear_color(Look.BAR)
	var frame := Control.new()  # cuts off insects that are still outside the map
	frame.name = "Frame"
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	view = Node2D.new()
	frame.add_child(view)
	ground_layer = Node2D.new()
	ground_layer.material = world.material
	ground_layer.draw.connect(func(): ground_layer.draw_texture_rect(world.sheet, Rect2(ORIGIN, _map_px()), false))
	view.add_child(ground_layer)
	map_layer = Node2D.new()
	map_layer.draw.connect(_draw_map_layer)
	view.add_child(map_layer)
	for id in ["ground", "effects", "trees", "live"]:
		var layer := Node2D.new()
		layers[id] = layer
		var paint: Callable = {"ground": _draw_ground, "effects": _draw_effects, "trees": _draw_trees, "live": _draw_live}[id]
		layer.draw.connect(func():
			ink = layer
			paint.call())
		view.add_child(layer)


## Draws each layer again only when it needs it. A layer that isn't redrawn costs almost nothing, so put
## anything that stands still on the ground or trees layer and add what it depends on to that layer's key.
## `changed`: the rules have moved on or something was clicked.
func _redraw(changed: bool) -> void:
	_update_map_layer()
	var focus := selected_tree if selected_tree >= 0 else hover_tree
	if changed or layer_keys.get("focus") != focus:
		layer_keys["focus"] = focus
		_redraw_if_new("ground", [battle.map_version, battle.wave, battle.state, focus, range_of(focus) if focus >= 0 else 0.0])
	if changed:
		layers.effects.queue_redraw()
		var trees := [selected_tree, battle.wave, battle.state, battle.map_version, battle.trees.size()]
		for i in battle.hives:
			var h: Dictionary = battle.hives[i]
			trees.append([i, h.level, h.caste, h.honey.center, h.honey.tier, h.honey.ranks, h.mastery, h.god, h.stun_t > 0.0, h.web_t > 0.0,
				h.infusions.map(func(inf): return inf.special)])
		_redraw_if_new("trees", trees)
	layers.live.queue_redraw()


func _redraw_if_new(id: String, key: Array) -> void:
	if layer_keys.get(id) != key:
		layer_keys[id] = key
		layers[id].queue_redraw()


# --- Input -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if help != null:
		if help is MapEditor:
			return  # it closes with its own button, so a stray key can't lose work
		if event is InputEventKey and event.pressed and not event.echo \
				and event.keycode in [KEY_H, KEY_G, KEY_ESCAPE, KEY_SPACE, KEY_ENTER]:
			_close_help()
		return
	if start.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			match event.keycode:
				KEY_ESCAPE:
					start.go_back()
				KEY_ENTER, KEY_SPACE:
					start.go()
				KEY_M:
					_on_sound()
					start.rebuild()
		return
	if hud.is_paused():
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_SPACE, KEY_ENTER]:
			hud.close_popups()
		elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
			_on_sound()
		return
	if not battle.offer.is_empty():
		# Nothing else until a gift is picked
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_1, KEY_2, KEY_3]:
			_on_gift(event.keycode - KEY_1)
		return
	if event is InputEventMouseMotion:
		hover_tree = _tree_at(to_map(event.position))
		plant_hover = _from_px(to_map(event.position))
	elif event is InputEventMouseButton and event.pressed:
		var at := to_map(event.position)
		plant_hover = _from_px(at)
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
					_count("planted")
					_sfx("build")
					_say("Planted: holds a hive from wave %d" % battle.tree_ready[selected_tree])
			else:
				planting = false
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if _tree_at(at) < 0 and _click_map(HexMap.cell_at(plant_hover)):
				return
			picked_event = ""
			if _tree_at(at) != selected_tree or selected_tree < 0:
				hud.picked()
			selected_tree = _tree_at(at)
			selected_enemy = _enemy_at(at) if selected_tree < 0 else -1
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
				_on_captain()
			KEY_H:
				_show_help()
			KEY_G:
				_show_guide()
			KEY_N:
				_on_auto()
			KEY_M:
				_on_sound()
			KEY_ESCAPE:
				if hud.mode() == "act":
					_cancel_act()
				elif selected_tree >= 0 or selected_enemy >= 0:
					_deselect()
				elif not hud.go_back():
					hud.open_menu()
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


## The tree at a spot on the map, in map pixels.
func _tree_at(px: Vector2) -> int:
	var best := -1
	var best_d := maxf(unit * 0.6, 24.0 / view.scale.x if hud.compact else 0.0)  # a fingertip on a phone
	for i in battle.trees.size():
		var d := _to_px(battle.trees[i]).distance_to(px)
		if d < best_d:
			best_d = d
			best = i
	return best


## The insect drawn nearest to px, or -1.
func _enemy_at(px: Vector2) -> int:
	var best := -1
	var best_d := unit * 0.6
	for e in battle.enemies:
		var d := insects.spot(e).distance_to(px)
		if not e.tunnel and d < best_d:
			best_d = d
			best = e.id
	return best


## From the window to the map's own pixels, and from the map (in units) to the window.
func to_map(at: Vector2) -> Vector2:
	return (at - view_at + Vector2(0, slide)) / view.scale.x


func to_screen(u: Vector2) -> Vector2:
	return _to_px(u) * view.scale.x + view_at - Vector2(0, slide)


func _from_px(px: Vector2) -> Vector2:
	return (px - ORIGIN) / unit


func _to_px(u: Vector2) -> Vector2:
	return ORIGIN + u * unit


# --- Drawing -----------------------------------------------------------------

## The map's own things: trails, tunnels, the queen, the picked tree's range, and flowers.
func _draw_ground() -> void:
	var hex: bool = data.map.has("hex")
	var pts := PackedVector2Array()
	for lane in range(battle.path.lanes.size() - 1, -1, -1):
		pts = PackedVector2Array()
		for p in battle.path.lanes[lane].points:
			pts.append(_to_px(p))
		var open: bool = battle.is_trail_open(lane, battle.wave + (0 if battle.state == "wave" else 1))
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
	world.draw(ink, "queen_hive", pts[-1] + Vector2(0, unit * 0.55))
	_draw_label(pts[-1] + Vector2(-unit * 0.5, -unit * 0.75), "queen", Color.WHITE)

	var focus := selected_tree if selected_tree >= 0 else hover_tree
	if focus >= 0:
		_draw_range(focus)
		for link in battle.tree_links[focus]:
			_draw_dashed(_to_px(battle.trees[focus]), _to_px(battle.flowers[link.flower].pos), Color(1, 1, 1, 0.55))

	for f in battle.flowers:
		if world.has("flower_" + f.color):
			world.draw(ink, "flower_" + f.color, _to_px(f.pos) + Vector2(0, 16))
		else:  # a color from a mod
			_draw_flower(_to_px(f.pos), Color(battle.honey_types[f.color].color))


## What hives and creatures leave on the map. It only moves when the rules do.
func _draw_effects() -> void:
	# Pools and spore clouds on the path
	for z in battle.zones:
		var spots := PackedVector2Array()
		var d: float = z.dist - z.half
		while d <= z.dist + z.half + 0.01:
			spots.append(_to_px(battle.path.position_at(d, z.lane)))
			d += 0.4
		attacks.zone(ink, z.id, z.special.get_slice("_", 0), battle.specials[z.special].kind == "drift", spots, z.t, _special_color(z.special))

	# Auras around hives: Scout's stealth reveal, then Fog
	for i in battle.hives:
		var caste: Dictionary = battle.caste_of(i)
		if caste.has("reveal_radius"):
			var rc: Color = Insects.STATUS_COLORS["reveal"]
			rc.a = 0.8 if i == selected_tree else 0.35
			_draw_area(_to_px(battle.trees[i]), battle.circle_of(i, "reveal_radius") * unit, Color.TRANSPARENT, rc)
		if i == selected_tree:
			_draw_boost(i, caste)
		for inf in battle.hives[i].infusions:
			if battle.specials[inf.special].kind == "aura":
				var col := _special_color(inf.special)
				col.a = 0.12
				_draw_area(_to_px(battle.trees[i]), battle.hive_range() * unit, col, Color.TRANSPARENT)
				attacks.aura(ink, inf.special.get_slice("_", 0), _to_px(battle.trees[i]), battle.hive_range() * unit, Rect2(ORIGIN, _map_px()), Color(col, 1.0))

	# The same rings for the type about to be built on the picked tree
	if selected_tree >= 0 and not battle.hives.has(selected_tree):
		var plan: Dictionary = battle.castes[hud.pick]
		if plan.has("reveal_radius"):
			_draw_area(_to_px(battle.trees[selected_tree]), float(plan.reveal_radius) * unit, Color.TRANSPARENT, Color(Insects.STATUS_COLORS["reveal"], 0.8))
		_draw_boost(selected_tree, plan)

	for t in battle.traps:
		var c := _to_px(t.pos)
		world.draw(ink, "caltrops", c + Vector2(0, 16))
		_draw_label(c + Vector2(15, 16), str(t.charges), Color.WHITE)

	for l in battle.lures:
		var la: Dictionary = battle.abilities[l.ability]
		var lc := Color(la.color)
		for k in 3:
			var grow := fposmod(l.t + k / 3.0, 1.0)  # rings closing in on the spot
			ink.draw_arc(_to_px(l.pos), grow * float(la.radius) * unit, 0, TAU, 32, Color(lc, 0.8 * (1.0 - grow)), 2.5)
		ink.draw_circle(_to_px(l.pos), 7.0, lc)

	for g in battle.guards:
		var c := _to_px(g.pos)
		for k in 3:
			var q := c + Vector2.from_angle(TAU * k / 3.0 - PI / 2) * unit * 0.36
			world.draw(ink, "guard_bee", q + Vector2(0, 16))
		var full: float = float(battle.abilities[g.ability].stamina)
		ink.draw_arc(c, unit * 0.5, -PI / 2, -PI / 2 + TAU * g.stamina / full, 24, Color(battle.abilities[g.ability].color), 3.0)

	# Slug slime on the path, unless it's burning
	for e in battle.enemies:
		var st: Dictionary = battle.enemy_types[e.type]
		if st.has("slimes") and e.burn_t <= 0.0:
			var d: float = maxf(0.0, e.dist - float(st.slimes.length))
			while d < e.dist:
				world.draw_turned(ink, "fx_slime", _to_px(battle.path.position_at(d, e.lane)), Vector2.UP, 0.8, Color(0.8, 0.95, 0.5, 0.4))
				d += 0.35


func _draw_trees() -> void:
	# From the back row to the front, so nearer trees stand before farther ones
	var by_row: Array = range(battle.trees.size())
	by_row.sort_custom(func(a, b): return battle.trees[a].y < battle.trees[b].y or (battle.trees[a].y == battle.trees[b].y and a < b))
	for i in by_row:
		var c := _to_px(battle.trees[i])
		var foot := c + Vector2(0, World.FOOT)
		if i == selected_tree:
			_draw_ring(foot - Vector2(0, 4), Color.WHITE)
		if battle.hives.has(i):
			_draw_hive(c, battle.hives[i])
		elif not battle.is_tree_ready(i):
			# Sapling, with the waves left until it can hold a hive
			world.draw(ink, "sapling", c + Vector2(0, 14))
			_draw_label(c + Vector2(-6, unit * 0.62), "%dw" % battle.waves_to_grow(i), Color(1, 1, 1, 0.85))
		else:
			world.draw(ink, "tree", foot)


## The recipe with the longest border in a hive, or "". Its specks drift around the tree.
func _main_recipe(h: Dictionary) -> String:
	var best := ""
	for key in h.honey.borders:
		if battle.combos.has(key) and (best == "" or h.honey.borders[key] > h.honey.borders[best]):
			best = key
	return best


## A hive's bees: out to a flower with nothing, around it for a moment, and back with its pollen.
## While a hive is picked, the other hives' bees fade, so its own stand out.
func _draw_workers(i: int, now: float) -> void:
	var h: Dictionary = battle.hives[i]
	var alpha := 0.3 if selected_tree >= 0 and selected_tree != i and battle.hives.has(selected_tree) else 1.0
	var home := _to_px(battle.trees[i]) + Vector2(0, -14)
	for k in h.links.size():
		var link: Dictionary = h.links[k]
		var f: Dictionary = battle.flowers[link.flower]
		var away := _to_px(f.pos) + Vector2(0, -8)
		var travel: float = link.dist / float(data.balance.forage.worker_speed)
		var gather := float(data.balance.forage.gather_seconds)
		var t: float = link.t
		var back := t >= travel + gather
		var part := clampf((t - travel - gather) / travel if back else t / travel, 0.0, 1.0)
		var at := away.lerp(home, part) if back else home.lerp(away, part)
		# Out along one side and home along the other, bobbing
		at += (away - home).normalized().orthogonal() * sin(PI * part) * (9.0 if back else -9.0)
		at.y += sin(now * 7.0 + i * 1.7 + k * 2.3) * 2.0
		var right := (home.x > away.x) == back
		if t >= travel and not back:
			at += Vector2(sin(now * 5.0 + k) * 4.0, 0)
			right = cos(now * 5.0 + k) > 0.0
		if back:
			world.draw_turned(ink, "fx_pollen", at + Vector2(-2 if right else 2, 6), Vector2.UP, 1.0, Color(Color(battle.honey_types[f.color].color).lightened(0.2), alpha))
		world.draw_turned(ink, "fx_worker_%s%d" % ["" if right else "l", 1 + int(now * 16.0 + k) % 2], at, Vector2.UP, 1.0, Color(1, 1, 1, alpha))


## A hive's honeys, by rank: the center's tints the leaves and blooms in the crown, the second runs
## down the hive, and the third flowers at the roots. The little comb beside its level shows the same.
func _draw_honeys(foot: Vector2, h: Dictionary) -> void:
	var ranks: Array = h.honey.ranks
	var col := func(n: int) -> Color: return Color(battle.honey_types[ranks[n]].color)
	var marks: Dictionary = world.marks.get(h.caste, world.marks.sting)
	if h.honey.center != "":
		for n in [2, 4, 6][h.honey.tier - 1]:
			world.draw_turned(ink, "fx_blossom", foot + Vector2(marks.leaves[n][0], marks.leaves[n][1]), Vector2.UP, 1.0, col.call(0).lightened(0.25))
	if ranks.size() > 1:
		for d in marks.drips:
			world.draw_turned(ink, "fx_drip_%d" % d[2], foot + Vector2(d[0], d[1] + 4), Vector2.UP, 1.0, col.call(1).lightened(0.1))
	if ranks.size() > 2:
		for n in 5:
			world.draw_turned(ink, "fx_bloom", foot + Vector2([-20, -13, -5, 12, 19][n], [-5, -1, 1, 0, -4][n]), Vector2.UP, 1.0, col.call(2).lightened(0.2))


## One large and two small cells, by rank, each with its job's symbol.
func _draw_comb(at: Vector2, h: Dictionary) -> void:
	var ranks: Array = h.honey.ranks
	for n in range(mini(3, ranks.size()) - 1, -1, -1):
		# Without a center there's no main honey yet, so all are small
		var r := 8.0 if n == 0 and h.honey.center != "" else 5.5
		var spot: Vector2 = at + [Vector2.ZERO, Vector2(-11, -5), Vector2(-11, 5)][n]
		ink.draw_texture_rect(Look.honey_icon(battle.honey_types[ranks[n]]), Rect2(spot - Vector2(r, r), Vector2(r, r) * 2.0), false)


## A ring lying on the ground around a tree's foot.
func _draw_ring(c: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 33:
		pts.append(c + Vector2.from_angle(TAU * k / 32.0) * Vector2(29, 11))
	ink.draw_polyline(pts, Color(0, 0, 0, 0.4), 5.0)
	ink.draw_polyline(pts, col, 2.5)


## Everything that moves, drawn every frame.
func _draw_live() -> void:
	var item := ink.get_canvas_item()
	var now := Time.get_ticks_msec() / 1000.0
	for i in battle.hives:
		var recipe := _main_recipe(battle.hives[i])
		if recipe != "":
			var kind: String = battle.combos[recipe].kind
			var speck: Array = ComboArt.SPECKS.get(kind, ["fx_spark", 1.0])
			ComboArt.drift(kind, _to_px(battle.trees[i]), now, i, Color(battle.combos[recipe].color), func(at: Vector2, col: Color):
				world.draw_turned(ink, speck[0], at, Vector2.UP, speck[1], col))
	for i in battle.hives:
		_draw_workers(i, now)
	if data.map.has("hex"):
		_draw_map_hover()

	insects.draw_bodies(ink)
	for v in insects.order:
		if v.special:
			_draw_extras(v)
	insects.draw_bars(ink, Color(battle.trait_types.armored.color))

	# Hidden stealth enemies: a pale see-through body and a broken outline, with no health bar
	for v in insects.hidden:
		var p: Vector2 = v.spot
		var r: float = v.kind.radius
		if Effects.is_under(v.e):
			# Burrowed: a mound of dirt
			world.draw_turned(ink, "fx_mound", p, Vector2.UP)
			continue
		insects.draw_ghost(ink, v)
		for k in 4:
			ink.draw_arc(p, r + 2.0, TAU * k / 4.0, TAU * (k + 0.6) / 4.0, 6, Insects.STATUS_COLORS["reveal"], 2.5)

	var seen := _inspected()
	if not seen.is_empty() and not seen.tunnel:
		var sp := insects.spot(seen)
		for k in 4:
			ink.draw_arc(sp, unit * 0.65, TAU * k / 4.0 + 0.3, TAU * (k + 1) / 4.0 - 0.3, 8, Color.WHITE, 3.0)

	for f in flashes:
		var a := _to_px(f.from)
		var b := _to_px(f.to)
		match str(f.caste):
			"captain":
				a = captain_at - Vector2(0, 14)
			"web", "raid":  # at a hive
				b += AttackArt.HIVE
			"drain":
				pass
			_:
				a += AttackArt.HIVE
				if f.caste == "burst":
					b = a
		attacks.shot(ink, f, a, b, f.jumps.map(func(p): return _to_px(p)), unit)
	for p in pops:
		attacks.pop(ink, p, _to_px(p.pos), unit)

	if battle.weather != "":
		_draw_weather(Vector2(data.map.size[0], data.map.size[1]) * unit)
	_draw_captain()

	for g in beams:
		attacks.god(ink, g.honey, _to_px(g.from) + AttackArt.HIVE, g.at.map(func(p): return _to_px(p)), 1.0 - g.t / 0.8, g.color)

	for r in combo_rings:
		ComboArt.burst(ink, r.kind, _to_px(r.pos), maxf(r.r, 0.8) * unit, 1.0 - clampf(r.t / r.max_t, 0.0, 1.0), r.color)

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
## The ground and what stands on it are drawn again only when the map changes.
func _update_map_layer() -> void:
	if not is_same(hex_cache.get("battle"), battle) or hex_cache.get("version") != battle.map_version:
		_build_hex_cache()
		world.set_map(battle, _map_px() / unit, unit)
		ground_layer.queue_redraw()
		map_layer.queue_redraw()


func _map_px() -> Vector2:
	return Vector2(data.map.size[0], data.map.size[1]) * unit


func _draw_map_layer() -> void:
	for m in hex_cache.get("marks", []):
		_draw_mark(m)


## Obstacles, gates, switches and burrows on the map layer.
func _draw_mark(m: Dictionary) -> void:
	var c: Vector2 = m.c
	match str(m.tile):
		"switch":
			world.draw(map_layer, "switch_left" if m.pos == 0 else "switch_right", c + Vector2(0, 16))
		"gate":
			world.draw(map_layer, "gate" if m.shut else "gate_open", c + Vector2(0, 16))
		"burrow":
			world.draw(map_layer, "burrow_plugged" if m.shut else "burrow", c + Vector2(0, 16))
		_:  # bramble, rock, log
			world.draw(map_layer, str(m.tile), c + Vector2(0, 16))


## Obstacles, gates, switches and burrows to draw, and the hexes' edges for planting.
func _build_hex_cache() -> void:
	var cells: Dictionary = battle.hex_cells
	var marks: Array = []
	var edges := PackedVector2Array()
	var box := Rect2(ORIGIN, _map_px()).grow(1.0)
	for cell in cells:
		var tile: String = cells[cell]
		var c := _to_px(HexMap.center(cell))
		match tile:
			"gate", "burrow":
				marks.append({"tile": tile, "c": c, "shut": battle.is_gate_shut(cell) if tile == "gate" else battle.is_plugged(cell)})
			"bramble", "rock", "log", "switch":
				var s: int = battle.switch_at(cell)
				marks.append({"tile": tile, "c": c, "pos": battle.toggle_state[s] if s >= 0 else 0})
		var corners := HexMap.corners(HexMap.center(cell))
		for k in 6:
			var a := _to_px(corners[k])
			var b := _to_px(corners[(k + 1) % 6])
			var other: Vector2i = HexMap.cell_at((_from_px(a) + _from_px(b)) - HexMap.center(cell))
			if box.has_point((a + b) * 0.5) and (cell < other or not cells.has(other)):  # each edge once
				edges.append_array([a, b])
	hex_cache = {"battle": battle, "version": battle.map_version, "edges": edges, "marks": marks}


func _draw_weather(map_size: Vector2) -> void:
	var col := Color(battle.weather_types[battle.weather].color)
	ink.draw_rect(Rect2(ORIGIN, map_size), Color(col, 0.22 if battle.weather == "fog" else 0.1))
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
	var streaks := PackedVector2Array()
	for k in 60:
		var at := Vector2(fposmod(k * 197.0 + drift.x * now, map_size.x), fposmod(k * 113.0 + drift.y * now, map_size.y)) + ORIGIN
		if battle.weather in ["rain", "wind"]:
			var tail := (at - drift * 0.04).clamp(ORIGIN, ORIGIN + map_size)
			streaks.append_array([tail, at])
		else:
			insects.draw_mark(ink.get_canvas_item(), insects.marks.flake, at, Color(col.lightened(0.3), 0.7))
	if not streaks.is_empty():
		ink.draw_multiline(streaks, Color(col.lightened(0.3), 0.45), 1.5)


## A burrow's way underground: a dotted line between the holes, on the trails that use it now.
func _draw_burrow_way(from: float, to: float, lane: int) -> void:
	if not lane in battle.active_lanes():
		return
	var a := _to_px(battle.path.position_at(from, lane))
	var b := _to_px(battle.path.position_at(to, lane))
	var n := maxi(2, int(a.distance_to(b) / (unit * 0.35)))
	for k in n + 1:
		ink.draw_circle(a.lerp(b, float(k) / n), 2.5, Color(0.15, 0.1, 0.05, 0.6))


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
		ink.draw_arc(c, unit * 0.55, 0, TAU, 24, Color(1, 1, 0.6, 0.9), 2.0)
		_draw_label(c + Vector2(unit * 0.6, -unit * 0.4), text, Color(1, 1, 0.7))


## A hollow log lying over the path, bent where the trail bends.
func _draw_tunnel(from: float, to: float, lane: int = 0) -> void:
	var pts := PackedVector2Array([_to_px(battle.path.position_at(from, lane))])
	var l: Dictionary = battle.path.lanes[lane]
	for k in l.points.size():
		if l.start + l.cum[k] > from + 0.01 and l.start + l.cum[k] < to - 0.01:
			pts.append(_to_px(l.points[k]))
	pts.append(_to_px(battle.path.position_at(to, lane)))
	world.draw_log(ink, pts)


func _draw_captain() -> void:
	if not battle.has_captain():
		return
	var cap: Dictionary = battle.captain
	var c := _to_px(cap.pos)
	var r := float(battle.captain_type.range) * unit
	if cap.goal != cap.pos:
		_draw_dashed(c, _to_px(cap.goal), COL_GOD)
		ink.draw_arc(_to_px(cap.goal), 6.0, 0, TAU, 16, COL_GOD, 2.0)
	_draw_area(c, r, Color.TRANSPARENT, Color(COL_GOD, 0.45))
	if sending:
		_draw_area(_to_px(plant_hover), r, Color(COL_GOD, 0.1), COL_GOD)
	# It glides after its place in the rules, facing the way it flies, over its shadow
	if captain_at.distance_to(c) > unit * 2.0:
		captain_at = c
	captain_at = captain_at.lerp(c, 1.0 - exp(-get_process_delta_time() * 12.0))
	if captain_at.distance_to(c) > 1.0:
		captain_way = captain_way.slerp((c - captain_at).normalized(), 0.25).normalized() if captain_way.dot(c - captain_at) > -0.9 * c.distance_to(captain_at) \
			else captain_way.rotated(0.3)
	var now := Time.get_ticks_msec() / 1000.0
	var wings: String = "captain_fly_%d" % [1, 2, 3, 4, 3, 2][int(now * 24.0) % 6]
	world.draw_turned(ink, wings, captain_at, captain_way, 0.8, Color(0, 0, 0, 0.35))
	c = captain_at - Vector2(0, 14.0 + 2.0 * sin(now * 3.0))
	world.draw_turned(ink, wings, c, captain_way)
	ink.draw_circle(c + Vector2(18, 14), 8.0, Color(0, 0, 0, 0.8))
	ink.draw_string(ThemeDB.fallback_font, c + Vector2(14, 19), str(cap.level + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COL_GOD)


## What a sprite can't show: a creature's power at work, its shield, or that it's a champion.
func _draw_extras(v: Insects.View) -> void:
	var e := v.e
	var et: Dictionary = battle.enemy_types[e.type]
	var p := v.spot
	var r := v.kind.radius * v.scale
	if et.has("heals"):
		ink.draw_arc(p, float(et.heals.radius) * unit, 0, TAU, 32, Color(0.5, 1, 0.5, 0.3), 1.5)
	elif et.has("rallies") and e.unhurt_t < float(et.rallies.seconds):
		ink.draw_arc(p, float(et.rallies.radius) * unit, 0, TAU, 32, Color(1, 0.35, 0.2, 0.5), 2.0)
	elif et.has("adapts") and e.resist != "":
		for id in battle.honey_types:
			if e.resist in battle.honey_types[id].get("resists", []):  # a gem in the color it now shrugs off
				var c := p + Vector2(0, r * 0.2)
				ink.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(5, 0), c + Vector2(0, 6), c + Vector2(-5, 0)]),
					Color(battle.honey_types[id].color))
	var ring := r + 3.0
	if e.shield > 0.0:
		ink.draw_arc(p, ring, -PI / 2, -PI / 2 + TAU * e.shield / e.shield_max, 24, Color("#9ad8ff"), 3.5)
		ring += 4.0
	if e.champion != "":
		var champ_col := Color(battle.champion_types[e.champion].color)
		ink.draw_arc(p, ring + 1.0, 0, TAU, 24, COL_GOD, 3.0)
		for k in 6:
			ink.draw_circle(p + Vector2.from_angle(TAU * k / 6.0 - PI / 2) * (ring + 5.0), 3.0, champ_col)
		_draw_label(p + Vector2(-34, ring + 20), battle.champion_name(e), champ_col.lightened(0.4))


func _draw_boss_bars() -> void:
	boss_bars = 0
	var y := 10.0 if not hud.compact else 76.0
	for e in battle.enemies:
		var et: Dictionary = battle.enemy_types[e.type]
		if not et.get("boss", false) and e.champion == "":
			continue
		var box := Rect2(ORIGIN.x + 360, y, 400, 16)
		ink.draw_rect(box, Color(0, 0, 0, 0.7))
		ink.draw_rect(Rect2(box.position, Vector2(box.size.x * clampf(e.hp / e.max_hp, 0.0, 1.0), box.size.y)), Color("#d9452b"))
		ink.draw_rect(box, COL_GOD, false, 1.5)
		_draw_label(box.position + Vector2(8, 13), "%s  %d / %d" % [et.name if e.champion == "" else battle.champion_name(e), ceili(e.hp), int(e.max_hp)], Color.WHITE)
		y += 22.0
		boss_bars += 1


func _draw_crosshair(u: Vector2, radius: float, col: Color) -> void:
	var c := _to_px(u)
	var fill := col
	fill.a *= 0.15
	ink.draw_circle(c, radius * unit, fill)
	ink.draw_arc(c, radius * unit, 0, TAU, 32, col, 1.5)
	ink.draw_line(c - Vector2(8, 0), c + Vector2(8, 0), col, 1.5)
	ink.draw_line(c - Vector2(0, 8), c + Vector2(0, 8), col, 1.5)


func _draw_plant_ghost() -> void:
	if not hex_cache.is_empty():
		ink.draw_multiline(hex_cache.edges, Color(0, 0, 0, 0.18), 1.0)
	var c := _to_px(battle.plant_spot(plant_hover))
	var ok: bool = battle.plant_problem(plant_hover) == ""
	var r: float = battle.hive_range() * unit
	_draw_area(c, r, Color(0.6, 1, 0.6, 0.10) if ok else Color(1, 0.4, 0.4, 0.10),
		Color(0.6, 1, 0.6, 0.7) if ok else Color(1, 0.4, 0.4, 0.7))
	world.draw(ink, "sapling", c + Vector2(0, 14), Color.WHITE if ok else Color(1, 0.45, 0.45))
	_draw_label(c + Vector2(14, -10), "covers %.1f" % battle.path_coverage_at(battle.plant_spot(plant_hover)), Color.WHITE)


## Color of a special: its honey color (key is "<color>_<Essence>").
func _special_color(id: String) -> Color:
	return Color(battle.honey_types[id.get_slice("_", 0)].color)


func _draw_flower(c: Vector2, col: Color) -> void:
	for k in 5:
		var a := TAU * k / 5.0
		ink.draw_circle(c + Vector2(cos(a), sin(a)) * 6.0, 4.5, col)
	ink.draw_circle(c, 3.5, Color("#ffe066"))


func _draw_dashed(a: Vector2, b: Vector2, col: Color) -> void:
	var length := a.distance_to(b)
	var dir := (b - a) / length
	var s := 0.0
	while s < length:
		ink.draw_line(a + dir * s, a + dir * minf(s + 6.0, length), col, 1.5)
		s += 12.0


## A filled circle with an edge, cut off at the edge of the map so it never covers the panels.
func _draw_area(c: Vector2, r: float, fill: Color, edge: Color) -> void:
	var key := Vector3(c.x, c.y, r)
	if not area_cache.has(key):
		if area_cache.size() > 200:
			area_cache.clear()
		var circle := PackedVector2Array()
		for k in 64:
			circle.append(c + Vector2.from_angle(TAU * k / 64.0) * r)
		var m := Vector2(data.map.size[0], data.map.size[1]) * unit
		var bounds := PackedVector2Array([ORIGIN, ORIGIN + Vector2(m.x, 0), ORIGIN + m, ORIGIN + Vector2(0, m.y)])
		var fills := Geometry2D.intersect_polygons(circle, bounds)
		circle.append(circle[0])
		area_cache[key] = [fills, Geometry2D.intersect_polyline_with_polygon(circle, bounds)]
	if fill.a > 0.0:
		for poly in area_cache[key][0]:
			ink.draw_colored_polygon(poly, fill)
	if edge.a > 0.0:
		for line in area_cache[key][1]:
			ink.draw_polyline(line, edge, 1.5)


func _boost_radius(i: int, caste: Dictionary) -> float:
	return battle.circle_of(i, "boost_radius") if battle.hives.has(i) else float(caste.boost_radius)


## The hives a support hive of this type on tree i would help.
func boosted_from(i: int, caste: Dictionary) -> Array:
	return battle.hives.keys().filter(func(j): return j != i and not battle.caste_of(j).has("boost_radius") \
		and battle.trees[i].distance_to(battle.trees[j]) <= _boost_radius(i, caste))


## How far a support hive on tree i helps, and a ring under each hive it would help.
func _draw_boost(i: int, caste: Dictionary) -> void:
	if not caste.has("boost_radius"):
		return
	var col := Color(1, 0.8, 0.9, 0.8)
	_draw_area(_to_px(battle.trees[i]), _boost_radius(i, caste) * unit, Color.TRANSPARENT, col)
	for j in boosted_from(i, caste):
		_draw_ring(_to_px(battle.trees[j]) + Vector2(0, World.FOOT - 4), col)


func _draw_range(i: int) -> void:
	var c := _to_px(battle.trees[i])
	var range_u := range_of(i)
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
				ink.draw_circle(_to_px(p), 3.0, Color(1, 1, 0.5, 0.8))
		d += 0.25


func _draw_hive(c: Vector2, h: Dictionary) -> void:
	var foot := c + Vector2(0, World.FOOT)
	var crown := c + Vector2(0, World.FOOT - 40.0)  # the middle of the leaves
	if h.god != "":
		_draw_ring(foot - Vector2(0, 4), COL_GOD)
	if world.has(h.caste):
		world.draw(ink, world.hive_sprite(h), foot)
	else:  # a type from a mod: the plain tree with a hive on it
		world.draw(ink, "tree", foot)
		ink.draw_circle(crown, unit * 0.25, COL_HIVE_EDGE)
		ink.draw_circle(crown, unit * 0.2, COL_HIVE)
	_draw_honeys(foot, h)
	if h.mastery >= 0:
		# A gold star, on the left or right by which mastery it is
		var star := c + Vector2(unit * (-0.55 if h.mastery == 0 else 0.55), unit * 0.4)
		var tips := PackedVector2Array()
		for k in 10:
			tips.append(star + Vector2.from_angle(TAU * k / 10.0 - PI / 2) * (7.0 if k % 2 == 0 else 3.2))
		ink.draw_colored_polygon(tips, COL_GOD)
	if h.god != "":
		world.draw(ink, "fx_crown", foot - Vector2(0, 54))
	if h.stun_t > 0.0:
		ink.draw_circle(crown, unit * 0.45, Color(0, 0, 0, 0.5))
		ink.draw_line(crown + Vector2(-9, -9), crown + Vector2(9, 9), Color("#ff5a1f"), 4.0)
		ink.draw_line(crown + Vector2(-9, 9), crown + Vector2(9, -9), Color("#ff5a1f"), 4.0)
	if h.web_t > 0.0 and h.honey.center != "red":
		for k in 4:
			var arm := Vector2.from_angle(PI * k / 4.0) * unit * 0.65
			ink.draw_line(crown - arm, crown + arm, Color(1, 1, 1, 0.8), 1.5)
		for r in [0.3, 0.55]:
			ink.draw_arc(crown, unit * r, 0, TAU, 8, Color(1, 1, 1, 0.8), 1.5)
	# Its level, and the honey in its center cell
	var pips := c + Vector2(0, World.FOOT + 5.0)
	var left: float = -(battle.max_level() - 1) * 3.5
	if h.level > 0:
		ink.draw_rect(Rect2(pips + Vector2(left - 5.0, -4.0), Vector2(battle.max_level() * 7.0 + 3.0, 8.0)), Color(0, 0, 0, 0.45))
	for k in int(h.level):
		ink.draw_circle(pips + Vector2(left + k * 7.0, 0), 2.5, Color.WHITE)
	_draw_comb(pips + Vector2(left - 13.0, 0), h)
	# Infused specials: essence initial in the special's honey color, above the hive
	var x: float = -(h.infusions.size() - 1) * 7.0
	for inf in h.infusions:
		var kind: String = inf.special.get_slice("_", 1)
		var badge := c + Vector2(x, -unit * (1.3 if h.god != "" else 1.05))
		ink.draw_circle(badge, 6.5, Color(0, 0, 0, 0.7))
		ink.draw_string(ThemeDB.fallback_font, badge + Vector2(-4, 4), kind.substr(0, 1),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, _special_color(inf.special).lightened(0.35))
		x += 14.0


func _draw_label(pos: Vector2, text: String, col: Color) -> void:
	ink.draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)


# --- UI ----------------------------------------------------------------------

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.compact = OS.has_feature("mobile")
	if not tool_run:
		var cfg := ConfigFile.new()
		if cfg.load(settings_path) == OK:
			hud.compact = bool(cfg.get_value("screen", "compact", hud.compact))
			full_screen = bool(cfg.get_value("screen", "full", false)) and not OS.has_feature("mobile")
			if full_screen:
				_show_full()
	hud.setup(self)
	layer.add_child(hud)
	start = Start.new()
	start.setup(self)
	layer.add_child(start)
	overlay_shade = ColorRect.new()
	overlay_shade.color = Color(0, 0, 0, 0.75)
	overlay_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_shade.visible = false
	layer.add_child(overlay_shade)
	overlay_layer = CanvasLayer.new()
	overlay_layer.layer = 2
	add_child(overlay_layer)
	if not DisplayServer.is_touchscreen_available():
		add_child(Tooltip.new())
	get_window().size_changed.connect(_fit_view)


## Scales the map to the window. On a phone the whole window counts as much smaller, so everything is bigger.
func _fit_view() -> void:
	var base: Vector2i = Hud.PHONE if hud.compact else Hud.DESKTOP
	if get_window().content_scale_size != base:
		get_window().content_scale_size = base  # comes back here through size_changed if anything moved
	var full := get_viewport().get_visible_rect()
	var room: Rect2 = full if start.visible else hud.map_area()
	var size := _map_px()
	var zoom := minf(room.size.x / size.x, room.size.y / size.y)
	if start.visible:  # behind the menus the map covers the window
		zoom = maxf(room.size.x / size.x, room.size.y / size.y)
	view.scale = Vector2(zoom, zoom)
	view_at = (room.position + (room.size - size * zoom) * 0.5).round()
	slide = 0.0
	_move_view()
	var window := get_viewport().get_visible_rect().size
	var fit := minf(window.x / 1600.0, window.y / 800.0)
	if help is MapEditor:
		overlay_layer.transform = Transform2D(0.0, Vector2(fit, fit), 0.0, (window - Vector2(1600, 800) * fit) * 0.5)
	else:
		overlay_layer.transform = Transform2D.IDENTITY
	ui_dirty = true


func _move_view() -> void:
	var frame: Control = view.get_parent()
	frame.position = view_at - Vector2(0, slide)
	frame.size = _map_px() * view.scale.x


## On a phone the strip along the bottom can cover the picked tree, so the map moves up a little.
func _slide_view(delta: float) -> void:
	var want := 0.0
	if hud.compact and hud.mode() in ["build", "hive"]:
		var y := _to_px(battle.trees[selected_tree]).y * view.scale.x + view_at.y
		want = maxf(0.0, y - (hud.free_area().end.y - 24.0))
	if slide != want:
		slide = move_toward(slide, want, delta * 400.0)
		_move_view()
		hud.place()


## Whether the battle stands still.
func is_halted() -> bool:
	return paused or help != null or hud.is_paused()


## How far a hive on tree i reaches, or would reach if the type picked in the strip were built there.
func range_of(i: int) -> float:
	if battle.hives.has(i) or i != selected_tree:
		return battle.hive_range(i)
	return float(battle.castes[hud.pick].range) * battle.colony_mult("range")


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


## All about a hive, for its card's info page.
func _describe_hive(i: int) -> String:
	var h: Dictionary = battle.hives[i]
	var cover: float = battle.cover(battle.trees[i], battle.hive_range(i))
	if battle.is_aimed(i):
		cover = battle.cover(h.aim, float(battle.caste_of(i).blast_radius), 0.1)
	var t := "Level %d of %d. %.1f damage each, %.2f a second: %.0f damage per second." % [
		h.level, battle.max_level(), battle.hive_damage(i), battle.hive_rate(i), battle.hive_dps(i)]
	if h.level < battle.max_level():
		t += " Next level: %.2f a second." % (battle.hive_rate(i) * float(data.balance.hive.level_rate_mult))
	t += " Range %.1f, covering %.1f of path." % [battle.hive_range(i), cover]
	var done: Array = battle.damage_share(i)
	if done[0] > 0.0:
		t += " Damage so far: %s, %d%% of all." % [_big_number(done[0]), roundi(done[1] * 100)]
	if battle.nurse_boost(i) > 1.0:
		t += " A Nurse is speeding it up."
	if battle.nurse_boost(i, "boost_range") > 1.0:
		t += " A Lookout gives it more reach."
	if h.cells.size() < Honeycomb.FULL_CELLS:
		t += " At level %d its honeycomb grows to %d cells." % [int(data.balance.honeycomb.full_comb_level), Honeycomb.FULL_CELLS]
	var gives: String = battle.ability_from(h.caste)
	if gives != "":
		t += " %s you %s." % ["It gives" if h.level >= int(battle.abilities[gives].level) else "At level %d it gives" % int(battle.abilities[gives].level), battle.abilities[gives].name]
	if h.mastery < 0 and h.level < int(data.balance.hive.mastery_level):
		t += " At level %d it can pick a mastery." % int(data.balance.hive.mastery_level)
	return t + "\n\n" + battle.describe_attack(i) + "\n\nBrings pollen from: " + _forage_text(i)


func _forage_text(tree: int) -> String:
	var parts := []
	for link in battle.tree_links[tree]:
		var f: Dictionary = battle.flowers[link.flower]
		parts.append("%s (%.0f s trip)" % [data.honey[f.color].name, battle.trip_seconds(link.dist)])
	return ", ".join(parts) if parts else "no flowers in reach"


## What to say when a named wave is at most 2 waves off and nothing here can answer it.
func threat_warning() -> String:
	for t in battle.coming_threats(1):
		if t.wave - battle.wave <= 2 and not t.missing.is_empty():
			return "%s %s! You need %s" % [t.threat.name, "next" if t.wave == battle.wave + 1 else "in 2 waves",
				" and ".join(t.missing.map(func(need): return data.threats[need].answers))]
	return ""


## The hive types that answer a named wave in the next 4 waves which nothing here answers yet.
func wanted_castes() -> Array:
	var out := []
	for t in battle.coming_threats(2):
		if t.wave - battle.wave <= 4:
			for need in t.missing:
				out.append_array(data.threats[need].castes)
	return out


## The named waves ahead, for the panel about the next wave.
func describe_threats(list: Array) -> String:
	var lines := []
	for t in list:
		var line := "Wave %d: %s." % [t.wave, t.threat.name]
		if t.threat.has("boss"):
			var et: Dictionary = battle.enemy_types[t.threat.boss]
			line += " %s." % (str(et.hint).left(1).to_upper() + str(et.hint).substr(1))
		for need in t.threat.get("needs", []):
			var td: Dictionary = data.threats[need]
			var have: int = battle.answers(need)
			line += " %s Answer: %s. %s" % [td.what, td.answers, "You have none yet!" if have == 0 else "You have %d." % have]
		lines.append(line)
	return "\n\n".join(lines)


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
	if e.shell > 0:
		t += " Its shell takes %d more hits to break." % e.shell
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
		hud.tip_panel.visible = false
		return
	tip_clock -= delta
	if tip_clock <= 0.0:
		tip_clock = 0.3
		tip = Tips.pick(data.tips.tips, battle, profile.tips)
		hud.lbl_tip.text = tip.text if not tip.is_empty() else ""
	hud.tip_panel.visible = not tip.is_empty() and help == null and not hud.is_paused() and not hud.gift_panel.visible and not hud.summary_panel.visible
	if hud.tip_panel.visible:
		tip_shown[tip.id] = tip_shown.get(tip.id, 0.0) + delta
		if tip_shown[tip.id] > float(data.tips.seconds):
			profile.tips[tip.id] = true
			tip_clock = 0.0


func _on_no_tips() -> void:
	profile.tips["off"] = true
	_log("tips_off")
	_save_profile()


## The player closed the tip, so it doesn't come back.
func _on_tip_done() -> void:
	if not tip.is_empty():
		profile.tips[tip.id] = true
		tip_clock = 0.0


func _toggle_tips() -> void:
	if profile.tips.has("off"):
		profile.tips.erase("off")
		_save_profile()
	else:
		_on_no_tips()


func _on_auto() -> void:
	auto_next = not auto_next
	auto_t = 0.0
	paused = paused and battle.state == "wave"
	if not tool_run:
		var cfg := ConfigFile.new()
		cfg.load(settings_path)  # keep the other settings
		cfg.set_value("play", "auto", auto_next)
		cfg.save(settings_path)
	_log("auto", {"on": auto_next})
	_say("Waves now start by themselves" if auto_next else "Waves wait for you")


## Waits while the player is busy with something that needs a click.
func _auto_start(delta: float) -> void:
	var busy: bool = paused or help != null or hud.is_paused() or planting or aiming or sending or casting != "" or not battle.offer.is_empty()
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


func _deselect() -> void:
	selected_tree = -1
	selected_enemy = -1
	hud.picked()


func _cancel_act() -> void:
	planting = false
	aiming = false
	casting = ""
	sending = false


## What the bottom strip says while a spot on the map is being chosen.
func act_text() -> String:
	var tap := "tap" if hud.compact else "click"
	if casting != "":
		return "%s: %s a spot" % [battle.abilities[casting].name, tap]
	if planting:
		return "Plant a tree: %s open grass" % tap
	if aiming:
		return "Mortar: %s a spot in range" % tap
	return "Captain: %s where it should go" % tap


func _on_captain() -> void:
	if not battle.has_captain() and not battle.can_summon():
		if battle.is_captain_allowed():
			_say(summon_text())
		return
	sending = not sending and battle.is_active()
	planting = false
	aiming = false
	casting = ""


## A cell of the picked hive was clicked with a honey color, an essence, or "" to empty it.
func _on_cell(cell: int, with: String) -> void:
	if with in battle.essence_kinds():
		var problem: String = battle.infuse_problem(selected_tree, cell, with)
		if problem != "":
			_sfx("no")
		elif battle.infuse(selected_tree, cell, with):
			_log("infuse", {"tree": selected_tree, "special": battle.hives[selected_tree].infusions[-1].special})
			_count("specials")
			_sfx("infuse")
		return
	var old: String = battle.hives[selected_tree].cells[cell]
	if battle.paint(selected_tree, cell, with):
		_log("paint", {"tree": selected_tree, "cell": cell, "color": with, "was": old, "combos": _combos_on(selected_tree)})
		if with != "" and with != old:
			_count("honey", 1, with)
		var ranks: Array = battle.hives[selected_tree].honey.ranks
		if with != "":
			# Each honey has its own note, so filling a comb plays a tune
			var place: int = data.honey.keys().find(with)
			sound_pitch(0.8 * [1.0, 1.122, 1.26, 1.498, 1.682][place % 5])
			hud.pour(selected_tree, cell)
			if cell == 0 or ranks.size() == 1:
				_test_shot(selected_tree)
			_learn_recipes(selected_tree)
		else:
			_sfx("paint")
	else:
		_sfx("no")
		if battle.state == "wave" and not bool(data.balance.honeycomb.paint_during_wave):
			_say("Cells can only change between waves")


func sound_pitch(pitch: float) -> void:
	if sound != null:
		sound.play("honey", pitch)


## Shows off a hive's new attack on the nearest bit of path, between waves. Looks only.
func _test_shot(i: int) -> void:
	if battle.state == "wave":
		return
	var h: Dictionary = battle.hives[i]
	var near: Dictionary = battle.path.nearest(battle.trees[i])
	var to: Vector2 = h.get("aim", battle.path.position_at(near.dist, near.lane))
	var main_col := COL_STING if h.honey.center == "" else Color(battle.honey_types[h.honey.center].color)
	var c: Dictionary = h.data
	flashes.append({"from": battle.trees[i], "to": to, "t": 0.6, "max_t": 0.6, "color": main_col,
		"trail": Color(battle.honey_types[h.honey.ranks[1]].color) if h.honey.ranks.size() > 1 else main_col, "caste": "sting" if h.caste == "mortar" else h.caste,
		"splash": minf(battle.hive_range(i), 3.0) if h.caste == "burst" else float(c.get("splash_radius", 0.0)), "jumps": [],
		"cone": float(c.get("cone_degrees", 0.0)), "reach": battle.hive_range(i), "power": 1.0})


func knows_recipe(key: String) -> bool:
	return profile.recipes.has(key)


## Two honeys touching for the first time go in the recipe book.
func _learn_recipes(i: int) -> void:
	for key in _combos_on(i):
		if knows_recipe(key):
			continue
		profile.recipes[key] = true
		_save_profile()
		_log("recipe", {"recipe": key})
		_say("New recipe, %s honey: %s" % [battle.combos[key].name, battle.combos[key].desc])
		message_time = 6.0
		_pop("shine", battle.trees[i], 1.2, 0.8, Color(battle.combos[key].color))
		_sfx("level")


func summon_text() -> String:
	if battle.can_summon():
		return "The Captain is ready to join you: click its button, then the map (F)"
	var need: Dictionary = battle.captain_type.summon
	return "To call the Captain, upgrade %d %s to level %d (%d so far)" % [need.types,
		"different types of hive" if battle.caste_types_open() >= int(need.types) else "hives", need.level, battle.summon_progress()[0]]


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


func _on_start_button() -> void:
	if battle.state == "lost":
		_new_battle()
	else:
		_on_start()


func _on_start() -> void:
	if not battle.offer.is_empty():
		return
	if battle.keep_going():
		hud.summary_panel.visible = false
		end_logged = false
		_log("endless")
		return
	_save_game()
	if battle.wave == 0:
		_count("games")
	if battle.start_wave():
		_sfx("wave")
		wave_size = battle.spawn_queue.size()
		hud.news_open = false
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
	if can_pause():
		paused = not paused


## Between waves, pausing holds the next one back
func can_pause() -> bool:
	return battle.state == "wave" or (battle.state == "build" and battle.wave > 0 and auto_next)


func _next_speed() -> void:
	_set_speed(SPEEDS[(SPEEDS.find(speed) + 1) % SPEEDS.size()])


func _set_speed(s: int) -> void:
	speed = s


func _on_build(caste: String = "sting") -> void:
	if selected_tree < 0 or battle.hives.has(selected_tree):
		return
	if battle.build_hive(selected_tree, caste):
		_log("build", {"tree": selected_tree, "caste": caste})
		_count("built", 1, caste)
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
	var had: Array = battle.abilities.keys().filter(battle.is_ability_unlocked)
	if battle.upgrade(selected_tree):
		for id in battle.abilities:
			if battle.is_ability_unlocked(id) and not id in had and bool(battle.cfg.rules.abilities):
				_say("New ability: %s (%s)" % [battle.abilities[id].name, battle.abilities[id].key])
		_log("upgrade", {"tree": selected_tree, "level": battle.hives[selected_tree].level})
		if battle.can_summon() and battle.hives[selected_tree].level == int(battle.captain_type.summon.level):
			_say("The Bumblebee Captain is ready to join you!")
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


func _on_sell() -> void:
	if selected_tree >= 0 and battle.hives.has(selected_tree):
		var caste: String = battle.hives[selected_tree].caste
		_count_damage()
		if battle.sell(selected_tree):
			counted.erase(selected_tree)
			_log("sell", {"tree": selected_tree, "caste": caste})
			_sfx("sell")


func _next_target() -> void:
	_on_target((Battle.TARGETING.find(battle.hives[selected_tree].targeting) + 1) % Battle.TARGETING.size())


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
	hud.lbl_summary.text = t
	hud.summary_panel.visible = true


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
			var fresh := Goals.new_profile()
			profile.merge(fresh)  # anything a file from an older version lacks
			profile.stats.merge(fresh.stats)


## Adds to the totals kept over all games. Like goals, modded games don't count.
func _count(stat: String, n := 1.0, key := "") -> void:
	if tool_run or not _active_mods().is_empty():
		return
	if key == "":
		profile.stats[stat] += n
	else:
		profile.stats[stat][key] = profile.stats[stat].get(key, 0.0) + n


## Hives keep their damage by tree, so it's added up by type while they stand
func _count_damage() -> void:
	for by in battle.dealt:
		var kind: String = battle.hives[by].caste if battle.hives.has(by) else str(by)
		if battle.hives.has(by) or kind in ["captain", "abilities"]:
			_count("damage", battle.dealt[by] - counted.get(by, 0.0), kind)
			counted[by] = battle.dealt[by]


## Called after each wave and when a game ends, so the profile is saved here too.
func _check_goals() -> void:
	if tool_run or not _active_mods().is_empty():  # modded games don't count toward goals
		return
	var reached := Goals.check(data.goals, battle, profile, records)
	for id in reached:
		goals_now.append(id)
		_log("goal", {"goal": id})
	if not reached.is_empty():
		hud.lbl_goal.text = "\n".join(reached.map(func(id): return "★ Goal reached: %s" % data.goals[id].name))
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


## A game was begun and isn't over
func has_game() -> bool:
	return battle.wave > 0 or not battle.hives.is_empty()


## What Continue goes back to: {map, wave}, or {} if there's nothing
func kept_game() -> Dictionary:
	if has_game() and battle.is_active():
		return {"map": map_id, "wave": maxi(1, battle.wave if battle.state == "wave" else battle.wave + 1)}
	return {} if saved.is_empty() else {"map": saved.map, "wave": int(saved.battle.wave) + 1}


func _to_menu() -> void:
	_save_game()
	if battle.state != "wave":
		_save_profile()
	start.open("home")


## Play, on the map screen. The first game ever opens the help.
func _on_play() -> void:
	start.close()
	if not tool_run and int(profile.stats.games) == 0:
		_show_help()


func _on_continue() -> void:
	if has_game() and battle.is_active():
		start.close()
		return
	map_id = saved.map
	difficulty = saved.difficulty
	challenge = saved.challenge
	custom_map = saved.get("custom", {})
	enabled_mods = saved.get("mods", []).duplicate()
	data = _load_data()
	_new_battle(saved.battle)
	paused = can_pause()  # time to look around first
	start.close()
	_say("Welcome back")


func _version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "?"))


# --- Sound ---------------------------------------------------------------------

func _load_sound() -> void:
	sound = Sound.new()
	add_child(sound)
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) == OK:
		auto_next = bool(cfg.get_value("play", "auto", true))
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


## The phone layout, for touch screens and small ones such as the Steam Deck's.
func _toggle_compact() -> void:
	hud.compact = not hud.compact
	var cfg := ConfigFile.new()
	cfg.load(settings_path)  # keep the other settings
	cfg.set_value("screen", "compact", hud.compact)
	cfg.save(settings_path)
	hud.new_battle.call_deferred()
	_fit_view.call_deferred()
	if start.visible:
		start.rebuild.call_deferred()
	else:
		hud.open_menu.call_deferred()


func _toggle_full() -> void:
	full_screen = not full_screen
	_show_full()
	var cfg := ConfigFile.new()
	cfg.load(settings_path)  # keep the other settings
	cfg.set_value("screen", "full", full_screen)
	cfg.save(settings_path)


func _show_full() -> void:
	get_window().mode = Window.MODE_FULLSCREEN if full_screen else Window.MODE_WINDOWED


func _quit() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	get_tree().quit()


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
	help.setup(self, data, costs, playtest_log.path if playtest_log != null else "")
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
	hud.close_popups()
	start.close()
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
	if start != null:
		start.map_data.clear()
		start.rebuild()


## Problems that stop a mod being used (another version only warns).
func _mod_blocked(id: String) -> bool:
	return mod_problems.get(id, []).any(func(p): return not p.begins_with("made for version"))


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
	start.map_data.clear()
	start.rebuild.call_deferred()
	data = _load_data()
	_new_battle()
	_say("%s %s" % [mods_found.filter(func(m): return m.id == id)[0].name, "on" if on else "off"])
	_log("mod", {"mod": id, "on": on})


func _show_guide() -> void:
	if help != null:
		return
	help = GuideScreen.new()
	help.setup(self, data, profile)
	_open_overlay("guide")


func _open_overlay(kind: String) -> void:
	overlay = kind
	help.closed.connect(_close_help)
	overlay_shade.visible = kind == "editor"
	overlay_layer.add_child(help)
	_fit_view()
	_log(kind + "_open")


func _close_help() -> void:
	if help is MapEditor:
		editor_map = help.to_map()  # kept for next time
	if help != null:
		help.queue_free()
		help = null
		overlay_shade.visible = false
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
		if battle.state != "wave":
			_save_profile()
		_log("quit")
