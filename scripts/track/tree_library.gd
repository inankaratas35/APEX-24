class_name TreeLibrary
extends RefCounted
## The modelled plants: meshes at two levels of detail and a billboard atlas of the same eight,
## all made by tools/generate_scenery.py.

const FOLDER := "res://assets/models/scenery"
const NAMES := ["pine_a", "pine_b", "pine_c", "broad_a", "broad_b", "broad_c", "cypress", "bush"]
const PINES := [0, 1, 2]
const BROADS := [3, 4, 5]
const CYPRESS := [6]
const BUSH := [7]

static var _meshes := {}
static var _material: ShaderMaterial
static var _far_material: ShaderMaterial
static var _far_quad: ArrayMesh

## `lod` is "near" or "mid".
static func mesh(index: int, lod: String) -> ArrayMesh:
	if _meshes.is_empty():
		var scene: Node = (load(FOLDER.path_join("trees.glb")) as PackedScene).instantiate()
		for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(mi.name)] = mi.mesh
		scene.free()
	return _meshes[NAMES[index] + "_" + lod]

## Width and height in metres, as the billboard atlas was drawn.
static func size(index: int) -> Vector2:
	var box := mesh(index, "near").get_aabb()
	return Vector2(maxf(absf(box.position.x), absf(box.end.x)) * 2.0, box.end.y)

static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/tree.gdshader")
		_material.set_shader_parameter("foliage", load(FOLDER.path_join("foliage.png")))
	return _material

static func far_material() -> ShaderMaterial:
	if _far_material == null:
		_far_material = ShaderMaterial.new()
		_far_material.shader = load("res://shaders/tree_far.gdshader")
		_far_material.set_shader_parameter("atlas", load(FOLDER.path_join("tree_far.png")))
	return _far_material

## A unit card standing on its bottom edge, scaled per tree.
static func far_quad() -> ArrayMesh:
	if _far_quad == null:
		var st := MeshUtil.begin()
		var n := Vector3.BACK
		MeshUtil.quad(st, [Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)],
			[n, n, n, n], [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
		_far_quad = MeshUtil.commit(st, null, false)
	return _far_quad
