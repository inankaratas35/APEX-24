extends Node
## A whole Grand Prix distance with 24 cars, run as fast as the machine will go: everyone
## gets to the flag, tyres take a stop or two, and nothing piles up as the laps go by.
##   godot --headless --path . res://tools/full_race_test.tscn -- [track] [laps] [difficulty]

const DT := 1.0 / 60.0

var failures := 0

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	if not ok:
		failures += 1

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var track := int(args[0]) if args.size() > 0 else 4
	var level := int(args[2]) if args.size() > 2 else 1
	GameState.config = {"track": track, "laps": 3, "lap_mode": "full", "weather": "sunny", "equal": false, "difficulty": level,
		"ai_fill": true, "damage": 2, "ghost_rule": 0}
	if args.size() > 1 and int(args[1]) > 0:
		GameState.config["lap_mode"] = "custom"
		GameState.config["laps"] = int(args[1])
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, true, 7)
	var race: Node = load("res://scenes/race.tscn").instantiate()
	race.autopilot = true
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	var director: RaceDirector = race.director
	var total := director.total_laps
	print("%s: %d laps, %d cars" % [TracksData.TRACKS[track]["id"], total, race.cars.size()])

	var ticks := 0
	var mark := Time.get_ticks_usec()
	var early_cost := 0.0
	var early_objects := 0
	var early_memory := 0
	var late_cost := 0.0
	var reported := 0
	var most_pieces := 0
	var limit := int(total * float(TracksData.TRACKS[track]["lap_time"]) * 2.0 / DT)
	while director.state != "finished" or not _all_in(director):
		race.sim_step(DT)
		ticks += 1
		if ticks % 3600 == 0:
			# One minute of racing: how long it took, and what exists now.
			var cost := (Time.get_ticks_usec() - mark) / 3600.0
			mark = Time.get_ticks_usec()
			await get_tree().process_frame
			mark = Time.get_ticks_usec()
			var lap := _leader_laps(director)
			if early_cost == 0.0 and lap >= 3:
				early_cost = cost
				early_objects = int(Performance.get_monitor(Performance.OBJECT_COUNT))
				early_memory = int(Performance.get_monitor(Performance.MEMORY_STATIC))
			late_cost = cost
			if lap >= reported + 5:
				reported = lap
				print("  lap %d: %.2f ms a tick, %d objects, %.0f MB, %d retired" % [lap, cost / 1000.0,
					int(Performance.get_monitor(Performance.OBJECT_COUNT)), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, _retired(director)])
		if ticks > limit:
			break

	var winner := INF
	var stops := 0
	var finishers := 0
	var fewest := 999
	var most := 0
	for i in race.cars.size():
		var d: Dictionary = director.info[i]
		if d["finished"]:
			finishers += 1
			winner = minf(winner, float(d["time"]))
			var n: int = race.cars[i].pit_stops
			stops += n
			fewest = mini(fewest, n)
			most = maxi(most, n)
	_check(director.state == "finished" and _all_in(director), "the race ran to the end (leader %d of %d laps)" % [_leader_laps(director), total])
	_check(finishers >= 20, "%d of %d took the flag, %d retired" % [finishers, race.cars.size(), _retired(director)])
	_check(winner < INF, "winner's time %d min %.0f s" % [int(winner / 60.0), fmod(winner, 60.0)])
	if finishers > 0 and total >= 30:
		var mean := float(stops) / finishers
		_check(mean >= 0.9 and mean <= 2.6, "%.1f stops a car (between %d and %d)" % [mean, fewest, most])
	var objects := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var memory := int(Performance.get_monitor(Performance.MEMORY_STATIC))
	_check(objects < early_objects * 1.15 + 500, "objects %d at lap 3, %d at the end" % [early_objects, objects])
	_check(memory < early_memory * 1.15, "memory %.0f MB at lap 3, %.0f MB at the end" % [early_memory / 1048576.0, memory / 1048576.0])
	_check(late_cost < early_cost * 1.5 + 500.0, "a tick costs %.2f ms early, %.2f ms late" % [early_cost / 1000.0, late_cost / 1000.0])
	print("full_race_test: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)

func _leader_laps(director: RaceDirector) -> int:
	var lap := 0
	for d: Dictionary in director.info:
		lap = maxi(lap, int(d["completed"]))
	return lap

func _retired(director: RaceDirector) -> int:
	return director.info.filter(func(d: Dictionary) -> bool: return d["dnf"]).size()

func _all_in(director: RaceDirector) -> bool:
	return director.info.all(func(d: Dictionary) -> bool: return d["finished"] or d["dnf"])
