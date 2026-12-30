class_name SmartGhostDirector
extends RefCounted
## Decides who passes through whom.  SMART catches a car about to ram another one and ghosts
## only that car, and ghosts a blockage of three or more cars; PILEUP keeps just the second
## part; OFF is full contact; FULL is no contact at all, for which nothing needs flagging.
## Host only; clients receive the flags.  Barriers stay solid under every rule.

# New rules go last: the number is what a room's settings carry.
enum Rule { SMART, PILEUP, OFF, FULL }

const CLUSTER_RADIUS := 14.0
const CLUSTER_SIZE := 3
const ZONE_RADIUS := 20.0
const ZONE_TIME := 4.0
const GRACE := 4.0               # slow cars are normal while the field gets away
const RAM_ARM := 3.0             # race time before the rammer detector works
const RAM_CLOSING := 55.0 / 3.6  # m/s faster than the car ahead
const RAM_TTC := 0.75
const RAM_GHOST := 3.0
const BRAKING := 0.35            # pedal that counts as really braking
const LINGER := 1.2              # minimum ghost time after the reason ends
const CLEARANCE := 1.5           # metres of daylight needed before turning solid
const HALF_LENGTH := 2.8
const HALF_WIDTH := 1.0
const SLOW := 35.0 / 3.6
const DECEL_WINDOW := 0.15
const CRASH_DROP := 12.0         # m/s lost within the window: no brakes do that

var track: TrackGenerator
var rule: int = Rule.SMART
var rams := 0                     # rammers caught, for tests and statistics
var zones: Array[Dictionary] = []   # {pos, s, time}
var _speed: Dictionary = {}       # car index -> [speed at window start, window age]
var _linger: Dictionary = {}

func _init(generator: TrackGenerator, ghost_rule: int = Rule.SMART) -> void:
	track = generator
	rule = ghost_rule

## Bounding boxes, seen from above, at least `margin` apart.
static func separated(a: FormulaCarController, b: FormulaCarController, margin: float) -> bool:
	var between := b.position - a.position
	if absf(between.y) > 2.5:
		return true
	var reach := HALF_LENGTH * 2.0 + margin + 0.5
	if between.x * between.x + between.z * between.z > reach * reach:
		return true
	var axes := [a.forward(), a.side(), b.forward(), b.side()]
	for axis: Vector3 in axes:
		var extent := 0.0
		for car: FormulaCarController in [a, b]:
			extent += absf(axis.dot(car.forward())) * HALF_LENGTH + absf(axis.dot(car.side())) * HALF_WIDTH
		if absf(axis.dot(between)) - extent > margin:
			return true
	return false

func update(cars: Array, dt: float, racing: bool, race_time: float) -> void:
	for zone in zones:
		zone["time"] -= dt
	zones = zones.filter(func(z: Dictionary) -> bool: return z["time"] > 0.0)
	# Off the line nobody is ghosted: slow cars are normal while the field gets away.
	var settled := racing and race_time > GRACE
	var involved: Array = []
	for i in cars.size():
		var car: FormulaCarController = cars[i]
		var speed := car.speed()
		var window: Array = _speed.get(i, [speed, 0.0])
		var crashed: bool = float(window[0]) - speed > CRASH_DROP
		window[1] += dt
		if window[1] >= DECEL_WINDOW or crashed:
			window = [speed, 0.0]
		_speed[i] = window
		car.hit_timer = maxf(car.hit_timer - dt, 0.0)
		_update_merge(cars, car, dt)
		var in_pits := car.pit_state != PitSystem.State.NONE or track.in_pit_lane(car.s, car.lateral)
		var spinning := speed > 4.0 and speed < 60.0 and (absf(atan2(car.vy, maxf(absf(car.vx), 1.0))) > 0.45 or absf(car.yaw_rate) > 1.9)
		if protects() and settled and not in_pits and (speed < SLOW or spinning or crashed or car.hit_timer > 0.0):
			involved.append(car)
	# Only a pile-up opens a zone: at least three cars in trouble close together.
	for car: FormulaCarController in involved:
		_detect(involved, car)
	if rule == Rule.SMART and racing and race_time > RAM_ARM:
		_catch_rammers(cars)

	for i in cars.size():
		var car: FormulaCarController = cars[i]
		car.troll_timer = maxf(car.troll_timer - dt, 0.0)
		car.recover_timer = maxf(car.recover_timer - dt, 0.0)
		# A car just put back on its wheels is a ghost under every rule.
		if car.recover_timer > 0.0 or (protects() and (car.troll_timer > 0.0 or _in_zone(car))):
			_linger[i] = LINGER
			car.ghost = true
		elif car.ghost:
			_linger[i] = float(_linger.get(i, 0.0)) - dt
			if _linger[i] <= 0.0 and _clear(cars, car):
				car.ghost = false

## True for the rules that turn particular cars into ghosts.
func protects() -> bool:
	return rule == Rule.SMART or rule == Rule.PILEUP

## A car closing far too fast, too late to stop and not trying to, passes through instead.
## Only that car turns ghost: the one it was about to hit stays solid for everybody else.
func _catch_rammers(cars: Array) -> void:
	# Nearly every pair of the field is nowhere near a hit: those are thrown out on plain
	# vectors, so the full prediction runs for a handful at most.
	var count := cars.size()
	var positions := PackedVector3Array()
	var velocities := PackedVector3Array()
	positions.resize(count)
	velocities.resize(count)
	for i in count:
		var car: FormulaCarController = cars[i]
		positions[i] = car.position
		velocities[i] = car.velocity()
	var slow := RAM_CLOSING * RAM_CLOSING
	for i in count:
		if velocities[i].length_squared() < slow:
			continue
		var rear: FormulaCarController = cars[i]
		if rear.ghost or rear.pit_state != PitSystem.State.NONE:
			continue
		for k in count:
			if positions[i].distance_squared_to(positions[k]) > 70.0 * 70.0 or velocities[i].distance_squared_to(velocities[k]) < slow:
				continue
			var front: FormulaCarController = cars[k]
			if k == i or front.ghost or front.pit_state != PitSystem.State.NONE:
				continue
			var ttc := time_to_hit(rear, front)
			if ttc < 0.0 or ttc >= RAM_TTC:
				continue
			# Past what the corner allows while the car ahead is slowing or turning for it.
			var diving := rear.speed() > track.line_speed[front.idx] * 1.35 \
				and (front.brake > 0.2 or absf(front.yaw_rate) > 0.25)
			if rear.brake >= BRAKING and not diving:
				continue
			rear.troll_timer = RAM_GHOST
			rear.ghost = true
			rams += 1
			break

## Seconds until `rear` reaches `front` at the present velocities, or -1 when it is not
## closing fast enough or will miss.
static func time_to_hit(rear: FormulaCarController, front: FormulaCarController) -> float:
	var between := front.position - rear.position
	if absf(between.y) > 2.5 or between.length_squared() > 70.0 * 70.0:
		return -1.0
	var heading := rear.velocity().normalized()
	var across := Vector3(-heading.z, 0.0, heading.x)
	var relative := rear.velocity() - front.velocity()
	var closing := relative.dot(heading)
	var gap := between.dot(heading)
	if closing < RAM_CLOSING or gap < 0.0:
		return -1.0
	var time := maxf(gap - HALF_LENGTH * 2.0, 0.0) / closing
	var miss := between.dot(across) - relative.dot(across) * time
	return time if absf(miss) < HALF_WIDTH * 2.0 + 0.3 else -1.0

## A car leaving the pits touches nobody until it has daylight around it.  Not ghost mode:
## it looks solid, and it applies whatever the rule is.
func _update_merge(cars: Array, car: FormulaCarController, dt: float) -> void:
	if not car.merging:
		return
	car.merge_timer -= dt
	if car.merge_timer <= 0.0 and _clear(cars, car):
		car.merging = false

func _detect(involved: Array, centre: FormulaCarController) -> void:
	var near := 0
	for other: FormulaCarController in involved:
		if other.position.distance_squared_to(centre.position) < CLUSTER_RADIUS * CLUSTER_RADIUS:
			near += 1
	if near < CLUSTER_SIZE:
		return
	for zone in zones:
		if (zone["pos"] as Vector3).distance_to(centre.position) < CLUSTER_RADIUS:
			zone["time"] = ZONE_TIME
			return
	zones.append({"pos": centre.position, "s": centre.s, "time": ZONE_TIME})

## Inside a zone, or closing on one too fast to stop.
func _in_zone(car: FormulaCarController) -> bool:
	for zone in zones:
		if car.position.distance_squared_to(zone["pos"]) < ZONE_RADIUS * ZONE_RADIUS:
			return true
		var ahead := fposmod(float(zone["s"]) - car.s, track.length)
		if car.speed() > SLOW and ahead < car.speed() * 1.1 + ZONE_RADIUS:
			return true
	return false

func _clear(cars: Array, car: FormulaCarController) -> bool:
	for other: FormulaCarController in cars:
		if other != car and not separated(car, other, CLEARANCE):
			return false
	return true
