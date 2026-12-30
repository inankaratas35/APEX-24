class_name CarMeshBuilder
extends RefCounted
## The open-wheel car, loaded from the models tools/generate_f1_car.py builds in Blender.
## Forward is -Z, origin on the ground between the axles.  Meshes are shared by all 24 cars.
## Four levels of detail use the same names and the same texture layout:
## PLAYER (the car in front of the camera), NEAR, MID and FAR.
##
## A part is called "<group>_<material>", plus "_v<n>" where the teams differ in shape
## (nose, sidepods, front wing tips).

const FRONT_Z := -1.80
const REAR_Z := 1.70
const WHEEL_R := 0.34
const TRACK_X := 0.82
const FOLDER := "res://assets/models/car"
## R,G: tangent-space normal (panel lines, hatches, screws), B: ambient occlusion.
const MAPS := "res://assets/models/car/car_maps.png"

enum { PLAYER, NEAR, MID, FAR }

const MATERIALS := ["paint", "matte", "carbon", "metal", "rubber", "glass", "fabric"]
## Groups that make up the undamaged body.  The suspension, the DRS flap and the parts in
## the driver's hands move, so they are never merged into it.
const BODY := ["body_", "nose_", "fw_l_", "fw_r_", "pod_l_", "pod_r_", "cover_", "rw_", "floor_"]
const SHAPES := [4, 3, 4]        # noses, sidepods, front wing tips

static var _cache: Dictionary = {}     # level -> {name: Mesh}
static var _whole: Dictionary = {}     # level and shape -> {material: ArrayMesh}
static var _far: Dictionary = {}       # shape -> ArrayMesh

static func maps() -> Texture2D:
	return load(MAPS)

## A team's nose, sidepod and wing-tip shapes.  The first two give all twelve pairs and the
## third follows from them, so every two teams differ in at least two of the three.
static func shape(team: int) -> Array:
	var nose := team % int(SHAPES[0])
	var pod := team % int(SHAPES[1])
	return [nose, pod, (nose + pod) % int(SHAPES[2])]

## The team-shape number in a part's name, or -1 for a part every team has.
static func variant_of(name: String) -> int:
	var at := name.rfind("_v")
	return name.substr(at + 2).to_int() if at > 0 and name.substr(at + 2).is_valid_int() else -1

## Which of the three shapes a variant part belongs to.
static func axis_of(name: String) -> int:
	if name.begins_with("nose_"):
		return 0
	return 1 if name.begins_with("pod_") else 2

## The material a part is made of: the last word of its name.
static func material_of(name: String) -> String:
	var plain := name.substr(0, name.rfind("_v")) if variant_of(name) >= 0 else name
	return plain.substr(plain.rfind("_") + 1)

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

## The mesh called `key` in the given team shape, or an empty one where there is no such part.
static func mesh(key: String, level: int, shaped: Array = [0, 0, 0]) -> Mesh:
	var parts := meshes(level)
	var found: Mesh = parts.get(key)
	if found == null:
		found = parts.get("%s_v%d" % [key, int(shaped[axis_of(key)])])
	return found if found != null else ArrayMesh.new()

## The names (without team shape) of every part starting with `prefix`, at full detail.
static func keys(prefix: String) -> Array:
	var out := {}
	for name: String in meshes(PLAYER):
		if name.begins_with(prefix):
			out[name.substr(0, name.rfind("_v")) if variant_of(name) >= 0 else name] = true
	return out.keys()

## The part names of one team's car.
static func _of_shape(level: int, shaped: Array) -> Array:
	return meshes(level).keys().filter(func(n: String) -> bool:
		var v := variant_of(n)
		return v < 0 or v == int(shaped[axis_of(n)]))

## The undamaged car's body as one mesh per material ("carbon_halo": the halo left in bare
## carbon).  The separate zone meshes are only needed once something bends or comes off,
## and cost dozens of draws a car until then.
static func whole(level: int = PLAYER, shaped: Array = [0, 0, 0]) -> Dictionary:
	var at := "%d %s" % [level, shaped]
	if not _whole.has(at):
		var names := _of_shape(level, shaped)
		var out := {}
		for material: String in MATERIALS:
			var wanted := names.filter(func(n: String) -> bool:
				return material_of(n) == material and BODY.any(func(group: String) -> bool: return n.begins_with(group)))
			if material == "metal" and names.has("halo_metal"):
				wanted.append("halo_metal")
			if not wanted.is_empty():
				out[material] = _join(wanted, level)
			if material == "carbon":
				out["carbon_halo"] = _join(wanted + ["halo"], level)
		_whole[at] = out
	return _whole[at]

static func _join(names: Array, level: int) -> ArrayMesh:
	var parts := meshes(level)
	var tool := SurfaceTool.new()
	for key: String in names:
		if parts.has(key):
			tool.append_from(parts[key], 0, Transform3D.IDENTITY)
	return tool.commit()

## The whole car as two surfaces (livery, dark parts) for cars in the distance.
static func far_mesh(shaped: Array = [0, 0, 0]) -> ArrayMesh:
	var at := str(shaped)
	if _far.has(at):
		return _far[at]
	var parts := meshes(FAR)
	var livery := SurfaceTool.new()
	var dark := SurfaceTool.new()
	for key: String in _of_shape(FAR, shaped):
		if key.ends_with("_tyre") or key.begins_with("helm"):
			continue
		var tool := livery if material_of(key) == "paint" else dark
		# The flap is built about its hinge: here it is put there, shut.
		var at_hinge := Transform3D(Basis(Vector3.RIGHT, -0.6), Vector3(0.0, 0.95, 2.26))
		tool.append_from(parts[key], 0, at_hinge if key.begins_with("flap_") else Transform3D.IDENTITY)
	for i in 4:
		var front := i < 2
		var side := -1.0 if i % 2 == 0 else 1.0
		var spot := Vector3(side * TRACK_X, WHEEL_R, FRONT_Z if front else REAR_Z)
		var basis := Basis.IDENTITY if side > 0.0 else Basis(Vector3.UP, PI)
		dark.append_from(parts["front_tyre" if front else "rear_tyre"], 0, Transform3D(basis, spot))
	var out := livery.commit()
	dark.commit(out)
	_far[at] = out
	return out
