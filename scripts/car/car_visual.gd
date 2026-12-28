class_name CarVisual
extends Node3D
## Visual representation of one car: shared meshes, team livery, helmet, numbers,
## animated wheels, DRS flap and the rear rain LED.

const PAINT := preload("res://shaders/car_paint.gdshader")
const CARBON := preload("res://shaders/carbon_fiber.gdshader")
const TYRE := preload("res://shaders/tire_rubber.gdshader")
const LED := preload("res://shaders/rain_led.gdshader")

static var _shared: Dictionary = {}

var driver_index := 0
var _helmet: Node3D
var _wheels: Array[Node3D] = []
var _steer_pivots: Array[Node3D] = []
var _flap: Node3D
var _led_material: ShaderMaterial
var _flap_angle := 0.0
var _spin := 0.0

static func _materials() -> Dictionary:
	if _shared.is_empty():
		var carbon := ShaderMaterial.new()
		carbon.shader = CARBON
		carbon.set_shader_parameter("weave_normal", TextureFactory.normal_map("carbon"))
		var tyre := ShaderMaterial.new()
		tyre.shader = TYRE
		tyre.set_shader_parameter("tread_normal", TextureFactory.normal_map("tread"))
		var rim := StandardMaterial3D.new()
		rim.albedo_color = Color(0.34, 0.35, 0.39)
		rim.metallic = 1.0
		rim.roughness = 0.28
		var suit := StandardMaterial3D.new()
		suit.albedo_color = Color(0.09, 0.09, 0.11)
		suit.roughness = 0.75
		var visor := StandardMaterial3D.new()
		visor.albedo_color = Color(0.02, 0.02, 0.05)
		visor.metallic = 1.0
		visor.roughness = 0.04
		var blob := StandardMaterial3D.new()
		blob.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		blob.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		blob.albedo_texture = TextureFactory.soft_dot()
		blob.albedo_color = Color(0, 0, 0, 0.75)
		blob.render_priority = -1
		_shared = {"carbon": carbon, "tyre": tyre, "rim": rim, "suit": suit, "visor": visor, "blob": blob}
	return _shared

func _part(mesh: Mesh, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	(parent if parent != null else self).add_child(mi)
	return mi

func setup(index: int) -> void:
	driver_index = index
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_wheels.clear()
	_steer_pivots.clear()
	var data := RosterData.driver(index)
	var team := RosterData.team_of(index)
	var meshes := CarMeshBuilder.meshes()
	var shared := _materials()

	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	paint.set_shader_parameter("primary", team["primary"])
	paint.set_shader_parameter("secondary", team["secondary"])
	paint.set_shader_parameter("accent", team["accent"])
	paint.set_shader_parameter("style", float(RosterData.TEAMS.find(team) % 3))

	_part(meshes["paint"], paint)
	_part(meshes["carbon"], shared["carbon"])
	_part(meshes["suit"], shared["suit"])

	_flap = Node3D.new()
	_flap.position = Vector3(0, 0.95, 2.26)
	_flap.rotation.x = -0.6
	add_child(_flap)
	_part(meshes["flap"], paint, _flap)

	_led_material = ShaderMaterial.new()
	_led_material.shader = LED
	_part(meshes["led"], _led_material)

	for i in 4:
		var front := i < 2
		var side := -1.0 if i % 2 == 0 else 1.0
		var kind := "front" if front else "rear"
		var pivot := Node3D.new()
		pivot.position = Vector3(side * CarMeshBuilder.TRACK_X, CarMeshBuilder.WHEEL_R, CarMeshBuilder.FRONT_Z if front else CarMeshBuilder.REAR_Z)
		add_child(pivot)
		var mirror := Node3D.new()
		mirror.rotation.y = 0.0 if side > 0.0 else PI
		pivot.add_child(mirror)
		var spin := Node3D.new()
		mirror.add_child(spin)
		_part(meshes[kind + "_tyre"], shared["tyre"], spin)
		_part(meshes[kind + "_rim"], shared["rim"], spin).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_wheels.append(spin)
		if front:
			_steer_pivots.append(pivot)

	_build_helmet(data, shared)
	_build_decals(data, team)

	var shadow := PlaneMesh.new()
	shadow.size = Vector2(2.7, 6.4)
	var blob := _part(shadow, shared["blob"])
	blob.position.y = 0.025
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_helmet(data: Dictionary, shared: Dictionary) -> void:
	_helmet = Node3D.new()
	add_child(_helmet)
	var color: Color = data["helmet_color"]
	var shell := StandardMaterial3D.new()
	shell.albedo_color = color
	shell.metallic = 0.3
	shell.roughness = 0.15
	shell.clearcoat_enabled = true
	var sphere := SphereMesh.new()
	sphere.radius = 0.15
	sphere.height = 0.30
	var head := _part(sphere, shell, _helmet)
	head.position = Vector3(0, 0.77, 0.12)
	var visor := BoxMesh.new()
	visor.size = Vector3(0.21, 0.065, 0.05)
	_part(visor, shared["visor"], _helmet).position = Vector3(0, 0.78, -0.015)
	var trim := StandardMaterial3D.new()
	trim.albedo_color = color.inverted()
	trim.roughness = 0.2
	# Four helmet patterns: crest, double band, halo ring, twin fins.
	match int(data["helmet"]):
		0:
			var m := BoxMesh.new()
			m.size = Vector3(0.045, 0.05, 0.24)
			_part(m, trim, _helmet).position = Vector3(0, 0.90, 0.12)
		1:
			for dy in [0.075, 0.115]:
				var t := TorusMesh.new()
				t.inner_radius = sqrt(0.0225 - dy * dy) - 0.01
				t.outer_radius = sqrt(0.0225 - dy * dy) + 0.008
				_part(t, trim, _helmet).position = Vector3(0, 0.77 + dy, 0.12)
		2:
			var t := TorusMesh.new()
			t.inner_radius = 0.135
			t.outer_radius = 0.158
			var ring := _part(t, trim, _helmet)
			ring.position = Vector3(0, 0.77, 0.12)
			ring.rotation.z = PI * 0.5
		_:
			for side in [-1.0, 1.0]:
				var m := BoxMesh.new()
				m.size = Vector3(0.025, 0.06, 0.2)
				_part(m, trim, _helmet).position = Vector3(side * 0.09, 0.88, 0.13)

func _label(text: String, size: int, color: Color, pos: Vector3, rot: Vector3, pixel: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = color
	l.outline_size = 10
	l.outline_modulate = Color(0, 0, 0, 0.8) if color.get_luminance() > 0.4 else Color(1, 1, 1, 0.8)
	l.position = pos
	l.rotation = rot
	l.double_sided = false
	l.visibility_range_end = 70.0
	add_child(l)

func _build_decals(data: Dictionary, team: Dictionary) -> void:
	var number := str(int(data["number"]))
	var ink: Color = Color.WHITE if (team["primary"] as Color).get_luminance() < 0.55 else Color.BLACK
	_label(number, 96, ink, Vector3(0, 0.60, -1.35), Vector3(-PI * 0.5 + 0.12, 0, 0), 0.0032)
	for side in [-1.0, 1.0]:
		_label(String(team["sponsor"]), 64, ink, Vector3(side * 0.835, 0.45, 0.05), Vector3(0, side * PI * 0.5, 0), 0.0024)
		_label(number, 96, ink, Vector3(side * 0.548, 0.74, 2.26), Vector3(0, side * PI * 0.5, 0), 0.0030)

## The helmet is hidden while the camera sits inside it.
func set_helmet_visible(value: bool) -> void:
	_helmet.visible = value

func update_visual(delta: float, speed: float, steer: float, drs_open: bool, led_on: bool) -> void:
	_spin = fmod(_spin - speed / CarMeshBuilder.WHEEL_R * delta, TAU)
	for i in _wheels.size():
		# Mirrored wheels spin the other way in their local frame.
		_wheels[i].rotation.x = _spin if i % 2 == 1 else -_spin
	for p in _steer_pivots:
		p.rotation.y = -steer
	_flap_angle = move_toward(_flap_angle, 1.0 if drs_open else 0.0, delta * 6.0)
	if _flap != null:
		_flap.rotation.x = lerpf(-0.6, -0.02, _flap_angle)
	if _led_material != null:
		_led_material.set_shader_parameter("blink", 1.0 if led_on else 0.0)
		_led_material.set_shader_parameter("brightness", 4.0 if led_on else 0.8)
