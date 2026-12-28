class_name GhostSystem
extends RefCounted
## Decides which cars pass through other cars: pile-up zones, individual hazards, the
## opening seconds and pit release.  Host only; clients receive the flag.  Barriers stay solid.

const CLUSTER_RADIUS := 14.0
const CLUSTER_SIZE := 3
const ZONE_RADIUS := 20.0
const ZONE_TIME := 4.0
const START_TIME := 5.0
const SETTLE_TIME := 8.0         # slow cars are normal while the field gets away
const LINGER := 1.2              # minimum ghost time after the reason ends
const CLEARANCE := 1.5           # metres of daylight needed before turning solid
const HALF_LENGTH := 2.8
const HALF_WIDTH := 1.0
const SLOW := 12.5               # 45 km/h
const DECEL_WINDOW := 0.15
const CRASH_DROP := 12.0         # m/s lost within the window: no brakes do that

var track: TrackGenerator
var start_ghost := true
var zones: Array[Dictionary] = []   # {pos, s, time}
var _speed: Dictionary = {}       # car index -> [speed at window start, window age]
var _linger: Dictionary = {}
var _off: Dictionary = {}

func _init(generator: TrackGenerator, ghost_start: bool = true) -> void:
	track = generator
	start_ghost = ghost_start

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
	var settled := racing and race_time > SETTLE_TIME
	var hazard: Array[bool] = []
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
		car.ghost_timer = maxf(car.ghost_timer - dt, 0.0)
		if absf(car.lateral) > track.half_width + 1.5:
			_off[i] = 2.5
		else:
			_off[i] = maxf(float(_off.get(i, 0.0)) - dt, 0.0)
		var in_pits := car.pit_state != PitSystem.State.NONE or track.in_pit_lane(car.s, car.lateral)
		var spinning := speed > 4.0 and speed < 60.0 and (absf(atan2(car.vy, maxf(absf(car.vx), 1.0))) > 0.45 or absf(car.yaw_rate) > 1.9)
		var wrong_way := speed > 3.0 and car.vx > 0.0 and car.forward().dot(track.tangent[car.idx]) < -0.3
		var stopped := settled and speed < 4.0
		var rejoining: bool = settled and _off[i] > 0.0 and speed < 25.0
		hazard.append(not in_pits and (spinning or wrong_way or stopped or rejoining))
		# Cluster detection: a troubled car with company.
		# A pack racing hard touches all the time; only real trouble opens a zone: slow,
		# spinning, a violent stop, or a hit that has left the car crawling.
		var troubled := not in_pits and settled and (speed < SLOW or spinning or crashed or (car.hit_timer > 0.0 and speed < 22.0))
		if troubled:
			_detect(cars, car)

	for i in cars.size():
		var car: FormulaCarController = cars[i]
		var reason := hazard[i] or car.ghost_timer > 0.0 or (start_ghost and racing and race_time < START_TIME) or _in_zone(car)
		if reason:
			_linger[i] = LINGER
			car.ghost = true
		elif car.ghost:
			_linger[i] = float(_linger.get(i, 0.0)) - dt
			if _linger[i] <= 0.0 and _clear(cars, car):
				car.ghost = false

func _detect(cars: Array, centre: FormulaCarController) -> void:
	var near := 0
	for other: FormulaCarController in cars:
		if other.pit_state == PitSystem.State.NONE and other.position.distance_squared_to(centre.position) < CLUSTER_RADIUS * CLUSTER_RADIUS:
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
