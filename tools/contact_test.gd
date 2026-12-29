extends Node
## Balance after contact, launches, rollovers and their aftermath, and the new car details.
##   godot --headless --path . res://tools/contact_test.tscn

const DT := 1.0 / 60.0

var race: Node
var failures := 0

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

func _new_race(mode: int) -> void:
	GameState.config = {"track": 0, "laps": 3, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": true, "damage": mode}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, true, 1)
	race = load("res://scenes/race.tscn").instantiate()
	race.force_visuals = true
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	for i in 600:
		race.sim_step(DT)

func _put(car: FormulaCarController, s: float, lateral: float, speed: float) -> void:
	var t: TrackGenerator = race.track
	car.idx = t.index_at(s)
	car.place(t.point_at(s, lateral), t.yaw_at(s))
	car.s = s
	car.lateral = lateral
	car.vx = speed
	car.ghost = false

func _park(except: Array) -> void:
	var t: TrackGenerator = race.track
	for i in race.cars.size():
		if not except.has(race.cars[i]):
			_put(race.cars[i], fposmod(t.length * 0.5 + i * 12.0, t.length), 0.0, 0.0)
			race.ais[i] = null

## `b` slides into the rear quarter of `a` from the right.
func _tap(a: FormulaCarController, b: FormulaCarController, speed: float, sideways: float) -> void:
	_put(a, 80.0, -1.0, speed)
	_put(b, 77.2, 0.8, speed)
	b.vy = -sideways
	race._collide(range(race.cars.size()), true)

func _run() -> void:
	_new_race(DamageModel.Mode.STANDARD)
	var a: FormulaCarController = race.local_car()
	var b: FormulaCarController = race.cars[1]
	_park([a, b])

	_tap(a, b, 30.0, 4.0)
	_check(a.yaw_rate > 0.2 and a.unsettled() > 0.2, "a rear-quarter tap turns the car (%.2f rad/s) and unsettles it" % a.yaw_rate)
	_check(b.unsettled() > 0.2 and not a.air and not b.air, "both feel it, neither flies at this speed")
	var heading := a.yaw
	var kicked := 0.0
	for i in 30:
		a.throttle = 0.4
		a.steer_input = 0.0
		a.step(DT)
		kicked = maxf(kicked, absf(a.steer))
	_check(angle_difference(heading, a.yaw) < -0.03, "left alone the nose keeps swinging (%.2f rad)" % angle_difference(heading, a.yaw))
	_check(kicked > 0.01, "the steering kicks back (%.3f)" % kicked)
	for i in 120:
		a.throttle = 0.3
		a.step(DT)
	_check(a.unsettled() == 0.0 and absf(a.yaw_rate) < 0.3, "it can be caught again")

	_tap(a, b, 55.0, 7.0)
	_check(not b.air and not a.air, "a firm side-by-side bump at 200 km/h stays on the ground")
	for i in 120:
		a.step(DT)
		b.step(DT)
	_tap(a, b, 55.0, 13.0)
	_check(b.air, "wheels locking together at 200 km/h throw the car behind")
	_check(not a.air, "the car in front stays down")

	# Upside down in Standard: scraping on the halo, then put back after three seconds.
	_put(a, 80.0, 0.0, 12.0)
	_park([a])
	a.launch(3.0, 0.0, 0.0, 0.0)
	a.air_roll = PI
	var scraped := false
	var seconds := 0.0
	var rested := 0.0
	while a.air and seconds < 10.0:
		race.sim_step(DT)
		seconds += DT
		scraped = scraped or a.roof_scrape
		rested = maxf(rested, a.upside_time)
	_check(scraped, "it slides on the halo throwing sparks")
	_check(not a.air and rested > 2.9 and seconds < 6.0, "put back on its wheels after 3 s at rest (%.1f s in all)" % seconds)
	_check(a.ghost and a.recover_timer > 2.5 and not a.wrecked, "ghosted while it gets going again")
	for i in 300:
		race.sim_step(DT)
	_check(not a.ghost, "solid again a few seconds later")

	# A roll that ends on its wheels just carries on.
	_put(a, 80.0, 0.0, 40.0)
	a.launch(6.0, 0.0, TAU / 1.2, 0.0)
	seconds = 0.0
	while a.air and seconds < 5.0:
		a.step(DT)
		seconds += DT
	_check(not a.air and a.speed() > 25.0, "a full barrel roll lands and drives on (%.0f km/h)" % a.speed_kmh())

	# However violent the hit, a car hops: it does not fly over the fences.
	_put(a, 80.0, 0.0, 60.0)
	a.launch(30.0, 9.0, 25.0, 9.0)
	a.launch(30.0, 9.0, 25.0, 9.0)
	var highest := 0.0
	seconds = 0.0
	while a.air and seconds < 8.0:
		a.step(DT)
		seconds += DT
		highest = maxf(highest, a.position.y - race.track.surface_height(a.position, a.idx))
	_check(highest > 0.8 and highest < 2.5 and seconds < 7.0, "the hardest hit throws it %.1f m up, no higher" % highest)

	var copy := StreamPeerBuffer.new()
	a.launch(2.0, 0.0, 0.0, 0.0)
	a.air_roll = 2.0
	SnapshotBuffer.write_car(copy, a, 0, false)
	copy.seek(0)
	var state := SnapshotBuffer.read_car(copy)
	_check(int(state["flags"]) & 32 != 0 and absf(float(state["roll"]) - 2.0) < 0.05 and copy.get_available_bytes() == 0, "tumbling replicates")
	_details(a)
	race.free()

	# Realistic: the same rollover ends the race.
	_new_race(DamageModel.Mode.REALISTIC)
	a = race.local_car()
	_park([a])
	_put(a, 80.0, 0.0, 10.0)
	a.launch(3.0, 0.0, 0.0, 0.0)
	a.air_roll = PI
	for i in 420:
		race.sim_step(DT)
	_check(a.wrecked and race.director.info[race.local_index]["dnf"] and a.air, "Realistic: left on its roof, out of the race")
	var results: Array = race.director.results()
	_check(results[-1]["driver"] == a.driver_index and results[-1]["dnf"], "classified last as Yarış Dışı")
	var at := a.position
	Input.action_press("throttle")
	for i in 60:
		race.sim_step(DT)
	Input.action_release("throttle")
	_check(a.position.distance_to(at) < 0.5, "the wreck cannot be driven")
	race.free()

	_field()
	_starts()
	print("CONTACT TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)

func _details(car: FormulaCarController) -> void:
	# The flights above bent things; start from a straight car.
	car.damage.repair()
	car.damage.tick(1.0)
	car.apply_condition()
	_put(car, 80.0, 0.0, 70.0)
	var visual: CarVisual = car.visual
	for i in 60:
		car.brake = 1.0
		car.vx = 70.0
		car.update_visuals(DT, false, true)
	_check(visual.brake_heat > 0.6 and visual._disc_material.emission_energy_multiplier > 1.5, "brake discs glow after a hard stop (%.2f)" % visual.brake_heat)
	for i in 600:
		car.brake = 0.0
		car.update_visuals(DT, false, true)
	_check(visual.brake_heat < 0.15, "and cool again (%.2f)" % visual.brake_heat)
	car.gear = 6
	car.update_visuals(DT, false, true)
	car.gear = 5
	car.update_visuals(DT, false, true)
	_check(visual.flaming() and visual._flames[0].visible, "a downshift flashes the exhaust")
	_check(CarVisual.lit_leds(8000.0) == 0 and CarVisual.lit_leds(12150.0) == 6 and CarVisual.lit_leds(15500.0) == 12, "rev lights follow the engine")
	car.steer = 0.2
	car.rpm = 15000.0
	car.wheel_travel = [0.05, -0.03, 0.0, 0.0]
	car.update_visuals(DT, false, true)
	_check(absf(visual._helm.rotation.z) > 0.8 and visual._steer_pivots[0].rotation.y != 0.0, "front wheels and steering wheel turn")
	var front_left := visual._wheels[0].get_parent().get_parent() as Node3D
	var front_right := visual._wheels[1].get_parent().get_parent() as Node3D
	_check(absf(front_left.position.y - front_right.position.y - 0.08) < 0.005, "wheels move on their suspension")

## A whole field racing for a minute: knocks happen, mass rollovers must not.
func _field() -> void:
	_new_race(DamageModel.Mode.STANDARD)
	race.autopilot = true
	for i in 60 * 75:
		race.sim_step(DT)
	var launches := 0
	var out := 0
	var moving := 0
	for car: FormulaCarController in race.cars:
		launches += car.launches
		moving += 1 if car.speed() > 15.0 else 0
		out += 1 if car.wrecked else 0
	print("    75 s of racing: %d launches, %d cars moving, %d pieces on track" % [launches, moving, race.track_debris.active_count()])
	_check(launches <= 6 and moving >= 20 and out == 0, "the field keeps racing")
	race.free()

## Opening laps are crowded and full of light contact.  None of that may turn into a
## pile-up: checked on several circuits, since a single start proves little.
func _starts() -> void:
	var damaged := 0
	var launches := 0
	var runs := 5
	for k in runs:
		seed(100 + k)
		GameState.config = {"track": k, "laps": 3, "weather": "sunny", "equal": false, "difficulty": 2, "ai_fill": true, "damage": 2}
		GameState.local_driver = 0
		GameState.grid = GameState.build_grid({1: 0}, true, 3 + k)
		race = load("res://scenes/race.tscn").instantiate()
		race.autopilot = true
		race.end_enabled = false
		add_child(race)
		race.set_physics_process(false)
		var steps := 0
		while steps < 60 * 40 and (race.director.state != "racing" or race.director.race_time < 20.0):
			race.sim_step(DT)
			steps += 1
		for car: FormulaCarController in race.cars:
			damaged += 1 if car.damage.needs_repair() else 0
			launches += car.launches
		race.free()
	print("    per start: %.1f cars damaged, %.1f launched" % [damaged / float(runs), launches / float(runs)])
	_check(damaged <= runs and launches <= runs / 2, "starts stay clean")
