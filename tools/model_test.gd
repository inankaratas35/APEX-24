extends Node
## The modelled car: every breakable part exists at every level of detail, the triangle
## budgets hold, teams have their own shapes, the moving parts move, and swapping levels
## keeps the livery, the damage and the tyres.
##   godot --headless --path . res://tools/model_test.tscn

## Triangles a whole car may cost, per level: player, near, mid, far.
const BUDGET := [[200000, 300000], [15000, 30000], [5000, 9000], [1000, 4000]]
## Parts that damage, detachment, the livery and the materials rely on, at every level.
const NEEDED := ["body_paint", "body_carbon", "halo", "nose_paint", "pod_l_paint", "pod_r_paint", "cover_paint",
	"fw_l_paint", "fw_r_paint", "fw_l_carbon", "fw_r_carbon", "rw_paint", "rw_carbon", "flap_paint",
	"floor_carbon", "susp_fl_carbon", "susp_fr_carbon", "susp_rl_carbon", "susp_rr_carbon",
	"front_tyre", "rear_tyre", "helmet"]
## Close up there is also everything a camera can pick out.
const CLOSE := ["body_matte", "body_fabric", "body_metal", "halo_metal", "pod_l_glass", "pod_r_glass",
	"helm", "helm_screen", "helm_buttons", "helm_gloves", "helmet_visor", "arm_upper", "arm_fore",
	"front_rim", "front_nut", "front_disc", "front_caliper", "front_duct", "rear_rim", "rear_nut",
	"rear_disc", "rear_caliper", "rear_duct", "drs_link"]
const MATERIALS := ["paint", "matte", "carbon", "metal", "rubber", "glass", "fabric"]

var _failures := 0

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	_failures += 0 if ok else 1

func _triangles(mesh: Mesh) -> int:
	var total := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var index: Variant = arrays[Mesh.ARRAY_INDEX]
		total += ((index as PackedInt32Array).size() if index != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return total

## One car of a shape: both wheels of an axle share a mesh, both arms share theirs, only
## one helmet pattern is worn and only the team's own nose, pods and wing tips.
func _car(level: int, shape: Array) -> int:
	var total := 0
	var meshes := CarMeshBuilder.meshes(level)
	for name: String in meshes:
		var times := 2 if name.begins_with("front_") or name.begins_with("rear_") or name.begins_with("arm_") else 1
		if name.begins_with("helmet_trim_") and name != "helmet_trim_0":
			times = 0
		var variant := CarMeshBuilder.variant_of(name)
		if variant >= 0 and variant != int(shape[CarMeshBuilder.axis_of(name)]):
			times = 0
		total += times * _triangles(meshes[name])
	return total

func _outline(mesh: Mesh) -> String:
	var box := mesh.get_aabb()
	return "%d %s %s" % [_triangles(mesh), box.position.snapped(Vector3.ONE * 0.005), box.size.snapped(Vector3.ONE * 0.005)]

func _shapes() -> void:
	var seen: Array = []
	var close := 0
	for team in RosterData.TEAMS.size():
		var shape := CarMeshBuilder.shape(team)
		for other: Array in seen:
			var differ := 0
			for k in 3:
				differ += 1 if shape[k] != other[k] else 0
			if differ < 2:
				close += 1
		seen.append(shape)
	_check(seen.size() == 12 and close == 0, "12 teams, every pair differs in two of nose, pods and wing tips (%d pairs too alike)" % close)
	for spec in [["nose_paint", 0, 4], ["pod_l_paint", 1, 3], ["fw_l_plate_paint", 2, 4]]:
		var outlines := {}
		for v in int(spec[2]):
			var mesh := CarMeshBuilder.mesh("%s_v%d" % [spec[0], v], CarMeshBuilder.PLAYER)
			if _triangles(mesh) > 0:
				outlines[_outline(mesh)] = true
		_check(outlines.size() == int(spec[2]), "%s comes in %d different shapes (%d)" % [spec[0], spec[2], outlines.size()])

func _moving(car: CarVisual) -> void:
	var motor := FormulaCarController.new()
	add_child(motor)
	var flap_closed := car.flap_angle()
	var arm_at_rest := car.arm_transform(1)
	var susp_at_rest := car.suspension_angle(1)
	motor.wheel_travel[1] = 0.05
	motor.brake = 1.0
	motor.vx = 80.0
	for i in 90:
		car.update_visual(1.0 / 60.0, 80.0, 0.2, true, false, motor)
	_check(absf(car.flap_angle() - flap_closed) > 0.3, "the DRS flap opens")
	_check(absf(car.suspension_angle(1) - susp_at_rest) > 0.05 and absf(car.suspension_angle(0)) < 0.01, "a suspension arm follows its own wheel")
	_check(not car.arm_transform(1).is_equal_approx(arm_at_rest), "the driver's arms follow the steering wheel")
	_check(car.disc_glow() > 0.5, "the discs glow under hard braking")
	motor.free()

func _run() -> void:
	Settings.use_default_assists()
	for level in 4:
		var meshes := CarMeshBuilder.meshes(level)
		var wanted: Array = NEEDED + (CLOSE if level == CarMeshBuilder.PLAYER else [])
		var missing := wanted.filter(func(n: String) -> bool: return _triangles(CarMeshBuilder.mesh(n, level, CarMeshBuilder.shape(0))) == 0)
		_check(missing.is_empty(), "level %d has every part (missing %s)" % [level, missing])
		for team in [0, 1, 2, 3]:
			var count := _car(level, CarMeshBuilder.shape(team))
			_check(count >= BUDGET[level][0] and count <= BUDGET[level][1], "level %d team %d: %d triangles (%d - %d)" % [level, team, count, BUDGET[level][0], BUDGET[level][1]])
		var stray := meshes.keys().filter(func(n: String) -> bool: return meshes[n] == null)
		_check(stray.is_empty(), "level %d has no empty objects %s" % [level, stray])
	_shapes()

	for team in [0, 5, 11]:
		var body: Dictionary = CarMeshBuilder.whole(CarMeshBuilder.PLAYER, CarMeshBuilder.shape(team))
		var bounds: AABB = (body["paint"] as Mesh).get_aabb()
		_check(absf(bounds.position.x + bounds.size.x * 0.5) < 0.01 and bounds.size.x > 1.7 and bounds.size.x < 2.1, "team %d body is symmetric and %.2f m wide" % [team, bounds.size.x])
		_check(bounds.position.z > -3.1 and bounds.end.z < 2.7 and bounds.position.y > 0.0, "it spans %.2f to %.2f m and clears the road" % [bounds.position.z, bounds.end.z])

	var car := CarVisual.new()
	add_child(car)
	car.setup(0)
	var used := car.material_kinds()
	var absent := MATERIALS.filter(func(m: String) -> bool: return not used.has(m))
	_check(absent.is_empty(), "the car wears all seven materials (missing %s)" % [absent])
	_moving(car)
	car.set_compound(TireSet.Compound.SOFT)
	var damage := DamageModel.new()
	damage.zones[DamageModel.Zone.FRONT_WING_L] = 0.0
	car.set_damage(damage)
	var tyre: MeshInstance3D = car._tyres[0]
	var fine := tyre.mesh
	car.set_level(CarMeshBuilder.MID)
	_check(tyre.mesh != fine and _triangles(tyre.mesh) < _triangles(fine) / 3, "a distant car wears the light model")
	_check(not car.parts.zone_visible(DamageModel.Zone.FRONT_WING_L) and car.parts.zone_visible(DamageModel.Zone.FRONT_WING_R), "it keeps its damage")
	_check(tyre.get_instance_shader_parameter("compound_color") == TireSet.COLORS[TireSet.Compound.SOFT], "and its tyres")
	car.set_level(CarMeshBuilder.PLAYER)
	_check(tyre.mesh == fine, "and comes back")

	# The contact shadow is shaped like a car: darkest where the tyres touch, gone past them.
	var shade := TextureFactory.contact_shadow().get_image()
	var at := func(x: float, z: float) -> float:
		var u := x / CarVisual.SHADOW_SIZE.x + 0.5
		var v := z / CarVisual.SHADOW_SIZE.y + 0.5
		return shade.get_pixel(int(u * (shade.get_width() - 1)), int(v * (shade.get_height() - 1))).a
	_check(at.call(CarMeshBuilder.TRACK_X, CarMeshBuilder.FRONT_Z) > 0.85 and at.call(-CarMeshBuilder.TRACK_X, CarMeshBuilder.REAR_Z) > 0.85, "dark under the tyres")
	_check(at.call(0.0, 0.3) > 0.55, "and under the floor")
	_check(at.call(1.25, 0.0) < 0.2 and at.call(1.3, 3.1) < 0.05, "open beside the car and at the corners")

	print("MODEL TEST: %d failure(s)" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)
