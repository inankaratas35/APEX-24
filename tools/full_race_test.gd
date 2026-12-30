extends Node
## A whole Grand Prix distance with 24 cars, run as fast as the machine will go: everyone
## gets to the flag, tyres take a stop or two, and nothing piles up as the laps go by.
##   godot --headless --path . res://tools/full_race_test.tscn -- [track] [laps] [difficulty]
## The physics engine gets exactly one step of 1/60 s for every tick of the race, so torn-off
## parts fly as they do in a game, however fast the machine is.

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
	var skipped := 0                 # physics steps the race did not see: should stay at none
	var early_cost := 0.0
	var early_objects := 0
	var early_memory := 0
	var late_cost := 0.0
	var reported := 0
	var most_pieces := 0
	var was: Array[int] = []
	was.resize(race.cars.size())
	was.fill(PitSystem.State.NONE)
	var reasons := {}               # why each car came in, so a wrong stop count explains itself
	var repairs := {}               # which parts were broken at those stops
	var history: Array = []         # per car, one line a stop
	var shed_hits := {}             # car -> loose parts run into since its last stop
	for i in race.cars.size():
		history.append([])
	race.track_debris.struck.connect(func(car: FormulaCarController, _slot: int, _closing: float) -> void:
		shed_hits[car.driver_index] = int(shed_hits.get(car.driver_index, 0)) + 1)
	# Many short steps of the clock a second, each worth 1/60 s, and never two to a frame.
	Engine.physics_ticks_per_second = 6000
	Engine.time_scale = 100.0
	Engine.max_physics_steps_per_frame = 1
	var limit := int(total * float(TracksData.TRACKS[track]["lap_time"]) * 2.0 / DT)
	while director.state != "finished" or not _all_in(director):
		race.sim_step(DT)
		ticks += 1
		for i in race.cars.size():
			var c: FormulaCarController = race.cars[i]
			if c.pit_state == PitSystem.State.ENTRY and was[i] != PitSystem.State.ENTRY:
				var why := "worn" if c.tyres.wear > TireSet.CRITICAL_WEAR else "healthy tyres"
				if c.damage.needs_repair():
					why += " + damage"
					for zone in DamageModel.Zone.values():
						if c.damage.zones[zone] < 0.55:
							var part: String = DamageModel.Zone.keys()[zone]
							repairs[part] = int(repairs.get(part, 0)) + 1
				reasons[why] = int(reasons.get(why, 0)) + 1
				var broken: Array = []
				for zone in DamageModel.Zone.values():
					if c.damage.zones[zone] < 0.55:
						broken.append(DamageModel.Zone.keys()[zone])
				history[i].append("L%d %s %s wear %.2f, %d parts hit" % [director.info[i]["completed"], why, broken, c.tyres.wear, shed_hits.get(c.driver_index, 0)])
				shed_hits[c.driver_index] = 0
			was[i] = c.pit_state
		var frame := Engine.get_physics_frames()
		await get_tree().physics_frame
		skipped += Engine.get_physics_frames() - frame - 1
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
	var said := {}
	for entry: Array in race.control.log:
		said[entry[0]] = int(said.get(entry[0], 0)) + 1
	_check(skipped == 0 and is_equal_approx(get_physics_process_delta_time(), DT),
		"physics kept step with the race (%d extra steps, %.4f s a step)" % [skipped, get_physics_process_delta_time()])
	print("  pit entries: %s" % [reasons])
	for i in race.cars.size():
		if history[i].size() >= 4:
			print("  car %d came in %d times: %s" % [i, history[i].size(), history[i]])
	print("  broken at entry: %s" % [repairs])
	print("  race control: %s" % [said])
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
