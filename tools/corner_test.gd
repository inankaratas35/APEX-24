extends Node
## Cornering authority.  Measures the turn a held key or stick really gives at each speed,
## then drives hairpins and S-bends with real input events, braking to the speeds the
## racing line advises.
##   godot --headless --path . res://tools/corner_test.tscn

const DT := 1.0 / 60.0

var failures := 0
var race: Node
var line: RacingLineRenderer
var _held := {}

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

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

func _release() -> void:
	for code in [KEY_W, KEY_S, KEY_A, KEY_D]:
		_key(code, false)
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_TRIGGER_LEFT]:
		_axis(axis, 0.0)
	Input.flush_buffered_events()
	if race != null:
		race.driver_input.reset()

func _load(track: int) -> void:
	GameState.config = {"track": track, "laps": 9, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": false}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, false, 1)
	race = load("res://scenes/race.tscn").instantiate()
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	for i in 600:
		race.sim_step(DT)
	line = RacingLineRenderer.new()
	line.plan(race.track)

func _unload() -> void:
	_release()
	line.free()
	race.free()
	race = null

## Full steering at a held speed on open ground: what the car actually does.
func _response() -> void:
	_load(0)
	var t: TrackGenerator = race.track
	t.half_width = 2000.0
	t.width_half.fill(2000.0)
	t.wall_left.fill(2000.0)
	t.wall_right.fill(2000.0)
	var car: FormulaCarController = race.local_car()
	# km/h, widest radius allowed (m), lowest steady lateral g, slowest acceptable turn-in (s)
	var targets := [[50, 13.0, 1.6, 0.14], [100, 38.0, 2.0, 0.14], [150, 70.0, 2.4, 0.16], [200, 100.0, 3.1, 0.16], [250, 120.0, 3.9, 0.18], [300, 150.0, 4.4, 0.18]]
	for pad in [false, true]:
		for target in targets:
			var v: float = target[0] / 3.6
			car.place(t.point_at(20.0), t.yaw_at(20.0))
			_release()
			car.vx = v
			if pad:
				_axis(JOY_AXIS_LEFT_X, 1.0)
			else:
				_key(KEY_D, true)
			var bite := -1.0
			var steady := 0.0
			var samples := 0
			for i in 90:
				if pad:
					_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0 if car.speed() < v else 0.0)
				else:
					_key(KEY_W, car.speed() < v)
				Input.flush_buffered_events()
				race.sim_step(DT)
				if bite < 0.0 and car.speed() * car.yaw_rate > 0.7 * target[2] * 9.8:
					bite = (i + 1) * DT
				if i >= 60:
					steady += car.yaw_rate
					samples += 1
			steady /= samples
			var radius := car.speed() / maxf(steady, 0.001)
			var g := car.speed() * steady / 9.8
			_check(radius <= target[1] and g >= target[2] and bite > 0.0 and bite <= target[3] and absf(car.slip_angle_rear) < 0.16,
				"%s %d km/h: radius %.0f m, %.1f g, bites in %.2f s, rear slip %.2f" % ["pad " if pad else "keys", target[0], radius, g, bite, absf(car.slip_angle_rear)])
	_unload()

## Drives from `from_s` to `to_s` along the racing line at the advised speeds.
func _drive(track: int, pad: bool, from_s: float, to_s: float, label: String) -> void:
	_load(track)
	var t: TrackGenerator = race.track
	var car: FormulaCarController = race.local_car()
	car.place(t.point_at(from_s, t.line[t.index_at(from_s)]), t.yaw_at(from_s))
	car.vx = minf(line.recommended(line.index_of(from_s)), 60.0)
	_release()
	var total := fposmod(to_s - from_s, t.length)
	var travelled := 0.0
	var previous := car.s
	var off := 0.0
	var walls := 0
	var peak_g := 0.0
	var tightest := INF
	var miss := 0.0
	var samples := 0
	var time := 0.0
	var step := 0
	while travelled < total and time < 90.0:
		if step % 3 == 0:
			var look := 7.0 + car.speed() * 0.34
			var target := t.point_at(car.s + look, t.line[t.index_at(car.s + look)])
			var to := target - car.position
			var aim := atan2(to.dot(car.side()), to.dot(car.forward())) - car.yaw_rate * 0.10
			var want := line.recommended(line.index_of(car.s + 3.0 + car.speed() * 0.12)) * 0.93
			if pad:
				# The stick is gentle round the middle: it takes a firm push to hold a line at speed.
				_axis(JOY_AXIS_LEFT_X, clampf(aim * (6.0 + car.speed() * 0.08), -1.0, 1.0))
				_axis(JOY_AXIS_TRIGGER_RIGHT, clampf(0.4 + (want - car.speed()) * 0.25, 0.0, 1.0))
				_axis(JOY_AXIS_TRIGGER_LEFT, clampf((car.speed() - want) * 0.2 - 0.1, 0.0, 1.0))
			else:
				var dead := 0.028 + car.speed() * 0.0001
				_key(KEY_D, aim > dead)
				_key(KEY_A, aim < -dead)
				_key(KEY_W, car.speed() < want)
				_key(KEY_S, car.speed() > want + 1.5)
			Input.flush_buffered_events()
		race.sim_step(DT)
		step += 1
		time += DT
		travelled += fposmod(car.s - previous + t.length * 0.5, t.length) - t.length * 0.5
		previous = car.s
		walls += 1 if car.wall_hit > 2.0 else 0
		off += DT if car.off_track else 0.0
		peak_g = maxf(peak_g, absf(car.speed() * car.yaw_rate) / 9.8)
		if absf(car.yaw_rate) > 0.25 and car.speed() > 8.0:
			tightest = minf(tightest, car.speed() / absf(car.yaw_rate))
		miss += absf(car.lateral - t.line[car.idx])
		samples += 1
	miss /= maxi(samples, 1)
	_check(travelled >= total and walls == 0 and off < 0.4 and miss < 2.2 and peak_g > 1.6,
		"%s %s %s: %.1f s, peak %.1f g, tightest radius %.0f m, mean distance from line %.1f m, off %.1f s, wall frames %d" % [TracksData.TRACKS[track]["id"], "pad " if pad else "keys", label, time, peak_g, tightest, miss, off, walls])
	_unload()

## The hairpin (largest angle) and the quickest left-right pair of a circuit.
func _sections(track: int) -> Array:
	_load(track)
	var corners: Array[Dictionary] = race.track.corners.duplicate()
	var length: float = race.track.length
	_unload()
	var hairpin: Dictionary = corners[0]
	for c in corners:
		if float(c["angle"]) > float(hairpin["angle"]):
			hairpin = c
	var chicane: Array = []
	var closest := INF
	for i in corners.size():
		var a: Dictionary = corners[i]
		var b: Dictionary = corners[(i + 1) % corners.size()]
		var gap := fposmod(float(b["start_s"]) - float(a["end_s"]), length)
		if a["dir"] != b["dir"] and gap < closest:
			closest = gap
			chicane = [a, b]
	return [["hairpin %d deg" % int(rad_to_deg(hairpin["angle"])), fposmod(float(hairpin["start_s"]) - 180.0, length), fposmod(float(hairpin["end_s"]) + 60.0, length)],
		["S-bend", fposmod(float(chicane[0]["start_s"]) - 180.0, length), fposmod(float(chicane[1]["end_s"]) + 60.0, length)]]

func _run() -> void:
	_response()
	for track in [0, 1]:       # Schwarzwald Ring, Monte Azur
		for section in _sections(track):
			for pad in [false, true]:
				_drive(track, pad, section[1], section[2], section[0])
	print("CORNER TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)
