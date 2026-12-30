extends Node
## Who gets taken into the pits, on every circuit: nobody who merely runs wide out of the
## last corner (50 speeds and widths), everybody who drives into the pit road (20 tries).
## Until the barrier begins the game touches no control.
##   godot --headless --path . res://tools/pit_entry_test.tscn [-- 0,1,2]

const DT := 1.0 / 60.0

var race: Node
var t: TrackGenerator
var car: FormulaCarController
var failures := 0

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		print("  FAIL " + message)
		failures += 1

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var tracks: Array = range(TracksData.TRACKS.size())
	if not args.is_empty():
		tracks = Array(args[0].split(",")).map(func(v: String) -> int: return int(v))
	for index in tracks:
		var name: String = TracksData.TRACKS[index]["id"]
		GameState.config = {"track": index, "laps": 5, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": false, "damage": 2}
		GameState.local_driver = 0
		GameState.grid = GameState.build_grid({1: 0}, false, 1)
		race = load("res://scenes/race.tscn").instantiate()
		race.end_enabled = false
		add_child(race)
		race.set_physics_process(false)
		for i in 600:
			race.sim_step(DT)
		t = race.track
		car = race.local_car()
		_geometry(name)
		_wide_exits(name)
		_deliberate(name)
		race.free()
	print("PIT ENTRY TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)

func _last_corner() -> Dictionary:
	var last: Dictionary = {}
	for corner in t.corners:
		if last.is_empty() or float(corner["end_s"]) > float(last["end_s"]):
			last = corner
	return last

## Metres past the pit entry, negative before it.
func _u() -> float:
	return wrapf(t.pit_u(car.s), -t.length * 0.5, t.length * 0.5)

func _geometry(name: String) -> void:
	var last := _last_corner()
	_check(t.pit_side == signf(float(last["dir"])), "%s: the pit road is on the side cars run wide to" % name)
	var after := fposmod(t.pit_start - float(last["end_s"]), t.length)
	_check(after >= 20.0 and after < t.length * 0.4, "%s: the entry starts %.0f m after the last corner" % [name, after])
	var i := t.index_at(t.pit_s(TrackGenerator.PIT_TAPER + 40.0))
	var wall: float = t.wall_left[i] if t.pit_side < 0.0 else t.wall_right[i]
	_check(wall >= t.half_width + TrackGenerator.PIT_OUTER_OFFSET - 0.1, "%s: no room for the pit road (wall %.1f)" % [name, wall - t.half_width])
	_check(TrackGenerator.PIT_GAP >= 2.5, "%s: the pit road is not separate from the track" % name)
	var mid := t.pit_s(TrackGenerator.PIT_TAPER + 60.0)
	_check(not t.in_pit_lane(mid, t.pit_lateral(1.0)), "%s: the grass beside the barrier counts as pit road" % name)
	_check(t.in_pit_lane(mid, t.pit_lateral(TrackGenerator.PIT_DRIVE_OFFSET)), "%s: the pit road does not count as pit road" % name)

## Sets the controls to hold `lateral` at about `want` m/s.
func _drive(lateral: float, want: float) -> void:
	var target := t.point_at(car.s + 8.0 + car.speed() * 0.3, lateral)
	var to := target - car.position
	var angle := atan2(to.dot(car.side()), to.dot(car.forward()))
	var delta := atan(2.0 * FormulaCarController.WHEELBASE * sin(angle) / maxf(Vector2(to.x, to.z).length(), 3.0))
	car.direct_steer = true
	car.steer_input = clampf(delta / FormulaCarController.max_steer_at(car.vx, car.wetness), -1.0, 1.0)
	car.throttle = 1.0 if car.speed() < want else 0.0
	car.brake = clampf((car.speed() - want) * 0.2, 0.0, 1.0)

## One step of this car alone.  Returns true if the pit system changed a control while the
## car was not yet its business.
func _step() -> bool:
	var before := [car.throttle, car.brake, car.steer_input]
	var held: bool = race.pit.update(car, race.cars, DT, true)
	var touched := car.pit_state == PitSystem.State.NONE and before != [car.throttle, car.brake, car.steer_input]
	if not held:
		car.step(DT)
	return touched

func _start(s: float, lateral: float, speed: float, request: bool) -> void:
	car.pit_state = PitSystem.State.NONE
	car.pit_cancel = false
	car.pit_request = request
	car.pit_timer = 0.0
	car.merging = false
	car.damage.repair()
	car.idx = t.index_at(s)
	car.place(t.point_at(s, lateral), t.yaw_at(s))
	car.s = fposmod(s, t.length)
	car.lateral = lateral
	car.vx = speed

func _wide_exits(name: String) -> void:
	var half := t.half_width
	var p := t.pit_side
	# Metres beyond the road edge: away from the pits to far into the run-off, towards
	# them over the kerb and the grass as far as the barrier.
	var offsets: Array[float] = []
	for beyond in [-2.0, 0.0, 1.0, 3.0, 6.0]:
		offsets.append(-p * (half + beyond))
	for beyond in [-2.5, -0.5, 0.8, 1.6, 2.4]:
		offsets.append(p * (half + beyond))
	var exit_s: float = float(_last_corner()["end_s"])
	var taken := 0
	var touched := 0
	var case := 0
	for speed in [14.0, 30.0, 45.0, 60.0, 80.0]:
		for lateral in offsets:
			case += 1
			_start(exit_s - 15.0, lateral, speed, case % 2 == 0)
			var time := 0.0
			var bad := false
			while time < 12.0 and _u() < TrackGenerator.PIT_TAPER + 60.0:
				_drive(lateral, speed)
				if _step():
					touched += 1
				bad = bad or car.pit_state != PitSystem.State.NONE
				time += DT
			if bad:
				taken += 1
				print("    %s: taken at %.0f km/h, %.1f m beyond the edge, u=%.0f offset now %.1f" % [name, speed * 3.6, lateral * p - half, _u(), car.lateral * p - half])
	_check(case == 50, "%s: %d wide exits instead of 50" % [name, case])
	_check(taken == 0, "%s: %d of 50 wide exits taken into the pits" % [name, taken])
	_check(touched == 0, "%s: a control was touched %d times outside the pit road" % [name, touched])

func _deliberate(name: String) -> void:
	var half := t.half_width
	var p := t.pit_side
	var lane := p * (half + TrackGenerator.PIT_DRIVE_OFFSET)
	var missed := 0
	var unserved := 0
	var touched := 0
	var worst_wall := 0.0
	var worst_speed := 0.0
	for k in 20:
		var speed: float = [17.0, 30.0, 45.0, 60.0, 83.0][k % 5]
		var request := k % 4 < 2
		# The fastest ones leave their braking until they are on the pit road.
		var brake_from := -10.0 if speed > 80.0 else -40.0
		# No faster than the corner it is coming out of allows.
		var arrive := minf(speed, t.line_speed[t.index_at(t.pit_start - 90.0)] * 0.9)
		_start(t.pit_start - 90.0, p * (half - 2.0) if k % 2 == 0 else p * 1.0, arrive, request)
		car.tyres.wear = 0.3
		var time := 0.0
		var states: Array[int] = [0]
		while time < 45.0:
			var u := _u()
			var lateral := lerpf(p * (half - 1.5), lane, smoothstep(-70.0, TrackGenerator.PIT_TAPER * 0.6, u))
			var want := speed
			want = minf(speed, t.line_speed[t.index_at(car.s + 10.0 + car.speed() * 0.6)] * 0.85)
			if u > brake_from:
				want = minf(want, sqrt(30.0 * 30.0 + 2.0 * 15.0 * maxf(TrackGenerator.PIT_TAPER - u, 0.0)))
			_drive(lateral, want)
			if _step():
				touched += 1
			if car.pit_state != states[-1]:
				states.append(car.pit_state)
				if car.pit_state == PitSystem.State.ENTRY and _u() > TrackGenerator.PIT_TAPER + 8.0:
					missed += 1
			if car.pit_state != PitSystem.State.NONE:
				worst_wall = maxf(worst_wall, car.wall_hit)
				if _u() > TrackGenerator.PIT_LIMIT and _u() < TrackGenerator.PIT_LENGTH - TrackGenerator.PIT_EXIT_TAPER:
					worst_speed = maxf(worst_speed, car.speed())
			elif states.size() > 1 or _u() > TrackGenerator.PIT_TAPER + 30.0:
				break
			time += DT
		if states.size() < 2 or states[1] != PitSystem.State.ENTRY:
			missed += 1
			if missed < 3:
				print("    %s try %d: u=%.0f lateral=%.1f (lane %.1f) speed=%.0f states=%s" % [name, k, _u(), car.lateral, lane, car.speed() * 3.6, states])
		elif states != [0, 1, 2, 3, 0]:
			unserved += 1
			if unserved < 3:
				print("    %s try %d: states %s u=%.0f speed=%.0f" % [name, k, states, _u(), car.speed() * 3.6])
	_check(missed == 0, "%s: %d of 20 deliberate entries not taken at the barrier" % [name, missed])
	_check(unserved == 0, "%s: %d of 20 entries did not complete the stop" % [name, unserved])
	_check(touched == 0, "%s: a control was touched %d times before the barrier" % [name, touched])
	_check(worst_wall < DamageModel.WALL_THRESHOLD, "%s: hit a barrier in the pits at %.1f m/s" % [name, worst_wall])
	_check(worst_speed < 23.5, "%s: %.0f km/h in the pit lane" % [name, worst_speed * 3.6])
