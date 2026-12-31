class_name Crowd
extends Node3D
## Spectators: small jointed-looking figures up close, cut-out cards further off.

const NEAR := 90.0
const FAR := 340.0
const HEIGHT := 1.58

var people := 0
var _stands: Array = []          # [near mmi, far mmi]
var _person: ArrayMesh
var _card: ArrayMesh
var _rng := RandomNumberGenerator.new()

## One stand's worth of spectators; `places` are their feet, `shirts` their colours.
func add_stand(places: Array, shirts: Array) -> void:
	if places.is_empty():
		return
	var centre := Vector3.ZERO
	for tr: Transform3D in places:
		centre += tr.origin
	centre /= places.size()
	var pair: Array = []
	for mesh: ArrayMesh in [person_mesh(), _card_mesh()]:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_custom_data = true
		multi.mesh = mesh
		multi.instance_count = places.size()
		for i in places.size():
			var tr: Transform3D = places[i]
			tr.origin -= centre
			multi.set_instance_transform(i, tr)
			multi.set_instance_custom_data(i, (shirts[i] as Color).srgb_to_linear())
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = multi
		mmi.position = centre
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi.layers = RearMirror.UNSEEN
		add_child(mmi)
		pair.append(mmi)
	_stands.append(pair)
	people += places.size()

func apply(reach: float) -> void:
	visible = reach > 0.5
	for pair: Array in _stands:
		var near: MultiMeshInstance3D = pair[0]
		var far: MultiMeshInstance3D = pair[1]
		near.visibility_range_end = NEAR * reach
		far.visibility_range_begin = NEAR * reach
		far.visibility_range_end = FAR * reach

## Legs, body, arms and head; the shoulders lie along Z, parallel to the track.
func person_mesh() -> ArrayMesh:
	if _person != null:
		return _person
	var st := MeshUtil.begin()
	var shirt := Color(1, 1, 1, 0)
	var trousers := Color(0.02, 0.025, 0.05)
	var skin := Color(0.45, 0.24, 0.15)
	for side in [-1.0, 1.0]:
		MeshUtil.box(st, Vector3(0, 0.36, side * 0.1), Vector3(0.17, 0.72, 0.13), Basis.IDENTITY, trousers)
		MeshUtil.box(st, Vector3(0, 0.97, side * 0.29), Vector3(0.11, 0.54, 0.1), Basis(Vector3.RIGHT, -side * 0.16), shirt)
	MeshUtil.box(st, Vector3(0, 1.02, 0), Vector3(0.24, 0.6, 0.42), Basis.IDENTITY, shirt)
	for ring in [[1.34, 0.05, 1.42, 0.12], [1.42, 0.12, 1.51, 0.11], [1.51, 0.11, HEIGHT, 0.02]]:
		for i in 7:
			var a0 := TAU * i / 7.0
			var a1 := TAU * (i + 1) / 7.0
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			MeshUtil.quad(st, [d0 * ring[1] + Vector3.UP * ring[0], d1 * ring[1] + Vector3.UP * ring[0], d1 * ring[3] + Vector3.UP * ring[2], d0 * ring[3] + Vector3.UP * ring[2]],
				[d0, d1, d1, d0], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN], skin)
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/person.gdshader")
	_person = MeshUtil.commit(st, material, false)
	return _person

func _card_mesh() -> ArrayMesh:
	if _card != null:
		return _card
	var st := MeshUtil.begin()
	var n := Vector3.BACK
	MeshUtil.quad(st, [Vector3(-0.34, 0, 0), Vector3(0.34, 0, 0), Vector3(0.34, HEIGHT, 0), Vector3(-0.34, HEIGHT, 0)],
		[n, n, n, n], [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/person_far.gdshader")
	material.set_shader_parameter("silhouette", _silhouette())
	_card = MeshUtil.commit(st, material, false)
	return _card

## The same figure drawn flat: head, sloping shoulders, arms and two legs.
func _silhouette() -> ImageTexture:
	var w := 32
	var h := 64
	var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var across := (x + 0.5) / w - 0.5
			var up := 1.0 - (y + 0.5) / h
			var colour := Color(0, 0, 0, 0)
			if Vector2(across * 0.68, (up - 0.915) * HEIGHT).length() < 0.125:
				colour = Color(1, 0, 0, 1)
			elif up > 0.45 and up < 0.835 and absf(across) < 0.46 - maxf(up - 0.76, 0.0) * 3.0:
				colour = Color(0, 1, 0, 1)
			elif up <= 0.45 and absf(across) < 0.27 and absf(across) > 0.03:
				colour = Color(0, 0, 0, 1)
			image.set_pixel(x, y, colour)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
