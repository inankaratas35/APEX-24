class_name VergeGrass
extends Node3D
## Short tufts of grass along the first metres of the verge, drawn only close to the camera.

const CHUNK := 40.0       # metres of track per MultiMesh
const PER_METRE := 8.0    # tufts per metre of each verge
const BAND := 2.4         # how far from the road edge they grow
const REACH := 70.0       # metres at the High preset

var _track: TrackGenerator
var _rng := RandomNumberGenerator.new()

func build(track: TrackGenerator, tint: Color) -> void:
	_track = track
	_rng.seed = hash(String(track.data["id"]) + "verge")
	var mesh := _tuft(tint)
	var from := 0.0
	while from < track.length:
		for side in [-1.0, 1.0]:
			_chunk(mesh, from, side)
		from += CHUNK

## `density` is 0..1 of the tufts; `reach` scales how far they are drawn.
func apply(density: float, reach: float) -> void:
	visible = density > 0.0
	for mmi: MultiMeshInstance3D in get_children():
		mmi.multimesh.visible_instance_count = int(mmi.multimesh.instance_count * density)
		mmi.visibility_range_end = REACH * reach

## Where a tuft can stand beside arc length `s`, or null: not on any road, gravel or pit lane.
func _spot(s: float, side: float) -> Variant:
	var t := _track
	var i := t.index_at(s)
	# A few metres spare at both ends, so no tuft pokes through the start or end of the lane.
	if t.in_tunnel(s) or (t.pit_u(s + 6.0) < TrackGenerator.PIT_LENGTH + 12.0 and side == t.pit_side):
		return null
	var corner := absf(t.curvature[i]) > 0.0045
	if corner and t.curvature[i] * side > 0.0:
		return null                                   # gravel trap
	# Clear of the kerb, whether or not this stretch has one.
	var inner := maxf(t.half(i), t.half(t.index_at(s + 3.0))) + TrackGenerator.KERB + 0.4
	var room: float = (t.wall_left[i] if side < 0.0 else t.wall_right[i]) - 0.3 - inner
	if room < 0.4:
		return null
	var at := t.point_at(s, side * (inner + pow(_rng.randf(), 1.6) * minf(room, BAND)))
	# A tuft is 0.2 m across: nothing of it on any stretch's road or kerb.
	if t.clearance(at, t.half_width + TrackGenerator.KERB + 1.0) < t.half_width + TrackGenerator.KERB + 0.35:
		return null                                   # another part of the lap runs here
	return at - Vector3.UP * 0.03

## Tuft placements along one verge of the chunk starting at `from`.  Random order along it,
## so drawing only the first of them thins the grass evenly.
func spots(from: float, side: float) -> Array[Transform3D]:
	var length := minf(CHUNK, _track.length - from)
	var out: Array[Transform3D] = []
	for k in int(length * PER_METRE):
		var at: Variant = _spot(from + _rng.randf() * length, side)
		if at != null:
			var size := _rng.randf_range(0.7, 1.35)
			out.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size, size)), at))
	return out

func _chunk(mesh: Mesh, from: float, side: float) -> void:
	var places := spots(from, side)
	if places.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = places.size()
	for k in places.size():
		multi.set_instance_transform(k, places[k])
		var dried := pow(_rng.randf(), 3.0)
		multi.set_instance_color(k, Color(1.0 + 0.7 * dried, 1.0 + 0.2 * dried, 1.0 - 0.2 * dried) * _rng.randf_range(0.75, 1.2))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = multi
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mmi.layers = RearMirror.UNSEEN
	add_child(mmi)

## Five blades leaning their own ways.  Normals point up so the tuft is lit like the ground,
## and each blade has both windings so it shows from either side.
func _tuft(tint: Color) -> ArrayMesh:
	var st := MeshUtil.begin()
	for blade in 5:
		var turn := TAU * blade / 5.0 + _rng.randf()
		var out := Vector3(cos(turn), 0, sin(turn))
		var root := out * 0.06
		var half := out.cross(Vector3.UP) * 0.028
		var tip := root + out * _rng.randf_range(0.02, 0.07) + Vector3.UP * _rng.randf_range(0.08, 0.14)
		var corners := [root - half, root + half, tip]
		var shades := [tint * 0.9, tint * 0.9, tint * 2.6]
		for order in [[0, 1, 2], [0, 2, 1]]:
			for v: int in order:
				st.set_color(shades[v])
				st.set_normal(Vector3.UP)
				st.add_vertex(corners[v])
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.metallic_specular = 0.1
	return MeshUtil.commit(st, material, false)
