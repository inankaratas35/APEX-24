class_name DestructibleCarSystem
extends RefCounted
## The breakable bodywork of one car.  Every zone owns a hinge node holding its meshes;
## damage bends it, hangs it crooked and fluttering, then takes it off.  Smashed sidepods
## leak vapour.

const SCUFFED := 0.85        # above this a part looks new
const HEAVY := 0.6           # below this it hangs, flutters or leaks

## Per zone: how far the part turns and drops once fully bent, and how hard it flutters.
const BEND := {
	DamageModel.Zone.FRONT_WING_L: [Vector3(-0.10, -0.12, 0.30), Vector3(0, -0.07, 0), 0.07],
	DamageModel.Zone.FRONT_WING_R: [Vector3(-0.10, 0.12, -0.30), Vector3(0, -0.07, 0), 0.07],
	DamageModel.Zone.NOSE: [Vector3(-0.07, 0.04, 0.05), Vector3(0, -0.03, 0), 0.015],
	DamageModel.Zone.REAR_WING: [Vector3(0.28, 0.0, 0.14), Vector3(0, -0.03, 0), 0.06],
	DamageModel.Zone.SIDEPOD_L: [Vector3(0.0, -0.10, 0.12), Vector3(-0.04, -0.03, 0), 0.025],
	DamageModel.Zone.SIDEPOD_R: [Vector3(0.0, 0.10, -0.12), Vector3(0.04, -0.03, 0), 0.025],
	DamageModel.Zone.ENGINE_COVER: [Vector3(-0.09, 0.03, 0.07), Vector3(0, 0.02, 0), 0.03],
	DamageModel.Zone.FLOOR: [Vector3(0.16, 0.0, 0.08), Vector3(0, -0.05, 0), 0.035],
	DamageModel.Zone.WHEEL_FL: [Vector3(0, 0.06, 0.22), Vector3(0, -0.02, 0), 0.05],
	DamageModel.Zone.WHEEL_FR: [Vector3(0, -0.06, -0.22), Vector3(0, -0.02, 0), 0.05],
	DamageModel.Zone.WHEEL_RL: [Vector3(0, 0.05, 0.18), Vector3(0, -0.02, 0), 0.04],
	DamageModel.Zone.WHEEL_RR: [Vector3(0, -0.05, -0.18), Vector3(0, -0.02, 0), 0.04],
}

var _car: Node3D
var _nodes: Array = []          # per zone: [{node, rest}]
var _health: Array[float] = []
var _vapour: Dictionary = {}    # sidepod zone -> CPUParticles3D
var _clock := 0.0
var _restless := false

func _init(car: Node3D) -> void:
	_car = car
	for i in DamageModel.COUNT:
		_nodes.append([])
		_health.append(1.0)

## Makes `node` part of a zone.  It keeps its own rotation about y (steering).
func add(zone: int, node: Node3D) -> void:
	_nodes[zone].append({"node": node, "rest": node.position})

func apply(model: DamageModel) -> void:
	_restless = false
	for zone in DamageModel.COUNT:
		var health := model.zones[zone]
		_health[zone] = health
		_restless = _restless or (health < HEAVY and health > 0.0)
		_pose(zone, Vector3.ZERO)
		if zone == DamageModel.Zone.SIDEPOD_L or zone == DamageModel.Zone.SIDEPOD_R:
			_leak(zone, health < HEAVY)

func _pose(zone: int, shake: Vector3) -> void:
	var health := _health[zone]
	var bend := clampf((SCUFFED - health) / (SCUFFED - DamageModel.DETACH_BELOW), 0.0, 1.0)
	var spec: Array = BEND[zone]
	var turn: Vector3 = (spec[0] as Vector3) * bend + shake
	for part in _nodes[zone]:
		var node: Node3D = part["node"]
		node.visible = health > 0.001
		node.rotation = Vector3(turn.x, node.rotation.y if zone >= DamageModel.Zone.WHEEL_FL else turn.y, turn.z)
		node.position = (part["rest"] as Vector3) + (spec[1] as Vector3) * bend

## Flutter and wobble of hanging parts, and the vapour behind a holed radiator.
func animate(delta: float, speed: float) -> void:
	for zone in _vapour:
		(_vapour[zone] as CPUParticles3D).emitting = _health[zone] < HEAVY and absf(speed) > 3.0
	if not _restless:
		return
	_clock += delta
	var air := clampf(absf(speed) / 60.0, 0.0, 1.0)
	for zone in DamageModel.COUNT:
		if _health[zone] >= HEAVY or _health[zone] <= 0.0:
			continue
		var amount: float = BEND[zone][2] * air * (1.0 - _health[zone])
		var wave := sin(_clock * (31.0 + zone)) + 0.5 * sin(_clock * (57.0 + zone * 2.0))
		_pose(zone, Vector3(wave * 0.5, 0.0, wave) * amount)

func _leak(zone: int, on: bool) -> void:
	if not on:
		if _vapour.has(zone):
			(_vapour[zone] as CPUParticles3D).emitting = false
		return
	if _vapour.has(zone):
		return
	var side := -1.0 if zone == DamageModel.Zone.SIDEPOD_L else 1.0
	var puff := CPUParticles3D.new()
	puff.amount = 20
	puff.lifetime = 0.7
	puff.local_coords = false
	puff.direction = Vector3(side * 0.4, 0.5, 1.0)
	puff.spread = 25.0
	puff.initial_velocity_min = 1.0
	puff.initial_velocity_max = 3.0
	puff.gravity = Vector3(0, 1.2, 0)
	puff.scale_amount_min = 0.5
	puff.scale_amount_max = 1.4
	var quad := QuadMesh.new()
	quad.size = Vector2(0.35, 0.35)
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.albedo_texture = TextureFactory.soft_dot()
	material.albedo_color = Color(0.86, 0.88, 0.9, 0.3)
	quad.material = material
	puff.mesh = quad
	puff.position = Vector3(side * 0.6, 0.5, 0.1)
	puff.visibility_range_end = 120.0
	_car.add_child(puff)
	_vapour[zone] = puff

## How far a bent zone has sagged; a flat tyre sits lower still.
func drop(zone: int) -> float:
	if zone >= DamageModel.Zone.WHEEL_FL and _health[zone] <= DamageModel.PUNCTURE_BELOW and _health[zone] > 0.0:
		return -0.07
	var bend := clampf((SCUFFED - _health[zone]) / (SCUFFED - DamageModel.DETACH_BELOW), 0.0, 1.0)
	return (BEND[zone][1] as Vector3).y * bend

## Nodes of a zone, for building the piece of debris it becomes.
func nodes(zone: int) -> Array:
	return _nodes[zone].map(func(part: Dictionary) -> Node3D: return part["node"])

func zone_visible(zone: int) -> bool:
	return _nodes[zone].all(func(part: Dictionary) -> bool: return (part["node"] as Node3D).visible)

func leaking(zone: int) -> bool:
	return _vapour.has(zone) and _health[zone] < HEAVY
