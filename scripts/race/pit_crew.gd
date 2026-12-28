class_name PitCrew
extends Node3D
## The animated box crew: four gunners, two jack men and a wheel carrier per side, in team
## colours.  Runs in, works the car, and peels away just before the release.

const STATIONS := [
	Vector3(-1.45, 0, -1.8), Vector3(1.45, 0, -1.8), Vector3(-1.5, 0, 1.7), Vector3(1.5, 0, 1.7),
	Vector3(0, 0, -3.5), Vector3(0, 0, 3.25), Vector3(-2.1, 0, -0.1), Vector3(2.1, 0, -0.1),
]

var duration := 2.2
var _time := 0.0
var _members: Array[Node3D] = []

static var _body: CapsuleMesh
static var _head: SphereMesh

func setup(color: Color, seconds: float) -> void:
	duration = seconds
	if _body == null:
		_body = CapsuleMesh.new()
		_body.radius = 0.2
		_body.height = 1.15
		_head = SphereMesh.new()
		_head.radius = 0.17
		_head.height = 0.34
	var suit := StandardMaterial3D.new()
	suit.albedo_color = color
	suit.roughness = 0.7
	var helmet := StandardMaterial3D.new()
	helmet.albedo_color = color.lerp(Color.WHITE, 0.7)
	helmet.roughness = 0.25
	var gun := BoxMesh.new()
	gun.size = Vector3(0.12, 0.12, 0.42)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.25, 0.26, 0.3)
	steel.metallic = 0.9
	for i in STATIONS.size():
		var member := Node3D.new()
		add_child(member)
		_part(member, _body, suit, Vector3(0, 0.62, 0))
		_part(member, _head, helmet, Vector3(0, 1.34, 0))
		if i < 6:
			_part(member, gun, steel, Vector3(0, 0.55, -0.3))
		var station: Vector3 = STATIONS[i]
		member.rotation.y = atan2(station.x, station.z)
		_members.append(member)
	_pose()

func _part(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	mi.visibility_range_end = 160.0
	parent.add_child(mi)

## Lets the crew leave early if the car is released sooner than expected.
func dismiss() -> void:
	_time = maxf(_time, duration)

func _process(delta: float) -> void:
	_time += delta
	_pose()
	if _time > duration + 0.6:
		queue_free()

func _pose() -> void:
	var arrive := smoothstep(0.0, 0.35, _time)
	var leave := smoothstep(duration - 0.15, duration + 0.45, _time)
	for i in _members.size():
		var station: Vector3 = STATIONS[i]
		var out := station * Vector3(2.4, 1.0, 1.35)
		var at := out.lerp(station, arrive * (1.0 - leave))
		var kneeling := arrive * (1.0 - leave) * (1.0 if i < 6 else 0.3)
		at.y = -0.28 * kneeling + absf(sin(_time * 34.0 + i)) * 0.025 * kneeling
		_members[i].position = at
		_members[i].rotation.x = -0.35 * kneeling
