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

var table: Dictionary = {}       # type -> [report low, medium, high]

func _play(type: String, level: int, frames: int = 150) -> Dictionary:
	var info := CrashScenarios.setup(race, type, level)
	var apart := 0.0
	for i in frames:
		CrashScenarios.step(race, info)
		if i < 60:
			apart = maxf(apart, absf((info["b"] as FormulaCarController).lateral - (info["a"] as FormulaCarController).lateral))
	var out := CrashScenarios.report(info)
	var zones: Dictionary = {}
	for name in ["a", "b"]:
		zones[name] = (info[name] as FormulaCarController).damage.zones.duplicate()
	out["zones_a"] = zones["a"]
	out["zones_b"] = zones["b"]
	out["apart"] = apart

	out["velocity_gap"] = ((info["a"] as FormulaCarController).velocity() - (info["b"] as FormulaCarController).velocity()).length()
	out["still_rolled"] = (info["a"] as FormulaCarController).overturned() or (info["b"] as FormulaCarController).overturned()
	return out

## Severity must show in the outcome: never less from a harder hit.
func _grows(type: String, keys: Array, what: String, slack: float = 0.03) -> void:
	var values: Array[float] = []
	for level in 3:
		var sum := 0.0
		for key: Array in keys:
			sum += float(table[type][level][key[0]]) * float(key[1])
		values.append(sum)
	_check(values[1] >= values[0] - slack and values[2] >= values[1] - slack and values[2] > values[0] + slack,
		"%s: %s grows with the hit (%.2f, %.2f, %.2f)" % [type, what, values[0], values[1], values[2]])

func _all(type: String, ok: Callable, message: String) -> void:
	var good := true
	for level in 3:
		good = good and ok.call(table[type][level])
	_check(good, "%s: %s" % [type, message])

func _print_table() -> void:
	print("    type    level  in m/s | lost a  lost b (km/h) | turn a  turn b | height  roll | damage a  damage b")
	for type: String in CrashScenarios.TYPES:
		for level in 3:
			var r: Dictionary = table[type][level]
			print("    %-7s %5d  %6.1f | %6.0f  %6.0f        | %6.0f  %6.0f | %6.2f  %4.0f | %8.2f  %8.2f" % [type, level + 1, CrashScenarios.LEVELS[type][level],
				r["loss_a"] * 3.6, r["loss_b"] * 3.6, r["turn_a"], r["turn_b"], r["height"], r["roll"], r["damage_a"], r["damage_b"]])

func _accidents() -> void:
	for type: String in CrashScenarios.TYPES:
		table[type] = []
		for level in 3:
			table[type].append(_play(type, level))
	_print_table()
	var Z := DamageModel.Zone

	for type: String in ["rub", "wheel", "wing", "tap", "rear", "climb", "tbone"]:
		_all(type, func(r: Dictionary) -> bool: return r["momentum_error"] < 0.6 and r["energy_gain"] < 1.0, "momentum is kept and no energy appears")
	_all("rub", func(r: Dictionary) -> bool: return r["height"] < 0.1 and r["turn_a"] < 10.0 and r["turn_b"] < 10.0 and r["loss_a"] < 4.0 and r["damage_a"] < 0.08 and r["damage_b"] < 0.08, "side by side rubbing is a shake and nothing more")

	_all("wheel", func(r: Dictionary) -> bool: return r["height"] < 0.15, "wheel to wheel from the side never leaves the ground")
	_check(table["wheel"][2]["apart"] > 2.0, "wheel: the cars are pushed apart (%.1f m)" % table["wheel"][2]["apart"])
	_check(table["wheel"][0]["damage_a"] < 0.1 and table["wheel"][2]["zones_a"][Z.WHEEL_FR] < 0.75, "wheel: a light touch leaves no mark, a hard one bends the suspension")
	_grows("wheel", [["damage_a", 1.0], ["damage_b", 1.0]], "damage")

	_check(table["wing"][2]["zones_b"][Z.FRONT_WING_L] < 0.6, "wing: the wing tip that did it is broken")
	_check(table["wing"][2]["zones_a"][Z.WHEEL_RR] <= 0.35 and table["wing"][0]["zones_a"][Z.WHEEL_RR] > 0.6, "wing: a hard cut punctures the rival's rear tyre, a light one does not")
	_all("wing", func(r: Dictionary) -> bool: return r["height"] < 0.15, "stays down")
	_grows("wing", [["damage_a", 1.0], ["damage_b", 1.0]], "damage")

	_check(table["tap"][0]["turn_a"] < 20.0, "tap: a light one is caught (%.0f deg)" % table["tap"][0]["turn_a"])
	_check(table["tap"][2]["turn_a"] > 90.0, "tap: a hard one spins the car in front (%.0f deg)" % table["tap"][2]["turn_a"])
	_all("tap", func(r: Dictionary) -> bool: return r["turn_b"] < 35.0 and r["height"] < 0.15, "the car that tapped carries on")
	_check(minf(table["tap"][1]["turn_a"], 100.0) >= table["tap"][0]["turn_a"] and minf(table["tap"][2]["turn_a"], 100.0) >= minf(table["tap"][1]["turn_a"], 100.0), "tap: the harder the tap, the further round")

	# Both cars have the throttle open, so compare them: the one in front ends up gaining.
	_all("rear", func(r: Dictionary) -> bool: return r["loss_a"] < 0.0 and r["loss_b"] - r["loss_a"] > 3.0 and r["height"] < 0.15, "the car in front is shoved on, the one behind slows, both stay down")
	_check(table["rear"][2]["zones_b"][Z.NOSE] < 0.7 and table["rear"][2]["zones_a"][Z.REAR_WING] < 0.7, "rear: a big one wrecks the nose behind and the rear wing in front")
	_grows("rear", [["damage_a", 1.0], ["damage_b", 1.0]], "damage")

	_check(table["climb"][0]["height"] < 0.2, "climb: at 15 km/h closing the nose only bobs (%.2f m)" % table["climb"][0]["height"])
	_check(table["climb"][2]["height"] > 0.7 and table["climb"][2]["height"] < 2.2, "climb: at 70 km/h closing the car really takes off (%.2f m)" % table["climb"][2]["height"])
	_all("climb", func(r: Dictionary) -> bool: return r["air_a"] == 0 and not r["still_rolled"], "the car in front stays down and nobody ends on its roof")
	_grows("climb", [["height", 1.0]], "height")

	_all("tbone", func(r: Dictionary) -> bool: return r["height"] < 0.3 and not r["still_rolled"], "a side impact does not flip anyone")
	_check(table["tbone"][2]["velocity_gap"] < 8.0, "tbone: the two slide on together (%.1f m/s apart)" % table["tbone"][2]["velocity_gap"])
	_check(table["tbone"][2]["zones_a"][Z.SIDEPOD_R] < 0.5, "tbone: the side that was hit is badly damaged")
	_grows("tbone", [["damage_a", 1.0]], "damage")

	_all("scrape", func(r: Dictionary) -> bool: return r["height"] < 0.1, "stays down")
	_check(table["scrape"][1]["loss_a"] < 45.0 * 0.35 and table["scrape"][1]["loss_a"] > 2.0, "scrape: the wall takes some speed, not most (%.0f km/h)" % (table["scrape"][1]["loss_a"] * 3.6))
	_grows("scrape", [["damage_a", 1.0]], "damage")
	_check(table["angle"][1]["turn_a"] > 15.0 and table["angle"][1]["speed_a"] > 10.0, "angle: bounces along the barrier and turns (%.0f deg, %.0f km/h left)" % [table["angle"][1]["turn_a"], table["angle"][1]["speed_a"] * 3.6])
	_all("angle", func(r: Dictionary) -> bool: return r["height"] < 0.2 and not r["still_rolled"], "stays on its wheels")
	_grows("angle", [["damage_a", 1.0]], "damage")
	_all("head", func(r: Dictionary) -> bool: return r["height"] < 0.3 and not r["still_rolled"] and r["speed_a"] < 8.0, "a head-on hit stops the car where it is")
	_check(table["head"][2]["zones_a"][Z.NOSE] <= 0.25, "head: the nose is destroyed")
	_grows("head", [["damage_a", 1.0]], "damage")

	_all("debris", func(r: Dictionary) -> bool: return r["height"] < 0.5 and r["roll"] < 30.0, "running over a wing is a jolt, not a flight")
	_grows("debris", [["damage_a", 1.0]], "damage")

	# A cut tyre runs flat: less grip, and it looks it.  A slide travels to the other players.
	_play("wing", 2)
	var cut: FormulaCarController = race.local_car()
	_check(cut.damage.punctured(Z.WHEEL_RR) and cut.grip_rear < 0.95 and cut.visual.parts.drop(Z.WHEEL_RR) < -0.05, "a punctured tyre grips less and sits flat (%.2f, %.3f)" % [cut.grip_rear, cut.visual.parts.drop(Z.WHEEL_RR)])
	cut.spinning = true
	var wire := StreamPeerBuffer.new()
	SnapshotBuffer.write_car(wire, cut, 0, false)
	wire.seek(0)
	_check(SnapshotBuffer.read_car(wire)["shaken"], "a spinning car is marked as such on the wire")

	# The same accident gives the same result.
	var again := _play("climb", 2)
	_check(absf(again["height"] - table["climb"][2]["height"]) < 0.001 and absf(again["turn_b"] - table["climb"][2]["turn_b"]) < 0.01, "the same hit gives the same result")
	again = _play("tap", 2)
	_check(absf(again["turn_a"] - table["tap"][2]["turn_a"]) < 0.01, "and so does a spin")

	# Barely moving, nothing gets thrown, whatever touches.
	var info := CrashScenarios.setup(race, "climb", 1)
	for car: FormulaCarController in info["cars"]:
		car.vx -= 36.0
	for i in 120:
		CrashScenarios.step(race, info)
	_check(info["height"] < 0.2, "a tyre climb at walking pace only bumps (%.2f m)" % info["height"])

func _run() -> void:
	_new_race(DamageModel.Mode.STANDARD)
	_accidents()
	var a: FormulaCarController = race.local_car()
	_park([a])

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
	# It may well come to rest on its roof, where it stays until it is recovered.
	while a.air and a.upside_time < 0.5 and seconds < 12.0:
		a.step(DT)
		seconds += DT
		highest = maxf(highest, a.position.y - race.track.surface_height(a.position, a.idx))
	print("    hardest hit: %.2f m, %.1f s" % [highest, seconds])
	_check(highest > 0.8 and highest < 2.5 and seconds < 12.0, "the hardest hit throws it %.1f m up, no higher" % highest)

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
			if car.damage.needs_repair():
				var broken: Array = []
				for z in DamageModel.COUNT:
					if car.damage.zones[z] < 0.55:
						broken.append("%s %.2f" % [DamageModel.Zone.keys()[z], car.damage.zones[z]])
				print("      track %d car %d: %s" % [k, race.cars.find(car), broken])
		race.free()
	print("    per start: %.1f cars damaged, %.1f launched" % [damaged / float(runs), launches / float(runs)])
	_check(damaged <= runs and launches <= runs / 2, "starts stay clean")
