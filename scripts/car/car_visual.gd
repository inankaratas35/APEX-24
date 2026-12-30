class_name CarVisual
extends Node3D
## Visual representation of one car: shared meshes, team livery, helmet, numbers,
## animated wheels, DRS flap and the rear rain LED.

const PAINT := preload("res://shaders/car_paint.gdshader")
const CARBON := preload("res://shaders/carbon_fiber.gdshader")
const TYRE := preload("res://shaders/tire_rubber.gdshader")
const LED := preload("res://shaders/rain_led.gdshader")

static var _shared: Dictionary = {}
enum { ALWAYS, SPLIT, WHOLE }
const HELMET_AT := Vector3(0.0, 0.73, 0.17)      # sunk into the cockpit, behind the wheel
const HELM_AT := Vector3(0.0, 0.68, -0.31)

var driver_index := 0
var design: Dictionary = {}          # a player's CarCustom design, or the team's paint
var _helmet: Node3D
var _wheels: Array[Node3D] = []
var _steer_pivots: Array[Node3D] = []
var _flap: Node3D
var parts: DestructibleCarSystem
var _holders: Array[Node3D] = []      # per zone, where its meshes live (car coordinates)
var _paint: ShaderMaterial
var _tyres: Array[MeshInstance3D] = []
var _compound := -1
var _ghost := false
var _see_through := 0.0

static var _ghost_overlay: ShaderMaterial
var _far: MeshInstance3D
var _blob: MeshInstance3D
var _led_material: ShaderMaterial
var _flap_angle := 0.0
var _spin := 0.0
var _helm: Node3D
var _leds: MeshInstance3D
var _lit := -1
var _wheel_parts: Array[GeometryInstance3D] = []
var _discs: Array[MeshInstance3D] = []
var _detail: Array[GeometryInstance3D] = []      # everything the merged far car replaces
var _homes: Array[Node] = []                     # where each of those belongs
var _kind: PackedByteArray = PackedByteArray()   # ALWAYS, SPLIT or WHOLE
var _intact := true                              # undamaged: the body is two meshes
var _detailed := true
var _disc_material: StandardMaterial3D
var level := CarMeshBuilder.PLAYER      # which of the model's detail levels is worn
const SHADOW_SIZE := Vector2(2.8, 6.4)  # metres covered by the contact shadow
var rain_lights := false                # the endplate strips burn only in the rain
var _strips: Array[MeshInstance3D] = []
var _strip_material: ShaderMaterial
var _keyed: Array = []                  # [MeshInstance3D, mesh name] for every modelled part
var _merged: Array = []                 # the same for the two one-piece bodies
var _gear_label: Label3D
var brake_heat := 0.0            # 0 .. 1, drives the glow of the discs
var _flames: Array[MeshInstance3D] = []
var _flame_time := 0.0
var _last_gear := 1

static func _materials() -> Dictionary:
	if _shared.is_empty():
		var carbon := ShaderMaterial.new()
		carbon.shader = CARBON
		carbon.set_shader_parameter("car_maps", CarMeshBuilder.maps())
		var tyre := ShaderMaterial.new()
		tyre.shader = TYRE
		tyre.set_shader_parameter("tread_normal", TextureFactory.normal_map("tread"))
		var rim := StandardMaterial3D.new()
		rim.albedo_color = Color(0.34, 0.35, 0.39)
		rim.metallic = 1.0
		rim.roughness = 0.28
		rim.vertex_color_use_as_albedo = true      # the centre lock is a different colour
		var seat := StandardMaterial3D.new()
		seat.albedo_color = Color(0.035, 0.035, 0.042)
		seat.roughness = 0.85
		var gloves := StandardMaterial3D.new()
		gloves.albedo_color = Color(0.10, 0.10, 0.12)
		gloves.roughness = 0.6
		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color(0.55, 0.62, 0.7)
		glass.metallic = 1.0
		glass.roughness = 0.02
		var screen := StandardMaterial3D.new()
		screen.albedo_color = Color(0.01, 0.015, 0.02)
		screen.roughness = 0.15
		screen.emission_enabled = true
		screen.emission = Color(0.02, 0.12, 0.2)
		var buttons := StandardMaterial3D.new()
		buttons.vertex_color_use_as_albedo = true
		buttons.roughness = 0.3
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
		blob.albedo_texture = TextureFactory.contact_shadow()
		blob.albedo_color = Color(0, 0, 0, 0.86)
		blob.render_priority = -1
		var dark := StandardMaterial3D.new()
		dark.albedo_color = Color(0.025, 0.026, 0.03)
		dark.roughness = 0.55
		var flame := StandardMaterial3D.new()
		flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flame.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		flame.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		flame.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		flame.billboard_keep_scale = true
		flame.albedo_texture = TextureFactory.soft_dot()
		flame.albedo_color = Color(1.0, 0.55, 0.12, 0.95)
		_shared = {"carbon": carbon, "tyre": tyre, "rim": rim, "suit": suit, "visor": visor, "blob": blob, "dark": dark,
			"flame": flame, "rev_lights": _rev_lights(), "seat": seat, "gloves": gloves, "glass": glass, "screen": screen, "buttons": buttons}
	return _shared

func _part(mesh: Mesh, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	(parent if parent != null else self).add_child(mi)
	return mi

## A part of the model by name, which follows the car's level of detail.
func _named(key: String, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := _part(CarMeshBuilder.mesh(key, level), material, parent)
	_keyed.append([mi, key])
	return mi

## Swaps every part for the same part of another level; nodes, damage and livery stay.
func set_level(value: int) -> void:
	if value == level:
		return
	level = value
	for entry: Array in _keyed:
		(entry[0] as MeshInstance3D).mesh = CarMeshBuilder.mesh(entry[1], level)
	for entry: Array in _merged:
		(entry[0] as MeshInstance3D).mesh = CarMeshBuilder.whole(level)[entry[1]]

func setup(index: int, custom: Dictionary = {}) -> void:
	driver_index = index
	design = CarCustom.sanitize(custom)
	_free_loose_parts()
	_detail.clear()
	_homes.clear()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_wheels.clear()
	_steer_pivots.clear()
	_tyres.clear()
	_keyed.clear()
	_merged.clear()
	_compound = -1
	var data := RosterData.driver(index)
	var team := RosterData.team_of(index)
	var shared := _materials()

	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	paint.set_shader_parameter("car_maps", CarMeshBuilder.maps())
	paint.set_shader_parameter("primary", team["primary"])
	paint.set_shader_parameter("secondary", team["secondary"])
	paint.set_shader_parameter("accent", team["accent"])
	paint.set_shader_parameter("style", float(RosterData.TEAMS.find(team) % 3))

	var rim_material: Material = shared["rim"]
	var halo_material: Material = shared["carbon"]
	if design["custom"]:
		paint.set_shader_parameter("primary", design["primary"])
		paint.set_shader_parameter("secondary", design["secondary"])
		paint.set_shader_parameter("accent", design["accent"])
		paint.set_shader_parameter("pattern", int(design["pattern"]))
		paint.set_shader_parameter("finish", int(design["finish"]))
		rim_material = _gloss(design["rim"], 0.9, 0.25)
		(rim_material as StandardMaterial3D).vertex_color_use_as_albedo = true
		halo_material = _gloss(design["accent"], 0.4, 0.2)

	_paint = paint
	var official: bool = not design["custom"]
	var split: Array[GeometryInstance3D] = [_named("paint", paint), _named("carbon", shared["carbon"])]
	var halo := _named("halo", halo_material)
	if official:
		split.append(halo)        # carbon like the rest, so it is part of the one mesh
	_named("suit", shared["suit"])
	_named("seat", shared["seat"])

	parts = DestructibleCarSystem.new(self)
	_holders.clear()
	_holders.resize(DamageModel.COUNT)
	# zone: [hinge point, [mesh, material], ...]
	var carbon: Material = shared["carbon"]
	var layout := {
		DamageModel.Zone.FRONT_WING_L: [Vector3(-0.1, 0.18, -2.7), ["fw_l_paint", paint], ["fw_l_carbon", carbon], ["fw_l_plate", paint]],
		DamageModel.Zone.FRONT_WING_R: [Vector3(0.1, 0.18, -2.7), ["fw_r_paint", paint], ["fw_r_carbon", carbon], ["fw_r_plate", paint]],
		DamageModel.Zone.NOSE: [Vector3(0, 0.36, -1.45), ["nose_paint", paint], ["nose_carbon", carbon]],
		DamageModel.Zone.REAR_WING: [Vector3(0, 0.45, 2.2), ["rw_paint", paint], ["rw_carbon", carbon]],
		DamageModel.Zone.SIDEPOD_L: [Vector3(-0.4, 0.3, -0.4), ["pod_l_paint", paint], ["pod_l_carbon", carbon]],
		DamageModel.Zone.SIDEPOD_R: [Vector3(0.4, 0.3, -0.4), ["pod_r_paint", paint], ["pod_r_carbon", carbon]],
		DamageModel.Zone.ENGINE_COVER: [Vector3(0, 0.5, 0.3), ["cover_paint", paint], ["cover_carbon", carbon]],
		DamageModel.Zone.FLOOR: [Vector3(0, 0.2, 1.7), ["diffuser_carbon", carbon]],
		DamageModel.Zone.WHEEL_FL: [Vector3(-0.2, 0.33, CarMeshBuilder.FRONT_Z), ["susp_fl", carbon]],
		DamageModel.Zone.WHEEL_FR: [Vector3(0.2, 0.33, CarMeshBuilder.FRONT_Z), ["susp_fr", carbon]],
		DamageModel.Zone.WHEEL_RL: [Vector3(-0.2, 0.33, CarMeshBuilder.REAR_Z), ["susp_rl", carbon]],
		DamageModel.Zone.WHEEL_RR: [Vector3(0.2, 0.33, CarMeshBuilder.REAR_Z), ["susp_rr", carbon]],
	}
	for zone: int in layout:
		var spec: Array = layout[zone]
		var hinge := _breakable(spec[0])
		_holders[zone] = hinge.get_child(0)
		for k in range(1, spec.size()):
			split.append(_named(spec[k][0], spec[k][1], _holders[zone]))
		parts.add(zone, hinge)
	_named("pod_l_glass", shared["glass"], _holders[DamageModel.Zone.SIDEPOD_L])
	_named("pod_r_glass", shared["glass"], _holders[DamageModel.Zone.SIDEPOD_R])

	_flap = Node3D.new()
	_flap.position = Vector3(0, 0.95, 2.26)
	_flap.rotation.x = -0.6
	_holders[DamageModel.Zone.REAR_WING].add_child(_flap)
	_named("flap", paint, _flap)

	_led_material = ShaderMaterial.new()
	_led_material.shader = LED
	_named("led", _led_material)

	# Thin upright strips down the trailing edge of each rear-wing endplate.
	_strip_material = ShaderMaterial.new()
	_strip_material.shader = LED
	_strip_material.set_shader_parameter("brightness", 0.0)
	_strip_material.set_shader_parameter("half_size", Vector2(0.001, 0.001))
	var strip := BoxMesh.new()
	strip.size = Vector3(0.016, 0.30, 0.012)
	_strips.clear()
	for side: float in [-1.0, 1.0]:
		var lit := _part(strip, _strip_material, _holders[DamageModel.Zone.REAR_WING])
		lit.position = Vector3(side * 0.527, 0.82, 2.53)
		lit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_strips.append(lit)

	_disc_material = StandardMaterial3D.new()
	_disc_material.albedo_color = Color(0.09, 0.09, 0.10)
	_disc_material.vertex_color_use_as_albedo = true
	_disc_material.metallic = 0.5
	_disc_material.roughness = 0.55
	_disc_material.emission_enabled = true
	_disc_material.emission = Color(1.0, 0.32, 0.04)
	_disc_material.emission_energy_multiplier = 0.0
	_discs.clear()
	var caliper := _gloss(paint.get_shader_parameter("accent"), 0.5, 0.3)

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
		_tyres.append(_named(kind + "_tyre", shared["tyre"], spin))
		_named(kind + "_rim", rim_material, spin).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var disc := _named(kind + "_disc", _disc_material, spin)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_discs.append(disc)
		# The caliper stands still while the wheel turns round it.
		_named(kind + "_caliper", caliper, mirror).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_wheels.append(spin)
		parts.add(DamageModel.Zone.WHEEL_FL + i, pivot)
		if front:
			_steer_pivots.append(pivot)

	set_compound(TireSet.Compound.MEDIUM)
	_build_wheel_details(shared)
	_build_helmet(data, shared)
	_build_decals(data, team)

	var shadow := PlaneMesh.new()
	shadow.size = SHADOW_SIZE
	var blob := _part(shadow, shared["blob"])
	blob.position.y = 0.025
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blob = blob

	var body := CarMeshBuilder.whole(level)
	var dark := "carbon_halo" if official else "carbon"
	var whole: Array[GeometryInstance3D] = [_part(body["paint"], paint), _part(body[dark], shared["carbon"])]
	_merged = [[whole[0], "paint"], [whole[1], dark]]

	_far = MeshInstance3D.new()
	_far.mesh = CarMeshBuilder.far_mesh()
	_far.set_surface_override_material(0, paint)
	_far.set_surface_override_material(1, shared["dark"])
	add_child(_far)
	_detailed = true
	_intact = true
	_kind = PackedByteArray()
	for node in find_children("*", "GeometryInstance3D", true, false):
		if node != _far and node != _blob:
			_detail.append(node)
			_homes.append(node.get_parent())
			_kind.append(SPLIT if split.has(node) else (WHOLE if whole.has(node) else ALWAYS))
	if not Settings.graphics_changed.is_connected(apply_lod):
		Settings.graphics_changed.connect(apply_lod)
	apply_lod()
	_arrange()

## Beyond the preset's distance the car is drawn as two merged surfaces instead of ~30 parts.
func apply_lod() -> void:
	var distance := float(Settings.gfx["lod"])
	for node in _geometry():
		var part := node as GeometryInstance3D
		if part == _far:
			part.visibility_range_begin = distance
		elif part != _blob:
			part.visibility_range_end = minf(distance, 70.0) if part is Label3D else distance
	# The wheel in the driver's hands is only ever seen from close by.
	for part in _wheel_parts:
		part.visibility_range_end = minf(distance, 14.0)
	_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if int(Settings.gfx["shadows"]) >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Parts past the preset's distance are not drawn anyway, but left in the tree every one
## of them is still moved each frame: a hundred per car.  So they are taken out of it.
func set_detailed(on: bool) -> void:
	if on == _detailed:
		return
	_detailed = on
	_arrange()

func detailed() -> bool:
	return _detailed

## Damage shows on separate parts; a sound car wears one body.
func set_intact(on: bool) -> void:
	if on == _intact:
		return
	_intact = on
	_arrange()

## Every zone as its own mesh, for building the piece that is about to lie on the road.
func expose_parts() -> void:
	_detailed = true
	_intact = false
	_arrange()

func _arrange() -> void:
	for i in _detail.size():
		var part := _detail[i]
		var wanted := _detailed and (_kind[i] == ALWAYS or (_kind[i] == WHOLE) == _intact)
		if wanted and part.get_parent() == null:
			_homes[i].add_child(part)
		elif not wanted and part.get_parent() != null:
			_homes[i].remove_child(part)

func _geometry() -> Array:
	var out := find_children("*", "GeometryInstance3D", true, false)
	for part in _detail:
		if part.get_parent() == null:
			out.append(part)
	return out

## Parts that are out of the tree would not be freed with the car.
func _free_loose_parts() -> void:
	for part in _detail:
		if is_instance_valid(part) and part.get_parent() == null:
			part.free()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_loose_parts()

static var _led_cache: ArrayMesh

static func _led_mesh() -> ArrayMesh:
	if _led_cache == null:
		var lamp := BoxMesh.new()
		lamp.size = Vector3(0.014, 0.012, 0.008)
		var arrays := lamp.get_mesh_arrays()
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 12:
			for index: int in arrays[Mesh.ARRAY_INDEX]:
				tool.set_color(Color((i + 0.5) / 12.0, 0, 0))
				tool.set_normal(arrays[Mesh.ARRAY_NORMAL][index])
				tool.add_vertex(arrays[Mesh.ARRAY_VERTEX][index] + Vector3(-0.099 + i * 0.018, 0, 0))
		_led_cache = tool.commit()
	return _led_cache

static func _rev_lights() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/rev_lights.gdshader")
	return m

## The steering wheel with its rev lights, buttons and gear readout, and the exhaust flame.
func _build_wheel_details(shared: Dictionary) -> void:
	_helm = Node3D.new()
	_helm.position = HELM_AT
	_helm.rotation.x = -0.25
	add_child(_helm)
	_wheel_parts = []
	for spec in [["helm", "carbon"], ["helm_screen", "screen"], ["helm_buttons", "buttons"], ["helm_gloves", "gloves"]]:
		var piece := _named(spec[0], shared[spec[1]], _helm)
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_wheel_parts.append(piece)
	_leds = _part(_led_mesh(), shared["rev_lights"], _helm)
	_leds.position = Vector3(0, 0.045, 0.02)
	_leds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lit = -1
	_gear_label = Label3D.new()
	_gear_label.text = "1"
	_gear_label.font_size = 64
	_gear_label.pixel_size = 0.0007
	_gear_label.modulate = Color(0.75, 0.95, 1.0)
	_gear_label.outline_size = 0
	_gear_label.position = Vector3(0, -0.006, 0.0215)
	_helm.add_child(_gear_label)
	_wheel_parts.append(_leds)
	_wheel_parts.append(_gear_label)

	_flames.clear()
	var glow := QuadMesh.new()
	glow.size = Vector2(0.34, 0.34)
	for offset in [Vector3(0, 0.34, 2.46), Vector3(0, 0.34, 2.62)]:
		var flame := _part(glow, shared["flame"])
		flame.position = offset
		flame.visible = false
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flames.append(flame)

## Unburnt fuel lighting in the exhaust on a downshift.
## Draws what is otherwise only seen mid-race, so that its shaders are compiled beforehand.
func show_effects() -> void:
	_disc_material.emission_energy_multiplier = 1.0
	for part: GeometryInstance3D in _flames:
		part.visible = true

func backfire() -> void:
	_flame_time = 0.11

func flaming() -> bool:
	return _flame_time > 0.0

## Rev lights: how many of the twelve are lit at `rpm`.
static func lit_leds(rpm: float) -> int:
	return int(clampf((rpm - 9500.0) / 5300.0, 0.0, 1.0) * 12.0)

func _build_helmet(data: Dictionary, shared: Dictionary) -> void:
	_helmet = Node3D.new()
	_helmet.position = HELMET_AT
	add_child(_helmet)
	var color: Color = design["helmet"] if design["custom"] else data["helmet_color"]
	var shell := StandardMaterial3D.new()
	shell.albedo_color = color
	shell.metallic = 0.3
	shell.roughness = 0.15
	shell.clearcoat_enabled = true
	_named("helmet", shell, _helmet)
	_named("helmet_visor", shared["visor"], _helmet)
	var trim := StandardMaterial3D.new()
	trim.albedo_color = design["helmet_trim"] if design["custom"] else color.inverted()
	trim.roughness = 0.2
	# Four helmet patterns: crest, double band, halo ring, twin fins.
	_named("helmet_trim_%d" % clampi(int(data["helmet"]), 0, 3), trim, _helmet)

func _label(text: String, size: int, color: Color, pos: Vector3, rot: Vector3, pixel: float, zone: int = -1) -> void:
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
	if zone < 0:
		add_child(l)
	else:
		_holders[zone].add_child(l)

func _build_decals(data: Dictionary, team: Dictionary) -> void:
	var custom: bool = design["custom"]
	var number := str(number_shown())
	var base: Color = design["primary"] if custom else team["primary"]
	# Carbon and neon designs are dark whatever their colour.
	if custom and (int(design["pattern"]) == 3 or int(design["pattern"]) == 5 or int(design["finish"]) == 2):
		base = Color.BLACK
	var ink: Color = Color.WHITE if base.get_luminance() < 0.55 else Color.BLACK
	_label(number, 96, ink, Vector3(0, 0.593, -1.35), Vector3(-PI * 0.5 + 0.115, 0, 0), 0.0030)
	if custom and design["tag"] != "":
		for side in [-1.0, 1.0]:
			_label(String(design["tag"]), 64, ink, Vector3(side * 0.546, 0.52, 2.28), Vector3(0, side * PI * 0.5, 0), 0.0020, DamageModel.Zone.REAR_WING)
	for side in [-1.0, 1.0]:
		_label(String(team["sponsor"]), 64, ink, Vector3(side * 0.842, 0.455, 0.02), Vector3(0, side * PI * 0.5, 0), 0.0023,
			DamageModel.Zone.SIDEPOD_L if side < 0.0 else DamageModel.Zone.SIDEPOD_R)
		_label(number, 96, ink, Vector3(side * 0.546, 0.74, 2.27), Vector3(0, side * PI * 0.5, 0), 0.0028, DamageModel.Zone.REAR_WING)
		# Small made-up backers, as a real car collects them.
		_label("APX", 48, ink, Vector3(side * 0.012, 0.745, 1.45), Vector3(0, side * PI * 0.5, 0), 0.0018, DamageModel.Zone.ENGINE_COVER)
		_label("KVANT", 40, ink, Vector3(side * 0.998, 0.21, -2.62), Vector3(0, side * PI * 0.5, 0), 0.0017,
			DamageModel.Zone.FRONT_WING_L if side < 0.0 else DamageModel.Zone.FRONT_WING_R)

func number_shown() -> int:
	if design["custom"] and int(design["number"]) > 0:
		return int(design["number"])
	return int(RosterData.driver(driver_index)["number"])

static func _gloss(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

## Translucent hologram look for cars that cannot be hit.
func set_ghost(on: bool) -> void:
	if on == _ghost:
		return
	_ghost = on
	_apply_see_through()
	if _ghost_overlay == null:
		_ghost_overlay = ShaderMaterial.new()
		_ghost_overlay.shader = load("res://shaders/ghost.gdshader")
	for node in _geometry():
		var mesh := node as MeshInstance3D
		if mesh == null or mesh == _blob:   # the contact shadow is a flat quad: tinting it paints a slab
			continue
		mesh.material_overlay = _ghost_overlay if on else null

## Plain translucency, no hologram: 0 solid .. 1 gone.
func set_see_through(amount: float) -> void:
	var stepped := snappedf(amount, 0.02)
	if stepped == _see_through:
		return
	_see_through = stepped
	_apply_see_through()

func _apply_see_through() -> void:
	var amount := maxf(0.65 if _ghost else 0.0, _see_through)
	for node in _geometry():
		var mesh := node as MeshInstance3D
		if mesh != null and mesh != _blob:
			mesh.transparency = amount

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
	var sound := true
	for health in model.zones:
		sound = sound and health >= DestructibleCarSystem.SCUFFED
	set_intact(sound)
	parts.apply(model)

## Front wing halves and rear wing, for tests.
func parts_visible() -> Array:
	return [parts.zone_visible(DamageModel.Zone.FRONT_WING_L), parts.zone_visible(DamageModel.Zone.FRONT_WING_R),
		parts.zone_visible(DamageModel.Zone.REAR_WING)]

## The helmet is hidden while the camera sits inside it.
func set_helmet_visible(value: bool) -> void:
	_helmet.visible = value

func strips() -> Array[MeshInstance3D]:
	return _strips

func strip_material() -> ShaderMaterial:
	return _strip_material

func update_visual(delta: float, speed: float, steer: float, drs_open: bool, led_on: bool, car: FormulaCarController = null) -> void:
	_spin = fmod(_spin - speed / CarMeshBuilder.WHEEL_R * delta, TAU)
	for i in _wheels.size():
		# Mirrored wheels spin the other way in their local frame.
		_wheels[i].rotation.x = _spin if i % 2 == 1 else -_spin
	parts.animate(delta, speed)
	if car != null:
		_animate_details(delta, car, steer)
	for p in _steer_pivots:
		# Drawn a little larger than the physics angle, which is a few degrees at speed.
		p.rotation.y = -clampf(steer * 1.5, -0.5, 0.5)
	_flap_angle = move_toward(_flap_angle, 1.0 if drs_open else 0.0, delta * 6.0)
	if _flap != null:
		_flap.rotation.x = lerpf(-0.6, -0.02, _flap_angle)
	if _led_material != null:
		_led_material.set_shader_parameter("blink", 1.0 if led_on else 0.0)
		_led_material.set_shader_parameter("brightness", 6.0 if led_on else 0.8)
		_strip_material.set_shader_parameter("blink", 1.0 if led_on else 0.0)
		_strip_material.set_shader_parameter("brightness", 2.6 if rain_lights else 0.0)

func _animate_details(delta: float, car: FormulaCarController, steer: float) -> void:
	# Discs soak up heat under braking and give it back to the air.
	var heating := car.brake * clampf(car.speed() / 60.0, 0.0, 1.4) * 1.8
	brake_heat = clampf(brake_heat + delta * (heating - brake_heat * (0.35 + car.speed() / 200.0)), 0.0, 1.0)
	var energy := brake_heat * brake_heat * 2.6 if brake_heat > 0.12 else 0.0
	if absf(_disc_material.emission_energy_multiplier - energy) > 0.04:
		_disc_material.emission_energy_multiplier = energy
	# Each wheel follows the road while the body rides on its springs.
	for i in _wheels.size():
		var pivot := _wheels[i].get_parent().get_parent() as Node3D
		var height := CarMeshBuilder.WHEEL_R + float(car.wheel_travel[i]) + parts.drop(DamageModel.Zone.WHEEL_FL + i)
		if absf(pivot.position.y - height) > 0.002:
			pivot.position.y = height
	var turn := -clampf(steer * 5.0, -1.9, 1.9)
	if absf(_helm.rotation.z - turn) > 0.01:
		_helm.rotation.z = turn
	var shown := str(car.gear)
	if _gear_label.text != shown:
		_gear_label.text = shown
	var lit := lit_leds(car.rpm)
	if lit != _lit:
		_lit = lit
		_leds.set_instance_shader_parameter("lit", float(lit))
	if car.gear < _last_gear and car.speed() > 20.0:
		backfire()
	_last_gear = car.gear
	if _flame_time <= 0.0:
		return
	_flame_time = maxf(_flame_time - delta, 0.0)
	for i in _flames.size():
		_flames[i].visible = _detailed and _flame_time > 0.0 and (i == 0 or fmod(_flame_time, 0.05) > 0.02)
		_flames[i].scale = Vector3.ONE * (0.6 + 6.0 * _flame_time)
