extends Node
## Ghost mode: only a pile-up of three or more cars triggers it, pass-through works, and a
## car never turns solid while it overlaps another one.
##   godot --headless --path . res://tools/ghost_test.tscn

const DT := 1.0 / 60.0

var failures := 0
var race: Node
var t: TrackGenerator
var cars: Array

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

## A frozen race: the ghost system is driven by hand so cars only do what the test says.
func _new_race(ghost_mode: bool) -> void:
	if race != null:
		race.free()
	GameState.config = {"track": 0, "laps": 3, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": true, "damage": 2, "ghost_mode": ghost_mode}
	GameState.grid = GameState.build_grid({1: 0}, true, 1)
	race = load("res://scenes/race.tscn").instantiate()
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	t = race.track
	cars = race.cars
	race.ghosts.zones.clear()
	# Park everyone far apart, out of the way.
	for i in cars.size():
		_put(i, 1200.0 + i * 60.0, 0.0, 60.0)

func _put(i: int, s: float, lateral: float, speed: float, turned: float = 0.0) -> void:
	var car: FormulaCarController = cars[i]
	car.s = fposmod(s, t.length)
	car.idx = t.index_at(car.s)
	car.place(t.point_at(car.s, lateral), t.yaw_at(car.s) + turned)
	car.lateral = lateral
	car.vx = speed

func _tick(seconds: float, race_time: float = 30.0) -> void:
	for i in int(seconds / DT):
		race.ghosts.update(cars, DT, true, race_time)

func _ghosts() -> int:
	return cars.filter(func(c: FormulaCarController) -> bool: return c.ghost).size()

## Three cars stopped across the road at `s`, and a fourth arriving at speed.
func _pileup(s: float) -> void:
	_put(0, s, 0.0, 3.0, 2.4)
	_put(1, s + 5.0, 2.0, 6.0)
	_put(2, s - 6.0, -2.0, 8.0)
	_put(3, s - 80.0, 0.0, 75.0)

func _run() -> void:
	_new_race(true)
	_tick(0.5)
	_check(_ghosts() == 0, "cars racing apart stay solid")
	_put(0, 100.0, -1.5, 70.0)
	_put(1, 100.0, 1.5, 70.0)
	_put(2, 108.0, 0.0, 70.0)
	_tick(0.5)
	_check(_ghosts() == 0, "three cars side by side at speed stay solid")

	_pileup(500.0)
	_tick(0.1)
	_check(race.ghosts.zones.size() >= 1, "a three-car incident opens a ghost zone")
	_check(cars[0].ghost and cars[1].ghost and cars[2].ghost, "cars in the pile-up are ghosted")
	_check(cars[3].ghost, "a car arriving at speed is ghosted before it gets there")
	_check(not cars[10].ghost, "cars far away are not")

	# The arriving car drives straight through without being touched.
	cars[3].vy = 0.0
	_put(3, 498.0, 0.0, 75.0)
	race._collide(range(cars.size()), true)
	_check(cars[3].vx == 75.0 and cars[0].vx == 3.0, "ghosts pass through each other")

	# Fewer than three cars in trouble never ghosts anyone.
	_new_race(true)
	_put(0, 500.0, 0.0, 3.0, 2.4)
	_put(1, 505.0, 2.0, 6.0)
	_tick(0.3)
	_check(_ghosts() == 0 and race.ghosts.zones.is_empty(), "a two-car incident stays solid")
	for case in [["stopped on track", 0.0, 0.0], ["going the wrong way", 20.0, PI], ["spinning", 30.0, 1.2]]:
		_new_race(true)
		_put(5, 900.0, 0.0, case[1], case[2])
		cars[5].yaw_rate = 3.0 if case[0] == "spinning" else 0.0
		_tick(0.3)
		_check(_ghosts() == 0, "a lone car %s stays solid" % case[0])

	# Hard braking in company is not an incident; three cars stopping dead is.
	_new_race(true)
	for i in 3:
		_put(i, 600.0 + i * 6.0, 0.0, 80.0)
	_tick(0.1)
	for step in 30:
		for i in 3:
			cars[i].vx -= 50.0 * DT
		race.ghosts.update(cars, DT, true, 30.0)
	_check(race.ghosts.zones.is_empty(), "hard braking in a pack is not an incident")
	for i in 3:
		cars[i].vx = 20.0
	_tick(0.05)
	_check(not race.ghosts.zones.is_empty(), "three cars stopping dead together is")

	# Off at the start, and off altogether when the option says so.
	_new_race(true)
	_pileup(500.0)
	_tick(0.3, 1.0)
	_check(_ghosts() == 0, "nobody is ghosted at the start of a race")
	_new_race(false)
	_pileup(500.0)
	_tick(0.3)
	_check(_ghosts() == 0, "with ghost mode off a pile-up stays solid")

	# Overlap rule: reasons gone, boxes still intersecting.
	_new_race(true)
	_put(0, 800.0, 0.0, 40.0)
	_put(1, 801.5, 0.6, 40.0)
	cars[0].ghost = true
	cars[1].ghost = true
	_tick(8.0)
	_check(cars[0].ghost and cars[1].ghost, "overlapping cars stay ghosted after the reason ends")
	_put(1, 806.5, 0.0, 40.0)      # 0.9 m of daylight
	_tick(2.0)
	_check(cars[0].ghost, "0.9 m apart is still not enough")
	_put(1, 807.6, 0.0, 40.0)      # 2.0 m
	_tick(2.0)
	_check(not cars[0].ghost and not cars[1].ghost, "they turn solid once clearly apart")

	# A car leaving the pits touches nobody until it is clear, whatever the ghost option says.
	_new_race(false)
	cars[7].pit_state = PitSystem.State.EXIT
	_put(7, t.pit_s(225.0), t.pit_lateral(0.0), 22.0)
	race.pit.update(cars[7], cars, DT, true)
	_put(7, t.pit_s(260.0), 0.0, 22.0)
	race.pit.update(cars[7], cars, DT, true)
	_put(8, t.pit_s(261.0), 0.5, 60.0)
	_tick(3.0)
	race._collide(range(cars.size()), true)
	_check(cars[7].merging and not cars[7].ghost and cars[8].vx == 60.0, "a car leaving the pits passes through while overlapping")
	_put(8, t.pit_s(290.0), 0.0, 60.0)
	_tick(0.1)
	_check(not cars[7].merging, "and is solid again once clear")

	# A full race from the grid: nobody is left ghosted forever.
	_new_race(true)
	race.free()
	GameState.config["laps"] = 2
	race = load("res://scenes/race.tscn").instantiate()
	race.autopilot = true
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	var ghost_time := 0.0
	var samples := 0
	var worst := 0.0
	var zone_count := 0
	var last_zones := 0
	var streak := PackedFloat32Array()
	streak.resize(race.cars.size())
	for step in 9000:
		race.sim_step(DT)
		if race.director.race_time > 10.0:
			zone_count += maxi(race.ghosts.zones.size() - last_zones, 0)
			last_zones = race.ghosts.zones.size()
			for i in race.cars.size():
				var car: FormulaCarController = race.cars[i]
				samples += 1
				streak[i] = streak[i] + DT if car.ghost else 0.0
				worst = maxf(worst, streak[i])
				ghost_time += 1.0 if car.ghost else 0.0
	print("  zones opened: ", zone_count)
	print("  race: ghosted %.1f%% of car-time, longest spell %.1f s" % [100.0 * ghost_time / maxf(samples, 1), worst])
	_check(ghost_time / maxf(samples, 1) < 0.12, "ghosting is the exception in normal racing")
	_check(worst < 25.0, "no car is stuck as a ghost")
	race.free()
	print("GHOST TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)
