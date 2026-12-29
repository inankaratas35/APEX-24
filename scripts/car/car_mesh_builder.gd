class_name CarMeshBuilder
extends RefCounted
## Procedural open-wheel car.  Forward is -Z, origin on the ground between the axles.
## Meshes are built once and shared by all 24 cars.

const FRONT_Z := -1.80
const REAR_Z := 1.70
const WHEEL_R := 0.34
const TRACK_X := 0.82

static var _cache: Dictionary = {}

static var _far: ArrayMesh

## The whole car as two surfaces (livery, dark parts) for cars in the distance.
static func far_mesh() -> ArrayMesh:
	if _far != null:
		return _far
	var parts := meshes()
	var livery := SurfaceTool.new()
	var dark := SurfaceTool.new()
	for key in ["paint", "nose_paint", "pod_l_paint", "pod_r_paint", "cover_paint", "fw_l_paint", "fw_r_paint", "fw_l_plate", "fw_r_plate", "rw_paint"]:
		livery.append_from(parts[key], 0, Transform3D.IDENTITY)
	for key in ["carbon", "halo", "suit", "nose_carbon", "pod_l_carbon", "pod_r_carbon", "cover_carbon", "diffuser_carbon",
			"susp_fl", "susp_fr", "susp_rl", "susp_rr", "fw_l_carbon", "fw_r_carbon", "rw_carbon"]:
		dark.append_from(parts[key], 0, Transform3D.IDENTITY)
	for i in 4:
		var front := i < 2
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := Vector3(side * TRACK_X, WHEEL_R, FRONT_Z if front else REAR_Z)
		var basis := Basis.IDENTITY if side > 0.0 else Basis(Vector3.UP, PI)
		dark.append_from(parts["front_tyre" if front else "rear_tyre"], 0, Transform3D(basis, at))
	_far = livery.commit()
	dark.commit(_far)
	return _far

static var _whole: Dictionary = {}

## The undamaged car's body as one mesh per material.  The separate zone meshes are only
## needed once something bends or comes off, and cost twenty draws a car until then.
static func whole() -> Dictionary:
	if _whole.is_empty():
		var parts := meshes()
		var paint := ["paint", "nose_paint", "pod_l_paint", "pod_r_paint", "cover_paint", "fw_l_paint", "fw_r_paint", "fw_l_plate", "fw_r_plate", "rw_paint"]
		var carbon := ["carbon", "nose_carbon", "pod_l_carbon", "pod_r_carbon", "cover_carbon", "diffuser_carbon",
			"susp_fl", "susp_fr", "susp_rl", "susp_rr", "fw_l_carbon", "fw_r_carbon", "rw_carbon"]
		_whole = {"paint": _join(paint), "carbon": _join(carbon), "carbon_halo": _join(carbon + ["halo"])}
	return _whole

static func _join(keys: Array) -> ArrayMesh:
	var parts := meshes()
	var tool := SurfaceTool.new()
	for key: String in keys:
		tool.append_from(parts[key], 0, Transform3D.IDENTITY)
	return tool.commit()

static func meshes() -> Dictionary:
	if _cache.is_empty():
		_build()
	return _cache

static func _build() -> void:
	var paint := MeshUtil.begin()
	var carbon := MeshUtil.begin()

	# Parts that can come off are built as their own meshes.
	var breakable := {}
	# Tapered nose and monocoque.  [z, x, half_width, bottom, top, exponent]
	var nose := MeshUtil.begin()
	var nose_carbon := MeshUtil.begin()
	MeshUtil.loft(nose, [[-2.78, 0, 0.07, 0.24, 0.33, 2.5], [-2.25, 0, 0.13, 0.22, 0.43, 2.5], [-1.45, 0, 0.23, 0.18, 0.57, 3.0]], 24)
	MeshUtil.loft(paint, [[-1.45, 0, 0.23, 0.18, 0.57, 3.0], [-0.65, 0, 0.35, 0.14, 0.65, 3.5], [-0.35, 0, 0.38, 0.14, 0.68, 3.5]], 24)
	MeshUtil.box(carbon, Vector3(0, 0.37, -1.44), Vector3(0.38, 0.32, 0.03))      # front bulkhead
	# Cockpit side walls leave the driver visible.
	for side in [-1.0, 1.0]:
		var key := "pod_l" if side < 0.0 else "pod_r"
		var pod := MeshUtil.begin()
		var pod_carbon := MeshUtil.begin()
		MeshUtil.loft(paint, [[-0.36, side * 0.31, 0.08, 0.16, 0.70, 3.0], [0.15, side * 0.33, 0.08, 0.16, 0.66, 3.0], [0.42, side * 0.28, 0.08, 0.16, 0.68, 3.0]], 12)
		# Undercut sidepods.
		MeshUtil.loft(pod, [[-0.48, side * 0.54, 0.20, 0.30, 0.57, 4.0], [-0.05, side * 0.57, 0.26, 0.27, 0.59, 3.5],
			[0.65, side * 0.50, 0.24, 0.17, 0.50, 3.0], [1.45, side * 0.34, 0.10, 0.17, 0.35, 2.5]], 18)
		# Radiator inlet, and the radiator core the bodywork hides.
		MeshUtil.box(pod_carbon, Vector3(side * 0.55, 0.45, -0.50), Vector3(0.30, 0.16, 0.04))
		MeshUtil.box(carbon, Vector3(side * 0.45, 0.33, 0.10), Vector3(0.10, 0.26, 0.60), Basis(Vector3.UP, side * 0.25))
		# Mirrors.
		MeshUtil.box(paint, Vector3(side * 0.55, 0.74, -0.42), Vector3(0.16, 0.08, 0.07))
		MeshUtil.tube(carbon, [Vector3(side * 0.37, 0.66, -0.38), Vector3(side * 0.52, 0.72, -0.42)], 0.012)
		breakable[key + "_paint"] = MeshUtil.commit(pod)
		breakable[key + "_carbon"] = MeshUtil.commit(pod_carbon)
	# Engine cover and airbox, over the engine itself.
	var cover := MeshUtil.begin()
	var cover_carbon := MeshUtil.begin()
	MeshUtil.loft(cover, [[0.30, 0, 0.34, 0.16, 0.66, 3.0], [0.62, 0, 0.20, 0.18, 1.00, 2.2], [1.30, 0, 0.15, 0.22, 0.80, 2.2], [2.05, 0, 0.07, 0.28, 0.48, 2.0]], 20)
	MeshUtil.box(cover_carbon, Vector3(0, 0.90, 0.56), Vector3(0.20, 0.13, 0.08))
	MeshUtil.box(cover, Vector3(0, 0.80, 1.35), Vector3(0.02, 0.24, 0.75))
	MeshUtil.box(carbon, Vector3(0, 0.34, 1.05), Vector3(0.22, 0.30, 1.10))
	for i in 5:
		MeshUtil.box(carbon, Vector3(0, 0.51, 0.65 + i * 0.19), Vector3(0.30, 0.05, 0.08))

	# Floor and plank; the diffuser is a breakable part of its own.
	MeshUtil.box(carbon, Vector3(0, 0.11, 0.25), Vector3(1.55, 0.04, 2.6))
	MeshUtil.box(carbon, Vector3(0, 0.075, -0.3), Vector3(0.34, 0.03, 3.2))
	for side in [-1.0, 1.0]:
		MeshUtil.box(carbon, Vector3(side * 0.79, 0.17, 0.35), Vector3(0.03, 0.09, 2.1))
	var diffuser := MeshUtil.begin()
	MeshUtil.box(diffuser, Vector3(0, 0.20, 1.98), Vector3(1.0, 0.03, 0.55), Basis(Vector3.RIGHT, -0.22))
	for i in range(-3, 4):
		MeshUtil.box(diffuser, Vector3(i * 0.16, 0.16, 2.02), Vector3(0.015, 0.17, 0.52), Basis(Vector3.RIGHT, -0.22))
	breakable["nose_paint"] = MeshUtil.commit(nose)
	breakable["cover_paint"] = MeshUtil.commit(cover)
	breakable["cover_carbon"] = MeshUtil.commit(cover_carbon)
	breakable["diffuser_carbon"] = MeshUtil.commit(diffuser)

	# Multi-element front wing: each half is its own mesh so it can bend and break off.
	for side in [-1.0, 1.0]:
		var elements_paint := MeshUtil.begin()
		var elements_carbon := MeshUtil.begin()
		var plate := MeshUtil.begin()
		MeshUtil.box(elements_carbon, Vector3(side * 0.52, 0.125, -2.82), Vector3(0.90, 0.022, 0.34), Basis(Vector3.UP, side * 0.07))
		MeshUtil.box(elements_paint, Vector3(side * 0.57, 0.19, -2.66), Vector3(0.80, 0.02, 0.24), Basis(Vector3.RIGHT, -0.20))
		MeshUtil.box(elements_paint, Vector3(side * 0.62, 0.26, -2.54), Vector3(0.70, 0.018, 0.17), Basis(Vector3.RIGHT, -0.38))
		MeshUtil.box(plate, Vector3(side * 0.98, 0.22, -2.70), Vector3(0.028, 0.25, 0.56))
		# The stubs of the wing pillars stay on the nose when the wing is gone.
		MeshUtil.tube(nose_carbon, [Vector3(side * 0.07, 0.25, -2.62), Vector3(side * 0.09, 0.13, -2.80)], 0.018)
		var key := "fw_l" if side < 0.0 else "fw_r"
		breakable[key + "_paint"] = MeshUtil.commit(elements_paint)
		breakable[key + "_carbon"] = MeshUtil.commit(elements_carbon)
		breakable[key + "_plate"] = MeshUtil.commit(plate)
		MeshUtil.box(carbon, Vector3(side * 0.53, 0.36, 2.20), Vector3(0.024, 0.20, 0.22))
	var rw_paint := MeshUtil.begin()
	var rw_carbon := MeshUtil.begin()
	for side in [-1.0, 1.0]:
		MeshUtil.box(rw_paint, Vector3(side * 0.53, 0.72, 2.26), Vector3(0.028, 0.56, 0.52))
	MeshUtil.box(rw_carbon, Vector3(0, 0.84, 2.22), Vector3(1.04, 0.04, 0.34), Basis(Vector3.RIGHT, -0.18))
	breakable["rw_paint"] = MeshUtil.commit(rw_paint)
	breakable["rw_carbon"] = MeshUtil.commit(rw_carbon)
	MeshUtil.box(carbon, Vector3(0, 0.47, 2.18), Vector3(1.02, 0.025, 0.18), Basis(Vector3.RIGHT, -0.2))
	MeshUtil.box(carbon, Vector3(0, 0.62, 2.12), Vector3(0.05, 0.44, 0.16))

	# Halo.
	var halo := MeshUtil.begin()
	for side in [-1.0, 1.0]:
		MeshUtil.tube(halo, [Vector3(side * 0.33, 0.68, 0.42), Vector3(side * 0.34, 0.90, 0.10), Vector3(side * 0.26, 0.95, -0.28), Vector3(0, 0.93, -0.55)], 0.034)
	MeshUtil.tube(halo, [Vector3(0, 0.93, -0.55), Vector3(0, 0.63, -0.68)], 0.032)

	breakable["nose_carbon"] = MeshUtil.commit(nose_carbon)

	# Suspension wishbones and push rods, one mesh per corner.
	for side in [-1.0, 1.0]:
		var front := MeshUtil.begin()
		var rear := MeshUtil.begin()
		for z in [FRONT_Z - 0.28, FRONT_Z + 0.30]:
			MeshUtil.tube(front, [Vector3(side * 0.18, 0.45, z), Vector3(side * 0.66, 0.44, FRONT_Z)], 0.016, 6)
			MeshUtil.tube(front, [Vector3(side * 0.18, 0.22, z), Vector3(side * 0.66, 0.23, FRONT_Z)], 0.016, 6)
		MeshUtil.tube(front, [Vector3(side * 0.64, 0.24, FRONT_Z), Vector3(side * 0.20, 0.52, FRONT_Z)], 0.018, 6)
		for z in [REAR_Z - 0.40, REAR_Z + 0.22]:
			MeshUtil.tube(rear, [Vector3(side * 0.16, 0.44, z), Vector3(side * 0.60, 0.42, REAR_Z)], 0.02, 6)
			MeshUtil.tube(rear, [Vector3(side * 0.16, 0.22, z), Vector3(side * 0.60, 0.24, REAR_Z)], 0.02, 6)
		breakable["susp_f" + ("l" if side < 0.0 else "r")] = MeshUtil.commit(front)
		breakable["susp_r" + ("l" if side < 0.0 else "r")] = MeshUtil.commit(rear)

	# Driver arms and steering wheel.
	var suit := MeshUtil.begin()
	for side in [-1.0, 1.0]:
		MeshUtil.tube(suit, [Vector3(side * 0.20, 0.55, 0.30), Vector3(side * 0.22, 0.58, -0.02), Vector3(side * 0.10, 0.66, -0.26)], 0.048)
	MeshUtil.loft(suit, [[0.12, 0, 0.20, 0.30, 0.66, 2.5], [0.40, 0, 0.22, 0.30, 0.70, 2.5]], 14)
	# The wheel is its own mesh so it can turn in the driver's hands.
	var helm := MeshUtil.begin()
	MeshUtil.box(helm, Vector3.ZERO, Vector3(0.22, 0.11, 0.03))
	for side in [-1.0, 1.0]:
		MeshUtil.box(helm, Vector3(side * 0.13, -0.01, 0.0), Vector3(0.045, 0.14, 0.04))

	var flap := MeshUtil.begin()
	MeshUtil.box(flap, Vector3(0, 0.0, 0.095), Vector3(1.04, 0.028, 0.19))

	# Wheels: tyre, then rim with spokes.  Built for the +X side; mirrored by rotation.
	var fronts := {}
	for spec in [["front", 0.34], ["rear", 0.44]]:
		var w: float = spec[1] * 0.5
		var tyre := MeshUtil.begin()
		MeshUtil.revolve(tyre, [Vector2(-w, 0.20), Vector2(-w, 0.27), Vector2(-w + 0.015, 0.315), Vector2(-w + 0.055, 0.34),
			Vector2(w - 0.055, 0.34), Vector2(w - 0.015, 0.315), Vector2(w, 0.27), Vector2(w, 0.20)], 32)
		var rim := MeshUtil.begin()
		MeshUtil.revolve(rim, [Vector2(w - 0.06, 0.04), Vector2(w - 0.07, 0.17), Vector2(w - 0.01, 0.19), Vector2(w - 0.005, 0.205), Vector2(w - 0.03, 0.21), Vector2(-w + 0.02, 0.20)], 28)
		MeshUtil.revolve(rim, [Vector2(w + 0.01, 0.0), Vector2(w - 0.005, 0.05), Vector2(w - 0.06, 0.06)], 14)
		for s in 10:
			var rot := Basis(Vector3.RIGHT, TAU * s / 10.0)
			MeshUtil.box(rim, rot * Vector3(w - 0.04, 0.11, 0), Vector3(0.018, 0.14, 0.022), rot)
		fronts[spec[0] + "_tyre"] = MeshUtil.commit(tyre)
		fronts[spec[0] + "_rim"] = MeshUtil.commit(rim)

	var led := MeshUtil.begin()
	MeshUtil.box(led, Vector3(0, 0.36, 2.40), Vector3(0.12, 0.09, 0.05))

	_cache = {
		"paint": MeshUtil.commit(paint),
		"carbon": MeshUtil.commit(carbon),
		"suit": MeshUtil.commit(suit),
		"flap": MeshUtil.commit(flap),
		"halo": MeshUtil.commit(halo),
		"helm": MeshUtil.commit(helm),
		"led": MeshUtil.commit(led),
	}
	_cache.merge(fronts)
	_cache.merge(breakable)
