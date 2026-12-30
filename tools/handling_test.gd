extends Node
## Handling verification.  A "keyboard driver" (digital keys, 15 Hz decisions) and a
## "gamepad driver" (analog stick and triggers) lap circuits using real input events.
##   godot --headless --path . res://tools/handling_test.tscn -- [tracks e.g. 0,1,6] [report]
## With "report" the numbers are printed but nothing fails.

const DT := 1.0 / 60.0

var failures := 0
var report_only := false
var race: Node
var _held := {}

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	if not ok and not report_only:
		failures += 1

func _key(code: Key, pressed: bool) -> void:
	if _held.get(code, false) == pressed:
		return
	_held[code] = pressed
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)

func _axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)

func _release_all() -> void:
	for code in [KEY_W, KEY_S, KEY_A, KEY_D]:
		_key(code, false)
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_TRIGGER_LEFT]:
		_axis(axis, 0.0)
	Input.flush_buffered_events()
	# Scenarios teleport the car, so forget any steering that was being held.
	if race != null:
		race.driver_input.reset()

func _load(track: int, weather: String) -> void:
	GameState.config = {"track": track, "laps": 9, "weather": weather, "equal": true, "difficulty": 1, "ai_fill": false}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, false, 1)
	race = load("res://scenes/race.tscn").instantiate()
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	for i in 600:
		race.sim_step(DT)

func _unload() -> void:
	_release_all()
	race.free()
	race = null

## Angle between the nose and the direction of travel.
func _beta(car: FormulaCarController) -> float:
	return atan2(car.vy, maxf(absf(car.vx), 4.0))

## Signed angle from the car's nose to a point on the racing line, positive = right.
func _aim(car: FormulaCarController) -> float:
	var t: TrackGenerator = race.track
	# Short at walking pace: aiming further ahead than a hairpin's radius cuts across it.
	var look := 4.0 + car.speed() * 0.5
	var i := t.index_at(car.s + look)
	var target := t.point_at(car.s + look, t.line[i])
	var to := target - car.position
	return atan2(to.dot(car.side()), to.dot(car.forward()))

func _target_speed(car: FormulaCarController, margin: float) -> float:
	var t: TrackGenerator = race.track
	var grip := lerpf(1.0, 0.82, car.wetness)
	var best := t.line_speed[t.index_at(car.s + 4.0 + car.speed() * 0.2)]
	return best * grip * margin

func _drive_keyboard(car: FormulaCarController) -> void:
	var aim := _aim(car) - car.yaw_rate * 0.16
	var dead := 0.022 + car.speed() * 0.0001
	_key(KEY_D, aim > dead)
	_key(KEY_A, aim < -dead)
	var want := _target_speed(car, 0.86)
	_key(KEY_W, car.speed() < want)
	_key(KEY_S, car.speed() > want + 3.0)

func _drive_pad(car: FormulaCarController) -> void:
	# Steers for where the car is going, and hard enough to hold the line: the stick is
	# gentle round the middle, so a small push barely turns the wheels at speed.
	var aim := _aim(car) - atan2(car.vy, maxf(absf(car.vx), 8.0)) - car.yaw_rate * 0.12
	var gain := 6.0 + car.speed() * 0.08
	_axis(JOY_AXIS_LEFT_X, clampf(aim * gain, -1.0, 1.0))
	var error := _target_speed(car, 0.9) - car.speed()
	_axis(JOY_AXIS_TRIGGER_RIGHT, clampf(0.5 + error * 0.25, 0.0, 1.0))
	_axis(JOY_AXIS_TRIGGER_LEFT, clampf(-error * 0.12 - 0.15, 0.0, 1.0))

## One flying lap from the grid.  Returns the collected statistics.
func _lap(track: int, weather: String, pad: bool) -> Dictionary:
	_load(track, weather)
	var car: FormulaCarController = race.local_car()
	var t: TrackGenerator = race.track
	var travelled := 0.0
	var previous := car.s
	var stats := {"time": 0.0, "walls": 0, "spins": 0, "max_beta": 0.0, "off": 0.0, "done": false, "max_yaw_rate": 0.0}
	var wall_cool := 0.0
	var spin_cool := 0.0
	var step := 0
	var limit: float = t.length / 18.0 + 30.0
	while travelled < t.length and stats["time"] < limit:
		if step % 4 == 0:
			if pad:
				_drive_pad(car)
			else:
				_drive_keyboard(car)
			Input.flush_buffered_events()
		race.sim_step(DT)
		step += 1
		stats["time"] += DT
		wall_cool -= DT
		spin_cool -= DT
		var ds := fposmod(car.s - previous + t.length * 0.5, t.length) - t.length * 0.5
		travelled += ds
		previous = car.s
		if car.wall_hit > 2.0 and wall_cool <= 0.0:
			stats["walls"] += 1
			wall_cool = 1.0
		if car.speed() > 8.0:
			var beta := absf(_beta(car))
			stats["max_beta"] = maxf(stats["max_beta"], beta)
			stats["max_yaw_rate"] = maxf(stats["max_yaw_rate"], absf(car.yaw_rate))
			if (beta > 0.5 or car.forward().dot(t.tangent[car.idx]) < 0.0) and spin_cool <= 0.0:
				stats["spins"] += 1
				spin_cool = 2.0
		if car.off_track:
			stats["off"] += DT
	stats["done"] = travelled >= t.length
	_unload()
	return stats

## Removes barriers and grass so a scenario measures the car, not the road's shape.
func _open_road() -> void:
	race.track.half_width = 600.0
	race.track.width_half.fill(600.0)
	race.track.wall_left.fill(600.0)
	race.track.wall_right.fill(600.0)

## Full throttle from standstill, then full throttle plus full steering out of a slow corner.
func _launch(weather: String) -> void:
	_load(6, weather)
	_open_road()
	var car: FormulaCarController = race.local_car()
	car.place(race.track.point_at(20.0), race.track.yaw_at(20.0))
	var max_slip := 0.0
	var max_beta := 0.0
	var t100 := -1.0
	_key(KEY_W, true)
	Input.flush_buffered_events()
	for i in 240:
		race.sim_step(DT)
		max_slip = maxf(max_slip, _wheel_slip(car))
		max_beta = maxf(max_beta, absf(_beta(car)))
		if i % 30 == 0 and OS.has_environment("HDEBUG"):
			print("    t=%.1f v=%.0f s=%.0f lat=%.2f beta=%.3f yawr=%.3f steer=%.3f wall=%.1f" % [i * DT, car.speed_kmh(), car.s, car.lateral, _beta(car), car.yaw_rate, car.steer, car.wall_hit])
		if t100 < 0.0 and car.speed_kmh() >= 100.0:
			t100 = i * DT
	_check(t100 > 0.0 and t100 < (3.6 if weather == "sunny" else 4.8), "[%s] launch 0-100 km/h %.2f s" % [weather, t100])
	_check(max_slip < 0.2, "[%s] launch wheel slip ratio peak %.3f (< 0.20 with TC full)" % [weather, max_slip])
	_check(max_beta < 0.03, "[%s] launch stays straight (slip angle %.3f)" % [weather, max_beta])
	# Slow corner exit: 70 km/h, then full throttle and full lock together.
	_release_all()
	car.place(race.track.point_at(20.0), race.track.yaw_at(20.0))
	car.vx = 19.0
	max_slip = 0.0
	max_beta = 0.0
	_key(KEY_W, true)
	_key(KEY_D, true)
	Input.flush_buffered_events()
	for i in 80:
		race.sim_step(DT)
		# Full lock reaches the barrier eventually; only the drive out of the corner counts.
		if car.wall_hit > 0.0:
			break
		max_slip = maxf(max_slip, _wheel_slip(car))
		max_beta = maxf(max_beta, absf(_beta(car)))
	_check(max_slip < 0.22, "[%s] corner exit wheel slip %.3f" % [weather, max_slip])
	_check(max_beta < 0.2, "[%s] corner exit slip angle %.3f rad (no snap oversteer)" % [weather, max_beta])
	# A quarter-second steering tap at about 300 km/h must not throw the car.
	_release_all()
	car.place(race.track.point_at(20.0), race.track.yaw_at(20.0))
	car.vx = 83.0
	var yaw0 := car.yaw
	var peak := 0.0
	var hits := 0
	_key(KEY_W, true)
	_key(KEY_D, true)
	Input.flush_buffered_events()
	for i in 15:
		race.sim_step(DT)
		peak = maxf(peak, absf(car.yaw_rate))
		hits += 1 if car.wall_hit > 0.0 else 0
		if OS.has_environment("HDEBUG"):
			print("    tap %d yawr=%.3f steer=%.4f in=%.2f beta=%.3f lat=%.2f" % [i, car.yaw_rate, car.steer, car.steer_input, _beta(car), car.lateral])
	_key(KEY_D, false)
	Input.flush_buffered_events()
	for i in 75:
		race.sim_step(DT)
		peak = maxf(peak, absf(car.yaw_rate))
		hits += 1 if car.wall_hit > 0.0 else 0
		if OS.has_environment("HDEBUG") and i % 5 == 0:
			print("    rel %d yawr=%.3f steer=%.4f in=%.2f beta=%.3f lat=%.2f" % [i, car.yaw_rate, car.steer, car.steer_input, _beta(car), car.lateral])
	var turned := absf(angle_difference(yaw0, car.yaw))
	_check(hits == 0, "[%s] 300 km/h tap: no barrier contact (lateral %.1f m)" % [weather, car.lateral])
	# Sharp steering turns a tap into a real nudge; it must still stay near the grip limit
	# (about 0.65 rad/s dry at this speed) and stop as soon as the key is up.
	_check(peak < 0.80, "[%s] 300 km/h tap: peak yaw rate %.2f rad/s" % [weather, peak])
	_check(turned < 0.17, "[%s] 300 km/h tap: heading changed %.3f rad" % [weather, turned])
	_check(absf(car.yaw_rate) < 0.04, "[%s] 300 km/h tap: settles after release (%.3f rad/s)" % [weather, car.yaw_rate])
	# Fast weave on the throttle, then hard braking while still steering.
	_release_all()
	car.place(race.track.point_at(20.0), race.track.yaw_at(20.0))
	car.vx = 62.0
	max_beta = 0.0
	_key(KEY_W, true)
	for i in 100:
		if i % 20 == 0:
			_key(KEY_D, (i / 20) % 2 == 0)
			_key(KEY_A, (i / 20) % 2 == 1)
			Input.flush_buffered_events()
		race.sim_step(DT)
		max_beta = maxf(max_beta, absf(_beta(car)))
	_check(max_beta < 0.12, "[%s] weave at 220 km/h: slip angle %.3f rad" % [weather, max_beta])
	_release_all()
	car.place(race.track.point_at(20.0), race.track.yaw_at(20.0))
	car.vx = 75.0
	max_beta = 0.0
	var locked := 0
	_key(KEY_S, true)
	_key(KEY_A, true)
	Input.flush_buffered_events()
	for i in 45:
		race.sim_step(DT)
		max_beta = maxf(max_beta, absf(_beta(car)))
		locked += 1 if car.lockup else 0
	_check(max_beta < 0.16, "[%s] trail braking from 270 km/h: slip angle %.3f rad" % [weather, max_beta])
	_check(locked == 0, "[%s] ABS prevents front lock-up (%d locked frames)" % [weather, locked])
	_unload()

func _wheel_slip(car: FormulaCarController) -> float:
	return absf(car.slip_ratio_rear) if "slip_ratio_rear" in car else 0.0

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var tracks: Array = [0, 1, 6, 9]
	if args.size() > 0 and args[0] != "report":
		tracks = []
		for part in args[0].split(","):
			tracks.append(int(part))
	report_only = args.has("report")
	for weather in ["sunny", "rain"]:
		_launch(weather)
		for pad in [false, true]:
			for track in tracks:
				var st := _lap(track, weather, pad)
				var tag := "[%s %s %s]" % [weather, "pad " if pad else "keys", TracksData.TRACKS[track]["id"]]
				var length_note := "lap=%.1fs walls=%d spins=%d max_slip_angle=%.2f off=%.1fs" % [st["time"], st["walls"], st["spins"], st["max_beta"], st["off"]]
				_check(st["done"] and st["spins"] == 0 and st["walls"] == 0 and st["off"] < 2.5, "%s %s" % [tag, length_note])
	print("HANDLING TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)
