class_name TrackDebrisManager
extends Node3D
## Torn-off parts left on the circuit: a ring of pooled rigid bodies wearing the colours of
## the car they came from.  Running into one hurts and unsettles a car, a big one at speed
## can throw it.  The host simulates them; clients follow its states, so everybody dodges
## the same pieces.  Marshals clear each one after `LIFE` seconds.

const MAX := 18
const LIFE := 45.0
const GROUND_LAYER := 1 << 8
const DEBRIS_LAYER := 1 << 9
const LAUNCH_SPEED := 180.0 / 3.6
const HIT_COOLDOWN := 1.0
const OWNER_GRACE := 1.5         # a car cannot run into the part it has only just shed

## Per zone: centre of the part on the car, collision box, mass, and whether it is big.
const PARTS := {
	DamageModel.Zone.FRONT_WING_L: [Vector3(-0.55, 0.20, -2.68), Vector3(0.95, 0.16, 0.55), 8.0, true],
	DamageModel.Zone.FRONT_WING_R: [Vector3(0.55, 0.20, -2.68), Vector3(0.95, 0.16, 0.55), 8.0, true],
	DamageModel.Zone.NOSE: [Vector3(0.0, 0.33, -2.10), Vector3(0.44, 0.34, 1.30), 12.0, true],
	DamageModel.Zone.REAR_WING: [Vector3(0.0, 0.72, 2.24), Vector3(1.05, 0.55, 0.50), 10.0, true],
	DamageModel.Zone.SIDEPOD_L: [Vector3(-0.55, 0.40, 0.30), Vector3(0.45, 0.30, 1.60), 6.0, false],
	DamageModel.Zone.SIDEPOD_R: [Vector3(0.55, 0.40, 0.30), Vector3(0.45, 0.30, 1.60), 6.0, false],
	DamageModel.Zone.ENGINE_COVER: [Vector3(0.0, 0.62, 1.10), Vector3(0.45, 0.55, 1.60), 8.0, false],
	DamageModel.Zone.FLOOR: [Vector3(0.0, 0.18, 2.00), Vector3(1.00, 0.20, 0.55), 5.0, false],
	DamageModel.Zone.WHEEL_FL: [Vector3(-0.82, 0.34, -1.80), Vector3(0.36, 0.68, 0.68), 20.0, true],
	DamageModel.Zone.WHEEL_FR: [Vector3(0.82, 0.34, -1.80), Vector3(0.36, 0.68, 0.68), 20.0, true],
	DamageModel.Zone.WHEEL_RL: [Vector3(-0.82, 0.34, 1.70), Vector3(0.44, 0.68, 0.68), 22.0, true],
	DamageModel.Zone.WHEEL_RR: [Vector3(0.82, 0.34, 1.70), Vector3(0.44, 0.68, 0.68), 22.0, true],
}

## A car has run into a piece (host only).
signal struck(car: FormulaCarController, slot: int, closing: float)
signal removed(slot: int)

var harmless := false           # full ghost: pieces lie about but no car is struck
var track: TrackGenerator
var authority := true
var slots: Array[Dictionary] = []     # {body, shape, skin, active, age, zone, owner, big, half}
var spawned := 0                      # running count, also the next slot in the ring
var _cooldown: Dictionary = {}        # [car, slot] -> seconds
var _targets: Dictionary = {}         # slot -> [position, rotation] on clients

func setup(generator: TrackGenerator, is_authority: bool) -> void:
	track = generator
	authority = is_authority
	_build_ground()
	var surface := PhysicsMaterial.new()
	surface.friction = 0.7
	surface.bounce = 0.25
	for i in MAX:
		var body := RigidBody3D.new()
		body.collision_layer = 0
		body.collision_mask = GROUND_LAYER
		body.physics_material_override = surface
		body.linear_damp = 0.25
		body.angular_damp = 0.8
		body.continuous_cd = true
		body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		body.freeze = true
		body.visible = false
		var shape := CollisionShape3D.new()
		shape.disabled = true
		body.add_child(shape)
		var skin := Node3D.new()
		body.add_child(skin)
		add_child(body)
		slots.append({"body": body, "shape": shape, "skin": skin, "active": false, "age": 0.0, "zone": 0, "owner": null, "big": false, "half": Vector3.ONE})

## Road, run-off and barriers as one static mesh, only for the debris to land on.
func _build_ground() -> void:
	var faces := PackedVector3Array()
	var samples := int(track.length / 6.0)
	var rows: Array = []
	for k in samples:
		var s := track.length * k / samples
		var i := track.index_at(s)
		var left := -track.wall_left[i]
		var right := track.wall_right[i]
		var row: Array = []
		for lateral in [left, -track.half_width, 0.0, track.half_width, right]:
			row.append(track.point_at(s, lateral))
		row.push_front(row[0] + Vector3.UP * 2.0)
		row.push_back(row[-1] + Vector3.UP * 2.0)
		rows.append(row)
	for k in samples:
		var a: Array = rows[k]
		var b: Array = rows[(k + 1) % samples]
		for j in a.size() - 1:
			faces.append_array([a[j], b[j], b[j + 1], a[j], b[j + 1], a[j + 1]])
	var mesh := ConcavePolygonShape3D.new()
	mesh.backface_collision = true
	mesh.set_faces(faces)
	var ground := StaticBody3D.new()
	ground.collision_layer = GROUND_LAYER
	ground.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = mesh
	ground.add_child(shape)
	add_child(ground)

static func part_centre(zone: int) -> Vector3:
	return PARTS[zone][0]

## Drops the part `zone` of `car` on the track.  Returns what a client needs to repeat it.
func spawn(zone: int, car: FormulaCarController) -> Dictionary:
	var side := signf(part_centre(zone).x)
	var heading := Basis(Vector3.UP, car.yaw)
	var event := {"type": "debris", "slot": spawned % MAX, "zone": zone, "car": car.driver_index,
		"pos": car.position + heading * part_centre(zone) + Vector3.UP * 0.15, "yaw": car.yaw,
		# The same crash throws the same pieces the same way.
		"vel": car.velocity() * 0.65 + car.side() * side * _spread(zone, car, 1, 2.0, 6.0) + Vector3.UP * _spread(zone, car, 2, 2.0, 4.5),
		"spin": Vector3(_spread(zone, car, 3, -7, 7), _spread(zone, car, 4, -7, 7), _spread(zone, car, 5, -7, 7))}
	place(event, car)
	return event

static func _spread(zone: int, car: FormulaCarController, k: int, low: float, high: float) -> float:
	return lerpf(low, high, fposmod(zone * 0.377 + car.driver_index * 0.611 + k * 0.273 + car.speed() * 0.013, 1.0))

## Puts a piece into its slot, reusing the oldest one when all are out.
func place(event: Dictionary, car: FormulaCarController) -> void:
	var index: int = event["slot"]
	var slot := slots[index]
	var zone: int = event["zone"]
	var spec: Array = PARTS[zone]
	spawned += 1
	slot["active"] = true
	slot["age"] = 0.0
	slot["zone"] = zone
	slot["owner"] = car
	slot["big"] = spec[3]
	slot["half"] = (spec[1] as Vector3) * 0.5
	var wheel := zone >= DamageModel.Zone.WHEEL_FL
	var shape: Shape3D
	if wheel:
		var ball := SphereShape3D.new()
		ball.radius = 0.34
		shape = ball
	else:
		var box := BoxShape3D.new()
		box.size = spec[1]
		shape = box
	var collider: CollisionShape3D = slot["shape"]
	collider.shape = shape
	collider.disabled = false
	_wear_skin(slot["skin"], zone, car)
	var body: RigidBody3D = slot["body"]
	body.global_transform = Transform3D(Basis(Vector3.UP, event["yaw"]), event["pos"])
	body.mass = spec[2]
	body.collision_layer = DEBRIS_LAYER
	body.visible = true
	_targets.erase(index)
	if authority:
		body.freeze = false
		body.sleeping = false
		body.linear_velocity = event["vel"]
		body.angular_velocity = event["spin"]

## Copies the car's own meshes for this part, so it keeps its livery.
func _wear_skin(skin: Node3D, zone: int, car: FormulaCarController) -> void:
	if car.visual != null:
		car.visual.expose_parts()      # they are not in the tree on a distant or sound car
	for child in skin.get_children():
		skin.remove_child(child)
		child.queue_free()
	if car == null or car.visual == null:
		return
	var wheel := zone >= DamageModel.Zone.WHEEL_FL
	var nodes: Array = car.visual.parts.nodes(zone)
	# A wheel's zone is its wishbones and the wheel itself; only the wheel flies.
	var root: Node3D = nodes[1] if wheel else (nodes[0] as Node3D).get_child(0)
	for found in root.find_children("*", "MeshInstance3D", true, false):
		var source := found as MeshInstance3D
		var place_in_car := source.transform
		var parent := source.get_parent() as Node3D
		while parent != root:
			place_in_car = parent.transform * place_in_car
			parent = parent.get_parent() as Node3D
		var copy := MeshInstance3D.new()
		copy.mesh = source.mesh
		copy.material_override = source.material_override
		copy.transform = place_in_car if wheel else Transform3D(Basis(), -part_centre(zone)) * place_in_car
		copy.visibility_range_end = 220.0
		if wheel:
			for parameter in ["compound_color", "treaded"]:
				var value: Variant = source.get_instance_shader_parameter(parameter)
				if value != null:
					copy.set_instance_shader_parameter(parameter, value)
		skin.add_child(copy)

func remove(index: int) -> void:
	var slot := slots[index]
	if not slot["active"]:
		return
	slot["active"] = false
	slot["owner"] = null
	var body: RigidBody3D = slot["body"]
	body.freeze = true
	body.visible = false
	body.collision_layer = 0
	# Not deferred: a slot reused in the same frame must stay solid.
	(slot["shape"] as CollisionShape3D).disabled = true
	removed.emit(index)

func clear() -> void:
	for i in MAX:
		remove(i)

func active_count() -> int:
	return slots.filter(func(slot: Dictionary) -> bool: return slot["active"]).size()

func position_of(index: int) -> Vector3:
	return (slots[index]["body"] as RigidBody3D).global_position

## Where the pieces lie, for computer drivers to steer round: {id, s, lateral}.
func hazards() -> Array:
	var out: Array = []
	for i in MAX:
		if not slots[i]["active"]:
			continue
		var at := position_of(i)
		var sample := track.nearest_index(at, -1)
		out.append({"id": i, "s": track.progress_of(at, sample), "lateral": track.lateral(at, sample)})
	return out

## Ages the pieces and, on the host, finds the cars running into them.
func step(dt: float, cars: Array) -> void:
	for key in _cooldown.keys():
		_cooldown[key] -= dt
		if _cooldown[key] <= 0.0:
			_cooldown.erase(key)
	for i in MAX:
		var slot := slots[i]
		if not slot["active"]:
			continue
		slot["age"] += dt
		var body: RigidBody3D = slot["body"]
		if _targets.has(i):
			var blend := 1.0 - exp(-dt * 14.0)
			var target: Array = _targets[i]
			body.global_transform = Transform3D(Basis(body.global_transform.basis.get_rotation_quaternion().slerp(target[1], blend)),
				body.global_position.lerp(target[0], blend))
		if authority and (slot["age"] > LIFE or body.global_position.y < track.bounds.position.y - 20.0):
			remove(i)
		elif authority:
			_collide_cars(i, cars)

func _collide_cars(i: int, cars: Array) -> void:
	if harmless:
		return
	var slot := slots[i]
	var body: RigidBody3D = slot["body"]
	var at := body.global_position
	var half: Vector3 = slot["half"]
	var reach := maxf(half.x, half.z)
	for car: FormulaCarController in cars:
		if car.ghost or car.air or car.pit_state != PitSystem.State.NONE:
			continue
		var between := at - car.position
		if between.length_squared() > 25.0 or between.y > 1.0 or between.y < -0.8:
			continue
		if absf(between.dot(car.side())) > 1.0 + reach or absf(between.dot(car.forward())) > 2.8 + reach:
			continue
		if car == slot["owner"] and slot["age"] < OWNER_GRACE:
			continue
		var key := [car.get_instance_id(), i]
		if _cooldown.has(key):
			continue
		_cooldown[key] = HIT_COOLDOWN
		var closing := (car.velocity() - Vector3(body.linear_velocity.x, 0.0, body.linear_velocity.z)).length()
		# The piece is knocked on its way.
		var away := between.normalized()
		body.sleeping = false
		body.linear_velocity = car.velocity() * 0.55 + Vector3(away.x, 0.0, away.z) * 4.0 + Vector3.UP * minf(1.0 + closing * 0.08, 6.0)
		body.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
		struck.emit(car, i, closing)

# ---------------------------------------------------------------- replication

## Moving pieces for the clients, or `everything` so that resting ones agree too.
func states(everything: bool = false) -> PackedByteArray:
	var buffer := StreamPeerBuffer.new()
	for i in MAX:
		var body: RigidBody3D = slots[i]["body"]
		if not slots[i]["active"] or (body.sleeping and not everything):
			continue
		buffer.put_u8(i)
		var at := body.global_position
		for value in [at.x, at.y, at.z]:
			buffer.put_float(value)
		var turn := body.global_transform.basis.get_rotation_quaternion()
		for value in [turn.x, turn.y, turn.z, turn.w]:
			buffer.put_16(int(round(value * 32000.0)))
	return buffer.data_array

func apply_states(data: PackedByteArray) -> void:
	var buffer := StreamPeerBuffer.new()
	buffer.data_array = data
	while buffer.get_available_bytes() >= 21:
		var i := buffer.get_u8()
		var at := Vector3(buffer.get_float(), buffer.get_float(), buffer.get_float())
		var turn := Quaternion(buffer.get_16() / 32000.0, buffer.get_16() / 32000.0, buffer.get_16() / 32000.0, buffer.get_16() / 32000.0).normalized()
		if i < MAX and slots[i]["active"]:
			_targets[i] = [at, turn]
