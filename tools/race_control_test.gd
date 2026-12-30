extends Node
## Race control: flags, virtual and real Safety Car, limits and penalties.
##   godot --headless --path . res://tools/race_control_test.tscn [-- scenario]

const DT := 1.0 / 60.0
const CAR_LENGTH := 5.5

var race: Node
var t: TrackGenerator
var c: RaceControl
var failures := 0

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

func _new_race(extra: Dictionary = {}, track: int = 0) -> void:
	if race != null:
		race.free()
	var config := {"track": track, "laps": 8, "lap_mode": "laps", "weather": "sunny", "equal": true, "difficulty": 2,
		"ai_fill": true, "damage": 2, "ghost_rule": SmartGhostDirector.Rule.SMART,
		"safety_car": RaceControl.SafetyCar.NORMAL, "rules": RaceControl.Rules.FULL}
	config.merge(extra, true)
	GameState.config = config
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, true, 3)
	race = load("res://scenes/race.tscn").instantiate()
	race.end_enabled = false
	race.autopilot = true
	add_child(race)
	race.set_physics_process(false)
	t = race.track
	c = race.control

func _sim(seconds: float, each: Callable = Callable()) -> void:
	for i in int(seconds / DT):
		race.sim_step(DT)
		if each.is_valid():
			each.call()

## Runs until the condition holds; returns false when it never did.
func _until(condition: Callable, limit: float, each: Callable = Callable()) -> bool:
	var left := int(limit / DT)
	while left > 0:
		if condition.call():
			return true
		race.sim_step(DT)
		if each.is_valid():
			each.call()
		left -= 1
	return condition.call()

func _put(car: FormulaCarController, s: float, lateral: float, speed: float) -> void:
	car.idx = t.index_at(s)
	car.place(t.point_at(s, lateral), t.yaw_at(s))
	car.vx = speed
	car.s = fposmod(s, t.length)
	car.lateral = lateral

## The car furthest from the leader, so that stopping it does not hold up the whole field.
func _backmarker(nth: int = 0) -> int:
	var order: Array = race.director.order()
	return order[order.size() - 1 - nth]

## Takes a car away from its driver and stands it across the road.
func _strand(i: int, s: float, lateral: float = 0.0) -> void:
	race.ais[i] = null
	var car: FormulaCarController = race.cars[i]
	car.throttle = 0.0
	car.brake = 1.0
	car.steer_input = 0.0
	_put(car, s, lateral, 0.0)

func _said(key: String) -> bool:
	return c.log.any(func(entry: Array) -> bool: return entry[0] == key)

func _penalty_seconds() -> float:
	var sum := 0.0
	for i in race.cars.size():
		sum += c.penalty_total(i)
	return sum

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var only: String = args[0] if args.size() > 0 else ""
	for scenario: String in ["yellow", "slow_corners", "vsc", "safety_car", "full_ghost", "limits", "off", "track_limits", "collisions", "pit", "finish", "blue_flag"]:
		if only == "" or only == scenario:
			print("-- ", scenario)
			call("_" + scenario)
	print("RACE CONTROL TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)

## Monaco's hairpin is taken at walking pace for a racing car: that is not an incident.
func _slow_corners() -> void:
	_new_race({}, 1)
	_sim(20.0)
	var slowest := 0
	for k in t.count:
		slowest = k if t.line_speed[k] < t.line_speed[slowest] else slowest
	var apex := slowest * t.step
	var clear_road := func() -> bool: return c.flags[0] == RaceControl.Flag.NONE and c.flags[1] == RaceControl.Flag.NONE and c.flags[2] == RaceControl.Flag.NONE
	var a := _backmarker()
	var b := _backmarker(1)
	for i in race.cars.size():
		if i != a and i != b:
			race.ais[i] = null
			_put(race.cars[i], fposmod(apex + t.length * 0.5 + i * 12.0, t.length), 0.0, 30.0)
	race.ais[a] = null
	var lone := func() -> void:
		for i in race.cars.size():
			if i != a:
				_put(race.cars[i], fposmod(apex + t.length * 0.4 + i * 14.0, t.length), 0.0, 30.0)
		_put(race.cars[a], apex, 0.0, t.line_speed[slowest] * 0.85)
	_until(clear_road, 12.0, lone)
	_sim(2.0, lone)
	_check(clear_road.call(), "a car at hairpin pace raises no flag (%.0f km/h)" % (t.line_speed[slowest] * 0.85 * 3.6))
	# Two cars nose to tail, crawling towards it in traffic.
	race.ais[b] = null
	var queue_at := fposmod(apex - 140.0, t.length)
	var jam := func() -> void:
		for i in race.cars.size():
			if i != a and i != b:
				_put(race.cars[i], fposmod(apex + t.length * 0.4 + i * 14.0, t.length), 0.0, 30.0)
		_put(race.cars[a], queue_at + 12.0, 0.0, 13.0)
		_put(race.cars[b], queue_at, 0.0, 9.0)
	_sim(2.0, jam)
	_check(clear_road.call(), "nor does a queue behind it")
	var crawl := func() -> void:
		for i in race.cars.size():
			if i != a:
				_put(race.cars[i], fposmod(apex + t.length * 0.4 + i * 14.0, t.length), 0.0, 30.0)
		_put(race.cars[a], queue_at, 0.0, 9.0)
	_sim(2.0, crawl)
	_check(not clear_road.call(), "but a car crawling alone on a fast stretch does")

func _yellow() -> void:
	_new_race()
	_sim(20.0)
	var i := _backmarker()
	var car: FormulaCarController = race.cars[i]
	var s := fposmod(race.cars[race.director.order()[0]].s + t.length * 0.4, t.length)
	var sector := c.sector_of(s)
	_strand(i, s, t.half_width - 1.2)
	_check(_until(func() -> bool: return c.flags[sector] != RaceControl.Flag.NONE, 2.0), "a car standing on the road brings out a yellow")
	_check(c.flags[(sector + 1) % 3] == RaceControl.Flag.NONE and c.flags[(sector + 2) % 3] == RaceControl.Flag.NONE, "only in its own sector")
	_check(c.phase == RaceControl.Phase.GREEN, "and no Safety Car for it yet")
	var other: int = race.director.order()[0]
	_check(c.speed_cap(other, s - 60.0) < t.line_speed[t.index_at(s - 60.0)] * 0.85, "drivers slow down for it")
	_check(c.speed_cap(other, s + t.length * 0.5) > 500.0, "but not elsewhere")
	# Driven away again.
	_put(car, s, t.wall_right[t.index_at(s)] - 1.3, 0.0)
	car.visible = false
	car.ghost = true
	c.forget(i)
	race.director.retire(i)
	_check(_until(func() -> bool: return c.flags[sector] == RaceControl.Flag.NONE, 40.0), "green once it is out of the way")
	_check(_said("flag_green"), "and it says so")

func _vsc() -> void:
	_new_race()
	_sim(20.0)
	var i := _backmarker()
	_strand(i, fposmod(race.cars[race.director.order()[0]].s + t.length * 0.45, t.length), 1.0)
	_check(_until(func() -> bool: return c.phase == RaceControl.Phase.VSC, 15.0), "one car stuck on the road becomes a virtual Safety Car")
	_check(c.safety_car == null or not c.safety_car.active, "with no car on the track")
	_sim(5.0)
	var fastest := [0.0]
	_sim(3.0, func() -> void:
		for k in race.cars.size():
			var car: FormulaCarController = race.cars[k]
			if k != i and car.pit_state == PitSystem.State.NONE and c.phase == RaceControl.Phase.VSC:
				fastest[0] = maxf(fastest[0], car.speed() / maxf(t.line_speed[car.idx], 20.0)))
	_check(fastest[0] < 0.8, "everyone holds the delta (%.2f of normal pace at most)" % fastest[0])
	_check(_until(func() -> bool: return c.phase == RaceControl.Phase.GREEN, 60.0), "the road is cleared and it ends")
	_check(_said("vsc_end"), "and says so")

func _safety_car() -> void:
	_new_race()
	_sim(30.0)
	var order: Array = race.director.order()
	var at := fposmod(race.cars[order[0]].s + t.length * 0.45, t.length)
	var a := _backmarker(0)
	var b := _backmarker(1)
	_strand(a, at, -1.5)
	_strand(b, at + 9.0, 1.5)
	var damage_before := 0.0
	for k in race.cars.size():
		if k != a and k != b:
			damage_before += race.cars[k].damage.total_loss()
	_check(_until(func() -> bool: return c.phase == RaceControl.Phase.SC, 20.0), "a blocked road brings out the Safety Car")
	_check(_said("sc_out"), "announced")
	var passes := [0]
	var before_ahead := {}
	var watch := func() -> void:
		if c.phase == RaceControl.Phase.GREEN:
			return
		for k in race.cars.size():
			var car: FormulaCarController = race.cars[k]
			var front := c.car_ahead(k)
			if before_ahead.has(k) and before_ahead[k] >= 0 and front != before_ahead[k]:
				var was: FormulaCarController = race.cars[before_ahead[k]]
				var gap := fposmod(was.s - car.s + t.length * 0.5, t.length) - t.length * 0.5
				if gap < -CAR_LENGTH and gap > -60.0 and was.speed() > 15.0 and was.pit_state == PitSystem.State.NONE \
						and car.pit_state == PitSystem.State.NONE and c.safety_car.active and c.safety_car.leading:
					passes[0] += 1
			before_ahead[k] = front
	_check(_until(func() -> bool: return c.safety_car.active and c.safety_car.leading, 150.0, watch), "it comes out of the pits and gets ahead of the leader")
	_check(_until(func() -> bool: return c.queue_formed(), 200.0, watch), "the field closes up behind it")
	var longest := 0.0
	var queue: Array = c.queue()
	for q in range(1, queue.size()):
		longest = maxf(longest, fposmod(race.cars[queue[q - 1]].s - race.cars[queue[q]].s, t.length))
	_check(longest <= CAR_LENGTH * 10.0 + CAR_LENGTH, "no gap longer than ten car lengths (%.0f m)" % longest)
	_check(not race.cars[a].visible or race.cars[a].s != at, "the stranded cars are taken away")
	_check(_until(func() -> bool: return _said("sc_in"), 200.0, watch), "then it says it is coming in this lap")
	_check(not c.safety_car.lights, "and puts its lights out")
	_check(_until(func() -> bool: return c.phase == RaceControl.Phase.GREEN, 200.0, watch), "and the race restarts")
	_check(_said("flag_green"), "with a green flag")
	_check(passes[0] == 0, "nobody overtook behind it (%d)" % passes[0])
	var damage_after := 0.0
	for k in race.cars.size():
		if k != a and k != b:
			damage_after += race.cars[k].damage.total_loss()
	_check(damage_after - damage_before < 0.05, "no pile-up in the queue (%.3f damage)" % (damage_after - damage_before))
	_sim(15.0)
	var given: Array = c.log.filter(func(entry: Array) -> bool: return String(entry[0]).begins_with("pen_"))
	_check(_penalty_seconds() == 0.0, "nobody is penalised for the restart (%.0f s %s)" % [_penalty_seconds(), given])

func _full_ghost() -> void:
	_new_race({"ghost_rule": SmartGhostDirector.Rule.FULL})
	_sim(20.0)
	var i := _backmarker()
	var s := fposmod(race.cars[race.director.order()[0]].s + t.length * 0.4, t.length)
	_strand(i, s, 0.0)
	var seen := [0]
	_sim(20.0, func() -> void:
		if c.phase != RaceControl.Phase.GREEN:
			seen[0] += 1)
	_check(seen[0] == 0, "no Safety Car of either kind in full ghost")
	_check(_said("flag_yellow"), "just a yellow")
	_check(not race.cars[i].visible or absf(race.cars[i].lateral) > t.half_width or race.cars[i].speed() > 5.0, "and the car is soon taken away")

func _limits() -> void:
	# A short race: one Safety Car at most, and none on the last lap.
	_new_race({"laps": 3})
	_sim(25.0)
	var at := fposmod(race.cars[race.director.order()[0]].s + t.length * 0.45, t.length)
	c.force_crash(at)
	_check(c.phase == RaceControl.Phase.SC, "first big crash: Safety Car")
	_check(_until(func() -> bool: return c.phase == RaceControl.Phase.GREEN, 400.0), "it goes again")
	c.force_crash(fposmod(race.cars[race.director.order()[0]].s + t.length * 0.45, t.length))
	_check(c.phase != RaceControl.Phase.SC, "a second one in a three-lap race stays under yellows or a VSC")
	_new_race({"laps": 3})
	_sim(10.0)
	race.director.info[race.director.order()[0]]["completed"] = 2
	c.force_crash(t.length * 0.5)
	_check(c.phase == RaceControl.Phase.GREEN, "nothing but flags on the last lap")

func _off() -> void:
	_new_race({"safety_car": RaceControl.SafetyCar.OFF})
	_sim(15.0)
	c.force_crash(t.length * 0.5)
	_check(c.phase == RaceControl.Phase.GREEN, "Safety Car off: none")
	_new_race({"rules": RaceControl.Rules.OFF, "safety_car": RaceControl.SafetyCar.OFF})
	_sim(15.0)
	var i := _backmarker()
	_strand(i, fposmod(race.cars[race.director.order()[0]].s + t.length * 0.4, t.length))
	_sim(3.0)
	_check(c.flags == [0, 0, 0] and c.log.is_empty(), "rules off: not even flags")

## Sends a car off the road at speed for a moment and brings it back.
func _cut(i: int, s: float) -> void:
	var car: FormulaCarController = race.cars[i]
	race.ais[i] = null
	_put(car, s, t.half_width - 1.0, 50.0)
	_sim(0.2, func() -> void: car.throttle = 0.5)
	for k in 30:
		_put(car, car.s + 50.0 * DT, t.half_width + 1.8, 50.0)
		c.update(DT, true)
	for k in 10:
		_put(car, car.s + 50.0 * DT, t.half_width - 1.5, 50.0)
		c.update(DT, true)

func _track_limits() -> void:
	_new_race()
	_sim(20.0)
	var i := _backmarker()
	for k in 3:
		_cut(i, 300.0 + k * 250.0)
		_sim(0.5)
	_check(c.warnings_given(i) == 3 and c.penalty_total(i) == 5.0, "three strikes: five seconds (%d warnings, %.0f s)" % [c.warnings_given(i), c.penalty_total(i)])
	_check(race.director.info[i]["invalid"], "and the lap does not count")
	_new_race({"rules": RaceControl.Rules.SIMPLE})
	_sim(20.0)
	i = _backmarker()
	for k in 4:
		_cut(i, 300.0 + k * 250.0)
		_sim(0.5)
	_check(c.warnings_given(i) == 4 and c.penalty_total(i) == 0.0, "simple rules only warn (%d, %.0f s)" % [c.warnings_given(i), c.penalty_total(i)])
	_new_race()
	_sim(20.0)
	i = _backmarker()
	c.note_contact(i)
	_cut(i, 300.0)
	_check(c.warnings_given(i) == 0, "a car that was pushed off is not warned")

func _collisions() -> void:
	_new_race()
	_sim(20.0)
	var a := _backmarker(0)
	var b := _backmarker(1)
	var rear: FormulaCarController = race.cars[a]
	var front: FormulaCarController = race.cars[b]
	_put(front, 400.0, 0.0, 40.0)
	_put(rear, 394.6, 0.0, 58.0)
	c.on_contact({"a": rear, "b": front, "approach": 18.0})
	_check(c.penalty_total(a) == 10.0 and c.penalty_total(b) == 0.0, "into the back of someone hard: ten seconds (%.0f)" % c.penalty_total(a))
	_new_race()
	_sim(20.0)
	rear = race.cars[a]
	front = race.cars[b]
	_put(front, 400.0, -0.9, 50.0)
	_put(rear, 399.0, 0.9, 52.0)
	c.on_contact({"a": rear, "b": front, "approach": 7.0})
	_check(c.penalty_total(a) == 0.0 and c.penalty_total(b) == 0.0, "side by side is a racing incident")

func _pit() -> void:
	_new_race()
	_sim(20.0)
	var i := _backmarker()
	var car: FormulaCarController = race.cars[i]
	race.ais[i] = null
	car.pit_auto_limiter = false
	car.pit_state = PitSystem.State.ENTRY
	_put(car, t.pit_s(TrackGenerator.PIT_LIMIT - 2.0), t.pit_lateral(TrackGenerator.PIT_DRIVE_OFFSET), 45.0)
	c.update(DT, true)
	_put(car, t.pit_s(TrackGenerator.PIT_LIMIT + 1.0), t.pit_lateral(TrackGenerator.PIT_DRIVE_OFFSET), 45.0)
	c.update(DT, true)
	_check(c.penalty_total(i) == 5.0 and _said("pen_pit_speed"), "over the pit limit at the line: five seconds")
	var time: float = race.pit.service_time(car)
	car.pit_state = PitSystem.State.SERVICE
	car.pit_timer = time
	c.update(DT, true)
	_check(absf(car.pit_timer - time - 5.0) < 0.2 and c.penalty_pending(i) == 0.0, "served standing still at the next stop")

func _finish() -> void:
	_new_race({"laps": 1})
	_sim(12.0)
	var leader: int = race.director.order()[0]
	c.penalise(leader, 10.0, "pen_collision")
	_check(_until(func() -> bool: return race.director.info[leader]["finished"], 240.0), "the leader finishes")
	_check(c.penalty_pending(leader) == 0.0 and absf(race.director.info[leader]["time"] - race.director.info[leader]["raw_time"] - 10.0) < 0.01, "an unserved penalty is added to the time")

## A leader coming up to lap someone, at forty places round the lap: the one being lapped
## gets out of the way without getting in the way.  Forcing it at every place is harsher
## than racing, so the bar comes from measurements: with no blue flag nobody is touched
## but the leader gets by at 4 places; a car that jumped aside regardless touched at 22.
## Now: touched at 3 (side by side into a braking corner), past at 23.
func _blue_flag() -> void:
	_new_race({"difficulty": 1, "safety_car": RaceControl.SafetyCar.OFF}, 4)
	_sim(12.0)
	# As in a real race: it is one of the quickest lapping one of the slowest.
	var slow := 0
	var fast := 0
	for i in race.cars.size():
		slow = i if race.ais[i].pace < race.ais[slow].pace else slow
		fast = i if race.ais[i].pace > race.ais[fast].pace else fast
	for i in race.cars.size():
		if i != slow and i != fast:
			race.director.retire(i)
	var a: FormulaCarController = race.cars[slow]
	var b: FormulaCarController = race.cars[fast]
	var touched := 0
	var through := 0
	var shown := 0
	var places := 40
	for k in places:
		for car: FormulaCarController in [a, b]:
			car.damage.repair()
			car.tyres.fit(TireSet.Compound.MEDIUM)
		var s := t.length * k / places
		var v := t.line_speed[t.index_at(s)]
		_put(a, s, t.line[t.index_at(s)], v * 0.85)
		_put(b, s - 24.0, t.line[t.index_at(s - 24.0)], v * 0.92)
		race.director.info[slow]["completed"] = 1
		race.director.info[slow]["prev_s"] = a.s
		race.director.info[fast]["completed"] = 2
		race.director.info[fast]["prev_s"] = b.s
		var before: int = race.touches
		var seen := [false, false]
		_sim(25.0, func() -> void:
			seen[0] = seen[0] or c.blue[slow] != 0
			seen[1] = seen[1] or fposmod(b.s - a.s + t.length * 0.5, t.length) - t.length * 0.5 > 6.0)
		shown += 1 if seen[0] else 0
		through += 1 if seen[1] else 0
		touched += 1 if race.touches > before else 0
	_check(shown >= places - 2, "the blue flag comes out (%d of %d)" % [shown, places])
	_check(touched <= places / 10, "and the two hardly ever touch (%d of %d did)" % [touched, places])
	_check(through >= places / 2, "the leader gets by (%d of %d within 25 s)" % [through, places])
