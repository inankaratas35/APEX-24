class_name CrashScenarios
extends RefCounted
## Set pieces for every kind of accident, each at three severities.  Used by the contact
## test (numbers) and by the crash screenshot tool (pictures).

const DT := 1.0 / 60.0
const TYPES := ["rub", "wheel", "wing", "tap", "rear", "climb", "tbone", "scrape", "angle", "head", "debris"]
## Sideways, closing or impact speed in m/s at low, medium and high severity.
const LEVELS := {
	"rub": [0.6, 1.2, 2.0], "wheel": [3.0, 6.0, 11.0], "wing": [2.0, 5.0, 9.0], "tap": [2.0, 4.0, 7.5],
	"rear": [4.0, 10.0, 24.0], "climb": [4.0, 9.0, 19.0], "tbone": [8.0, 16.0, 30.0],
	"scrape": [20.0, 45.0, 75.0], "angle": [20.0, 35.0, 55.0], "head": [12.0, 25.0, 45.0], "debris": [25.0, 50.0, 80.0],
}
const SINGLE := ["scrape", "angle", "head", "debris"]
const BASE_S := 90.0          # the scenes are staged on Strada (track 5), whose straight runs 600 m

static func put(race: Node, car: FormulaCarController, s: float, lateral: float, speed: float) -> void:
	var t: TrackGenerator = race.track
	car.damage.repair()
	car.damage.tick(5.0)
	car.apply_condition()
	car.tyres.fit(TireSet.Compound.MEDIUM)
	car.stop()
	car.gear = 6
	car.idx = t.index_at(s)
	car.place(t.point_at(s, lateral), t.yaw_at(s))
	car.s = s
	car.lateral = lateral
	car.vx = speed
	car.ghost = false
	car.merging = false
	car.direct_steer = false
	car.substeps = FormulaCarController.SUBSTEPS
	car.throttle = 0.0
	car.brake = 0.0
	car.steer_input = 0.0

## Heads left at an angle that closes sideways at `sideways` m/s, as steering would.  The
## car turns about the part `ahead` metres in front of its middle, so that part starts
## where it was put.
static func veer(car: FormulaCarController, sideways: float, ahead: float) -> void:
	var angle := atan(sideways / maxf(car.vx, 1.0))
	car.position += car.side() * ahead * sin(angle)
	car.yaw += angle

## Everything not in the scene is parked far away and left alone.
static func park(race: Node, cars: Array) -> void:
	var t: TrackGenerator = race.track
	for i in race.cars.size():
		if not cars.has(race.cars[i]):
			put(race, race.cars[i], fposmod(t.length * 0.5 + i * 12.0, t.length), 0.0, 0.0)
		race.ais[i] = null

## `a` is the car hit (or alone), `b` the one doing the hitting.
static func setup(race: Node, type: String, level: int) -> Dictionary:
	var t: TrackGenerator = race.track
	var v: float = LEVELS[type][level]
	var a: FormulaCarController = race.cars[race.local_index]
	var b: FormulaCarController = race.cars[(race.local_index + 1) % race.cars.size()]
	var cars: Array = [a] if SINGLE.has(type) else [a, b]
	park(race, cars)
	race.track_debris.clear()
	race.contacts.reset()
	# The pit lane is on one side; walls are tried on the other.
	var side := -t.pit_side
	match type:
		"rub":
			put(race, a, BASE_S, -1.1, 45.0)
			put(race, b, BASE_S, 0.95, 45.0)
			veer(b, v, 1.8)
		"wheel":
			put(race, a, BASE_S, -1.2, 55.0)
			put(race, b, BASE_S + 0.3, 1.0, 55.0)
			veer(b, v, 1.8)
		"wing":
			# The attacker's wing tip sweeps across the rear tyre from the side.
			put(race, a, BASE_S, -1.2, 50.0)
			put(race, b, BASE_S - 4.5, 0.95, 50.0)
			veer(b, v, 2.55)
		"tap":
			# Front wheel against the inside of a rear wheel.
			put(race, a, BASE_S, -1.1, 45.0)
			put(race, b, BASE_S - 3.42, 1.02, 45.0)
			veer(b, v, 1.8)
		"rear":
			put(race, a, BASE_S, 0.0, 30.0)
			put(race, b, BASE_S - 5.9, 0.0, 30.0 + v)
		"climb":
			# Offset so the wing passes outside and tyre meets tyre from behind.
			put(race, a, BASE_S, -0.9, 40.0)
			put(race, b, BASE_S - 5.2, 0.86, 40.0 + v)
		"tbone":
			put(race, a, BASE_S, -1.0, 8.0)
			put(race, b, BASE_S + 0.4, 3.4, 0.0)
			b.yaw = a.yaw + PI * 0.5
			b.vx = v
		"scrape", "angle", "head":
			var limits := t.lateral_limits(t.index_at(BASE_S), 0.0)
			var edge := limits.y if side > 0.0 else -limits.x
			var degrees: float = {"scrape": 4.0, "angle": 28.0, "head": 80.0}[type]
			var room: float = {"scrape": 0.15, "angle": 1.2, "head": 3.5}[type]
			put(race, a, BASE_S, side * (edge - room), v)
			a.yaw -= side * deg_to_rad(degrees)
		"debris":
			put(race, a, BASE_S, 0.0, v)
			var litter := race.cars[(race.local_index + 2) % race.cars.size()] as FormulaCarController
			put(race, litter, BASE_S + 12.0, 0.0, 0.0)
			var piece: Dictionary = race.track_debris.spawn(DamageModel.Zone.FRONT_WING_R, litter)
			var body := race.track_debris.slots[piece["slot"]]["body"] as RigidBody3D
			body.global_position = t.point_at(BASE_S + 12.0, 0.0) + Vector3.UP * 0.15
			body.linear_velocity = Vector3.ZERO
			body.angular_velocity = Vector3.ZERO
			put(race, litter, fposmod(t.length * 0.5, t.length), 0.0, 0.0)
	var info := {"type": type, "level": level, "a": a, "b": b, "cars": cars, "frames": 0, "height": 0.0, "roll": 0.0,
		"momentum_error": 0.0, "energy_gain": 0.0, "launches": {}, "start": {}}
	for car: FormulaCarController in cars:
		info["start"][car] = {"speed": car.speed(), "yaw": car.yaw, "loss": car.damage.total_loss()}
		info["launches"][car] = car.launches
		info["spin_" + str(car.get_instance_id())] = 0.0
		info["turned_" + str(car.get_instance_id())] = 0.0
		info["yaw_" + str(car.get_instance_id())] = car.yaw
	return info

## One frame: hands off the wheel, a light throttle.
static func step(race: Node, info: Dictionary) -> void:
	var cars: Array = info["cars"]
	# Having hit something, the attacker straightens up again.
	if info["type"] in ["rub", "wheel", "wing", "tap"]:
		var attacker: FormulaCarController = info["b"]
		info["touched"] = info.get("touched", false) or attacker.rubbing > 0.0 or (info["a"] as FormulaCarController).rubbing > 0.0
		if info["touched"] and not attacker.spinning:
			attacker.yaw = rotate_toward(attacker.yaw, race.track.yaw_at(attacker.s), 0.6 * DT)
	for car: FormulaCarController in cars:
		car.throttle = 0.15 if car.speed() > 5.0 and not info["type"] in ["head", "tbone"] else 0.0
		car.brake = 0.0
		car.steer_input = 0.0
		car.step(DT)
	if cars.size() > 1:
		var before := Vector3.ZERO
		var energy := 0.0
		for car: FormulaCarController in cars:
			before += car.velocity()
			energy += _energy(car)
		race._collide([race.cars.find(cars[0]), race.cars.find(cars[1])], true)
		var after := Vector3.ZERO
		var energy_after := 0.0
		for car: FormulaCarController in cars:
			after += car.velocity()
			energy_after += _energy(car)
		info["momentum_error"] = maxf(info["momentum_error"], Vector2(after.x - before.x, after.z - before.z).length())
		info["energy_gain"] = maxf(info["energy_gain"], energy_after - energy)
	race.track_debris.step(DT, cars)
	info["frames"] += 1
	for car: FormulaCarController in cars:
		var ground: float = race.track.surface_height(car.position, car.idx)
		info["height"] = maxf(info["height"], car.position.y - ground)
		if car.air:
			info["roll"] = maxf(info["roll"], absf(rad_to_deg(car.air_roll)))
		# Total turning since the start, so a full spin reads as 360 and not as nothing.
		var id := str(car.get_instance_id())
		info["turned_" + id] += rad_to_deg(angle_difference(info["yaw_" + id], car.yaw))
		info["yaw_" + id] = car.yaw
		info["spin_" + id] = maxf(info["spin_" + id], absf(info["turned_" + id]))

## Motion energy per unit mass, turning included.
static func _energy(car: FormulaCarController) -> float:
	return car.velocity().length_squared() + car.yaw_rate * car.yaw_rate * FormulaCarController.INERTIA / FormulaCarController.MASS

static func report(info: Dictionary) -> Dictionary:
	var out := {"height": info["height"], "roll": info["roll"], "momentum_error": info["momentum_error"], "energy_gain": info["energy_gain"]}
	for name in ["a", "b"]:
		var car: FormulaCarController = info[name]
		if not info["cars"].has(car):
			out["loss_" + name] = 0.0
			out["turn_" + name] = 0.0
			out["damage_" + name] = 0.0
			out["speed_" + name] = 0.0
			out["air_" + name] = 0
			continue
		var start: Dictionary = info["start"][car]
		out["loss_" + name] = float(start["speed"]) - car.speed()
		out["speed_" + name] = car.speed()
		out["turn_" + name] = info["spin_" + str(car.get_instance_id())]
		out["damage_" + name] = car.damage.total_loss() - float(start["loss"])
		out["air_" + name] = car.launches - int(info["launches"][car])
	return out
