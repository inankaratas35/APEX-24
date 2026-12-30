class_name RaceDirector
extends RefCounted
## Start lights, ordered checkpoints (anti-cut), lap and sector timing, classification.

signal lights_changed(count: int)
signal race_started
signal lap_completed(car_index: int, lap_time: float)
signal car_finished(car_index: int)
signal car_retired(car_index: int)

const FINISH_GRACE := 45.0       # seconds the race stays open after the winner, at least
const FINISH_GRACE_LAPS := 1.5   # and in laps at the winner's pace: all get to finish theirs

var track: TrackGenerator
var cars: Array = []
var total_laps := 3
var state := "grid"        # grid, lights, racing, finished
var race_time := 0.0
var lights := 0
var info: Array = []
var winner_time := -1.0
var fastest_lap := INF
var fastest_driver := -1
var _clock := 0.0
var _hold := 1.2

func setup(generator: TrackGenerator, car_list: Array, laps: int, rng_seed: int) -> void:
	track = generator
	cars = car_list
	total_laps = maxi(laps, 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	_hold = rng.randf_range(0.6, 2.0)
	info.clear()
	for car in cars:
		info.append({"completed": -1, "next_cp": 0, "prev_s": car.s, "lap_start": 0.0, "best": INF, "last": 0.0,
			"sector": 0, "sector_start": 0.0, "sectors": [0.0, 0.0, 0.0], "finished": false, "time": 0.0, "order": 999, "dnf": false,
			"raw_time": 0.0, "invalid": false})

func start_lights() -> void:
	state = "lights"
	_clock = 0.0

func start_racing() -> void:
	state = "racing"
	race_time = 0.0
	lights = 0
	lights_changed.emit(0)
	race_started.emit()

func update(dt: float, authority: bool) -> void:
	if state == "lights" and authority:
		_clock += dt
		var n := clampi(int(_clock - 0.5), 0, 5)
		if n != lights:
			lights = n
			lights_changed.emit(n)
		if _clock > 5.5 + _hold:
			start_racing()
		return
	if state != "racing" and state != "finished":
		return
	race_time += dt
	for i in cars.size():
		_track_car(i, authority)

func _track_car(i: int, authority: bool) -> void:
	var d: Dictionary = info[i]
	var s: float = cars[i].s
	var length := track.length
	var delta := fposmod(s - float(d["prev_s"]) + length * 0.5, length) - length * 0.5
	var prev: float = d["prev_s"]
	d["prev_s"] = s
	if delta <= 0.0 or delta > 60.0 or d["finished"] or d["dnf"]:
		return
	var checkpoints := track.checkpoints
	var cp_s: float = length * int(d["next_cp"]) / checkpoints
	var ahead := fposmod(cp_s - prev, length)
	if ahead > delta:
		return
	var cp: int = d["next_cp"]
	d["next_cp"] = (cp + 1) % checkpoints
	# Three sectors, each ending on a checkpoint.
	@warning_ignore("integer_division")
	var third := checkpoints / 3
	if cp % third == 0 and int(d["completed"]) >= 0:
		@warning_ignore("integer_division")
		var k := cp / third - 1 if cp > 0 else 2
		d["sectors"][k] = race_time - float(d["sector_start"])
		d["sector_start"] = race_time
	if cp != 0:
		return
	d["completed"] = int(d["completed"]) + 1
	if int(d["completed"]) == 0:
		return
	var lap_time: float = race_time - float(d["lap_start"])
	d["lap_start"] = race_time
	d["last"] = lap_time
	# A lap with a track-limits mark against it counts, but not as a best one.
	if not d["invalid"]:
		d["best"] = minf(float(d["best"]), lap_time)
		if lap_time < fastest_lap:
			fastest_lap = lap_time
			fastest_driver = cars[i].driver_index
	d["invalid"] = false
	lap_completed.emit(i, lap_time)
	# Clients only time laps.  Their lap count comes from the host and can be one ahead of the
	# interpolated car, so finishing is the host's call (sent as a "finish" event).
	if authority and (int(d["completed"]) >= total_laps or winner_time >= 0.0):
		_finish(i)

func _finish(i: int) -> void:
	var d: Dictionary = info[i]
	d["finished"] = true
	d["time"] = race_time
	d["raw_time"] = race_time
	var order := 0
	for other in info:
		if other["finished"]:
			order += 1
	d["order"] = order
	if winner_time < 0.0:
		winner_time = race_time
		state = "finished"
	car_finished.emit(i)

## Out of the race for good.
func retire(i: int) -> void:
	if info[i]["dnf"] or info[i]["finished"]:
		return
	info[i]["dnf"] = true
	car_retired.emit(i)

## True once every car has either finished or retired.
func all_done() -> bool:
	return info.all(func(d: Dictionary) -> bool: return d["finished"] or d["dnf"])

func progress(i: int) -> float:
	var d: Dictionary = info[i]
	var s: float = cars[i].s
	var p: float = int(d["completed"]) * track.length + s
	if int(d["next_cp"]) == 1 and s > track.length * 0.5:
		p -= track.length
	elif int(d["next_cp"]) == 0 and s < track.length * 0.5:
		p += track.length
	return p

## Car indices from first to last.
func order() -> Array:
	var keys: Array = []
	for i in cars.size():
		var d: Dictionary = info[i]
		var score: float
		if d["finished"]:
			score = 1.0e9 + int(d["completed"]) * 1.0e6 - float(d["time"])
		elif d["dnf"]:
			score = -1.0e9 + progress(i)
		else:
			score = progress(i)
		keys.append([score, i])
	keys.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return keys.map(func(k: Array) -> int: return k[1])

func current_lap(i: int) -> int:
	return clampi(int(info[i]["completed"]) + 1, 1, total_laps)

func should_close() -> bool:
	if all_done():
		return true
	if winner_time < 0.0:
		return false
	var lap := winner_time / maxi(total_laps, 1)
	return race_time - winner_time > maxf(FINISH_GRACE, lap * FINISH_GRACE_LAPS)

func results() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in order():
		var d: Dictionary = info[i]
		out.append({"driver": cars[i].driver_index, "finished": d["finished"], "time": d["time"],
			"best": d["best"] if d["best"] < INF else 0.0, "laps": maxi(int(d["completed"]), 0), "dnf": d["dnf"]})
	return out

static func format_time(t: float) -> String:
	if t <= 0.0 or t == INF:
		return "--:--.---"
	var ms := int(round(t * 1000.0))
	return "%d:%02d.%03d" % [ms / 60000, (ms / 1000) % 60, ms % 1000]
