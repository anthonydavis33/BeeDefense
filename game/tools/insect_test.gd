## Checks the enemy drawings: every type has its sprites, stays near where the rules have it, and moves smoothly.
##   godot --headless --path game --script res://tools/insect_test.gd    # must print INSECTS OK
extends SceneTree

const GameData = preload("res://scripts/core/game_data.gd")
const Battle = preload("res://scripts/core/battle.gd")
const Insects = preload("res://scripts/game/insects.gd")
const UNIT := 40.0
const DT := 1.0 / 60.0

var failures := 0


func _check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


func _initialize() -> void:
	var insects := Insects.new()
	for map in GameData.MAPS:
		var b := Battle.new(GameData.load_all(map))
		insects.reset(b, Vector2.ZERO, UNIT)
		for type in b.enemy_types:
			_check("%s has a sprite" % type, insects.has(type) and insects.kinds[type].still != null)
			b.enemies.clear()
			b._spawn({"type": type, "traits": []}, b.path.start(0) + 1.0, 0)
			var e: Dictionary = b.enemies[0]
			insects.sync()
			insects.advance(DT)
			var last := insects.spot(e)
			var far := 0.0
			var jump := 0.0
			for frame in 900:
				if frame % 3 == 0:
					b._place(e, e.dist + float(e.speed) * 0.05)
				insects.sync()
				insects.advance(DT)
				var pose := insects.view_of(e)
				var at := insects.spot(e)
				far = maxf(far, pose.at.distance_to(e.pos * UNIT))
				jump = maxf(jump, at.distance_to(last))
				last = at
				if pose.frame >= pose.strip.frames:
					_check("%s's frame exists" % type, false)
			_check("%s stays near its place on %s (%.0f px off)" % [type, map, far], far < UNIT * 0.75)
			_check("%s moves smoothly on %s (%.0f px in a frame)" % [type, map, jump], jump < 12.0)
	_test_leap(insects)
	_test_held(insects)
	_check("the sheet loads", insects.sheet != null and insects.sheet.get_width() > 0)
	print("INSECTS OK" if failures == 0 else "INSECTS FAIL: %d" % failures)
	quit(0 if failures == 0 else 1)


## The rules' leap is instant; the drawing jumps from the old spot to the new one.
func _test_leap(insects: Insects) -> void:
	var b := Battle.new(GameData.load_all("meadow"))
	insects.reset(b, Vector2.ZERO, UNIT)
	b.state = "wave"
	b._spawn({"type": "bullfrog", "traits": []}, 5.0, 0)
	var e: Dictionary = b.enemies[0]
	insects.sync()
	insects.advance(DT)
	var from: Vector2 = e.pos * UNIT
	e["act_cd"] = 0.0
	b._behave(0.05)
	var ev: Array = b.events.filter(func(x): return x.kind == "leap")
	_check("the frog leaps", ev.size() == 1 and e.dist > 7.0)
	insects.leap(ev[0].id, ev[0].distance)
	_check("a leap starts where it was", insects.view_of(e).at.distance_to(from) < UNIT * 0.2)
	var high := 0.0
	for k in 60:
		insects.sync()
		insects.advance(DT)
		high = maxf(high, insects.view_of(e).lift)
	_check("goes through the air", high > 30.0)
	_check("and ends where the rules have it", insects.view_of(e).at.distance_to(e.pos * UNIT) < UNIT * 0.75)


func _test_held(insects: Insects) -> void:
	var b := Battle.new(GameData.load_all("meadow"))
	insects.reset(b, Vector2.ZERO, UNIT)
	b._spawn({"type": "moth", "traits": ["flying"]}, 5.0, 0)
	b._spawn({"type": "wasp", "traits": []}, 5.0, 0)
	insects.sync()
	insects.advance(DT)
	var moth: Dictionary = b.enemies[0]
	_check("Flying insects are higher up", insects.view_of(moth).lift > insects.view_of(b.enemies[1]).lift)
	moth["grounded_t"] = 5.0
	for k in 30:
		insects.sync()
		insects.advance(DT)
	_check("pulled down, a flyer lands", insects.view_of(moth).lift < 1.0)
