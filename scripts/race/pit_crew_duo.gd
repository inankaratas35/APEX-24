class_name PitCrewDuo
extends Node3D
## The box crew, both original to this game and built in code.  Sef Duduk, a boxy purple
## three-wheeler with a screen for a face and a roof megaphone, cheers the driver in and out,
## while Civata, a one-eyed orange robot on tracks, zips round all four wheels.
## Placed at the box with the same heading as the stopped car (-Z forward).

signal wheel_started(index: int)

enum Phase { WAITING, SERVICE, DONE }

## Wheel hubs in the car's frame: front left, front right, rear left, rear right.
const WHEELS := [Vector3(-0.82, 0.36, -1.8), Vector3(0.82, 0.36, -1.8), Vector3(-0.82, 0.36, 1.66), Vector3(0.82, 0.36, 1.66)]
const WORK_X := 1.95
const LINGER := 2.4

static var _shared: Dictionary = {}

var phase := Phase.WAITING
var side := 1.0                  # local x of the garage side, where the crew waits
var compound: int = TireSet.Compound.MEDIUM
var look_target: Node3D
var visited: Array[int] = []     # wheels changed so far, in order
var service_seconds := 2.2
var helper: Node3D
var boss: Node3D

var _time := 0.0
var _clock := 0.0
var _route: Array = []           # {from, to, start, end, wheel}
var _carriage: Node3D
var _eyes: Array = []            # {root, pupil, travel}
var _lamp: MeshInstance3D
var _sparks: Array[MeshInstance3D] = []
var _spare_rings: Array[MeshInstance3D] = []

func setup(pit_side_x: float, tyre: int) -> void:
	side = pit_side_x
	compound = tyre
	_materials()
	boss = Node3D.new()
	add_child(boss)
	_build_boss()
	boss.position = _boss_home()
	helper = Node3D.new()
	add_child(helper)
	_build_helper()
	helper.position = _standby()
	helper.rotation.y = _heading(Vector3(-side, 0, -0.4))

func _boss_home() -> Vector3:
	return Vector3(side * 2.3, 0.0, -3.1)

func _standby() -> Vector3:
	return Vector3(side * 2.35, 0.0, 3.0)

static func _heading(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)

## The car has stopped: change all four wheels within `seconds`.
func start_service(seconds: float, tyre: int) -> void:
	phase = Phase.SERVICE
	service_seconds = seconds
	compound = tyre
	_time = 0.0
	visited.clear()
	for ring in _spare_rings:
		ring.material_override = _tyre_colour(tyre)
	# Garage side front, round the nose, the far side, round the tail and home.
	var near := side
	var stops := [[_work(near, 1.66), 2 if near < 0.0 else 3], [_work(near, -1.8), 0 if near < 0.0 else 1],
		[Vector3(near * 1.9, 0, -3.7), -1], [Vector3(-near * 1.9, 0, -3.7), -1],
		[_work(-near, -1.8), 0 if near > 0.0 else 1], [_work(-near, 1.66), 2 if near > 0.0 else 3],
		[Vector3(-near * 1.9, 0, 3.7), -1], [Vector3(near * 1.9, 0, 3.7), -1], [_standby(), -1]]
	var length := 0.0
	var from: Vector3 = helper.position
	for stop in stops:
		length += from.distance_to(stop[0])
		from = stop[0]
	var work := seconds * 0.11
	var travel := seconds * 0.92 - work * 4.0
	var at := 0.0
	from = helper.position
	_route.clear()
	for stop in stops:
		var duration := travel * from.distance_to(stop[0]) / length
		_route.append({"from": from, "to": stop[0], "start": at, "end": at + duration, "wheel": -1})
		at += duration
		if int(stop[1]) >= 0:
			_route.append({"from": stop[0], "to": stop[0], "start": at, "end": at + work, "wheel": stop[1]})
			at += work
		from = stop[0]

func _work(x_side: float, z: float) -> Vector3:
	return Vector3(x_side * WORK_X, 0.0, z)

## Released: wave, hop, and leave after a moment.
func release() -> void:
	if phase != Phase.DONE:
		phase = Phase.DONE
		_time = 0.0

func _process(delta: float) -> void:
	advance(delta)

## Separate from _process so tests can step it.
func advance(delta: float) -> void:
	_time += delta
	_clock += delta
	var working := -1
	match phase:
		Phase.WAITING:
			_hop(boss, _boss_home(), 7.0, 0.16)
			helper.position.y = absf(sin(_clock * 3.0)) * 0.02
			_carriage.position.y = 0.05 + 0.05 * sin(_clock * 2.0)
		Phase.SERVICE:
			_hop(boss, _boss_home(), 4.0, 0.05)
			working = _drive_route(delta)
		Phase.DONE:
			_hop(boss, _boss_home(), 10.0, 0.34)
			helper.position = helper.position.lerp(_standby(), minf(delta * 8.0, 1.0))
			helper.rotation.y += delta * 7.0
			_carriage.position.y = 0.35 + 0.3 * sin(_clock * 12.0)
			if _time > LINGER:
				queue_free()
	_spray(working)
	_animate_eyes()

func _hop(node: Node3D, home: Vector3, speed: float, height: float) -> void:
	var bounce := absf(sin(_clock * speed))
	node.position = home + Vector3(0, bounce * height, 0)
	node.scale = Vector3(1.0, 1.0 - 0.1 * (1.0 - bounce) * clampf(height * 4.0, 0.0, 1.0), 1.0)
	node.rotation.y = _heading(Vector3(-side, 0, 0.55)) + sin(_clock * speed * 0.5) * height * 0.6

## Returns the wheel being worked on, or -1.
func _drive_route(delta: float) -> int:
	for leg in _route:
		if _time >= float(leg["end"]):
			continue
		var from: Vector3 = leg["from"]
		var to: Vector3 = leg["to"]
		var wheel: int = leg["wheel"]
		var k := clampf(inverse_lerp(leg["start"], leg["end"], _time), 0.0, 1.0)
		helper.position = from.lerp(to, smoothstep(0.0, 1.0, k))
		var facing: Vector3 = to - from if wheel < 0 else Vector3(-signf((WHEELS[wheel] as Vector3).x), 0, 0)
		if facing.length_squared() > 0.01:
			helper.rotation.y = lerp_angle(helper.rotation.y, _heading(facing), minf(delta * 25.0, 1.0))
		if wheel >= 0:
			if not visited.has(wheel):
				visited.append(wheel)
				wheel_started.emit(wheel)
			_carriage.position.y = 0.22 + 0.03 * sin(_clock * 60.0)
		else:
			_carriage.position.y = move_toward(_carriage.position.y, 0.05, delta * 3.0)
		return wheel
	helper.position = _standby()
	return -1

## Wheel-gun sparks at the hub being worked on.
func _spray(wheel: int) -> void:
	for k in _sparks.size():
		var spark := _sparks[k]
		spark.visible = wheel >= 0
		if wheel >= 0:
			var hub: Vector3 = WHEELS[wheel]
			var out := signf(hub.x)
			var phase_k := fposmod(_clock * 9.0 + k * 0.137, 1.0)
			var angle := k * 2.4 + _clock * 3.0
			spark.position = hub + Vector3(out * (0.25 + phase_k * 0.5), sin(angle) * phase_k * 0.55, cos(angle) * phase_k * 0.55)
			spark.scale = Vector3.ONE * (1.0 - phase_k)

func _animate_eyes() -> void:
	var blink := fposmod(_clock, 3.1) > 2.95
	for eye in _eyes:
		var root: Node3D = eye["root"]
		var pupil: Node3D = eye["pupil"]
		root.scale.y = 0.12 if blink else 1.0
		var aim := Vector2.ZERO
		if look_target != null and is_instance_valid(look_target) and root.is_inside_tree():
			var local := root.to_local(look_target.global_position + Vector3.UP * 0.7).normalized()
			aim = Vector2(local.x, local.y)
		var travel: float = eye["travel"]
		pupil.position.x = aim.x * travel
		pupil.position.y = aim.y * travel
	_lamp.visible = fposmod(_clock * 2.5, 1.0) < 0.6

static func _paint(color: Color, rough: float = 0.25, metal: float = 0.1, coat: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	m.clearcoat_enabled = coat
	m.clearcoat_roughness = 0.05
	return m

static func _materials() -> void:
	if not _shared.is_empty():
		return
	_shared = {
		"purple": _paint(Color(0.45, 0.14, 0.72)), "orange": _paint(Color(1.0, 0.38, 0.02)),
		"lime": _paint(Color(0.62, 0.95, 0.1)),
		"chrome": _paint(Color(0.85, 0.87, 0.9), 0.12, 1.0, false), "rubber": _paint(Color(0.03, 0.03, 0.035), 0.8, 0.0, false),
		"white": _paint(Color(0.95, 0.95, 0.95), 0.35, 0.0, false), "black": _paint(Color(0.02, 0.02, 0.02), 0.3, 0.0, false),
		"steel": _paint(Color(0.3, 0.32, 0.36), 0.35, 0.8, false), "spark": SignBuilder.glow(Color(1.0, 0.8, 0.25), 2.0),
		"led": SignBuilder.glow(Color(0.55, 1.0, 0.25), 1.6), "lens": SignBuilder.glow(Color(0.2, 0.95, 1.0), 1.5),
		"amber": SignBuilder.glow(Color(1.0, 0.6, 0.05), 1.8),
	}

static func _tyre_colour(tyre: int) -> StandardMaterial3D:
	var key := "tyre_%d" % tyre
	if not _shared.has(key):
		_shared[key] = SignBuilder.glow(TireSet.COLORS[tyre])
	return _shared[key]

func _part(parent: Node3D, mesh: Mesh, material: Variant, at: Vector3, size: Vector3 = Vector3.ONE, turn: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _shared[material] if material is String else material
	mi.position = at
	mi.scale = size
	mi.rotation = turn
	mi.visibility_range_end = 160.0
	parent.add_child(mi)
	return mi

static func _ball(radius: float = 1.0) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 16
	m.rings = 8
	return m

static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m

static func _can(radius: float, height: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = 14
	m.rings = 1
	return m

static func _ring(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 16
	m.ring_segments = 8
	return m

## A small wheel on a transverse axle with a bright hub.
func _little_wheel(parent: Node3D, at: Vector3, radius: float) -> void:
	_part(parent, _can(radius, radius * 0.7), "rubber", at, Vector3.ONE, Vector3(0, 0, PI * 0.5))
	_part(parent, _can(radius * 0.45, radius * 0.74), "lime", at, Vector3.ONE, Vector3(0, 0, PI * 0.5))

func _build_boss() -> void:
	# Square little van body with a flat lid.
	_part(boss, _box(Vector3(0.92, 0.62, 1.02)), "purple", Vector3(0, 0.62, 0.02))
	_part(boss, _box(Vector3(0.98, 0.1, 1.08)), "lime", Vector3(0, 0.98, 0.02))
	_part(boss, _box(Vector3(0.96, 0.1, 0.1)), "lime", Vector3(0, 0.3, -0.52))
	# The face: a dark screen with two lit eyes and a grin.
	_part(boss, _box(Vector3(0.76, 0.44, 0.03)), "black", Vector3(0, 0.68, -0.5))
	for x in [-0.18, 0.18]:
		var root := Node3D.new()
		root.position = Vector3(x, 0.74, -0.525)
		boss.add_child(root)
		var pupil := Node3D.new()
		root.add_child(pupil)
		_part(pupil, _box(Vector3(0.12, 0.16, 0.012)), "led", Vector3.ZERO)
		_eyes.append({"root": root, "pupil": pupil, "travel": 0.06})
	for k in 5:
		var x := (k - 2) * 0.07
		_part(boss, _box(Vector3(0.065, 0.035, 0.012)), "led", Vector3(x, 0.54 + x * x * 2.2, -0.525))
	# Roof megaphone and whip aerial.
	var horn := CylinderMesh.new()
	horn.top_radius = 0.23
	horn.bottom_radius = 0.07
	horn.height = 0.46
	_part(boss, horn, "white", Vector3(0, 1.26, -0.2), Vector3.ONE, Vector3(-PI * 0.5, 0, 0))
	_part(boss, _can(0.075, 0.16), "black", Vector3(0, 1.26, 0.11), Vector3.ONE, Vector3(PI * 0.5, 0, 0))
	_part(boss, _box(Vector3(0.06, 0.2, 0.06)), "steel", Vector3(0, 1.12, 0.0))
	_part(boss, _can(0.01, 0.55), "steel", Vector3(0.36, 1.3, 0.4))
	_part(boss, _ball(0.045), "amber", Vector3(0.36, 1.6, 0.4))
	# Three wheels: one under the nose, two at the back.
	_little_wheel(boss, Vector3(0.001, 0.21, -0.36), 0.21)
	for x in [-0.52, 0.52]:
		_little_wheel(boss, Vector3(x, 0.24, 0.3), 0.24)

func _build_helper() -> void:
	# Two rubber tracks.
	for x in [-0.33, 0.33]:
		_part(helper, _box(Vector3(0.16, 0.22, 0.62)), "rubber", Vector3(x, 0.14, 0.08))
		for z in [-0.23, 0.39]:
			_part(helper, _can(0.11, 0.16), "rubber", Vector3(x, 0.14, z), Vector3.ONE, Vector3(0, 0, PI * 0.5))
		for z in [-0.2, 0.08, 0.36]:
			_part(helper, _can(0.05, 0.18), "steel", Vector3(x, 0.13, z), Vector3.ONE, Vector3(0, 0, PI * 0.5))
	# Body with hazard bars on its back.
	_part(helper, _box(Vector3(0.5, 0.4, 0.5)), "orange", Vector3(0, 0.46, 0.1))
	for k in 4:
		_part(helper, _box(Vector3(0.11, 0.3, 0.02)), "black" if k % 2 == 0 else "white", Vector3((k - 1.5) * 0.11, 0.46, 0.36), Vector3.ONE, Vector3(0, 0, 0.5))
	# Neck, camera head, single lens and a flashing lamp.
	_part(helper, _can(0.05, 0.34), "steel", Vector3(0, 0.82, 0.1))
	_part(helper, _can(0.19, 0.3), "orange", Vector3(0, 1.08, 0.06), Vector3.ONE, Vector3(PI * 0.5, 0, 0))
	_part(helper, _can(0.15, 0.04), "black", Vector3(0, 1.08, -0.11), Vector3.ONE, Vector3(PI * 0.5, 0, 0))
	var root := Node3D.new()
	root.position = Vector3(0, 1.08, -0.14)
	helper.add_child(root)
	var pupil := Node3D.new()
	root.add_child(pupil)
	_part(pupil, _ball(0.075), "lens", Vector3.ZERO, Vector3(1, 1, 0.3))
	_part(pupil, _ball(0.022), "white", Vector3(0.025, 0.03, -0.025))
	_eyes.append({"root": root, "pupil": pupil, "travel": 0.05})
	_lamp = _part(helper, _ball(0.06), "amber", Vector3(0, 1.31, 0.08))
	# Two jointed arms, each gripping a fresh tyre.
	_carriage = Node3D.new()
	helper.add_child(_carriage)
	for x in [-1.0, 1.0]:
		_part(_carriage, _ball(0.075), "steel", Vector3(x * 0.3, 0.52, 0.02))
		_part(_carriage, _box(Vector3(0.07, 0.07, 0.44)), "steel", Vector3(x * 0.42, 0.45, -0.19), Vector3.ONE, Vector3(-0.3, -x * 0.25, 0))
		_part(_carriage, _ball(0.06), "lime", Vector3(x * 0.47, 0.39, -0.4))
		_part(_carriage, _box(Vector3(0.06, 0.06, 0.4)), "steel", Vector3(x * 0.45, 0.38, -0.59), Vector3.ONE, Vector3(0, x * 0.1, 0))
		var at := Vector3(x * 0.27, 0.38, -0.76)
		_part(_carriage, _can(0.23, 0.17), "rubber", at, Vector3.ONE, Vector3(0, 0, PI * 0.5))
		for out in [-1.0, 1.0]:
			_spare_rings.append(_part(_carriage, _ring(0.14, 0.18), _tyre_colour(compound), at + Vector3(out * 0.087, 0, 0), Vector3(1, 0.25, 1), Vector3(0, 0, PI * 0.5)))
			_part(_carriage, _can(0.1, 0.01), "chrome", at + Vector3(out * 0.088, 0, 0), Vector3.ONE, Vector3(0, 0, PI * 0.5))
	for k in 12:
		var spark := _part(self, _box(Vector3(0.05, 0.05, 0.05)), "spark", Vector3.ZERO)
		spark.visible = false
		_sparks.append(spark)
