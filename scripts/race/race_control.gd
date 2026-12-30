class_name RaceControl
extends RefCounted
## Flags, the virtual and real Safety Car, track limits and penalties.  The host decides all
## of it; clients are told (see `write` / `read` and the "control" events).

signal said(key: String, car: int, value: float)     # car -1: for everyone

enum Flag { NONE, YELLOW, DOUBLE_YELLOW }
enum Phase { GREEN, VSC, SC, RED }
enum SafetyCar { OFF, FEW, NORMAL }
enum Rules { OFF, SIMPLE, FULL }

const SETTLE := 8.0              # the start is never policed
const SLOW := 12.0               # m/s: slower than this on the circuit is in trouble
const SPIN_HOLD := 0.3           # seconds in trouble before the flag comes out
const BLUE_CLEAR := 8.0          # metres a lapping car must be ahead before the blue goes
const CLEAR_HOLD := 2.0          # seconds of nothing before it goes away
const STUCK_VSC := 4.0           # a car standing on the road this long
const CLEAR_STRANDED := 7.0      # marshals have it away after this, once the field is slowed
const GHOST_CLEAR := 6.0         # full ghost: no neutralisation, so just quickly
const CRASH_SPREAD := 150.0      # two stopped cars this close are one big accident
const VSC_PACE := 0.65
const EASE_IN := 4.0             # seconds over which a neutralisation takes hold
const VSC_MIN := 10.0
const YELLOW_PACE := 0.75
const DOUBLE_PACE := 0.55
const SC_SPEED := 52.0           # m/s flat out; slower where the corners ask for it
const SC_CORNER := 0.55
const QUEUE_GAP := 14.0
const MAX_GAP := 55.0            # ten car lengths
const CAR_LENGTH := 5.5
const OFF_EDGE := 1.0            # the centre this far past the white line: all four wheels out
const PUSH_MEMORY := 2.5
const LIMIT_WARNINGS := 3
const LIGHT_HIT := 8.0           # closing speed below which nothing is anybody's fault
const HARD_HIT := 18.0

## The car with the lamps.  It is driven by distance along the lap, not by physics.
class Pace:
	var active := false
	var leading := false       # the leader is behind it
	var lights := false
	var coming_in := false
	var s := 0.0
	var lateral := 0.0
	var speed := 0.0
	var driven := 0.0

var track: TrackGenerator
var director: RaceDirector
var cars: Array = []
var debris: TrackDebrisManager
var sc_setting: int = SafetyCar.NORMAL
var rules: int = Rules.SIMPLE
var full_ghost := false

var phase: int = Phase.GREEN
var flags: Array = [0, 0, 0]
var safety_car := Pace.new()
var log: Array = []                  # [key, car], for the tests
var delta := PackedFloat32Array()    # VSC: seconds ahead (+) or behind (-) of the target
var blue := PackedByteArray()        # being lapped: get out of the way
var lapper := PackedInt32Array()     # host: by whom, while the flag is out

var _phase_time := 0.0
var _sc_used := 0
var _cases: Dictionary = {}          # car -> {time, on_road}
var _quiet: Array = [0.0, 0.0, 0.0]
var _removed: Dictionary = {}
var _warnings := PackedInt32Array()
var _strikes := PackedInt32Array()
var _pending := PackedFloat32Array()
var _given := PackedFloat32Array()
var _off: Array = []                 # per car: {time, speed} while off the road, else null
var _rejoined := PackedFloat32Array()
var _pushed := PackedFloat32Array()
var _ahead: Array = []               # per car: the car physically in front, last tick
var _last_s := PackedFloat32Array()
var _last_u := PackedFloat32Array()
var _served: Dictionary = {}
var _launched: Dictionary = {}       # car -> throttle was up when last looked, during the lights
var _debris_on_road := 0

func setup(generator: TrackGenerator, race_director: RaceDirector, car_list: Array, config: Dictionary) -> void:
	track = generator
	director = race_director
	cars = car_list
	sc_setting = int(config.get("safety_car", SafetyCar.NORMAL))
	rules = int(config.get("rules", Rules.SIMPLE))
	full_ghost = int(config.get("ghost_rule", 0)) == SmartGhostDirector.Rule.FULL
	var n := cars.size()
	delta.resize(n)
	blue.resize(n)
	lapper.resize(n)
	_warnings.resize(n)
	_strikes.resize(n)
	_pending.resize(n)
	_given.resize(n)
	_rejoined.resize(n)
	_pushed.resize(n)
	_last_s.resize(n)
	_last_u.resize(n)
	_off.resize(n)
	_ahead.resize(n)
	for i in n:
		_ahead[i] = -1
		_last_u[i] = -1.0

# ------------------------------------------------------------------ questions

func sector_of(s: float) -> int:
	return clampi(int(fposmod(s, track.length) / track.length * 3.0), 0, 2)

func neutral() -> bool:
	return phase != Phase.GREEN

## The fastest car `i` may be driven at `s`, or a huge number where it is free.
func speed_cap(i: int, s: float) -> float:
	var normal := maxf(track.line_speed[track.index_at(s)], 20.0)
	# Nobody can lose a third of their speed between one instant and the next.
	var held := lerpf(1.0, VSC_PACE, clampf(_phase_time / EASE_IN, 0.0, 1.0))
	match phase:
		Phase.VSC:
			return normal * held
		Phase.SC, Phase.RED:
			# The leader sets the pace once the Safety Car has gone in.
			if safety_car.coming_in and not safety_car.active:
				return INF if i == _leader() else minf(normal * 0.9, 80.0)
			# Held to the delta until the Safety Car is ahead, then free to close up.
			return minf(normal * 0.85, 75.0) if safety_car.leading else normal * held
	# Slow from a little before the flagged sector, so it is entered at the right speed.
	for look: float in [0.0, 120.0]:
		if not _near_incident(sector_of(s + look), s):
			continue
		match int(flags[sector_of(s + look)]):
			Flag.DOUBLE_YELLOW:
				return normal * DOUBLE_PACE
			Flag.YELLOW:
				return normal * YELLOW_PACE
	return INF

## The flag covers its whole sector, but the computer drivers only need to lift on the way to
## whatever caused it: slowing the whole third of a lap bunches the field into each other.
func _near_incident(sector: int, s: float) -> bool:
	var known := false
	for i: int in _cases:
		if sector_of(cars[i].s) != sector:
			continue
		known = true
		var ahead := fposmod(cars[i].s - s + 60.0, track.length)
		if ahead < 450.0:
			return true
	return not known

## Behind the Safety Car: how fast car `i` should go to take up its place, or a huge number.
func queue_speed(i: int) -> float:
	if phase != Phase.SC and phase != Phase.RED:
		return INF
	var car: FormulaCarController = cars[i]
	var gap := INF
	var lead_speed := 0.0
	if safety_car.active and safety_car.leading:
		var to_sc := fposmod(safety_car.s - car.s, track.length)
		if to_sc < gap:
			gap = to_sc
			lead_speed = safety_car.speed
	var front := car_ahead(i)
	if front >= 0:
		var to_car := fposmod(cars[front].s - car.s, track.length)
		if to_car < gap:
			gap = to_car
			lead_speed = cars[front].speed()
	if gap == INF:
		return INF
	# The leader with the Safety Car gone in backs the field up, then goes near the line.
	if safety_car.coming_in and not safety_car.active and i == _leader():
		return 30.0 if fposmod(track.length - car.s, track.length) > 250.0 else INF
	return maxf(lead_speed + (gap - QUEUE_GAP) * 0.45, 0.0)

## True when car `i` must not go by the one in front.
func no_passing(i: int) -> bool:
	if rules == Rules.OFF:
		return false
	if phase != Phase.GREEN:
		return true
	return flags[sector_of(cars[i].s)] != Flag.NONE

## Cars that count for queueing and passing: running, on the circuit, not in the pits.
func _running(i: int) -> bool:
	var car: FormulaCarController = cars[i]
	var d: Dictionary = director.info[i]
	return not d["dnf"] and not d["finished"] and not _removed.has(i) and car.pit_state == PitSystem.State.NONE

## The nearest running car up the road, or -1.
func car_ahead(i: int) -> int:
	var best := -1
	var gap := track.length * 0.5
	for k in cars.size():
		if k == i or not _running(k) or _cases.has(k):
			continue
		var to := fposmod(cars[k].s - cars[i].s, track.length)
		if to > 0.0 and to < gap:
			gap = to
			best = k
	return best

func _leader() -> int:
	for i: int in director.order():
		if _running(i) and not _cases.has(i):
			return i
	return -1

## Running cars behind the Safety Car, in road order from the front.
func queue() -> Array:
	var out: Array = []
	for i in cars.size():
		if _running(i) and not _cases.has(i):
			out.append(i)
	out.sort_custom(func(a: int, b: int) -> bool:
		return fposmod(safety_car.s - cars[a].s, track.length) < fposmod(safety_car.s - cars[b].s, track.length))
	return out

func queue_formed() -> bool:
	var line := queue()
	if line.is_empty() or not safety_car.active or not safety_car.leading:
		return false
	var front := safety_car.s
	for i: int in line:
		var gap := fposmod(front - cars[i].s, track.length)
		if gap > MAX_GAP:
			return false
		front = cars[i].s
	return true

func warnings_given(i: int) -> int:
	return _warnings[i]

func penalty_total(i: int) -> float:
	return _given[i]

func penalty_pending(i: int) -> float:
	return _pending[i]

# ------------------------------------------------------------------ telling

func _say(key: String, car: int = -1, value: float = 0.0) -> void:
	log.append([key, car])
	said.emit(key, car, value)

func penalise(i: int, seconds: float, key: String) -> void:
	if director.info[i]["finished"]:
		return
	_pending[i] += seconds
	_given[i] += seconds
	_say(key, i, seconds)

## The car took a knock: what it does in the next moments is not all its own doing.
func note_contact(i: int) -> void:
	_pushed[i] = PUSH_MEMORY

## Forget everything that was going on with a car that has been taken away.
func forget(i: int) -> void:
	_cases.erase(i)
	_removed[i] = true

# ------------------------------------------------------------------ contacts

## Fault is only given where it is plain: a car run into from behind, or a car driven into by
## one that has just come back on to the road.  Anything else is a racing incident.
func on_contact(hit: Dictionary) -> void:
	var i := cars.find(hit["a"])
	var k := cars.find(hit["b"])
	if i < 0 or k < 0:
		return
	var fault := _fault(i, k, float(hit["approach"]))
	note_contact(i)
	note_contact(k)
	if fault >= 0 and rules == Rules.FULL:
		var victim := k if fault == i else i
		var hard: bool = float(hit["approach"]) >= HARD_HIT or director.info[victim]["dnf"]
		penalise(fault, 10.0 if hard else 5.0, "pen_collision")
		_pushed[fault] = PUSH_MEMORY

func _fault(i: int, k: int, approach: float) -> int:
	if approach < LIGHT_HIT or director.race_time < SETTLE:
		return -1
	for pair: Array in [[i, k], [k, i]]:
		var from: int = pair[0]
		var to: int = pair[1]
		if _rejoined[from] > 0.0 and _rejoined[to] <= 0.0:
			return from
		var rear: FormulaCarController = cars[from]
		var front: FormulaCarController = cars[to]
		var between := front.position - rear.position
		var along := between.dot(rear.forward())
		var across := absf(between.dot(rear.side()))
		# Nose into tail: behind, in line, and the one closing is the one going faster.
		if along > 3.4 and across < 1.3 and rear.forward().dot(front.forward()) > 0.9 \
				and rear.speed() > front.speed() + LIGHT_HIT * 0.6 and _pushed[from] <= 0.0 and not front.spinning:
			return from
	return -1

# ------------------------------------------------------------------ the tick

## Host only.
func update(dt: float, authority: bool) -> void:
	if not authority:
		return
	if director.state == "lights":
		_watch_start()
		return
	if director.state != "racing" and director.state != "finished":
		return
	_phase_time += dt
	for i in cars.size():
		_pushed[i] = maxf(_pushed[i] - dt, 0.0)
		_rejoined[i] = maxf(_rejoined[i] - dt, 0.0)
		if rules != Rules.OFF:
			_watch_limits(i, dt)
		_watch_pits(i)
		_watch_finish(i)
	if rules == Rules.OFF:
		return
	_watch_incidents(dt)
	_update_flags(dt)
	_update_phase(dt)
	_watch_passing()
	_watch_blue()

## With all the lamps lit, a fresh stab of throttle before they go out is a jumped start.
func _watch_start() -> void:
	if rules != Rules.FULL or director.lights < 5:
		for i in cars.size():
			_launched[i] = cars[i].throttle > 0.3
		return
	for i in cars.size():
		var car: FormulaCarController = cars[i]
		var up := car.throttle > 0.7
		if up and not bool(_launched.get(i, false)) and car.brake < 0.3 and not car.direct_steer:
			penalise(i, 5.0, "pen_jump_start")
		_launched[i] = car.throttle > 0.3

func _on_road(car: FormulaCarController) -> bool:
	return absf(car.lateral) < track.half_width + 0.5

## The pit road and its mouth are no part of the circuit.
func _off_the_circuit(car: FormulaCarController) -> bool:
	return car.pit_state != PitSystem.State.NONE or track.in_pit_lane(car.s, car.lateral)

## All four wheels past the white line, without losing by it: a warning, and the lap is gone.
func _watch_limits(i: int, dt: float) -> void:
	var car: FormulaCarController = cars[i]
	var out := absf(car.lateral) > track.half_width + OFF_EDGE and not _off_the_circuit(car) and not car.air
	if out:
		if _off[i] == null:
			_off[i] = {"time": 0.0, "speed": car.speed(), "slowest": car.speed(), "pushed": _pushed[i] > 0.0 or car.spinning}
		var spell: Dictionary = _off[i]
		spell["time"] += dt
		spell["slowest"] = minf(spell["slowest"], car.speed())
		if _pushed[i] > 0.0 or car.spinning:
			spell["pushed"] = true
		return
	if _off[i] == null:
		return
	var spell: Dictionary = _off[i]
	_off[i] = null
	_rejoined[i] = 2.0
	var gained: bool = spell["time"] > 0.25 and spell["time"] < 5.0 and spell["speed"] > 25.0 \
			and spell["slowest"] > spell["speed"] * 0.9 and not spell["pushed"] and director.race_time > SETTLE
	if not gained or director.info[i]["finished"]:
		return
	director.info[i]["invalid"] = true
	_warnings[i] += 1
	_strikes[i] += 1
	if rules == Rules.FULL and _strikes[i] >= LIMIT_WARNINGS:
		_strikes[i] = 0
		penalise(i, 5.0, "pen_track_limits")
	else:
		_say("warn_track_limits", i, _strikes[i])

func _watch_pits(i: int) -> void:
	var car: FormulaCarController = cars[i]
	var u := track.pit_u(car.s)
	var before := _last_u[i]
	_last_u[i] = u
	if car.pit_state == PitSystem.State.ENTRY and rules == Rules.FULL and before >= 0.0 and before < TrackGenerator.PIT_LIMIT \
			and u >= TrackGenerator.PIT_LIMIT and u - before < 12.0 and car.speed() > TrackGenerator.PIT_SPEED + 5.0 / 3.6:
		penalise(i, 5.0, "pen_pit_speed")
	# Time owed is served standing still, before anybody touches the car.
	if car.pit_state == PitSystem.State.SERVICE:
		if not _served.has(i) and _pending[i] > 0.0:
			_served[i] = true
			car.pit_timer += _pending[i]
			_say("pen_served", i, _pending[i])
			_pending[i] = 0.0
	else:
		_served.erase(i)

func _watch_finish(i: int) -> void:
	var d: Dictionary = director.info[i]
	if d["finished"] and _pending[i] > 0.0:
		d["time"] = float(d["raw_time"]) + _pending[i]
		_say("pen_added", i, _pending[i])
		_pending[i] = 0.0

## Who is in trouble, and for how long.
func _watch_incidents(dt: float) -> void:
	if director.race_time < SETTLE:
		return
	for i in cars.size():
		var car: FormulaCarController = cars[i]
		var d: Dictionary = director.info[i]
		if _removed.has(i):
			# A car put back on the road by the marshals is part of the race again.
			if not d["dnf"] and car.speed() > SLOW:
				_removed.erase(i)
			continue
		var turned := absf(car.forward().dot(track.tangent[car.idx])) < 0.5 or car.forward().dot(track.tangent[car.idx]) < -0.5
		var trouble: bool = not d["finished"] and not _off_the_circuit(car) \
				and absf(car.lateral) < track.half_width + 4.0 \
				and (_crawling(i) or car.spinning or car.air or (turned and car.speed() < 30.0))
		# Held up in a queue is not being in trouble.
		if trouble and neutral() and car.speed() > 3.0 and not car.spinning and not turned:
			trouble = false
		if not trouble:
			_cases.erase(i)
			continue
		if not _cases.has(i):
			_cases[i] = {"time": 0.0, "stopped": 0.0, "on_road": false}
		var case_: Dictionary = _cases[i]
		case_["time"] += dt
		case_["stopped"] = case_["stopped"] + dt if car.speed() < 3.0 else 0.0
		case_["on_road"] = _on_road(car)
		var limit := GHOST_CLEAR if full_ghost else CLEAR_STRANDED
		if case_["stopped"] > limit and (neutral() or full_ghost or not case_["on_road"]):
			_take_away(i)
	_debris_on_road = 0
	if debris != null and debris.active_count() > 0:
		for piece: Dictionary in debris.hazards():
			if absf(float(piece["lateral"])) < track.half_width:
				_debris_on_road += 1

## Slow for where it is.  A hairpin taken at 40 km/h, or a queue into one, is just racing.
func _crawling(i: int) -> bool:
	var car: FormulaCarController = cars[i]
	var speed := car.speed()
	if speed >= minf(SLOW, track.line_speed[car.idx] * 0.6):
		return false
	if speed < 4.0:
		return true
	for k in cars.size():
		var other: FormulaCarController = cars[k]
		var gap := fposmod(other.s - car.s, track.length)
		if k != i and gap > 0.0 and gap < 25.0 and other.speed() < SLOW + 6.0 and not other.spinning:
			return false
	return true

## Marshals get a stranded car out of the way: one that can still drive is pushed on to the
## verge, from where it may rejoin, a wreck is taken off the circuit.
func _take_away(i: int) -> void:
	var car: FormulaCarController = cars[i]
	_cases.erase(i)
	_removed[i] = true
	if director.info[i]["dnf"] or car.wrecked or car.overturned():
		if not director.info[i]["dnf"]:
			director.retire(i)
		var at := track.point_at(car.s, signf(car.lateral + 0.001) * (track.half_width + 40.0))
		car.place(at + Vector3(0.0, -6.0, 0.0), car.yaw)
		car.ghost = true
		car.visible = false
	else:
		var side := 1.0 if car.lateral >= 0.0 else -1.0
		var wall: float = (track.wall_right if side > 0.0 else track.wall_left)[car.idx]
		var lateral := side * minf(track.half_width + 2.2, wall - 1.3)
		car.place(track.point_at(car.s, lateral), track.yaw_at(car.s))
		car.lateral = lateral
		car.recover_timer = 3.0      # nobody drives into it while it gets going again
	_say("car_removed", i)

func _update_flags(dt: float) -> void:
	var wanted := [0, 0, 0]
	var counted := [0, 0, 0]
	for i: int in _cases:
		var case_: Dictionary = _cases[i]
		if case_["time"] < SPIN_HOLD:
			continue
		var sector := sector_of(cars[i].s)
		counted[sector] += 1 if case_["on_road"] else 0
		wanted[sector] = maxi(wanted[sector], Flag.DOUBLE_YELLOW if counted[sector] >= 2 else Flag.YELLOW)
	for sector in 3:
		if wanted[sector] >= flags[sector]:
			_quiet[sector] = 0.0
			if wanted[sector] > flags[sector]:
				flags[sector] = wanted[sector]
				_say("flag_double_yellow" if wanted[sector] == Flag.DOUBLE_YELLOW else "flag_yellow", -1, sector + 1)
			continue
		_quiet[sector] += dt
		if _quiet[sector] >= CLEAR_HOLD:
			flags[sector] = wanted[sector]
			if flags[sector] == Flag.NONE and phase == Phase.GREEN:
				_say("flag_green", -1, sector + 1)

## Cars stopped on the road, and whether any two of them are one accident.
func _wreckage() -> Dictionary:
	var stopped: Array = []
	var longest := 0.0
	for i: int in _cases:
		if _cases[i]["on_road"] and _cases[i]["stopped"] > 1.0:
			stopped.append(cars[i])
			longest = maxf(longest, _cases[i]["stopped"])
	var pile := false
	var blocked := 0
	for a: FormulaCarController in stopped:
		var near := 0
		for b: FormulaCarController in stopped:
			var apart := absf(fposmod(a.s - b.s + track.length * 0.5, track.length) - track.length * 0.5)
			if apart < CRASH_SPREAD:
				near += 1
		pile = pile or near >= 2
		blocked = maxi(blocked, near)
	return {"stopped": stopped.size(), "longest": longest, "pile": pile, "blocked": blocked}

func _last_lap() -> bool:
	var leader := _leader()
	return leader >= 0 and int(director.info[leader]["completed"]) >= director.total_laps - 1

func _sc_allowed() -> bool:
	@warning_ignore("integer_division")
	var most := 1 if director.total_laps <= 5 else 1 + director.total_laps / 20
	return sc_setting != SafetyCar.OFF and not full_ghost and _sc_used < most and not _last_lap() and director.winner_time < 0.0

func _vsc_allowed() -> bool:
	return sc_setting != SafetyCar.OFF and not full_ghost and not _last_lap() and director.winner_time < 0.0

func _set_phase(next: int) -> void:
	phase = next
	_phase_time = 0.0

func _update_phase(dt: float) -> void:
	var state := _wreckage()
	match phase:
		Phase.GREEN:
			# Road shut: three or more stopped together across it.
			if int(state["blocked"]) >= 3 and _sc_allowed():
				_deploy(Phase.RED)
			elif state["pile"] and _sc_allowed() and (sc_setting == SafetyCar.NORMAL or int(state["blocked"]) >= 3):
				_deploy(Phase.SC)
			elif (float(state["longest"]) > STUCK_VSC or _debris_on_road >= 6) and _vsc_allowed():
				_set_phase(Phase.VSC)
				delta.fill(0.0)
				_say("vsc_out")
		Phase.VSC:
			_track_delta(dt)
			if state["pile"] and _sc_allowed() and sc_setting == SafetyCar.NORMAL:
				_deploy(Phase.SC)
				return
			if _phase_time > 4.0:
				_clear_debris()
			if _phase_time > VSC_MIN and int(state["stopped"]) == 0 and flags == [0, 0, 0]:
				_set_phase(Phase.GREEN)
				_say("vsc_end")
				_say("flag_green")
				_judge_delta()
		Phase.SC, Phase.RED:
			_drive_safety_car(dt)

## A big accident, whether or not the cars are standing where they can be seen (tests).
func force_crash(s: float) -> void:
	if phase == Phase.GREEN and _sc_allowed():
		_deploy(Phase.SC)
	elif phase == Phase.GREEN and _vsc_allowed():
		_set_phase(Phase.VSC)
		delta.fill(0.0)
		_say("vsc_out")
	else:
		flags[sector_of(s)] = Flag.DOUBLE_YELLOW
		_quiet[sector_of(s)] = -3.0
		_say("flag_double_yellow", -1, sector_of(s) + 1)

func _deploy(next: int) -> void:
	_set_phase(next)
	_sc_used += 1
	safety_car = Pace.new()
	safety_car.lights = true
	_say("flag_red" if next == Phase.RED else "sc_out")

## The pit road, joined ahead of the leader.
func _drive_safety_car(dt: float) -> void:
	if _phase_time > 4.0:
		_clear_debris()
	var sc := safety_car
	var leader := _leader()
	if leader < 0:
		_end_neutral()
		return
	var exit_s := track.pit_s(TrackGenerator.PIT_LENGTH)
	if not sc.active and not sc.coming_in:
		# Waits at the pit exit for the leader to come round, then pulls out ahead.
		var away := fposmod(exit_s - cars[leader].s, track.length)
		if away < 220.0 and away > 40.0:
			sc.active = true
			sc.leading = true
			sc.s = exit_s
			sc.lateral = track.line[track.index_at(exit_s)]
			sc.speed = 20.0
		return
	if sc.active:
		var normal := maxf(track.line_speed[track.index_at(sc.s + 25.0)], 20.0)
		var want := minf(normal * SC_CORNER, SC_SPEED)
		# Waits for a leader who has fallen back.
		var behind := fposmod(sc.s - cars[leader].s, track.length)
		if behind > 60.0 and behind < track.length * 0.5:
			want = minf(want, 30.0)
		sc.speed = move_toward(sc.speed, want, dt * 9.0)
		sc.s = fposmod(sc.s + sc.speed * dt, track.length)
		sc.driven += sc.speed * dt
		if not sc.coming_in:
			sc.lateral = move_toward(sc.lateral, track.line[track.index_at(sc.s)], dt * 3.0)
			var due := queue_formed() and int(_wreckage()["stopped"]) == 0 and sc.driven > track.length * 0.5
			# Never held out for ever, whatever a driver does at the back.
			if due or sc.driven > track.length * 2.6:
				# Announced with most of a lap still to run.
				var to_pit := fposmod(track.pit_start - sc.s, track.length)
				if to_pit > track.length * 0.45:
					sc.coming_in = true
					sc.lights = false
					_say("sc_in")
		else:
			# Off down the pit road.
			var u := track.pit_u(sc.s)
			if u < TrackGenerator.PIT_LENGTH * 0.5:
				sc.leading = false
				sc.lateral = move_toward(sc.lateral, track.pit_lateral(TrackGenerator.PIT_DRIVE_OFFSET), dt * 8.0)
				if u > TrackGenerator.PIT_TAPER + 30.0:
					sc.active = false
					for i in cars.size():
						_last_s[i] = cars[i].s
			else:
				sc.lateral = move_toward(sc.lateral, track.pit_side * (track.half_width - 2.0), dt * 2.0)
		return
	# Green as the leader takes the line; each car is free once it has crossed it too.
	var lead: FormulaCarController = cars[leader]
	if lead.s < _last_s[leader] - track.length * 0.5:
		_end_neutral()
	for i in cars.size():
		_last_s[i] = cars[i].s

func _end_neutral() -> void:
	safety_car.active = false
	safety_car.lights = false
	safety_car.leading = false
	_set_phase(Phase.GREEN)
	flags = [0, 0, 0]
	_say("flag_green")

func _clear_debris() -> void:
	if debris != null and debris.active_count() > 0:
		debris.clear()

## Seconds in hand against the VSC pace.
func _track_delta(dt: float) -> void:
	for i in cars.size():
		if not _running(i):
			continue
		var car: FormulaCarController = cars[i]
		var target := maxf(track.line_speed[car.idx], 20.0) * lerpf(1.0, VSC_PACE, clampf(_phase_time / EASE_IN, 0.0, 1.0))
		delta[i] = clampf(delta[i] + (target - car.speed()) / target * dt, -20.0, 20.0)

## Ending the VSC well inside the delta costs time.
func _judge_delta() -> void:
	for i in cars.size():
		if rules == Rules.FULL and _running(i) and delta[i] < -1.5:
			penalise(i, 5.0, "pen_vsc")
	delta.fill(0.0)

## Going by another car under a yellow or behind the Safety Car.
func _watch_passing() -> void:
	for i in cars.size():
		var before: int = _ahead[i]
		var now := car_ahead(i) if _running(i) else -1
		_ahead[i] = now
		if rules != Rules.FULL or before < 0 or before == now or not _running(i) or not _running(before):
			continue
		var car: FormulaCarController = cars[i]
		var was: FormulaCarController = cars[before]
		var gap := fposmod(was.s - car.s + track.length * 0.5, track.length) - track.length * 0.5
		if gap > -CAR_LENGTH or gap < -60.0 or director.race_time < SETTLE:
			continue
		# Passing one that has slowed right down, spun or pulled over is allowed.
		if was.speed() < 15.0 or was.spinning or was.ghost or was.recover_timer > 0.0 or _cases.has(before) or _pushed[before] > 0.0:
			continue
		if phase == Phase.SC or phase == Phase.RED:
			penalise(i, 10.0, "pen_pass_sc")
		elif phase == Phase.GREEN and flags[sector_of(car.s)] != Flag.NONE and _quiet[sector_of(car.s)] == 0.0:
			penalise(i, 5.0, "pen_pass_yellow")

## A leader coming up to lap someone: that driver is shown blue.
func _watch_blue() -> void:
	for i in cars.size():
		var shown := 0
		if _running(i) and phase == Phase.GREEN and director.race_time > SETTLE:
			for k in cars.size():
				if k == i or not _running(k):
					continue
				# Until the one lapping is clean past, not just level.
				var back := fposmod(cars[i].s - cars[k].s, track.length)
				if (back < 45.0 or back > track.length - BLUE_CLEAR) and director.progress(k) - director.progress(i) > track.length * 0.6:
					shown = 1
					lapper[i] = k
					break
		if shown == 1 and blue[i] == 0:
			_say("flag_blue", i)
		blue[i] = shown

# ------------------------------------------------------------------ network

func write(out: StreamPeerBuffer) -> void:
	out.put_u8(phase)
	for sector in 3:
		out.put_u8(flags[sector])
	out.put_u8((1 if safety_car.active else 0) | (2 if safety_car.leading else 0) | (4 if safety_car.lights else 0) | (8 if safety_car.coming_in else 0))
	out.put_float(safety_car.s)
	out.put_float(safety_car.lateral)
	out.put_float(safety_car.speed)
	for i in cars.size():
		out.put_u8(int(minf(_pending[i], 255.0)))
		out.put_8(int(clampf(delta[i] * 10.0, -127.0, 127.0)))
		out.put_u8(blue[i])

func read(from: StreamPeerBuffer) -> void:
	phase = from.get_u8()
	for sector in 3:
		flags[sector] = from.get_u8()
	var bits := from.get_u8()
	safety_car.active = bits & 1 != 0
	safety_car.leading = bits & 2 != 0
	safety_car.lights = bits & 4 != 0
	safety_car.coming_in = bits & 8 != 0
	safety_car.s = from.get_float()
	safety_car.lateral = from.get_float()
	safety_car.speed = from.get_float()
	for i in cars.size():
		_pending[i] = from.get_u8()
		delta[i] = from.get_8() * 0.1
		blue[i] = from.get_u8()
