class_name GhostSystem
extends RefCounted
## Ghost mode: when three or more cars are caught in a pile-up, cars there (and cars about to
## arrive) pass through each other.  Host only; clients receive the flag.  Barriers stay solid.

const CLUSTER_RADIUS := 14.0
const CLUSTER_SIZE := 3
const ZONE_RADIUS := 20.0
const ZONE_TIME := 4.0
const SETTLE_TIME := 8.0         # slow cars are normal while the field gets away
const LINGER := 1.2              # minimum ghost time after the reason ends
const CLEARANCE := 1.5           # metres of daylight needed before turning solid
const HALF_LENGTH := 2.8
const HALF_WIDTH := 1.0
const SLOW := 12.5               # 45 km/h
const DECEL_WINDOW := 0.15
const CRASH_DROP := 12.0         # m/s lost within the window: no brakes do that

var track: TrackGenerator
var enabled := true
var zones: Array[Dictionary] = []   # {pos, s, time}
var _speed: Dictionary = {}       # car index -> [speed at window start, window age]
var _linger: Dictionary = {}

func _init(generator: TrackGenerator, ghost_mode: bool = true) -> void:
	track = generator
	enabled = ghost_mode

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
	var settled := racing and race_time > SETTLE_TIME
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
		if enabled and settled and not in_pits and (speed < SLOW or spinning or crashed or car.hit_timer > 0.0):
			involved.append(car)
	# Only a pile-up opens a zone: at least three cars in trouble close together.
	for car: FormulaCarController in involved:
		_detect(involved, car)

	for i in cars.size():
		var car: FormulaCarController = cars[i]
		if enabled and _in_zone(car):
			_linger[i] = LINGER
			car.ghost = true
		elif car.ghost:
			_linger[i] = float(_linger.get(i, 0.0)) - dt
			if _linger[i] <= 0.0 and _clear(cars, car):
				car.ghost = false

## A car leaving the pits touches nobody until it has daylight around it.  Not ghost mode:
## it looks solid, and it applies whether ghost mode is on or not.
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
