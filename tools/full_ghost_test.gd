extends Node
## "Full ghost": no car ever touches another, walls stay solid, the computer drivers do not
## brake for traffic they cannot hit and still spread across the road.
##   godot --headless --path . res://tools/full_ghost_test.tscn [-- laps]

const DT := 1.0 / 60.0

var race: Node
var t: TrackGenerator
var failures := 0

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

func _new_race(rule: int, laps: int) -> void:
	GameState.config = {"track": 0, "laps": laps, "weather": "sunny", "equal": true, "difficulty": 2, "ai_fill": true, "damage": 2, "ghost_rule": rule}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, true, 3)
	race = load("res://scenes/race.tscn").instantiate()
	race.end_enabled = false
	race.autopilot = true
	add_child(race)
	race.set_physics_process(false)
	t = race.track

func _put(car: FormulaCarController, s: float, lateral: float, speed: float) -> void:
	car.idx = t.index_at(s)
	car.place(t.point_at(s, lateral), t.yaw_at(s))
	car.vx = speed

## Pairs of cars whose bodies overlap right now.
func _overlaps(min_distance: float) -> int:
	var count := 0
	for i in race.cars.size():
		for k in range(i + 1, race.cars.size()):
			var a: FormulaCarController = race.cars[i]
			var b: FormulaCarController = race.cars[k]
			if a.pit_state == PitSystem.State.NONE and b.pit_state == PitSystem.State.NONE \
					and a.position.distance_to(b.position) < min_distance:
				count += 1
	return count

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var laps := int(args[0]) if args.size() > 0 else 5
	_check(SmartGhostDirector.Rule.FULL == 3 and SmartGhostDirector.Rule.OFF == 2, "the new rule is last, the old ones keep their numbers")

	# Nose into tail and straight through, with no damage.
	_new_race(SmartGhostDirector.Rule.FULL, 3)
	for i in 600:
		race.sim_step(DT)
	for i in range(2, race.cars.size()):
		_put(race.cars[i], 900.0 + i * 12.0, 0.0, 0.0)
	var a: FormulaCarController = race.cars[0]
	var b: FormulaCarController = race.cars[1]
	_put(a, 200.0, 0.0, 60.0)
	_put(b, 215.0, 0.0, 0.0)
	for i in 45:
		race.sim_step(DT)
	_check(race.touches == 0 and a.damage.total_loss() == 0.0 and b.damage.total_loss() == 0.0, "driven straight through (%d touches)" % race.touches)
	_check(a.s > b.s, "and out the other side")
	_check(not a.ghost and not b.ghost, "without turning into holograms")

	# The computer driver sees no reason to brake for it.
	var ai: AIDriverController = race.ais[1] if race.ais[1] != null else race.ais[2]
	var chaser: FormulaCarController = ai.car
	_put(chaser, 300.0, t.line[t.index_at(300.0)], 50.0)
	var wall_car: FormulaCarController = race.cars[5] if race.cars[5] != chaser else race.cars[6]
	_put(wall_car, 318.0, t.line[t.index_at(318.0)], 0.0)
	var braked := 0.0
	for i in 20:
		ai.update(race.cars, DT, true)
		braked = maxf(braked, chaser.brake)
	_check(braked == 0.0, "no braking for a car it cannot hit (%.2f)" % braked)

	# Walls are as solid as ever.
	_put(a, 200.0, t.wall_right[t.index_at(200.0)] - 1.4, 30.0)
	a.yaw -= 0.5
	var hit := 0.0
	for i in 60:
		a.throttle = 0.5
		a.step(DT)
		hit = maxf(hit, a.wall_hit)
	_check(hit > 5.0 and a.lateral < t.wall_right[t.index_at(a.s)], "the barrier still stops a car (%.0f m/s)" % hit)

	# A piece of a car lying on the road hurts nobody.
	var piece: Dictionary = race.track_debris.spawn(DamageModel.Zone.WHEEL_FL, race.cars[3])
	_put(b, 400.0, 0.0, 40.0)
	var slot: int = piece["slot"]
	var body: RigidBody3D = race.track_debris.slots[slot]["body"]
	body.global_position = b.position + Vector3.UP * 0.3
	var struck: Array = []
	race.track_debris.struck.connect(func(car: FormulaCarController, _slot: int, _closing: float) -> void: struck.append(car))
	race.track_debris.step(DT, race.cars)
	_check(struck.is_empty(), "debris does not hit a car")
	race.free()

	# A whole race from the grid, twenty four cars.
	_new_race(SmartGhostDirector.Rule.FULL, laps)
	var time := 0.0
	var overlapping := 0
	var stacked := 0
	var samples := 0
	var drafted := false
	while time < laps * 130.0 and not race.director.all_done():
		race.sim_step(DT)
		time += DT
		if int(time / DT) % 30 == 0 and race.director.race_time > 8.0:
			samples += 1
			overlapping += _overlaps(2.0)
			stacked += _overlaps(0.7)
			drafted = drafted or race.cars.any(func(c: FormulaCarController) -> bool: return c.draft > 0.2)
	var done := range(race.cars.size()).filter(func(i: int) -> bool: return race.director.info[i]["finished"]).size()
	_check(done >= 22, "%d of 24 finished %d laps in %.0f s" % [done, laps, time])
	_check(race.touches == 0, "%d car to car touches in the whole race" % race.touches)
	_check(overlapping > 0, "cars did share road (%d samples of overlap)" % overlapping)
	_check(float(stacked) / maxf(samples, 1.0) < 1.0, "not all on one line: %.2f pairs on top of each other on average" % (float(stacked) / maxf(samples, 1.0)))
	_check(drafted, "the slipstream still works")
	race.free()

	# The same start with contact on does touch, so the count above means something.
	_new_race(SmartGhostDirector.Rule.OFF, 1)
	for i in int(40.0 / DT):
		race.sim_step(DT)
	_check(race.touches > 0, "with contact on, the same field does touch (%d)" % race.touches)
	race.free()

	print("FULL GHOST TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)
