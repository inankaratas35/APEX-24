extends Node
## The modelled car: every breakable part exists at every level of detail, the triangle
## budgets hold, and swapping levels keeps the livery, the damage and the tyres.
##   godot --headless --path . res://tools/model_test.tscn

## Triangles a whole car may cost, per level: player, near, mid, far.
const BUDGET := [[80000, 150000], [15000, 25000], [5000, 8000], [1000, 4000]]
## Parts that damage, detachment and the livery rely on.
const NEEDED := ["paint", "carbon", "halo", "nose_paint", "nose_carbon", "pod_l_paint", "pod_r_paint", "cover_paint", "cover_carbon",
	"fw_l_paint", "fw_r_paint", "fw_l_carbon", "fw_r_carbon", "fw_l_plate", "fw_r_plate", "rw_paint", "rw_carbon", "flap",
	"diffuser_carbon", "susp_fl", "susp_fr", "susp_rl", "susp_rr", "front_tyre", "rear_tyre", "helmet"]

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

## One car: both wheels of an axle share a mesh, and only one helmet pattern is worn.
func _car(level: int) -> int:
	var total := 0
	var meshes := CarMeshBuilder.meshes(level)
	for name: String in meshes:
		var times := 2 if name.begins_with("front_") or name.begins_with("rear_") else 1
		if name.begins_with("helmet_trim_") and name != "helmet_trim_0":
			times = 0
		total += times * _triangles(meshes[name])
	return total

func _run() -> void:
	Settings.use_default_assists()
	for level in 4:
		var meshes := CarMeshBuilder.meshes(level)
		var missing := NEEDED.filter(func(n: String) -> bool: return not meshes.has(n) or _triangles(meshes[n]) == 0)
		_check(missing.is_empty(), "level %d has every part (missing %s)" % [level, missing])
		var count := _car(level)
		_check(count >= BUDGET[level][0] and count <= BUDGET[level][1], "level %d: %d triangles a car (%d - %d)" % [level, count, BUDGET[level][0], BUDGET[level][1]])

	var bounds: AABB = CarMeshBuilder.whole()["paint"].get_aabb()
	_check(absf(bounds.position.x + bounds.size.x * 0.5) < 0.01 and bounds.size.x > 1.7 and bounds.size.x < 2.1, "the body is symmetric and %.2f m wide" % bounds.size.x)
	_check(bounds.position.z > -3.1 and bounds.end.z < 2.7 and bounds.position.y > 0.0, "it spans %.2f to %.2f m and clears the road" % [bounds.position.z, bounds.end.z])

	var car := CarVisual.new()
	add_child(car)
	car.setup(0)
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
