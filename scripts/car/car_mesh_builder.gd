class_name CarMeshBuilder
extends RefCounted
## The open-wheel car, loaded from the models tools/generate_f1_car.py builds in Blender.
## Forward is -Z, origin on the ground between the axles.  Meshes are shared by all 24 cars.
## Four levels of detail use the same names and the same texture layout:
## PLAYER (the car in front of the camera), NEAR, MID and FAR.

const FRONT_Z := -1.80
const REAR_Z := 1.70
const WHEEL_R := 0.34
const TRACK_X := 0.82
const FOLDER := "res://assets/models/car"
## R,G: tangent-space normal (panel lines, hatches, screws), B: ambient occlusion.
const MAPS := "res://assets/models/car/car_maps.png"

enum { PLAYER, NEAR, MID, FAR }

const PAINTED := ["paint", "nose_paint", "pod_l_paint", "pod_r_paint", "cover_paint", "fw_l_paint", "fw_r_paint", "fw_l_plate", "fw_r_plate", "rw_paint"]
const CARBON_PARTS := ["carbon", "nose_carbon", "pod_l_carbon", "pod_r_carbon", "cover_carbon", "diffuser_carbon",
	"susp_fl", "susp_fr", "susp_rl", "susp_rr", "fw_l_carbon", "fw_r_carbon", "rw_carbon"]

static var _cache: Dictionary = {}     # level -> {name: Mesh}
static var _whole: Dictionary = {}     # level -> {material: ArrayMesh}
static var _far: ArrayMesh

static func maps() -> Texture2D:
	return load(MAPS)

## Every part of one level.  A part a distant level leaves out is simply missing.
static func meshes(level: int = PLAYER) -> Dictionary:
	if not _cache.has(level):
		var found := {}
		var root: Node = (load(FOLDER.path_join("car_%d.glb" % level)) as PackedScene).instantiate()
		for node in root.find_children("*", "MeshInstance3D", true, false):
			found[String(node.name)] = (node as MeshInstance3D).mesh
		root.free()
		_cache[level] = found
	return _cache[level]

## The mesh called `key`, or an empty one where this level has no such part.
static func mesh(key: String, level: int) -> Mesh:
	var found: Mesh = meshes(level).get(key)
	return found if found != null else ArrayMesh.new()

## The undamaged car's body as one mesh per material.  The separate zone meshes are only
## needed once something bends or comes off, and cost twenty draws a car until then.
static func whole(level: int = PLAYER) -> Dictionary:
	if not _whole.has(level):
		_whole[level] = {"paint": _join(PAINTED, level), "carbon": _join(CARBON_PARTS, level), "carbon_halo": _join(CARBON_PARTS + ["halo"], level)}
	return _whole[level]

static func _join(keys: Array, level: int) -> ArrayMesh:
	var parts := meshes(level)
	var tool := SurfaceTool.new()
	for key: String in keys:
		if parts.has(key):
			tool.append_from(parts[key], 0, Transform3D.IDENTITY)
	return tool.commit()

## The whole car as two surfaces (livery, dark parts) for cars in the distance.
static func far_mesh() -> ArrayMesh:
	if _far != null:
		return _far
	var parts := meshes(FAR)
	var livery := SurfaceTool.new()
	var dark := SurfaceTool.new()
	for key: String in PAINTED:
		if parts.has(key):
			livery.append_from(parts[key], 0, Transform3D.IDENTITY)
	for key: String in CARBON_PARTS + ["halo", "suit"]:
		if parts.has(key):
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
