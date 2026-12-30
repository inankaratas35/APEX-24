extends Node
## Clean AI laps on every circuit against its target time: Hard within 3 %, Medium about 3 %
## slower than the target, Easy about 7 % slower.  Also the car's own figures.
##   godot --headless --path . res://tools/laptime_test.tscn -- [tracks e.g. 0,5] [difficulties e.g. 2,1,0] [report]

const DT := 1.0 / 60.0
const SLOWER := [1.07, 1.03, 1.0]          # Easy, Medium, Hard against the target
const ALLOWED := [0.025, 0.02, 0.03]
const NAMES := ["easy", "medium", "hard"]

var failures := 0
var report_only := false

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	if not ok and not report_only:
		failures += 1

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	report_only = args.has("report")
	if OS.get_environment("PLAN_CORNER") != "":
		TrackGenerator.plan_corner = float(OS.get_environment("PLAN_CORNER"))
		TrackGenerator.plan_brake = float(OS.get_environment("PLAN_BRAKE"))
	var tracks: Array = range(TracksData.TRACKS.size())
	var levels: Array = [2, 1, 0]
	if args.size() > 0 and args[0] != "report":
		tracks = Array(args[0].split(",")).map(func(x: String) -> int: return int(x))
	if args.size() > 1 and args[1] != "report":
		levels = Array(args[1].split(",")).map(func(x: String) -> int: return int(x))
	_figures()
	var table: PackedStringArray = []
	for track: int in tracks:
		var data: Dictionary = TracksData.TRACKS[track]
		var target: float = data["lap_time"]
		var row := "%-12s target %s" % [data["id"], _clock(target)]
		for level: int in levels:
			var result := _laps(track, level)
			var best: float = result["best"]
			var over: float = best / (target * float(SLOWER[level])) - 1.0
			row += " | %s %s %+.1f%% off %d wall %d" % [NAMES[level], _clock(best), over * 100.0, result["off"], result["walls"]]
			_check(absf(over) <= ALLOWED[level], "%s %s: %s against %s (%+.1f%%)" % [data["id"], NAMES[level], _clock(best), _clock(target * SLOWER[level]), over * 100.0])
			_check(result["walls"] == 0, "%s %s: clean laps, no barrier (%d hits, %d ticks off the road)" % [data["id"], NAMES[level], result["walls"], result["off"]])
		table.append(row)
		print(row)
	print("\n".join(table))
	print("laptime_test: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)

func _clock(seconds: float) -> String:
	return "%d:%05.2f" % [int(seconds / 60.0), fmod(seconds, 60.0)]

## 0-100 km/h and the top speed on a long flat straight.
func _figures() -> void:
	var t := TrackGenerator.new()
	add_child(t)
	t.build(5, false)          # Monza: the longest straights
	var car := FormulaCarController.new()
	add_child(car)
	car.setup(0, t, true, false)
	car.place(t.point_at(20.0), t.yaw_at(20.0))
	var time := 0.0
	var to_100 := 0.0
	var top := 0.0
	while time < 30.0:
		car.throttle = 1.0
		# Hold the middle of the straight.
		car.direct_steer = true
		var aim := t.point_at(car.s + 30.0) - car.position
		car.steer_input = clampf(atan2(aim.dot(car.side()), aim.dot(car.forward())) * 2.0, -1.0, 1.0)
		car.step(DT)
		time += DT
		if to_100 == 0.0 and car.speed_kmh() >= 100.0:
			to_100 = time
		top = maxf(top, car.speed_kmh())
		if car.s > 560.0 and car.s < t.length * 0.5:
			# Wrap back to the start of the straight, keeping the speed.
			var v := car.vx
			car.place(t.point_at(20.0), t.yaw_at(20.0))
			car.vx = v
			car.gear = 8 if v > 87.0 else car.gear
	_check(to_100 > 2.2 and to_100 < 3.0, "0-100 km/h in %.2f s" % to_100)
	_check(top > 328.0 and top < 355.0, "top speed %.0f km/h" % top)
	car.free()
	t.free()

## Best of three flying laps by the strongest driver, alone, dry, on softs.
func _laps(track: int, level: int) -> Dictionary:
	GameState.config = {"track": track, "laps": 9, "weather": "sunny", "equal": true, "difficulty": level, "ai_fill": false}
	var driver := 0
	for d in RosterData.DRIVERS.size():
		if float(RosterData.driver(d)["skill"]) > float(RosterData.driver(driver)["skill"]):
			driver = d
	GameState.local_driver = driver
	GameState.grid = GameState.build_grid({1: driver}, false, level)
	var race: Node = load("res://scenes/race.tscn").instantiate()
	race.autopilot = true
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	var car: FormulaCarController = race.cars[0]
	var off := 0
	var walls := 0
	var best := INF
	var guard := 0
	while int(race.director.info[0]["completed"]) < 4 and guard < 60 * 900:
		race.sim_step(DT)
		car.tyres.wear = 0.0
		guard += 1
		if int(race.director.info[0]["completed"]) >= 1:
			off += 1 if car.off_track else 0
			walls += 1 if car.wall_hit > 1.0 else 0
			var lap: float = race.director.info[0]["best"]
			best = minf(best, lap)
	race.free()
	return {"best": best, "off": off, "walls": walls}
