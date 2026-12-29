class_name Forest
extends Node3D
## Trees in square chunks, each drawn three ways by distance: the full model, a lighter one,
## and a flat picture of itself.  All three hold the same trees.

const CHUNK := 96.0
const NEAR := 35.0        # metres of full detail, before the LOD setting is added
const FAR := 750.0        # metres at the High preset

var chunks: Array[Dictionary] = []    # {road, kinds, near: {kind: mmi}, mid: {kind: mmi}, far}

## Each spot: {kind: TreeLibrary index, at: Transform3D, tint: linear Color, road: bool}.
## Their order should be random: drawing fewer keeps the first of each chunk.
func build(spots: Array) -> void:
	var groups := {}
	for spot: Dictionary in spots:
		var o: Vector3 = (spot["at"] as Transform3D).origin
		var key := Vector3i(floori(o.x / CHUNK), floori(o.z / CHUNK), int(spot["road"]))
		if not groups.has(key):
			groups[key] = []
		groups[key].append(spot)
	for key: Vector3i in groups:
		_chunk(groups[key], key.z == 1)

func _chunk(list: Array, road: bool) -> void:
	var centre := Vector3.ZERO
	for spot: Dictionary in list:
		centre += (spot["at"] as Transform3D).origin
	centre /= list.size()
	var box := AABB(Vector3.ZERO, Vector3.ZERO)
	var kinds := PackedInt32Array()
	var by_kind := {}
	for spot: Dictionary in list:
		var o: Vector3 = (spot["at"] as Transform3D).origin - centre
		box = box.expand(o - Vector3(8, 1, 8)).expand(o + Vector3(8, 16, 8))
		var kind: int = spot["kind"]
		kinds.append(kind)
		if not by_kind.has(kind):
			by_kind[kind] = []
		by_kind[kind].append(spot)
	var chunk := {"road": road, "kinds": kinds, "near": {}, "mid": {}, "far": null}
	for kind: int in by_kind:
		for lod in ["near", "mid"]:
			var multi := _multi(TreeLibrary.mesh(kind, lod), by_kind[kind].size(), false)
			for k in by_kind[kind].size():
				var spot: Dictionary = by_kind[kind][k]
				var at: Transform3D = spot["at"]
				at.origin -= centre
				multi.set_instance_transform(k, at)
				multi.set_instance_color(k, spot["tint"])
			chunk[lod][kind] = _instance(multi, TreeLibrary.material(), centre, box)
	var far := _multi(TreeLibrary.far_quad(), list.size(), true)
	for k in list.size():
		var spot: Dictionary = list[k]
		var at: Transform3D = spot["at"]
		var size := TreeLibrary.size(spot["kind"])
		var stretch := at.basis.get_scale()
		var card := Basis.from_scale(Vector3(size.x * stretch.x, size.y * stretch.y, size.x * stretch.x))
		far.set_instance_transform(k, Transform3D(card, at.origin - centre))
		far.set_instance_color(k, spot["tint"])
		far.set_instance_custom_data(k, Color(float(spot["kind"]), 0, 0, 0))
	chunk["far"] = _instance(far, TreeLibrary.far_material(), centre, box)
	chunks.append(chunk)

func _multi(mesh: Mesh, count: int, custom: bool) -> MultiMesh:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = custom
	multi.mesh = mesh
	multi.instance_count = count
	return multi

## The three versions of a chunk share one box, so they swap at the same moment.
func _instance(multi: MultiMesh, material: Material, centre: Vector3, box: AABB) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = multi
	mmi.material_override = material
	mmi.position = centre
	mmi.custom_aabb = box
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mmi)
	return mmi

## `fraction` of the trees, draw distance scale, LOD setting in metres, shadow quality 0..4.
func apply(fraction: float, reach: float, lod: float, quality: int) -> void:
	var near_end := NEAR + lod
	var mid_end := near_end * 2.6
	var far_end := maxf(FAR * reach, mid_end + 30.0)
	for chunk: Dictionary in chunks:
		var kinds: PackedInt32Array = chunk["kinds"]
		var cut := int(kinds.size() * fraction)
		var counts := {}
		for k in cut:
			counts[kinds[k]] = int(counts.get(kinds[k], 0)) + 1
		var casts: bool = quality >= 4 or (quality >= 3 and chunk["road"])
		for level in [["near", 0.0, near_end], ["mid", near_end, mid_end]]:
			for kind: int in chunk[level[0]]:
				var mmi: MultiMeshInstance3D = chunk[level[0]][kind]
				mmi.multimesh.visible_instance_count = counts.get(kind, 0)
				mmi.visibility_range_begin = level[1]
				mmi.visibility_range_end = level[2]
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var far: MultiMeshInstance3D = chunk["far"]
		far.multimesh.visible_instance_count = cut
		far.visibility_range_begin = mid_end
		far.visibility_range_end = far_end

## The modelled versions of the chunks beside the road, which shade it.
func roadside() -> Array:
	var out: Array = []
	for chunk: Dictionary in chunks:
		if chunk["road"]:
			out.append_array(chunk["near"].values())
			out.append_array(chunk["mid"].values())
	return out

func all() -> Array:
	var out: Array = []
	for chunk: Dictionary in chunks:
		out.append_array(chunk["near"].values())
		out.append_array(chunk["mid"].values())
		out.append(chunk["far"])
	return out
