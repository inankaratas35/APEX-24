extends Node
## Parts torn off a car lie on the track as rigid bodies that other cars can hit.
##   godot --headless --path . res://tools/debris_test.tscn

const DT := 1.0 / 60.0

var race: Node
var failures := 0

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

func _physics(seconds: float) -> void:
	for i in int(seconds / DT):
		await get_tree().physics_frame
		race.track_debris.step(DT, [])

## Puts a car on the road at `s`, `lateral` metres off the centre, doing `speed`.
func _put(car: FormulaCarController, s: float, lateral: float, speed: float) -> void:
	var t: TrackGenerator = race.track
	car.idx = t.index_at(s)
	car.place(t.point_at(s, lateral), t.yaw_at(s))
	car.s = s
	car.lateral = lateral
	car.vx = speed
	car.ghost = false

## Everybody else out of the way.
func _park(except: Array) -> void:
	var t: TrackGenerator = race.track
	for i in race.cars.size():
		var car: FormulaCarController = race.cars[i]
		if not except.has(car):
			_put(car, fposmod(t.length * 0.5 + i * 9.0, t.length), 0.0, 0.0)

## Drives `car` in a straight line over the piece in `slot`; returns once it has been hit.
func _drive_over(car: FormulaCarController, slot: int, speed: float) -> bool:
	var debris: TrackDebrisManager = race.track_debris
	var t: TrackGenerator = race.track
	var at := debris.position_of(slot)
	var sample := t.nearest_index(at, -1)
	var s := t.progress_of(at, sample)
	_put(car, fposmod(s - 8.0, t.length), t.lateral(at, sample), speed)
	var hits := [false]
	var watch := func(struck: FormulaCarController, _slot: int, _closing: float) -> void:
		if struck == car:
			hits[0] = true
	debris.struck.connect(watch)
	for i in 40:
		car.throttle = 0.5
		car.step(DT)
		debris.step(DT, race.cars)
		if hits[0]:
			break
	debris.struck.disconnect(watch)
	return hits[0]

func _run() -> void:
	GameState.config = {"track": 0, "laps": 3, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": true, "damage": DamageModel.Mode.STANDARD}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, true, 1)
	race = load("res://scenes/race.tscn").instantiate()
	race.force_visuals = true
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	for i in 600:
		race.sim_step(DT)
	var t: TrackGenerator = race.track
	var debris: TrackDebrisManager = race.track_debris
	var a: FormulaCarController = race.cars[1]
	var b: FormulaCarController = race.local_car()
	_park([a, b])

	# Car A loses its left front wing against something.
	_put(a, 80.0, 0.0, 30.0)
	a.damage.impact(19.0, Vector2(-0.3, 1.0), DamageModel.Mode.STANDARD, false)
	_check(a.damage.gone(DamageModel.Zone.FRONT_WING_L) and not a.visual.parts.zone_visible(DamageModel.Zone.FRONT_WING_L), "the wing comes off car A")
	_check(debris.active_count() >= 1, "it is now on the track (%d pieces)" % debris.active_count())
	var wing := -1
	for i in TrackDebrisManager.MAX:
		if debris.slots[i]["active"] and debris.slots[i]["zone"] == DamageModel.Zone.FRONT_WING_L:
			wing = i
	var body: RigidBody3D = debris.slots[wing]["body"]
	var meshes: Array = debris.slots[wing]["skin"].get_children()
	_check(body is RigidBody3D and meshes.size() >= 3 and meshes.any(func(m: MeshInstance3D) -> bool: return m.material_override == a.visual._paint),
		"a rigid body wearing car A's livery (%d meshes)" % meshes.size())
	_park([b])
	await _physics(3.0)
	var at := body.global_position
	var ground := t.surface_height(at, t.nearest_index(at, -1))
	_check(at.y > ground - 0.1 and at.y < ground + 0.8 and body.linear_velocity.length() < 3.0, "it lands and lies on the road (%.2f m up, %.1f m/s)" % [at.y - ground, body.linear_velocity.length()])

	# Car B runs into it at 108 km/h: damaged and shaken, but stays down.
	b.damage.repair()
	_check(_drive_over(b, wing, 30.0), "car B hits the fallen wing")
	var front := minf(b.damage.zones[DamageModel.Zone.FRONT_WING_L], b.damage.zones[DamageModel.Zone.FRONT_WING_R])
	_check(front < 0.95 and b.damage.zones[DamageModel.Zone.FLOOR] < 0.95 and b.tyres.wear > 0.02, "front wing %.2f, floor %.2f and tyres %.2f damaged" % [front, b.damage.zones[DamageModel.Zone.FLOOR], b.tyres.wear])
	_check(b.unsettled() > 0.0 and not b.air, "it is jolted but not launched at 108 km/h")

	# Flat out over the same piece: a harder jolt and a cut tyre, but no flight.
	await _physics(3.0)
	b.damage.repair()
	_check(b.visual.parts.zone_visible(DamageModel.Zone.FRONT_WING_L) and b.grip_front == 1.0, "repair puts car B right again")
	var before := b.launches
	_check(_drive_over(b, wing, 62.0), "car B hits it again, flat out")
	_check(not b.air and b.launches == before and b.unsettled() > 0.0, "a wing at 220 km/h shakes the car without throwing it")
	_check(minf(b.damage.zones[DamageModel.Zone.WHEEL_FL], b.damage.zones[DamageModel.Zone.WHEEL_FR]) < 0.95 and b.damage.zones[DamageModel.Zone.FLOOR] < 0.9, "it costs floor and tyre")

	# A loose wheel is heavy enough to lift it.
	await _physics(1.0)
	var wheel: int = debris.spawn(DamageModel.Zone.WHEEL_FL, a)["slot"]
	await _physics(3.0)
	b.damage.repair()
	_check(_drive_over(b, wheel, 70.0), "car B runs into a loose wheel")
	_check(b.air and b.launches == before + 1, "a wheel at 250 km/h throws the car")
	var height := 0.0
	for i in 60 * 8:
		b.step(DT)
		height = maxf(height, b.position.y - t.surface_height(b.position, b.idx))
		if not b.air:
			break
	_check(height > 0.3 and height < 2.0 and not b.overturned(), "up %.1f m and down on its wheels" % height)
	_check(absf(b.lateral) < maxf(t.wall_left[b.idx], t.wall_right[b.idx]) + 0.5, "barriers still hold it")

	# The computer steers round what it sees.
	debris.clear()
	_park([a])
	a.damage.repair()
	var s := 140.0
	var line := t.line[t.index_at(s)]
	_put(b, s - 90.0, line, 0.0)
	var id := 0
	var ai: AIDriverController = race.ais[1]
	while not ai.notices(id):
		id += 1
	var closest := 99.0
	_put(a, s - 90.0, t.line[t.index_at(s - 90.0)], 45.0)
	ai.hazards = [{"id": id, "s": s, "lateral": line}]
	for i in 240:
		ai.update(race.cars, DT, true)
		a.step(DT)
		if absf(a.s - s) < 3.0:
			closest = minf(closest, absf(a.lateral - line))
		if a.s > s + 3.0:
			break
	_check(closest > 1.5, "AI gives debris on its line %.1f m of room" % closest)

	# The pool is a ring: never more than 18, and marshals clear old pieces.
	debris.clear()
	for i in 30:
		_put(a, fposmod(200.0 + i * 12.0, t.length), 0.0, 20.0)
		debris.spawn(DamageModel.Zone.FRONT_WING_R if i % 2 == 0 else DamageModel.Zone.WHEEL_FL, a)
	_check(debris.active_count() == TrackDebrisManager.MAX and debris.get_child_count() == TrackDebrisManager.MAX + 1,
		"ring buffer holds %d pieces after 30 drops" % debris.active_count())
	_park([])

	# A client rebuilds the same pieces from the host's messages.
	var client := TrackDebrisManager.new()
	add_child(client)
	client.setup(t, false)
	_put(a, 80.0, 0.0, 30.0)
	debris.clear()
	var event := debris.spawn(DamageModel.Zone.NOSE, a)
	client.place(event, a)
	for i in 150:
		await get_tree().physics_frame
		if i % 4 == 0:
			client.apply_states(debris.states(i % 20 == 0))
		client.step(DT, [])
	var host_at := debris.position_of(event["slot"])
	_check(client.position_of(event["slot"]).distance_to(host_at) < 1.0, "client follows the host's piece (%.2f m apart)" % client.position_of(event["slot"]).distance_to(host_at))
	client.free()

	# A distant car's parts are out of the tree: what it sheds must still have a skin.
	if a.visual != null:
		debris.clear()
		a.visual.set_detailed(false)
		var shed := debris.spawn(DamageModel.Zone.FRONT_WING_L, a)
		var skin := debris.slots[shed["slot"]]["skin"] as Node3D
		var live := skin.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
		_check(a.visual.detailed() and live.size() >= 2, "a part torn off a distant car is drawn (%d meshes)" % live.size())
	for i in int(TrackDebrisManager.LIFE / 0.5) + 2:
		debris.step(0.5, race.cars)
	_check(debris.active_count() == 0, "marshals clear it after %d s" % TrackDebrisManager.LIFE)
	race.free()
	print("DEBRIS TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)
