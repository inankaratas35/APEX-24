extends Node
## Headless gameplay test.
##   godot --headless --path . res://tools/smoke_test.tscn -- [track|all] [laps] [weather]
## Builds each circuit, checks its geometry and runs a 24-car AI race to the flag.

var failures: Array[String] = []

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _fail(message: String) -> void:
	failures.append(message)
	print("FAIL: ", message)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var which: String = args[0] if args.size() > 0 else "all"
	var laps := int(args[1]) if args.size() > 1 else 1
	var weather: String = args[2] if args.size() > 2 else "sunny"
	var tracks: Array = range(10) if which == "all" else [int(which)]
	for index in tracks:
		_test_track(index, laps, weather)
	print("SMOKE TEST: %d failure(s)" % failures.size())
	get_tree().quit(1 if failures.size() > 0 else 0)

func _geometry(t: TrackGenerator, label: String) -> void:
	var min_radius := INF
	for k in t.curvature:
		min_radius = minf(min_radius, 1.0 / maxf(absf(k), 0.0001))
	var overlaps := 0
	for i in range(0, t.count, 3):
		for j in t.samples_near(t.pos[i], t.half_width * 2.0):
			if t.arc_distance(i, j) > 80.0 and absf(t.pos[i].y - t.pos[j].y) < 5.0 \
					and Vector2(t.pos[i].x - t.pos[j].x, t.pos[i].z - t.pos[j].z).length() < t.half_width * 2.0:
				overlaps += 1
				break
	print("  %s length=%.0f m min_radius=%.1f m drs=%d overlaps=%d" % [label, t.length, min_radius, t.drs_zones.size(), overlaps])
	if min_radius < t.half_width + 3.0:
		_fail("%s: corner radius %.1f m is too tight" % [label, min_radius])
	if overlaps > 0:
		_fail("%s: road overlaps itself at %d samples" % [label, overlaps])
	if t.drs_zones.is_empty():
		_fail("%s: no DRS zone" % label)

func _test_track(index: int, laps: int, weather: String) -> void:
	var label: String = TracksData.TRACKS[index]["id"]
	GameState.config = {"track": index, "laps": laps, "weather": weather, "equal": false, "difficulty": 2, "ai_fill": true}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, true, 5)
	var race: Node = load("res://scenes/race.tscn").instantiate()
	race.autopilot = true
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	_geometry(race.track, label)
	var dt := 1.0 / 60.0
	var steps := 0
	var max_steps := int((laps * race.track.length / 30.0 + 90.0) * 60.0)
	var resets_off := 0
	var top := 0.0
	var started := Time.get_ticks_msec()
	while steps < max_steps and not race.director.should_close():
		race.sim_step(dt)
		steps += 1
		if steps % 30 == 0:
			for car in race.cars:
				top = maxf(top, car.speed_kmh())
				if car.off_track:
					resets_off += 1
				if not is_finite(car.position.x) or absf(car.position.y - race.track.pos[car.idx].y) > 3.0:
					_fail("%s: car %d left the surface at step %d (%s)" % [label, car.driver_index, steps, car.position])
					race.queue_free()
					return
	var broken := 0
	var wear := 0.0
	for car in race.cars:
		broken += 1 if car.damage.needs_repair() else 0
		wear += car.damage.total_loss()
	var stops := 0
	var in_pit := 0
	for car in race.cars:
		stops += car.pit_stops
		in_pit += 1 if car.pit_state != 0 else 0
	print("  damage: cars needing repair=%d, average zone loss=%.2f, pit stops=%d, still in pit=%d" % [broken, wear / race.cars.size(), stops, in_pit])
	var finished := 0
	var best := INF
	var slowest_completed := 999
	for d in race.director.info:
		if d["finished"]:
			finished += 1
		best = minf(best, d["best"])
		slowest_completed = mini(slowest_completed, d["completed"])
	print("  race: finished=%d/24 best_lap=%s top=%.0f km/h offtrack_samples=%d min_laps=%d sim=%.0fs wall=%.1fs" % [finished,
		RaceDirector.format_time(best), top, resets_off, slowest_completed, steps * dt, (Time.get_ticks_msec() - started) / 1000.0])
	if finished < 22:
		_fail("%s: only %d/24 cars finished" % [label, finished])
	race.free()
