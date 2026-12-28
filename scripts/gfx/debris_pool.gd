class_name DebrisPool
extends Node3D
## Pooled carbon-fibre shards (one MultiMesh) and spark bursts for every car in the race.

const COUNT := 90
const BURSTS := 5

var _mesh := MultiMesh.new()
var _pos: PackedVector3Array = PackedVector3Array()
var _vel: PackedVector3Array = PackedVector3Array()
var _axis: PackedVector3Array = PackedVector3Array()
var _age: PackedFloat32Array = PackedFloat32Array()
var _floor: PackedFloat32Array = PackedFloat32Array()
var _next := 0
var _alive := 0
var _sparks: Array[GPUParticles3D] = []
var _next_burst := 0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	var shard := PrismMesh.new()
	shard.size = Vector3(0.16, 0.12, 0.015)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.03, 0.03, 0.035)
	mat.metallic = 0.7
	mat.roughness = 0.3
	shard.material = mat
	_mesh.transform_format = MultiMesh.TRANSFORM_3D
	_mesh.mesh = shard
	_mesh.instance_count = COUNT
	_mesh.visible_instance_count = COUNT
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mesh
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-2000, -100, -2000), Vector3(4000, 300, 4000))
	add_child(mmi)
	_pos.resize(COUNT)
	_vel.resize(COUNT)
	_axis.resize(COUNT)
	_age.resize(COUNT)
	_floor.resize(COUNT)
	var hidden := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	for i in COUNT:
		_age[i] = 99.0
		_mesh.set_instance_transform(i, hidden)
	for i in BURSTS:
		var p := ParticleFactory.sparks()
		p.one_shot = true
		p.explosiveness = 0.9
		p.visibility_aabb = AABB(Vector3(-15, -5, -15), Vector3(30, 15, 30))
		add_child(p)
		_sparks.append(p)

func spark(at: Vector3, yaw: float) -> void:
	var p := _sparks[_next_burst]
	_next_burst = (_next_burst + 1) % BURSTS
	p.global_position = at
	p.rotation.y = yaw
	p.restart()
	p.emitting = true

func shatter(at: Vector3, carried: Vector3, amount: int) -> void:
	for n in amount:
		var i := _next
		_next = (_next + 1) % COUNT
		_pos[i] = at + Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(0.1, 0.5), _rng.randf_range(-0.6, 0.6))
		_vel[i] = carried * _rng.randf_range(0.3, 0.8) + Vector3(_rng.randf_range(-6, 6), _rng.randf_range(2, 7), _rng.randf_range(-6, 6))
		_axis[i] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
		_age[i] = 0.0
		_floor[i] = at.y + 0.02
	_alive = COUNT

func _process(delta: float) -> void:
	if _alive == 0:
		return
	_alive = 0
	for i in COUNT:
		if _age[i] > 3.0:
			continue
		_age[i] += delta
		_vel[i] += Vector3.DOWN * 11.0 * delta
		_pos[i] += _vel[i] * delta
		if _pos[i].y < _floor[i]:
			_pos[i].y = _floor[i]
			_vel[i] = Vector3(_vel[i].x * 0.55, -_vel[i].y * 0.25, _vel[i].z * 0.55)
		var size := clampf((3.0 - _age[i]) * 2.0, 0.0, 1.0)
		var spin := Basis(_axis[i], _age[i] * 9.0 if _pos[i].y > _floor[i] + 0.01 else 1.57)
		_mesh.set_instance_transform(i, Transform3D(spin.scaled(Vector3.ONE * size), _pos[i]))
		_alive += 1
