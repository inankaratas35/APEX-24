extends Node
## Ten full-field races driven by the computer: how often cars leave the ground, roll,
## spin, lose parts or retire.
##   godot --headless --path . res://tools/crash_stats.tscn [-- <races> <seconds>]

const DT := 1.0 / 60.0

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var races := int(args[0]) if args.size() > 0 else 10
	var seconds := float(args[1]) if args.size() > 1 else 120.0
	var total := {"air": 0, "roll": 0, "spin": 0, "damaged": 0, "parts": 0, "dnf": 0, "moving": 0}
	print("race  track  weather  airborne  rollovers  spins  damaged  parts_lost  dnf  moving")
	for k in races:
		seed(500 + k)
		var weather := "rain" if k % 5 == 4 else "sunny"
		GameState.config = {"track": k % 10, "laps": 5, "weather": weather, "equal": false, "difficulty": 2, "ai_fill": true, "damage": DamageModel.Mode.STANDARD}
		GameState.local_driver = 0
		GameState.grid = GameState.build_grid({1: 0}, true, 7 + k)
		var race: Node = load("res://scenes/race.tscn").instantiate()
		race.autopilot = true
		race.end_enabled = false
		add_child(race)
		race.set_physics_process(false)
		var row := {"air": 0, "roll": 0, "spin": 0, "damaged": 0, "parts": 0, "dnf": 0, "moving": 0}
		var parts := [0]
		for car: FormulaCarController in race.cars:
			car.damage.detached.connect(func(_zone: int) -> void: parts[0] += 1)
		var spun: Dictionary = {}
		var over: Dictionary = {}
		var steps := 0
		while steps < 60 * int(seconds + 30.0) and race.director.race_time < seconds:
			race.sim_step(DT)
			steps += 1
			if race.director.state != "racing":
				continue
			for i in race.cars.size():
				var car: FormulaCarController = race.cars[i]
				var off: float = absf(angle_difference(car.yaw, race.track.yaw_at(car.s)))
				var spinning: bool = car.pit_state == 0 and off > 1.75 and car.speed() > 6.0
				if spinning and not spun.get(i, false):
					row["spin"] += 1
				spun[i] = spinning or (spun.get(i, false) and off > 0.6)
				if car.overturned() and not over.get(i, false):
					row["roll"] += 1
				over[i] = car.overturned() or (over.get(i, false) and car.air)
		for i in race.cars.size():
			var car: FormulaCarController = race.cars[i]
			row["air"] += car.launches
			row["damaged"] += 1 if car.damage.needs_repair() else 0
			row["dnf"] += 1 if car.wrecked else 0
			row["moving"] += 1 if car.speed() > 15.0 else 0
		row["parts"] = parts[0]
		print("%4d  %5d  %7s  %8d  %9d  %5d  %7d  %10d  %3d  %6d" % [k + 1, k % 10, weather, row["air"], row["roll"], row["spin"], row["damaged"], row["parts"], row["dnf"], row["moving"]])
		for key in total:
			total[key] += row[key]
		race.free()
	print("AVERAGE per race: airborne %.1f, rollovers %.1f, spins %.1f, damaged cars %.1f, parts lost %.1f, dnf %.1f, moving %.1f" % [
		total["air"] / float(races), total["roll"] / float(races), total["spin"] / float(races), total["damaged"] / float(races),
		total["parts"] / float(races), total["dnf"] / float(races), total["moving"] / float(races)])
	get_tree().quit()
