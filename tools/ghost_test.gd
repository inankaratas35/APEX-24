extends Node
## Anti-pileup ghosting: triggers, pass-through, and the rule that a car never turns solid
## while it overlaps another one.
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
func _new_race(start_ghost: bool) -> void:
	if race != null:
		race.free()
	GameState.config = {"track": 0, "laps": 3, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": true, "damage": 2, "start_ghost": start_ghost}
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

func _run() -> void:
	_new_race(false)
	_tick(0.5)
	_check(_ghosts() == 0, "cars racing apart stay solid")
	_put(0, 100.0, -1.5, 70.0)
	_put(1, 100.0, 1.5, 70.0)
	_put(2, 108.0, 0.0, 70.0)
	_tick(0.5)
	_check(_ghosts() == 0, "three cars side by side at speed stay solid")

	_put(0, 500.0, 0.0, 3.0, 2.4)
	_put(1, 505.0, 2.0, 6.0)
	_put(2, 494.0, -2.0, 8.0)
	_put(3, 420.0, 0.0, 75.0)
	_tick(0.1)
	_check(race.ghosts.zones.size() >= 1, "a three-car incident opens a ghost zone")
	_check(cars[0].ghost and cars[1].ghost and cars[2].ghost, "cars in the zone are ghosted")
	_check(cars[3].ghost, "a car arriving at speed is ghosted before it gets there")
	_check(not cars[10].ghost, "cars far away are not")

	# A violent stop in company counts too, ordinary braking does not.
	_new_race(false)
	for i in 3:
		_put(i, 600.0 + i * 6.0, 0.0, 80.0)
	_tick(0.1)
	for step in 30:
		for i in 3:
			cars[i].vx -= 50.0 * DT
		race.ghosts.update(cars, DT, true, 30.0)
	_check(race.ghosts.zones.is_empty(), "hard braking in a pack is not an incident")
	cars[1].vx = 30.0
	_tick(0.05)
	_check(not race.ghosts.zones.is_empty(), "a car stopping dead in a pack is")

	_new_race(false)
	_put(0, 500.0, 0.0, 3.0, 2.4)
	_put(1, 505.0, 2.0, 6.0)
	_put(2, 494.0, -2.0, 8.0)
	_put(3, 420.0, 0.0, 75.0)
	_tick(0.1)

	# The arriving car drives straight through without being touched.
	cars[3].vy = 0.0
	_put(3, 498.0, 0.0, 75.0)
	race._collide(range(cars.size()), true)
	_check(cars[3].vx == 75.0 and cars[0].vx == 3.0, "ghosts pass through each other")

	# Overlap rule: reasons gone, boxes still intersecting.
	_new_race(false)
	_put(0, 800.0, 0.0, 40.0)
	_put(1, 801.5, 0.6, 40.0)
	cars[0].ghost_timer = 0.5
	cars[1].ghost_timer = 0.5
	_tick(8.0)
	_check(cars[0].ghost and cars[1].ghost, "overlapping cars stay ghosted after the reason ends")
	_put(1, 806.5, 0.0, 40.0)      # 0.9 m of daylight
	_tick(2.0)
	_check(cars[0].ghost, "0.9 m apart is still not enough")
	_put(1, 807.6, 0.0, 40.0)      # 2.0 m
	_tick(2.0)
	_check(not cars[0].ghost and not cars[1].ghost, "they turn solid once clearly apart")

	for case in [["stopped on track", 0.0, 0.0, 0.0], ["wrong way", 20.0, PI, 0.0], ["rejoining slowly", 15.0, 0.0, 9.5]]:
		_new_race(false)
		_put(5, 900.0, case[3], case[1], case[2])
		_tick(0.2)
		if case[0] == "rejoining slowly":
			_put(5, 903.0, 2.0, case[1])
			_tick(0.2)
		_check(cars[5].ghost and _ghosts() == 1, "a lone car %s is ghosted" % case[0])
	_new_race(false)
	_put(5, 900.0, 0.0, 30.0)
	cars[5].yaw_rate = 3.0
	_tick(0.1)
	_check(cars[5].ghost, "a spinning car is ghosted")
	cars[5].yaw_rate = 0.0
	cars[5].vx = 60.0
	_tick(3.0)
	_check(not cars[5].ghost, "and recovers once it is driving again")

	_new_race(false)
	cars[7].pit_state = PitSystem.State.EXIT
	_put(7, t.pit_s(225.0), t.pit_lateral(0.0), 22.0)
	race.pit.update(cars[7], cars, DT, true)
	_put(7, t.pit_s(260.0), 0.0, 22.0)
	race.pit.update(cars[7], cars, DT, true)
	_tick(0.1)
	_check(cars[7].ghost, "a car leaving the pits is briefly ghosted")

	_new_race(true)
	_tick(0.1, 1.0)
	_check(_ghosts() == cars.size(), "start ghost mode covers the field for the first five seconds")
	_tick(2.0, 12.0)
	_check(_ghosts() == 0, "and ends afterwards")
	_new_race(false)
	_tick(0.1, 1.0)
	_check(_ghosts() == 0, "with the option off the start is solid")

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
