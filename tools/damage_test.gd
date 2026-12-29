extends Node
## Damage rules, mechanical effects, breakable parts and replication.
##   godot --headless --path . res://tools/damage_test.tscn

const DT := 1.0 / 60.0

var failures := 0

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

## Drives the car into the right-hand barrier at `speed`, nose turned `angle` towards it.
func _crash(race: Node, speed: float, angle: float) -> void:
	var car: FormulaCarController = race.local_car()
	var t: TrackGenerator = race.track
	var s := 60.0
	var i := t.index_at(s)
	car.idx = i
	car.place(t.point_at(s, t.wall_right[i] - 1.4), t.yaw_at(s) - angle)
	car.vx = speed
	for step in 90:
		race.sim_step(DT)
		if car.wall_hit > 0.0:
			break
	for step in 30:
		race.sim_step(DT)

func _new_race(mode: int) -> Node:
	GameState.config = {"track": 0, "laps": 3, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": false, "damage": mode}
	GameState.grid = GameState.build_grid({1: 0}, false, 1)
	var race: Node = load("res://scenes/race.tscn").instantiate()
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	for i in 600:
		race.sim_step(DT)
	return race

func _run() -> void:
	var race := _new_race(DamageModel.Mode.STANDARD)
	var car: FormulaCarController = race.local_car()
	_crash(race, 10.0, 0.08)
	_check(car.damage.total_loss() == 0.0 and car.damage.scratches > 0.0, "a light brush only scratches (loss %.2f)" % car.damage.total_loss())
	car.damage.repair()
	_crash(race, 30.0, 0.55)
	var z := car.damage.zones
	_check(z[DamageModel.Zone.FRONT_WING_R] < 0.6, "hard nose impact breaks the right front wing (%.2f)" % z[DamageModel.Zone.FRONT_WING_R])
	_check(z[DamageModel.Zone.REAR_WING] > 0.95, "rear wing untouched by a nose impact")
	_check(car.grip_front < 0.97 and car.downforce_front < 0.95 and car.drag_mult > 1.01, "front damage costs front grip and adds drag")
	var bytes := car.damage.to_bytes()
	var copy := DamageModel.new()
	copy.from_bytes(bytes)
	_check(absf(copy.total_loss() - car.damage.total_loss()) < 0.03, "damage survives the network encoding")
	var visual := CarVisual.new()
	add_child(visual)
	visual.setup(0)
	for i in DamageModel.COUNT:
		copy.zones[i] = 0.1
	visual.set_damage(copy)
	_check(visual.parts_visible() == [false, false, false], "destroyed wings come off the model")
	copy.repair()
	visual.set_damage(copy)
	_check(visual.parts_visible() == [true, true, true], "repair restores every part")
	visual.free()
	car.damage.repair()
	_check(car.grip_front == 1.0 and car.power_mult == 1.0 and not car.drs_broken, "repair removes every penalty")
	car.damage.impact(16.0, Vector2(0, -1), DamageModel.Mode.STANDARD, false)
	_check(car.drs_broken and car.downforce_rear < 0.95, "rear impact disables DRS and costs rear downforce")
	car.damage.repair()
	car.damage.tick(1.0)
	car.damage.impact(14.0, Vector2(1, 0), DamageModel.Mode.STANDARD, false)
	_check(absf(car.steer_pull) > 0.01 and car.bumpiness > 0.1, "side impact bends the suspension")
	# A badly damaged car still drives back to the pits.
	for i in DamageModel.COUNT:
		car.damage.zones[i] = 0.0
	car.apply_condition()
	car.reset_to_track()
	car.place(race.track.point_at(20.0), race.track.yaw_at(20.0))
	car.throttle = 1.0
	car.traction = FormulaCarController.Traction.FULL
	for i in 240:
		car.step(DT)
	_check(car.speed_kmh() > 90.0, "a wrecked car in Standard mode still reaches %.0f km/h" % car.speed_kmh())
	race.free()
	for mode in [DamageModel.Mode.OFF, DamageModel.Mode.VISUAL, DamageModel.Mode.REALISTIC]:
		race = _new_race(mode)
		car = race.local_car()
		_crash(race, 45.0, 0.9)
		if mode == DamageModel.Mode.OFF:
			_check(car.damage.total_loss() == 0.0, "Off: no damage")
		elif mode == DamageModel.Mode.VISUAL:
			_check(car.damage.total_loss() > 0.5 and car.grip_front == 1.0 and car.downforce_front == 1.0, "Visual: looks broken, drives normally")
		else:
			_check(car.damage.total_loss() > 0.8 and car.grip_front < 0.9, "Realistic: heavy loss (%.2f)" % car.damage.total_loss())
			for i in DamageModel.COUNT:
				car.damage.zones[i] = 0.0
			car.apply_condition()
			_check(car.damage.terminal(mode) and car.power_mult == 0.0, "Realistic: a destroyed car is terminal")
		race.free()
	print("DAMAGE TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)
