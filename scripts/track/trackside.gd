class_name Trackside
extends Node3D
## What lines the road: advert boards, red and white corner barriers, an advert footbridge,
## straw bale walls and white tents.  Everything stands on or behind the barrier line, so
## nothing here changes where a car can go.  All brands are invented.

const BRANDS := 8                 # rows in adverts.png
const PANEL := 6.0                # metres per advert board
const COUNTRY := ["park", "pine", "moor", "sakura", "alpine", "jungle"]   # bales and tents
const WHITE := Color(0.90, 0.90, 0.88)
const RED := Color(0.72, 0.04, 0.04)

var t: TrackGenerator
var _ground: Callable
var _rng := RandomNumberGenerator.new()
var _taken: Array[Vector3] = []   # x, z and radius of things trees must keep off

func build(track: TrackGenerator, ground: Callable) -> void:
	t = track
	_ground = ground
	_rng.seed = hash(String(t.data["id"]) + "trackside")
	_boards()
	_barriers()
	_bridge()
	if String(t.data["biome"]) in COUNTRY:
		_bales()
		_tents()

## Keeps a circle of ground free of trees.
func reserve(at: Vector3, radius: float) -> void:
	_taken.append(Vector3(at.x, at.z, radius))

func blocked(x: float, z: float) -> bool:
	for spot in _taken:
		if Vector2(x - spot.x, z - spot.y).length_squared() < spot.z * spot.z:
			return true
	return false

## False in tunnels and along the pit lane.
func _free(s: float, side: float) -> bool:
	return not t.in_tunnel(s) and not (side == t.pit_side and t.pit_u(s + 10.0) < TrackGenerator.PIT_LENGTH + 20.0)

func _wall(s: float, side: float) -> float:
	var i := t.index_at(s)
	return t.wall_left[i] if side < 0.0 else t.wall_right[i]

## A point `off` metres beyond the barrier (negative: just in front of it), `up` above it.
func _at(s: float, side: float, off: float, up: float) -> Vector3:
	return t.point_at(s, side * (_wall(s, side) + off)) + Vector3.UP * up

func _commit(st: SurfaceTool, part: String, material: Material, shadows: bool) -> MeshInstance3D:
	var mesh := MeshUtil.commit(st, material, false)
	if mesh.get_surface_count() == 0:
		return null
	var mi := MeshInstance3D.new()
	mi.name = part
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _painted(rough: float = 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	return m

func _advert_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(TreeLibrary.FOLDER.path_join("adverts.png"))
	m.roughness = 0.55
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

## One advert facing the road, its bottom edge from `a` to `b` in driving order.
func _advert(st: SurfaceTool, a: Vector3, b: Vector3, height: float, side: float, brand: int) -> void:
	var inward: Vector3 = -t.right[t.nearest_index(a, -1)] * side
	var top := float(brand) / BRANDS
	var bottom := float(brand + 1) / BRANDS
	# Read left to right by someone looking at it from the road.
	var u0 := 0.0 if side < 0.0 else 1.0
	var u1 := 1.0 - u0
	var up := Vector3.UP * height
	MeshUtil.quad(st, [a, b, b + up, a + up], [inward, inward, inward, inward],
		[Vector2(u0, bottom), Vector2(u1, bottom), Vector2(u1, top), Vector2(u0, top)])

## Boards on the barrier along the straights, and now and then a tall hoarding behind it.
func _boards() -> void:
	var st := MeshUtil.begin()
	for side in [-1.0, 1.0]:
		var s := 0.0
		var run := 0
		var brand := 0
		var shown := false
		while s + PANEL < t.length:
			if run % 5 == 0:
				shown = _rng.randf() < 0.72
				brand = _rng.randi_range(0, BRANDS - 1)
			run += 1
			var straight := absf(t.curvature[t.index_at(s)]) < 0.0025 and absf(t.curvature[t.index_at(s + PANEL)]) < 0.0025
			if shown and straight and _free(s, side):
				_advert(st, _at(s, side, -0.06, 0.06), _at(s + PANEL - 0.15, side, -0.06, 0.06), 0.88, side, brand)
				if run % 23 == 0:
					_advert(st, _at(s, side, 1.4, 1.7), _at(s + PANEL * 1.5, side, 1.4, 1.7), 1.6, side, (brand + 3) % BRANDS)
			s += PANEL
	_commit(st, "Boards", _advert_material(), false)

## Red and white panels on the outside of every corner.
func _barriers() -> void:
	var st := MeshUtil.begin()
	var colours := [RED.srgb_to_linear(), WHITE.srgb_to_linear()]
	var length := 2.0
	var k := 0
	var s := 0.0
	while s + length < t.length:
		var curve := t.curvature[t.index_at(s)]
		var side := signf(curve)
		if absf(curve) > 0.0045 and _free(s, side):
			var a := _at(s, side, -0.09, 0.0)
			var b := _at(s + length, side, -0.09, 0.0)
			var up := Vector3.UP * 1.14
			var inward: Vector3 = -t.right[t.index_at(s)] * side
			var back := -inward * 0.08
			MeshUtil.flat_quad(st, [a, b, b + up, a + up], inward, colours[k % 2])
			MeshUtil.flat_quad(st, [a + up, b + up, b + up + back, a + up + back], Vector3.UP, colours[k % 2])
		k += 1
		s += length
	var material := _painted(0.5)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_commit(st, "Barriers", material, false)

## A footbridge dressed in adverts over one straight, with a tower behind each barrier.
func _bridge() -> void:
	var s := 0.0
	for k in 200:
		var at := t.length * 0.5 + (k / 2) * 12.0 * (1 if k % 2 == 0 else -1)
		if absf(t.curvature[t.index_at(at)]) < 0.0015 and _free(at, -1.0) and _free(at, 1.0) and t.pit_u(at) > TrackGenerator.PIT_LENGTH + 30.0:
			s = at
			break
	if s == 0.0:
		return
	var yaw := t.yaw_at(s)
	var basis := Basis(Vector3.UP, yaw)
	var centre := t.point_at(s)
	var left := _wall(s, -1.0) + 1.8
	var right := _wall(s, 1.0) + 1.8
	var width := left + right
	var middle := (right - left) * 0.5
	var steel := Color(0.14, 0.15, 0.18).srgb_to_linear()
	var st := MeshUtil.begin()
	MeshUtil.box(st, centre + basis * Vector3(middle, 5.75, 0), Vector3(width, 0.3, 2.6), basis, steel)
	MeshUtil.box(st, centre + basis * Vector3(middle, 8.5, 0), Vector3(width + 0.4, 0.2, 2.8), basis, steel)
	for end in [-left, right]:
		var foot := centre + basis * Vector3(end, 0, 0)
		var base: float = _ground.call(foot.x, foot.z) - 0.3
		for z in [-1.15, 1.15]:
			var height := centre.y + 8.5 - base
			MeshUtil.box(st, Vector3(foot.x, base + height * 0.5, foot.z) + basis * Vector3(0, 0, z), Vector3(0.3, height, 0.3), basis, steel)
		reserve(foot, 9.0)
	var mesh := MeshUtil.commit(st, _painted(0.5), false)
	# The advert faces, three or four brands across each side.
	var panels := maxi(int(width / 7.5), 2)
	var faces := MeshUtil.begin()
	for front in [1.0, -1.0]:
		for p in panels:
			var brand := (p * 3 + (0 if front > 0.0 else 1)) % BRANDS
			var x0 := -left + width * p / panels
			var x1 := -left + width * (p + 1) / panels
			if front < 0.0:
				var swap := x0
				x0 = x1
				x1 = swap
			var n: Vector3 = basis * Vector3(0, 0, front)
			var z: float = 1.32 * front
			var top := float(brand) / BRANDS
			var bottom := float(brand + 1) / BRANDS
			MeshUtil.quad(faces, [centre + basis * Vector3(x0, 5.9, z), centre + basis * Vector3(x1, 5.9, z), centre + basis * Vector3(x1, 7.35, z), centre + basis * Vector3(x0, 7.35, z)],
				[n, n, n, n], [Vector2(0, bottom), Vector2(1, bottom), Vector2(1, top), Vector2(0, top)])
	faces.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, _advert_material())
	var mi := MeshInstance3D.new()
	mi.name = "Bridge"
	mi.mesh = mesh
	mi.set_meta("deck", AABB(centre + Vector3(0, 5.6, 0), Vector3.ZERO).expand(centre + basis * Vector3(-left, 5.6, 0)).expand(centre + basis * Vector3(right, 8.6, 0)))
	add_child(mi)

## Stacked straw bales behind the barrier at every third corner.
func _bales() -> void:
	var st := MeshUtil.begin()
	for c in range(0, t.corners.size(), 3):
		var corner: Dictionary = t.corners[c]
		var side := -float(corner["dir"])
		var from: float = corner["start_s"]
		var k := 0
		while k < 20:
			var s := from + k * 1.35
			k += 1
			if not _free(s, side):
				continue
			var at := _at(s, side, 0.9, 0.0)
			if t.clearance(at, t.half_width + 2.0) < t.half_width + 1.0:
				continue
			var ahead := Basis(Vector3.UP, t.yaw_at(s))
			for level in 2 if k % 7 != 0 else 1:
				var straw := Color(0.72, 0.58, 0.26).srgb_to_linear() * _rng.randf_range(0.75, 1.15)
				_bale(st, at + Vector3.UP * (0.47 + level * 0.88), ahead, straw)
			reserve(at, 3.0)
	_commit(st, "HayBales", _painted(0.95), true)

## A round-edged bale lying along the barrier.
func _bale(st: SurfaceTool, centre: Vector3, basis: Basis, colour: Color) -> void:
	var half := Vector3(0, 0, 0.64)
	for i in 8:
		var a0 := TAU * i / 8.0
		var a1 := TAU * (i + 1) / 8.0
		var d0 := basis * Vector3(cos(a0), sin(a0), 0) * 0.47
		var d1 := basis * Vector3(cos(a1), sin(a1), 0) * 0.47
		var z := basis * half
		MeshUtil.quad(st, [centre + d0 - z, centre + d1 - z, centre + d1 + z, centre + d0 + z],
			[d0.normalized(), d1.normalized(), d1.normalized(), d0.normalized()], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN], colour)
		for end in [-1.0, 1.0]:
			var n: Vector3 = basis * Vector3(0, 0, end)
			MeshUtil.tri(st, [centre + z * end, centre + d0 + z * end, centre + d1 + z * end], [n, n, n], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE], colour * 0.82)

## Rows of white tents on a few flat spots back from the road.
func _tents() -> void:
	var st := MeshUtil.begin()
	for entry in [[0.03, 1.0], [0.12, -1.0], [0.34, 1.0], [0.62, -1.0], [0.83, 1.0], [0.9, -1.0]]:
		var from: float = entry[0] * t.length
		var side: float = entry[1]
		for k in 5:
			var s := from + k * 6.4
			if not _free(s, side):
				continue
			var at := _at(s, side, 13.0, 0.0)
			if t.clearance(at, t.half_width + 16.0) < t.half_width + 11.0 or t.near_pit(at, 14.0):
				continue
			at.y = _ground.call(at.x, at.z) - 0.05
			var trim := [RED, Color(0.08, 0.2, 0.62), WHITE][(k + int(from)) % 3] as Color
			_tent(st, at, Basis(Vector3.UP, t.yaw_at(s)), trim.srgb_to_linear())
			reserve(at, 7.0)
	var material := _painted(0.8)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_commit(st, "Tents", material, true)

func _tent(st: SurfaceTool, at: Vector3, basis: Basis, trim: Color) -> void:
	var cloth := WHITE.srgb_to_linear()
	var half := 2.6
	var eaves := 2.4
	var corners := [Vector3(-half, eaves, -half), Vector3(half, eaves, -half), Vector3(half, eaves, half), Vector3(-half, eaves, half)]
	var apex := Vector3(0, 4.3, 0)
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var out := (basis * ((a + b) * 0.5 - Vector3(0, eaves, 0))).normalized()
		var n := (out + Vector3.UP * 1.2).normalized()
		MeshUtil.tri(st, [at + basis * a, at + basis * b, at + basis * apex], [n, n, n], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE], cloth)
		# The coloured valance under the roof, and a pole at each corner.
		var drop := Vector3.DOWN * 0.34
		MeshUtil.flat_quad(st, [at + basis * a + drop, at + basis * b + drop, at + basis * b, at + basis * a], out, trim)
		MeshUtil.box(st, at + basis * Vector3(a.x, eaves * 0.5, a.z), Vector3(0.1, eaves, 0.1), basis, cloth * 0.6)
