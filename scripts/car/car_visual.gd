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
var _wing_left: Node3D
var _wing_right: Node3D
var _plate_left: MeshInstance3D
var _plate_right: MeshInstance3D
var _rear_wing: Node3D
var _paint: ShaderMaterial
var _tyres: Array[MeshInstance3D] = []
var _compound := -1
var _ghost := false

static var _ghost_overlay: ShaderMaterial
var _far: MeshInstance3D
var _blob: MeshInstance3D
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
		var dark := StandardMaterial3D.new()
		dark.albedo_color = Color(0.025, 0.026, 0.03)
		dark.roughness = 0.55
		_shared = {"carbon": carbon, "tyre": tyre, "rim": rim, "suit": suit, "visor": visor, "blob": blob, "dark": dark}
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
	_tyres.clear()
	_compound = -1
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

	_paint = paint
	_part(meshes["paint"], paint)
	_part(meshes["carbon"], shared["carbon"])
	_part(meshes["suit"], shared["suit"])

	_wing_left = _breakable(Vector3(-0.1, 0.18, -2.7))
	_wing_right = _breakable(Vector3(0.1, 0.18, -2.7))
	_rear_wing = _breakable(Vector3(0, 0.45, 2.2))
	for entry in [[_wing_left, "fw_l"], [_wing_right, "fw_r"], [_rear_wing, "rw"]]:
		var holder: Node3D = entry[0].get_child(0)
		_part(meshes[entry[1] + "_paint"], paint, holder)
		_part(meshes[entry[1] + "_carbon"], shared["carbon"], holder)
	_plate_left = _part(meshes["fw_l_plate"], paint, _wing_left.get_child(0))
	_plate_right = _part(meshes["fw_r_plate"], paint, _wing_right.get_child(0))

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
		_tyres.append(_part(meshes[kind + "_tyre"], shared["tyre"], spin))
		_part(meshes[kind + "_rim"], shared["rim"], spin).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_wheels.append(spin)
		if front:
			_steer_pivots.append(pivot)

	set_compound(TireSet.Compound.MEDIUM)
	_build_helmet(data, shared)
	_build_decals(data, team)

	var shadow := PlaneMesh.new()
	shadow.size = Vector2(2.7, 6.4)
	var blob := _part(shadow, shared["blob"])
	blob.position.y = 0.025
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blob = blob

	_far = MeshInstance3D.new()
	_far.mesh = CarMeshBuilder.far_mesh()
	_far.set_surface_override_material(0, paint)
	_far.set_surface_override_material(1, shared["dark"])
	add_child(_far)
	if not Settings.graphics_changed.is_connected(apply_lod):
		Settings.graphics_changed.connect(apply_lod)
	apply_lod()

## Beyond the preset's distance the car is drawn as two merged surfaces instead of ~30 parts.
func apply_lod() -> void:
	var distance := float(Settings.gfx["lod"])
	for node in find_children("*", "GeometryInstance3D", true, false):
		var part := node as GeometryInstance3D
		if part == _far:
			part.visibility_range_begin = distance
		elif part != _blob:
			part.visibility_range_end = minf(distance, 70.0) if part is Label3D else distance
	_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if int(Settings.gfx["shadows"]) >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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

## Translucent hologram look for cars that cannot be hit.
func set_ghost(on: bool) -> void:
	if on == _ghost:
		return
	_ghost = on
	if _ghost_overlay == null:
		_ghost_overlay = ShaderMaterial.new()
		_ghost_overlay.shader = load("res://shaders/ghost.gdshader")
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh == _blob:   # the contact shadow is a flat quad: tinting it paints a slab
			continue
		mesh.transparency = 0.65 if on else 0.0
		mesh.material_overlay = _ghost_overlay if on else null

## One corner shows its new tyre while the crew is still at work on the others.
func preview_compound(wheel: int, compound: int) -> void:
	var tyre: GeometryInstance3D = _tyres[wheel]
	tyre.set_instance_shader_parameter("compound_color", TireSet.COLORS[compound])
	tyre.set_instance_shader_parameter("treaded", 0.0 if TireSet.is_slick(compound) else 1.0)
	_compound = -1

## Sidewall colour and tread, as per-instance uniforms so all cars share one material.
func set_compound(compound: int) -> void:
	if compound == _compound:
		return
	_compound = compound
	for tyre in _tyres:
		tyre.set_instance_shader_parameter("compound_color", TireSet.COLORS[compound])
		tyre.set_instance_shader_parameter("treaded", 0.0 if TireSet.is_slick(compound) else 1.0)

## A pivot with a counter-offset child, so parts hinge at `pivot` while their meshes keep
## car coordinates (the livery shader depends on them).
func _breakable(pivot: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = pivot
	add_child(node)
	var holder := Node3D.new()
	holder.position = -pivot
	node.add_child(holder)
	return node

## Bends, sheds and removes parts to match the damage zones.
func set_damage(model: DamageModel) -> void:
	_paint.set_shader_parameter("scratch", model.scratches)
	for entry in [[_wing_left, _plate_left, model.zones[DamageModel.Zone.FRONT_WING_L], -1.0], [_wing_right, _plate_right, model.zones[DamageModel.Zone.FRONT_WING_R], 1.0]]:
		var wing: Node3D = entry[0]
		var health: float = entry[2]
		var side: float = entry[3]
		var bend := clampf((0.85 - health) / 0.55, 0.0, 1.0)
		wing.rotation = Vector3(-0.10 * bend, side * 0.12 * bend, -side * 0.30 * bend)
		wing.position.y = 0.18 - 0.07 * bend
		(entry[1] as MeshInstance3D).visible = health > 0.62
		wing.visible = health > 0.28
	var rear: float = model.zones[DamageModel.Zone.REAR_WING]
	var lean := clampf((0.75 - rear) / 0.5, 0.0, 1.0)
	_rear_wing.rotation = Vector3(0.28 * lean, 0.0, 0.14 * lean)
	_rear_wing.visible = rear > 0.2
	_flap.visible = rear > 0.45

## Current state of the breakable parts, for tests.
func parts_visible() -> Array:
	return [_wing_left.visible, _wing_right.visible, _rear_wing.visible]

## The helmet is hidden while the camera sits inside it.
func set_helmet_visible(value: bool) -> void:
	_helmet.visible = value

func update_visual(delta: float, speed: float, steer: float, drs_open: bool, led_on: bool) -> void:
	_spin = fmod(_spin - speed / CarMeshBuilder.WHEEL_R * delta, TAU)
	for i in _wheels.size():
		# Mirrored wheels spin the other way in their local frame.
		_wheels[i].rotation.x = _spin if i % 2 == 1 else -_spin
	for p in _steer_pivots:
		# Drawn a little larger than the physics angle, which is a few degrees at speed.
		p.rotation.y = -clampf(steer * 1.5, -0.5, 0.5)
	_flap_angle = move_toward(_flap_angle, 1.0 if drs_open else 0.0, delta * 6.0)
	if _flap != null:
		_flap.rotation.x = lerpf(-0.6, -0.02, _flap_angle)
	if _led_material != null:
		_led_material.set_shader_parameter("blink", 1.0 if led_on else 0.0)
		_led_material.set_shader_parameter("brightness", 4.0 if led_on else 0.8)
