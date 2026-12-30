extends Node
## Full pit cycle on every circuit: lane geometry, a damaged AI car that boxes itself, and
## a driver holding full throttle who relies on the limiter and lane assist.
##   godot --headless --path . res://tools/pit_test.tscn [-- 0,1,2 [report]]

const DT := 1.0 / 60.0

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
	if not args.is_empty() and args[0] != "all":
		tracks = Array(args[0].split(",")).map(func(v: String) -> int: return int(v))
	for index in tracks:
		for human in [false, true]:
			_cycle(index, human)
	print("PIT TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)

func _cycle(index: int, human: bool) -> void:
	var name: String = TracksData.TRACKS[index]["id"]
	GameState.config = {"track": index, "laps": 5, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": false, "damage": 2}
	GameState.grid = GameState.build_grid({1: 0}, false, 1)
	var race: Node = load("res://scenes/race.tscn").instantiate()
	race.end_enabled = false
	race.autopilot = not human
	add_child(race)
	race.set_physics_process(false)
	for i in 600:
		race.sim_step(DT)
	var car: FormulaCarController = race.local_car()
	var t: TrackGenerator = race.track
	var label := "%s %s" % [name, "driver" if human else "ai"]

	# Put the car 160 m before the pit entry at racing speed, damaged and on old tyres.
	var s := fposmod(t.pit_start - 220.0, t.length)
	car.idx = t.index_at(s)
	car.place(t.point_at(s, t.pit_side * 2.0), t.yaw_at(s))
	car.vx = minf(60.0, t.line_speed[car.idx] * 0.85)
	car.damage.zones[DamageModel.Zone.FRONT_WING_L] = 0.15
	car.apply_condition()
	car.tyres.wear = 0.8
	if human:
		car.pit_request = true
		car.next_compound = TireSet.Compound.HARD

	var states: Array[int] = [0]
	var served := 0.0
	var top_in_lane := 0.0
	var wall_hits := 0.0      # only where the pit system is responsible for the car
	var stop_error := 99.0
	var elapsed := 0.0
	while elapsed < 60.0:
		if human:
			_drive(race, car, t)
		race.sim_step(DT)
		elapsed += DT
		if not human and car.pit_state == 0 and int(elapsed * 60.0) % 15 == 0:
			print("    T u=%.0f lat=%.1f v=%.0f in=%.2f steer=%.3f yr=%.2f vy=%.1f" % [fposmod(t.pit_u(car.s) + 300.0, t.length) - 300.0, car.lateral, car.speed(), car.steer_input, car.steer, car.yaw_rate, car.vy])
		if car.pit_state != states[-1]:
			states.append(car.pit_state)
			if car.pit_state == PitSystem.State.SERVICE:
				stop_error = absf(t.pit_u(car.s) - race.pit.box_u(car, race.cars))
		if car.pit_state == PitSystem.State.SERVICE:
			served += DT
		var u := t.pit_u(car.s)
		if car.pit_state != PitSystem.State.NONE and u > TrackGenerator.PIT_LIMIT + 2.0 and u < TrackGenerator.PIT_LENGTH - TrackGenerator.PIT_EXIT_TAPER - 2.0:
			top_in_lane = maxf(top_in_lane, car.speed())
		var mine := car.pit_state != PitSystem.State.NONE or fposmod(t.pit_start - car.s, t.length) < 60.0
		if mine and car.wall_hit > 2.0 and wall_hits <= 2.0 and OS.get_cmdline_user_args().size() > 1:
			print("    hit: state=%d u=%.0f lat=%.1f speed=%.0f limit=%.0f into=%.1f half=%.1f curv=%.4f" % [car.pit_state, fposmod(t.pit_u(car.s) + 300.0, t.length) - 300.0, car.lateral, car.speed() * 3.6, car.speed_limit * 3.6, car.wall_hit, t.half_width, t.curvature[car.idx]])
		if mine:
			wall_hits = maxf(wall_hits, car.wall_hit)
		if states.size() > 2 and car.pit_state == PitSystem.State.NONE:
			break
	for action in ["throttle", "brake", "steer_left", "steer_right"]:
		Input.action_release(action)
	if OS.get_cmdline_user_args().size() > 1:
		print("  %s side=%d states=%s served=%.1f lane_top=%.0f km/h box_error=%.1f m wall=%.1f t=%.1f" % [label, int(t.pit_side), states, served, top_in_lane * 3.6, stop_error, wall_hits, elapsed])
	_check(states == [0, 1, 2, 3, 0], "%s: states %s (lat %.1f u %.0f speed %.1f)" % [label, states, car.lateral, t.pit_u(car.s), car.speed()])
	_check(absf(served - 5.7) < 0.3, "%s: service took %.1f s" % [label, served])
	_check(top_in_lane < 23.5, "%s: %.0f km/h in the lane" % [label, top_in_lane * 3.6])
	_check(stop_error < 2.0, "%s: stopped %.1f m from the box" % [label, stop_error])
	_check(wall_hits < DamageModel.WALL_THRESHOLD, "%s: hit a barrier at %.1f m/s" % [label, wall_hits])
	_check(car.damage.total_loss() == 0.0, "%s: damage not repaired" % label)
	_check(car.tyres.wear < 0.05, "%s: tyres not changed (wear %.2f)" % [label, car.tyres.wear])
	_check(not human or car.tyres.compound == TireSet.Compound.HARD, "%s: wrong compound" % label)
	race.free()

## The human stand-in: follows the road on the pit side up to the entry, then just holds
## the throttle and leaves the rest to the limiter and lane assist.
func _drive(race: Node, car: FormulaCarController, t: TrackGenerator) -> void:
	var throttle := 1.0
	var brake := 0.0
	var steer := 0.0
	if car.pit_state == PitSystem.State.NONE and (car.pit_request or car.pit_stops == 0):
		var u := fposmod(t.pit_u(car.s) + 300.0, t.length) - 300.0
		# Over to the pit half, then into the lane: nothing does this for the driver any more.
		var half := lerpf(t.line[t.index_at(car.s + 20.0)], t.pit_side * t.half_width * 0.6, clampf((u + 170.0) / 100.0, 0.0, 1.0))
		var lat := lerpf(half, t.pit_lateral(TrackGenerator.PIT_DRIVE_OFFSET), smoothstep(-70.0, TrackGenerator.PIT_TAPER * 0.6, u))
		var target := t.point_at(car.s + 8.0 + car.speed() * 0.3, lat)
		var to := target - car.position
		# Steers for where the car is going: it slides a little, and a driver allows for it.
		var angle := atan2(to.dot(car.side()), to.dot(car.forward())) - atan2(car.vy, maxf(absf(car.vx), 8.0))
		var delta := atan(2.0 * FormulaCarController.WHEELBASE * sin(angle) / maxf(Vector2(to.x, to.z).length(), 3.0))
		steer = clampf(delta / FormulaCarController.max_steer_at(car.vx, car.wetness), -1.0, 1.0)
		var want := t.line_speed[t.index_at(car.s + 5.0 + car.speed() * 0.5)] * 0.72
		# And brakes for the mouth.
		if u > -150.0:
			want = minf(want, sqrt(30.0 * 30.0 + 2.0 * 15.0 * maxf(TrackGenerator.PIT_TAPER - u, 0.0)))
		throttle = 1.0 if car.speed() < want else 0.0
		brake = clampf((car.speed() - want) * 0.2, 0.0, 1.0)
		# Nearly on full lock with a broken wing: off the throttle until the nose comes round.
		if absf(steer) > 0.7:
			throttle = 0.0
	_hold("throttle", throttle)
	_hold("brake", brake)
	_hold("steer_right", maxf(steer, 0.0))
	_hold("steer_left", maxf(-steer, 0.0))

func _hold(action: String, strength: float) -> void:
	if strength > 0.02:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)
