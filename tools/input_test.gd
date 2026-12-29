extends Node
## Drives the car through the real input actions and checks the handling.
##   godot --headless --path . res://tools/input_test.tscn

const DT := 1.0 / 60.0

var race: Node
var failures := 0

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

## Holds the given actions for `seconds`, returns {max_slip, yaw_change}.
func _hold(actions: Array, seconds: float) -> Dictionary:
	for a in actions:
		Input.action_press(a)
	var car: FormulaCarController = race.local_car()
	var last := car.yaw
	var turned := 0.0
	var slip := 0.0
	for i in int(seconds / DT):
		race.sim_step(DT)
		turned += angle_difference(last, car.yaw)
		last = car.yaw
		slip = maxf(slip, absf(atan2(car.vy, maxf(absf(car.vx), 5.0))))
	for a in actions:
		Input.action_release(a)
	return {"max_slip": slip, "yaw_change": turned}

func _restart() -> void:
	var car: FormulaCarController = race.local_car()
	car.place(race.track.point_at(20.0), race.track.yaw_at(20.0))

func _run() -> void:
	for wet in ["sunny", "rain"]:
		GameState.config = {"track": 5, "laps": 3, "weather": wet, "equal": true, "difficulty": 1, "ai_fill": false}
		GameState.grid = GameState.build_grid({1: 0}, false, 1)
		race = load("res://scenes/race.tscn").instantiate()
		race.end_enabled = false
		add_child(race)
		race.set_physics_process(false)
		print("[%s]" % wet)
		for i in 600:
			race.sim_step(DT)
		var car: FormulaCarController = race.local_car()
		_check(race.director.state == "racing", "lights sequence reaches racing")
		_check(car.speed() < 0.5, "car stands still without input (%.2f m/s)" % car.speed())
		_restart()
		var t := 0.0
		Input.action_press("throttle")
		while car.speed_kmh() < 100.0 and t < 10.0:
			race.sim_step(DT)
			t += DT
		Input.action_release("throttle")
		_check(t < 5.0, "0-100 km/h in %.1f s" % t)
		_hold(["throttle"], 4.0)
		_check(car.speed_kmh() > (220.0 if wet == "sunny" else 180.0), "keeps accelerating: %.0f km/h, gear %d" % [car.speed_kmh(), car.gear])
		var r := _hold(["throttle", "steer_right"], 0.7)
		_check(r["yaw_change"] < -0.1, "steer right turns right (%.2f rad)" % r["yaw_change"])
		_check(r["max_slip"] < 0.4, "no spin at speed, peak slip %.2f rad" % r["max_slip"])
		_restart()
		_hold(["throttle"], 3.0)
		r = _hold(["steer_left"], 0.6)
		_check(r["yaw_change"] > 0.1, "steer left turns left (%.2f rad)" % r["yaw_change"])
		_restart()
		_hold(["throttle"], 6.0)
		var before := car.speed_kmh()
		_hold(["brake"], 2.0)
		_check(car.speed_kmh() < before - (130.0 if wet == "sunny" else 80.0), "brakes %.0f -> %.0f km/h in 2 s" % [before, car.speed_kmh()])
		_hold(["brake"], 6.0)
		_check(car.vx < -1.0, "holding brake engages reverse (%.1f m/s)" % car.vx)
		_restart()
		_hold(["throttle"], 3.0)
		r = _hold(["throttle", "steer_left"], 4.0)
		_check(absf(car.lateral) <= maxf(race.track.wall_left[car.idx], race.track.wall_right[car.idx]), "barriers keep the car in (lateral %.1f m)" % car.lateral)
		r = _hold(["throttle"], 3.0)
		_check(car.speed_kmh() > 30.0, "recovers and drives away after hitting the wall (%.0f km/h)" % car.speed_kmh())
		race.free()
	print("INPUT TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)
