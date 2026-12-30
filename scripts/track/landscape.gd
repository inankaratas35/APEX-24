class_name Landscape
extends Node3D
## The country a circuit sits in: hills out to the horizon instead of a world's edge, and
## what each place is known for.  All of it is our own design.  Monte Azur has riviera.gd.

const INNER := 260.0             # how far past the circuit the detailed ground reaches
const OUTER := 1500.0            # and the horizon beyond that
const CELL := 40.0
# Height of the horizon above the edge of the ground, by biome.
const RISE := {"pine": 130.0, "desert": 34.0, "sakura": 170.0, "alpine": 390.0, "park": 62.0, "city": 120.0,
	"canyon": 130.0, "moor": 30.0, "jungle": 135.0}
# Which biomes wear forest on their hills, and its colour.
const FOREST := {"pine": Color(0.10, 0.24, 0.14), "sakura": Color(0.24, 0.38, 0.18), "alpine": Color(0.12, 0.27, 0.19),
	"park": Color(0.24, 0.36, 0.14), "jungle": Color(0.13, 0.34, 0.13)}

var t: TrackGenerator
var features: Dictionary = {}    # name -> how many
var footprints: Array = []       # {pos, radius} of everything built near the road
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _ground: Callable
var _trackside: Trackside
var _crowd: Crowd
var _paint: StandardMaterial3D
var _inner: Rect2
var _edge: Dictionary = {}       # ground height at the rim, cached
var _bay_from := INF             # city: water east of this
var _lake := Vector3.ZERO        # jungle: x, z, radius
var _lake_level := 0.0

# ------------------------------------------------------------------ the ground

## Decides what the terrain itself must allow for, before it is built.
func plan(track: TrackGenerator) -> void:
	t = track
	_rng.seed = hash(String(t.data["id"]) + "land")
	_noise.seed = _rng.seed % 100000
	_noise.frequency = 0.0022
	_inner = Rect2(t.bounds.position.x, t.bounds.position.z, t.bounds.size.x, t.bounds.size.z).grow(INNER)
	match String(t.data["biome"]):
		"city":
			_bay_from = t.bounds.get_center().x + t.bounds.size.x * 0.22
		"jungle":
			# The widest empty ground inside or beside the lap.
			var best := 0.0
			for k in 900:
				var x := t.bounds.position.x + _rng.randf() * t.bounds.size.x
				var z := t.bounds.position.z + _rng.randf() * t.bounds.size.z
				var room := 0.0
				while room < 110.0 and t.clearance(Vector3(x, 0, z), room + 42.0) >= room + 40.0:
					room += 10.0
				if room > best:
					best = room
					_lake = Vector3(x, z, room)
			_lake_level = INF
			for i in range(0, t.count, 4):
				if Vector2(t.pos[i].x - _lake.x, t.pos[i].z - _lake.y).length() < _lake.z + 120.0:
					_lake_level = minf(_lake_level, t.pos[i].y)
			_lake_level = (0.0 if _lake_level == INF else _lake_level) - 2.0

## Is this open water (the bay, or the lake)?
func wet(x: float, z: float) -> bool:
	if _lake.z > 0.0 and Vector2(x - _lake.x, z - _lake.y).length() < _lake.z:
		return true
	return x > _bay_from and t.clearance(Vector3(x, 0, z), 90.0) > 80.0

## Ground height anywhere, out to the horizon.
func far_height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var q := p.clamp(_inner.position, _inner.end)
	var outside := p.distance_to(q)
	if outside <= 0.0:
		return _ground.call(x, z)
	var key := Vector2i(roundi(q.x / 20.0), roundi(q.y / 20.0))
	if not _edge.has(key):
		_edge[key] = float(_ground.call(q.x, q.y))
	var base: float = _edge[key]
	var biome := String(t.data["biome"])
	var rise: float = RISE.get(biome, 40.0)
	var ridge := 1.0 - absf(_noise.get_noise_2d(x, z)) * 1.7
	var shape := 0.55 + 0.45 * ridge + _noise.get_noise_2d(x * 3.0 + 70.0, z * 3.0) * 0.25
	var climb := smoothstep(20.0, 620.0, outside)
	if biome == "canyon":
		# Flat-topped buttes: the height comes in steps.
		shape = floorf(clampf(shape, 0.0, 1.0) * 4.0) / 4.0 + 0.2
	elif biome == "desert":
		shape += sin((x + z * 0.6) * 0.035 + _noise.get_noise_2d(x * 2.0, z * 2.0) * 6.0) * 0.18
	if x > _bay_from:
		# Across the bay the far shore rises late.
		if outside < 560.0:
			return -6.0
		climb = smoothstep(560.0, 900.0, outside)
	return base + rise * maxf(shape, 0.15) * climb - 0.5

func _colour(x: float, z: float, h: float, steep: float, base: Color) -> Color:
	var grain := _noise.get_noise_2d(x * 9.0, z * 9.0)
	var c := base.linear_to_srgb() * (1.0 + grain * 0.25)
	match String(t.data["biome"]):
		"alpine":
			c = c.lerp(Color(0.42, 0.40, 0.38), smoothstep(0.25, 0.6, steep))
			c = c.lerp(Color(0.92, 0.94, 0.98), smoothstep(175.0, 225.0, h + grain * 45.0))
		"canyon":
			var band := fposmod(h, 17.0) / 17.0
			c = c.lerp(Color(0.80, 0.42, 0.22) if band < 0.45 else Color(0.62, 0.26, 0.14), smoothstep(0.08, 0.35, steep))
		"pine", "sakura", "park", "jungle":
			var woods: Color = FOREST[String(t.data["biome"])]
			c = c.lerp(woods, smoothstep(-0.25, 0.2, grain) * smoothstep(4.0, 30.0, h))
		"city":
			c = Color(0.13, 0.15, 0.20) if h < 25.0 else Color(0.10, 0.17, 0.14)
	c.a = 1.0
	return c

# ------------------------------------------------------------------ building

func build(track: TrackGenerator, ground: Callable, trackside: Trackside, crowd: Crowd, base: Color) -> void:
	_ground = ground
	_trackside = trackside
	_crowd = crowd
	_paint = StandardMaterial3D.new()
	_paint.vertex_color_use_as_albedo = true
	_paint.vertex_color_is_srgb = true
	_paint.roughness = 0.9
	_horizon(base)
	match String(t.data["biome"]):
		"pine":
			_stadium()
		"desert":
			_floodlights()
			_tents("tents", Color(0.95, 0.93, 0.86), 36)
			_oasis()
		"sakura":
			_ferris_wheel(38.0, 0.06, Color(0.85, 0.12, 0.10))
			_pagoda()
		"alpine":
			_houses("chalets", 90, true)
			_flowers()
		"park":
			_old_trees()
			_old_banking()
		"city":
			_skyline()
			_ferris_wheel(62.0, 0.52, Color(0.30, 0.75, 1.0))
			_bay()
		"canyon":
			_mesas()
			_tower()
		"moor":
			_big_stands()
			_hangars()
			_tents("camp", Color(0.25, 0.45, 0.80), 110)
		"jungle":
			_houses("houses", 1500, false)
			_water_disc()
	if FOREST.has(String(t.data["biome"])):
		_far_woods()

func _count(name: String, n: int = 1) -> void:
	features[name] = int(features.get(name, 0)) + n

## Room for something this wide: off the road, the pits, the water and everything else.
func _clear(x: float, z: float, radius: float) -> bool:
	var at := Vector3(x, 0, z)
	var need := t.half_width + t._runoff_width() + radius + 3.0
	if wet(x, z) or t.clearance(at, need + 1.0) < need or t.near_pit(at, radius + 6.0):
		return false
	return not _trackside.blocked(x, z)

func _place(at: Vector3, radius: float) -> void:
	footprints.append({"pos": at, "radius": radius})
	_trackside.reserve(at, radius)

## A spot beside the road near `frac` of the lap, or INF.
func _beside(frac: float, radius: float, prefer: float, extra: float = 0.0) -> Vector3:
	for off: float in [6.0, 18.0, 34.0, 56.0, 85.0, 120.0]:
		for slide: float in [0.0, -40.0, 40.0, -90.0, 90.0, -160.0, 160.0]:
			for side: float in [prefer, -prefer]:
				var at := t.point_at(t.length * frac + slide, side * (t.half_width + t._runoff_width() + radius + off + extra))
				if _clear(at.x, at.z, radius):
					at.y = _ground.call(at.x, at.z)
					return at
	return Vector3.INF

func _anywhere(area: Rect2, radius: float, tries: int = 40) -> Vector3:
	for k in tries:
		var x := area.position.x + _rng.randf() * area.size.x
		var z := area.position.y + _rng.randf() * area.size.y
		if _clear(x, z, radius):
			return Vector3(x, _ground.call(x, z), z)
	return Vector3.INF

func _facing(at: Vector3) -> Basis:
	var near := t.pos[t.nearest_index(at, -1)]
	return Basis(Vector3.UP, atan2(at.x - near.x, at.z - near.z))

func _mesh(st: SurfaceTool, material: Material = null) -> ArrayMesh:
	return MeshUtil.commit(st, material if material != null else _paint, false)

func _add(mesh: Mesh, tr: Transform3D, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = tr
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

## Many of one thing, cut into blocks so the ones out of view are not drawn.
func _scatter(mesh: Mesh, places: Array, colours: Array, shadows: bool, range_end: float = 0.0) -> void:
	var blocks := {}
	for i in places.size():
		var o: Vector3 = (places[i] as Transform3D).origin
		var key := Vector2i(floori(o.x / 320.0), floori(o.z / 320.0))
		if not blocks.has(key):
			blocks[key] = []
		blocks[key].append(i)
	for key: Vector2i in blocks:
		var list: Array = blocks[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = not colours.is_empty()
		mm.mesh = mesh
		mm.instance_count = list.size()
		var centre := Vector3((key.x + 0.5) * 320.0, 0.0, (key.y + 0.5) * 320.0)
		for k in list.size():
			var tr: Transform3D = places[list[k]]
			tr.origin -= centre
			mm.set_instance_transform(k, tr)
			if mm.use_colors:
				mm.set_instance_color(k, colours[list[k]])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.position = centre
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if range_end > 0.0:
			mmi.visibility_range_end = range_end
		add_child(mmi)

static func _box(st: SurfaceTool, at: Vector3, size: Vector3, color: Color, basis: Basis = Basis.IDENTITY) -> void:
	MeshUtil.box(st, at, size, basis, color)

## A gabled roof over a w x d footprint whose eaves are at `y`.
static func _roof(st: SurfaceTool, y: float, w: float, d: float, rise: float, color: Color) -> void:
	for side: float in [-1.0, 1.0]:
		MeshUtil.flat_quad(st, [Vector3(-w * 0.5, y, side * d * 0.5), Vector3(w * 0.5, y, side * d * 0.5), Vector3(w * 0.5, y + rise, 0), Vector3(-w * 0.5, y + rise, 0)], Vector3(0, 1, side), color)
		MeshUtil.tri(st, [Vector3(side * w * 0.5, y, -d * 0.5), Vector3(side * w * 0.5, y, d * 0.5), Vector3(side * w * 0.5, y + rise, 0)],
			[Vector3(side, 0, 0), Vector3(side, 0, 0), Vector3(side, 0, 0)], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE], color * 0.85)

# -- the horizon -------------------------------------------------------

func _horizon(base: Color) -> void:
	var area := _inner.grow(OUTER)
	var nx := int(area.size.x / CELL) + 1
	var nz := int(area.size.y / CELL) + 1
	var heights := PackedFloat32Array()
	heights.resize((nx + 1) * (nz + 1))
	var hole := _inner.grow(-CELL * 1.5)
	for z in nz + 1:
		for x in nx + 1:
			var p := area.position + Vector2(x, z) * CELL
			var h := 0.0
			if _inner.has_point(p):
				# Under the near ground, so the two never show a gap.
				h = (-6.0 if wet(p.x, p.y) else float(_ground.call(p.x, p.y)) - 3.0) if not hole.has_point(p) else 0.0
			else:
				h = far_height(p.x, p.y)
			heights[z * (nx + 1) + x] = h
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for z in nz + 1:
		for x in nx + 1:
			var p := area.position + Vector2(x, z) * CELL
			var h := heights[z * (nx + 1) + x]
			verts.append(Vector3(p.x, h, p.y))
			var hx := heights[z * (nx + 1) + mini(x + 1, nx)] - heights[z * (nx + 1) + maxi(x - 1, 0)]
			var hz := heights[mini(z + 1, nz) * (nx + 1) + x] - heights[maxi(z - 1, 0) * (nx + 1) + x]
			var normal := Vector3(-hx, CELL * 2.0, -hz).normalized()
			normals.append(normal)
			colors.append(_colour(p.x, p.y, h, clampf((1.0 - normal.y) * 3.0, 0.0, 1.0), base))
	for z in nz:
		for x in nx:
			var p := area.position + Vector2(x, z) * CELL
			if hole.has_point(p) and hole.has_point(p + Vector2(CELL, CELL)):
				continue
			var a := z * (nx + 1) + x
			indices.append_array([a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _paint)
	_add(mesh, Transform3D.IDENTITY, false)

## Cheap trees on the distant slopes: two cones each.
func _far_woods() -> void:
	var st := MeshUtil.begin()
	var biome := String(t.data["biome"])
	var leaf: Color = FOREST[biome]
	if biome in ["pine", "alpine"]:
		_drum(st, 0.0, 9.0, 3.4, 0.0, leaf, 6)
		_drum(st, 5.0, 13.0, 2.4, 0.0, leaf * 1.15, 6)
	else:
		_drum(st, 1.0, 5.0, 2.0, 4.6, leaf, 6)
		_drum(st, 5.0, 10.0, 4.6, 0.0, leaf * 1.2, 6)
	var places: Array = []
	var colours: Array = []
	var area := _inner.grow(520.0)
	var tries := 0
	while places.size() < 5000 and tries < 30000:
		tries += 1
		var x := area.position.x + _rng.randf() * area.size.x
		var z := area.position.y + _rng.randf() * area.size.y
		if _inner.grow(-20.0).has_point(Vector2(x, z)) or _noise.get_noise_2d(x * 4.0, z * 4.0) < -0.12:
			continue
		var h := far_height(x, z)
		if biome == "alpine" and h > 165.0:
			continue
		var size := _rng.randf_range(0.7, 1.4)
		places.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size), Vector3(x, h - 0.8, z)))
		var shade := _rng.randf_range(0.8, 1.2)
		var tint := Color(shade, shade, shade)
		if biome == "sakura" and _rng.randf() < 0.22:
			tint = Color(3.6, 1.6, 3.0)        # blossom among the green
		colours.append(tint)
	_scatter(_mesh(st), places, colours, false)
	_count("far_woods", places.size())

## A tapered drum round the origin's Y axis.
static func _drum(st: SurfaceTool, bottom: float, top: float, r0: float, r1: float, color: Color, sides: int = 10, at: Vector3 = Vector3.ZERO) -> void:
	for i in sides:
		var d0 := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
		var d1 := Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
		var slope := (r0 - r1) / maxf(top - bottom, 0.01)
		var n0 := (d0 + Vector3.UP * slope).normalized()
		var n1 := (d1 + Vector3.UP * slope).normalized()
		MeshUtil.quad(st, [at + d0 * r0 + Vector3.UP * bottom, at + d1 * r0 + Vector3.UP * bottom, at + d1 * r1 + Vector3.UP * top, at + d0 * r1 + Vector3.UP * top],
			[n0, n1, n1, n0], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN], color)

# -- grandstands -------------------------------------------------------

## A deep tiered stand `long` metres long, rising away from the road along local +Z.
func _stand(at: Vector3, long: float, rows: int) -> void:
	var st := MeshUtil.begin()
	var concrete := Color(0.62, 0.63, 0.66)
	for row in rows:
		_box(st, Vector3(0, 0.5 + row * 0.55, row * 0.95), Vector3(long, 1.0 + row * 0.04, 0.95), concrete * (0.8 + 0.2 * (row % 2)))
		_box(st, Vector3(0, row * 0.28 - 2.0, row * 0.95), Vector3(long, row * 0.56 + 4.0, 0.95), concrete * 0.6)
	var back := rows * 0.95
	var high := rows * 0.55 + 4.5
	_box(st, Vector3(0, high, back * 0.55), Vector3(long + 1.0, 0.35, back + 2.0), Color(0.16, 0.20, 0.34), Basis(Vector3.RIGHT, 0.08))
	for k in int(long / 12.0) + 1:
		_box(st, Vector3(-long * 0.5 + k * 12.0, high * 0.5, back), Vector3(0.3, high, 0.3), concrete)
	var tr := Transform3D(_facing(at), at)
	_add(_mesh(st), tr)
	var places: Array = []
	var shirts: Array = []
	for row in rows:
		for n in int(long / 0.85):
			if _rng.randf() < 0.75:
				places.append(tr * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-long * 0.5 + 0.5 + n * 0.85, 1.0 + row * 0.57, row * 0.95)))
				shirts.append(Color.from_hsv(_rng.randf(), _rng.randf_range(0.2, 0.85), _rng.randf_range(0.35, 0.95)))
	_crowd.add_stand(places, shirts)

func _stands_along(name: String, fracs: Array, long: float, rows: int) -> void:
	for frac: float in fracs:
		for side: float in [1.0, -1.0]:
			var at := _beside(frac, long * 0.5, side)
			if at == Vector3.INF:
				continue
			_stand(at, long, rows)
			_place(at, long * 0.5)
			_count(name)

## The stadium section: banks of seats wrapped round the last corners.
func _stadium() -> void:
	_stands_along("stadium", [0.84, 0.89, 0.93, 0.97], 44.0, 14)

func _big_stands() -> void:
	_stands_along("grandstands", [0.02, 0.12, 0.3, 0.45, 0.62, 0.78, 0.93], 40.0, 11)

# -- desert ------------------------------------------------------------

func _floodlights() -> void:
	var st := MeshUtil.begin()
	var steel := Color(0.55, 0.56, 0.60)
	_drum(st, 0.0, 30.0, 0.5, 0.3, steel, 6)
	_box(st, Vector3(0, 30.0, 0), Vector3(5.0, 1.6, 0.5), steel)
	var mast := _mesh(st)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.97, 0.9)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var bulbs := MeshUtil.begin()
	for k in 6:
		_box(bulbs, Vector3(-2.0 + k * 0.8, 30.0, -0.32), Vector3(0.6, 1.1, 0.1), Color.WHITE)
	var lamps := _mesh(bulbs, glow)
	var masts: Array = []
	for k in int(t.length / 190.0):
		var at := _beside(k * 190.0 / t.length, 3.0, 1.0 if k % 2 == 0 else -1.0, 4.0)
		if at == Vector3.INF:
			continue
		masts.append(Transform3D(_facing(at), at))
		_place(at, 3.0)
		_count("floodlights")
	_scatter(mast, masts, [], false)
	_scatter(lamps, masts, [], false)

## Rows of peaked tents: hospitality in the desert, campers on the moor.
func _tents(name: String, cloth: Color, want: int) -> void:
	var st := MeshUtil.begin()
	_box(st, Vector3(0, 1.0, 0), Vector3(5.0, 2.0, 5.0), Color(0.92, 0.90, 0.84))
	for k in 4:
		var turn := Basis(Vector3.UP, k * PI * 0.5)
		MeshUtil.tri(st, [turn * Vector3(-2.8, 2.0, -2.8), turn * Vector3(2.8, 2.0, -2.8), Vector3(0, 4.4, 0)],
			[turn * Vector3(0, 0.6, -0.8), turn * Vector3(0, 0.6, -0.8), turn * Vector3(0, 0.6, -0.8)], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE], Color.WHITE if k % 2 == 0 else Color(0.85, 0.85, 0.85))
	var places: Array = []
	var colours: Array = []
	var field := 0
	while places.size() < want and field < 14:
		field += 1
		var corner := _anywhere(_inner.grow(-90.0), 24.0)
		if corner == Vector3.INF:
			continue
		var turn := _rng.randf() * TAU
		for k in 24:
			var at: Vector3 = corner + Basis(Vector3.UP, turn) * Vector3((k % 6) * 8.0 - 20.0, 0, (k / 6) * 9.0 - 14.0)
			if places.size() >= want or not _clear(at.x, at.z, 4.0):
				continue
			at.y = _ground.call(at.x, at.z)
			places.append(Transform3D(Basis(Vector3.UP, turn), at))
			colours.append(cloth if name == "tents" else [cloth, Color(0.85, 0.20, 0.12), Color(0.95, 0.75, 0.15), Color(0.15, 0.55, 0.30), Color(0.9, 0.9, 0.9)][_rng.randi() % 5])
			_place(at, 4.0)
	_scatter(_mesh(st), places, colours, false, 900.0)
	_count(name, places.size())

func _palm_mesh() -> ArrayMesh:
	var st := MeshUtil.begin()
	for k in 5:
		_drum(st, k * 1.3, (k + 1) * 1.3, 0.3 - k * 0.025, 0.28 - k * 0.025, Color(0.45, 0.32, 0.18), 6)
	for i in 9:
		var dir := Vector3(cos(TAU * i / 9.0), 0, sin(TAU * i / 9.0))
		var side := dir.cross(Vector3.UP) * 0.7
		var hub := Vector3(0, 6.5, 0)
		var mid := hub + dir * 2.0 + Vector3.UP * 0.6
		var end := hub + dir * 3.8 - Vector3.UP * 1.0
		var green := Color(0.16, 0.40, 0.10) * (1.0 + (i % 3) * 0.12)
		MeshUtil.flat_quad(st, [hub, mid + side, end, mid - side], Vector3.UP, green)
	var material: StandardMaterial3D = _paint.duplicate()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mesh(st, material)

func _oasis() -> void:
	var centre := _anywhere(_inner.grow(-150.0), 40.0, 200)
	if centre == Vector3.INF:
		return
	var st := MeshUtil.begin()
	_drum(st, -1.0, 0.25, 22.0, 20.0, Color(0.35, 0.45, 0.18), 20)
	_drum(st, -0.8, 0.32, 14.0, 13.0, Color(0.05, 0.42, 0.55), 20)
	_drum(st, 0.31, 0.33, 13.0, 0.0, Color(0.06, 0.48, 0.62), 20)
	_add(_mesh(st), Transform3D(Basis.IDENTITY, centre), false)
	var palms: Array = []
	for k in 46:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(15.0, 36.0)
		var at := centre + Vector3(cos(a) * r, 0, sin(a) * r)
		at.y = _ground.call(at.x, at.z)
		if _clear(at.x, at.z, 3.0):
			palms.append(Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.3)), at))
	_scatter(_palm_mesh(), palms, [], true)
	_place(centre, 36.0)
	_count("oasis")

# -- sakura and city landmarks -----------------------------------------

## A giant observation wheel with its cabins.
func _ferris_wheel(radius: float, frac: float, colour_: Color) -> void:
	var at := Vector3.INF
	for f: float in [frac, frac + 0.2, frac + 0.4, frac + 0.6, frac + 0.8]:
		at = _beside(fposmod(f, 1.0), radius * 0.55, 1.0, 20.0)
		if at != Vector3.INF:
			break
	if at == Vector3.INF:
		return
	var st := MeshUtil.begin()
	var white := Color(0.90, 0.91, 0.94)
	var hub := radius + 6.0
	var spokes := 24
	for i in spokes:
		var a := TAU * i / spokes
		var rim := Vector3(cos(a) * radius, hub + sin(a) * radius, 0)
		var along := Basis(Vector3.BACK, a)
		var chord := TAU * radius / spokes + 0.4
		_box(st, rim, Vector3(0.7, chord, 0.7), colour_, along)
		_box(st, Vector3(cos(a) * radius * 0.5, hub + sin(a) * radius * 0.5, 0), Vector3(radius, 0.18, 0.18), white, along)
		_box(st, rim + Vector3(0, -1.8, 0), Vector3(2.6, 2.4, 2.2), [colour_, white, Color(0.95, 0.75, 0.2)][i % 3])
	for side: float in [-1.0, 1.0]:
		for leg: float in [-1.0, 1.0]:
			var foot := Vector3(leg * radius * 0.45, 0, side * 4.5)
			var top := Vector3(0, hub, side * 1.5)
			var dir := (top - foot).normalized()
			var across := dir.cross(Vector3.BACK).normalized()
			_box(st, (foot + top) * 0.5, Vector3(1.3, foot.distance_to(top), 1.3), white, Basis(across, dir, across.cross(dir)))
	_drum(st, hub - 1.5, hub + 1.5, 1.8, 1.8, white, 10)
	_add(_mesh(st), Transform3D(_facing(at), at))
	_place(at, radius * 0.55)
	_count("ferris_wheel")

func _pagoda() -> void:
	var at := _beside(0.45, 12.0, -1.0, 10.0)
	if at == Vector3.INF:
		return
	var st := MeshUtil.begin()
	var red := Color(0.72, 0.14, 0.10)
	var tile := Color(0.16, 0.20, 0.24)
	_box(st, Vector3(0, -1.5, 0), Vector3(16.0, 4.0, 16.0), Color(0.62, 0.60, 0.55))
	var y := 0.5
	for k in 5:
		var w := 10.0 - k * 1.3
		_box(st, Vector3(0, y + 2.0, 0), Vector3(w, 4.0, w), red)
		for side in 4:
			_box(st, Basis(Vector3.UP, side * PI * 0.5) * Vector3(0, y + 2.0, -w * 0.5 - 0.02), Vector3(w * 0.4, 2.2, 0.1), Color(0.92, 0.86, 0.66), Basis(Vector3.UP, side * PI * 0.5))
		_drum(st, y + 4.0, y + 5.4, w * 1.15, w * 0.52, tile, 4)
		y += 5.0
	_drum(st, y + 0.3, y + 8.0, 0.35, 0.05, Color(0.85, 0.65, 0.2), 6)
	_add(_mesh(st), Transform3D(_facing(at), at))
	_place(at, 12.0)
	_count("pagoda")

# -- alps and jungle: houses -------------------------------------------

## Alpine chalets, or the close-packed bright houses on Serra's hills.
func _houses(name: String, want: int, chalet: bool) -> void:
	var walls: Array = [Color(0.45, 0.28, 0.16), Color(0.55, 0.36, 0.22), Color(0.92, 0.88, 0.80)] if chalet \
		else [Color(0.92, 0.55, 0.25), Color(0.90, 0.85, 0.30), Color(0.35, 0.65, 0.85), Color(0.85, 0.35, 0.40), Color(0.95, 0.92, 0.85), Color(0.45, 0.75, 0.50)]
	var st := MeshUtil.begin()
	_box(st, Vector3(0, 0.5, 0), Vector3(8.0, 7.0, 6.0), Color.WHITE)
	for x: float in [-2.4, 0.0, 2.4]:
		for y: float in [1.2, 3.0]:
			_box(st, Vector3(x, y, -3.03), Vector3(1.1, 1.0, 0.08), Color(0.20, 0.24, 0.32))
	if chalet:
		_box(st, Vector3(0, 2.15, -3.4), Vector3(8.6, 0.25, 1.0), Color(0.6, 0.5, 0.4))
		_roof(st, 4.0, 10.0, 8.4, 2.8, Color(0.30, 0.20, 0.16))
	else:
		_roof(st, 4.0, 8.4, 6.4, 1.0, Color(0.75, 0.45, 0.32))
	var mesh := _mesh(st)
	var places: Array = []
	var colours: Array = []
	var area := _inner if chalet else _inner.grow(260.0)
	var tries := 0
	while places.size() < want and tries < want * 12:
		tries += 1
		var x := area.position.x + _rng.randf() * area.size.x
		var z := area.position.y + _rng.randf() * area.size.y
		# Villages, not a sprinkling.
		if _noise.get_noise_2d(x * 3.0 + 900.0, z * 3.0) < (0.1 if chalet else 0.02):
			continue
		var near := _inner.has_point(Vector2(x, z))
		if near and not _clear(x, z, 6.0 if chalet else 8.0):
			continue
		var h := far_height(x, z)
		var at := Vector3(x, h - 0.3, z)
		var slope := Vector2(far_height(x + 6.0, z) - far_height(x - 6.0, z), far_height(x, z + 6.0) - far_height(x, z - 6.0))
		var yaw := atan2(slope.x, slope.y) + _rng.randf_range(-0.3, 0.3)
		var size := _rng.randf_range(0.8, 1.15) * (1.0 if chalet else 1.35)
		places.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), at))
		colours.append(walls[_rng.randi() % walls.size()])
		if near:
			_place(at, 6.0 if chalet else 8.0)
	_scatter(mesh, places, colours, false)
	_count(name, places.size())

func _flowers() -> void:
	var st := MeshUtil.begin()
	for k in 7:
		var p := Vector3(cos(k * 2.4) * (0.2 + k * 0.12), 0.0, sin(k * 2.4) * (0.2 + k * 0.12))
		_drum(st, 0.0, 0.3, 0.02, 0.02, Color(0.2, 0.45, 0.12), 4, p)
		_drum(st, 0.3, 0.42, 0.11, 0.0, Color.WHITE, 5, p)
	var places: Array = []
	var colours: Array = []
	var tries := 0
	while places.size() < 2600 and tries < 9000:
		tries += 1
		var i := _rng.randi() % t.count
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var at: Vector3 = t.pos[i] + t.right[i] * side * (t.half_width + t._runoff_width() + _rng.randf_range(2.0, 38.0))
		if _noise.get_noise_2d(at.x * 8.0, at.z * 8.0) < 0.0 or not _clear(at.x, at.z, 1.0):
			continue
		at.y = _ground.call(at.x, at.z)
		places.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), at))
		colours.append([Color(1.0, 0.9, 0.2), Color(1.0, 1.0, 1.0), Color(0.8, 0.35, 0.9), Color(1.0, 0.45, 0.4)][_rng.randi() % 4])
	_scatter(_mesh(st), places, colours, false, 220.0)
	_count("flowers", places.size())

## Serra's lake, lying in the hollow the terrain leaves for it.
func _water_disc() -> void:
	if _lake.z <= 0.0:
		return
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/water.gdshader")
	material.set_shader_parameter("ripple_normal", TextureFactory.normal_map("ripple"))
	var disc := CylinderMesh.new()
	disc.top_radius = _lake.z + 8.0
	disc.bottom_radius = _lake.z + 8.0
	disc.height = 0.1
	disc.radial_segments = 40
	disc.material = material
	_add(disc, Transform3D(Basis.IDENTITY, Vector3(_lake.x, _lake_level, _lake.y)), false)
	_count("lake")

func lake_level() -> float:
	return _lake_level

# -- park --------------------------------------------------------------

## The royal park's old trees: thick trunks and crowns that meet high above.
func _old_trees() -> void:
	var st := MeshUtil.begin()
	var bark := Color(0.30, 0.22, 0.14)
	_drum(st, -0.5, 7.0, 1.0, 0.55, bark, 8)
	for k in 6:
		var a := TAU * k / 6.0
		var at := Vector3(cos(a) * 3.4, 0, sin(a) * 3.4) if k > 0 else Vector3.ZERO
		var y := 7.5 + (k % 3) * 1.6
		var leaf := Color(0.16, 0.34, 0.10) * (0.85 + (k % 3) * 0.16)
		leaf.a = 1.0
		_drum(st, y - 2.6, y, 2.2, 4.2, leaf, 9, at)
		_drum(st, y, y + 2.6, 4.2, 2.6, leaf * 1.15, 9, at)
		_drum(st, y + 2.6, y + 3.8, 2.6, 0.0, leaf * 1.28, 9, at)
	var places: Array = []
	var colours: Array = []
	var tries := 0
	while places.size() < 420 and tries < 4000:
		tries += 1
		var i := _rng.randi() % t.count
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var at: Vector3 = t.pos[i] + t.right[i] * side * (t.half_width + t._runoff_width() + _rng.randf_range(10.0, 45.0))
		if not _clear(at.x, at.z, 8.0):
			continue
		at.y = _ground.call(at.x, at.z)
		var size := _rng.randf_range(0.85, 1.45)
		places.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size), at))
		var shade := _rng.randf_range(0.8, 1.2)
		colours.append(Color(shade, shade, shade * 0.9))
		_place(at, 6.0)
	_scatter(_mesh(st), places, colours, true, 800.0)
	_count("old_trees", places.size())

## A stretch of long-abandoned banking in the woods.
func _old_banking() -> void:
	var radius := 90.0
	var centre := Vector3.INF
	for k in 300:
		var at := _anywhere(_inner.grow(-60.0), 30.0, 1)
		if at == Vector3.INF:
			continue
		var fits := true
		for n in 9:
			var a := PI * 0.6 * n / 8.0
			var p := at + Vector3(cos(a), 0, sin(a)) * radius - Vector3(0.7, 0, 0.7) * radius
			fits = fits and _clear(p.x, p.z, 10.0)
		if fits:
			centre = at - Vector3(0.7, 0, 0.7) * radius
			break
	if centre == Vector3.INF:
		return
	var st := MeshUtil.begin()
	var concrete := Color(0.58, 0.56, 0.52)
	for n in 28:
		var a0 := PI * 0.6 * n / 28.0
		var a1 := PI * 0.6 * (n + 1) / 28.0
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var y: float = _ground.call(centre.x + d0.x * radius, centre.z + d0.z * radius)
		var lift := Vector3(0, y, 0)
		var shade := concrete * (0.9 if n % 2 == 0 else 1.0)
		shade.a = 1.0
		MeshUtil.flat_quad(st, [centre + d0 * (radius - 5.0) + lift, centre + d1 * (radius - 5.0) + lift, centre + d1 * (radius + 5.0) + lift + Vector3.UP * 7.0, centre + d0 * (radius + 5.0) + lift + Vector3.UP * 7.0], Vector3.UP - d0, shade)
		MeshUtil.flat_quad(st, [centre + d0 * (radius + 5.0) + lift + Vector3.UP * 7.0, centre + d1 * (radius + 5.0) + lift + Vector3.UP * 7.0, centre + d1 * (radius + 5.0) + lift + Vector3.DOWN * 3.0, centre + d0 * (radius + 5.0) + lift + Vector3.DOWN * 3.0], d0, shade * 0.65)
		if n % 4 == 0:
			_place(centre + d0 * radius + lift, 9.0)
	var material: StandardMaterial3D = _paint.duplicate()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add(_mesh(st, material), Transform3D.IDENTITY)
	_count("old_banking")

# -- city --------------------------------------------------------------

## A ring of lit towers across the water and behind the city.
func _skyline() -> void:
	var st := MeshUtil.begin()
	_box(st, Vector3(0, 0.5, 0), Vector3(1, 1, 1), Color.WHITE)
	# Unlit, so a far tower is still a dark shape at night and its lights have something to sit on.
	var silhouette: StandardMaterial3D = _paint.duplicate()
	silhouette.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mesh := _mesh(st, silhouette)
	var band := MeshUtil.begin()
	for k in 9:
		_box(band, Vector3(0, 0.08 + k * 0.1, 0), Vector3(1.02, 0.018, 1.02), Color.WHITE)
	var glow := StandardMaterial3D.new()
	glow.vertex_color_use_as_albedo = true
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var bands := _mesh(band, glow)
	var towers: Array = []
	var walls: Array = []
	var lights: Array = []
	var tries := 0
	while towers.size() < 260 and tries < 3000:
		tries += 1
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(0.0, 650.0)
		var x := _inner.get_center().x + cos(a) * (_inner.size.x * 0.5 + r)
		var z := _inner.get_center().y + sin(a) * (_inner.size.y * 0.5 + r)
		var width := _rng.randf_range(18.0, 34.0)
		if _inner.has_point(Vector2(x, z)) and not _clear(x, z, width * 0.7):
			continue
		var h := far_height(x, z)
		if h < -3.0:
			continue
		towers.append(Transform3D(Basis().scaled(Vector3(width, _rng.randf_range(50.0, 170.0), width)), Vector3(x, h - 1.0, z)))
		walls.append([Color(0.23, 0.29, 0.46), Color(0.33, 0.25, 0.47), Color(0.19, 0.33, 0.42)][_rng.randi() % 3])
		lights.append(Color.from_hsv([0.52, 0.87, 0.11, 0.6][_rng.randi() % 4], 0.7, _rng.randf_range(0.6, 1.0)))
	_scatter(mesh, towers, walls, false)
	_scatter(bands, towers, lights, false)
	_count("skyline", towers.size())

## Lamps on a waterfront, and boats' lights out on the bay.
func _bay() -> void:
	var glow := StandardMaterial3D.new()
	glow.vertex_color_use_as_albedo = true
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var st := MeshUtil.begin()
	_box(st, Vector3(0, 0.6, 0), Vector3(3.0, 1.2, 9.0), Color(0.75, 0.78, 0.85))
	var lamp := MeshUtil.begin()
	_box(lamp, Vector3(0, 2.0, 0), Vector3(0.8, 0.8, 0.8), Color.WHITE)
	var boats: Array = []
	var colours: Array = []
	var tries := 0
	while boats.size() < 36 and tries < 800:
		tries += 1
		var x := _bay_from + _rng.randf() * (_inner.end.x + 400.0 - _bay_from)
		var z := _inner.position.y + _rng.randf() * _inner.size.y
		if not wet(x, z):
			continue
		boats.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(x, -2.4, z)))
		colours.append(Color.from_hsv(_rng.randf(), 0.6, 1.0))
	_scatter(_mesh(st), boats, [], false)
	_scatter(_mesh(lamp, glow), boats, colours, false)
	_count("bay", 1 if not boats.is_empty() else 0)

# -- canyon ------------------------------------------------------------

## Red buttes standing alone on the plain.
func _mesas() -> void:
	var st := MeshUtil.begin()
	_drum(st, -0.2, 0.25, 1.35, 1.0, Color(0.62, 0.28, 0.14), 9)
	_drum(st, 0.25, 0.55, 1.0, 0.92, Color(0.78, 0.40, 0.20), 9)
	_drum(st, 0.55, 0.72, 0.92, 0.86, Color(0.55, 0.22, 0.12), 9)
	_drum(st, 0.72, 1.0, 0.86, 0.80, Color(0.72, 0.34, 0.17), 9)
	_drum(st, 0.99, 1.0, 0.80, 0.0, Color(0.66, 0.36, 0.20), 9)
	var places: Array = []
	var colours: Array = []
	var area := _inner.grow(420.0)
	var tries := 0
	while places.size() < 46 and tries < 1500:
		tries += 1
		var x := area.position.x + _rng.randf() * area.size.x
		var z := area.position.y + _rng.randf() * area.size.y
		var wide := _rng.randf_range(12.0, 42.0)
		if _inner.has_point(Vector2(x, z)) and not _clear(x, z, wide * 1.4):
			continue
		var at := Vector3(x, far_height(x, z) - 1.0, z)
		places.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(wide, _rng.randf_range(22.0, 70.0), wide * _rng.randf_range(0.6, 1.0))), at))
		var shade := _rng.randf_range(0.85, 1.15)
		colours.append(Color(shade, shade, shade))
		if _inner.has_point(Vector2(x, z)):
			_place(at, wide * 1.4)
	_scatter(_mesh(st), places, colours, false)
	_count("mesas", places.size())

## An observation tower: two white legs, a red stair ribbon and a deck on top.
func _tower() -> void:
	var at := Vector3.INF
	for frac: float in [0.1, 0.3, 0.5, 0.7, 0.9]:
		at = _beside(frac, 16.0, 1.0, 20.0)
		if at != Vector3.INF:
			break
	if at == Vector3.INF:
		return
	var st := MeshUtil.begin()
	var white := Color(0.93, 0.93, 0.95)
	var red := Color(0.80, 0.10, 0.07)
	for side: float in [-1.0, 1.0]:
		_drum(st, -1.0, 62.0, 1.6, 0.9, white, 8, Vector3(side * 4.0, 0, 0))
	for k in 130:
		var turn := k * 0.155
		var y := k * 0.48
		_box(st, Vector3(cos(turn) * 7.0, y + 1.0, sin(turn) * 7.0), Vector3(0.6, 0.9, 1.5), red, Basis(Vector3.UP, -turn))
	_drum(st, 62.0, 64.0, 7.0, 10.0, white, 16)
	_drum(st, 64.0, 66.5, 10.0, 10.0, Color(0.20, 0.30, 0.45), 16)
	_drum(st, 66.5, 67.5, 10.6, 9.0, red, 16)
	_drum(st, 67.5, 80.0, 0.5, 0.05, white, 6)
	_add(_mesh(st), Transform3D(_facing(at), at))
	_place(at, 14.0)
	_count("tower")

# -- moorland ----------------------------------------------------------

## The airfield's old hangars.
func _hangars() -> void:
	var st := MeshUtil.begin()
	var tin := Color(0.55, 0.60, 0.62)
	for k in 12:
		var a0 := PI * k / 12.0
		var a1 := PI * (k + 1) / 12.0
		var p0 := Vector3(cos(a0) * 14.0, sin(a0) * 9.0, 0)
		var p1 := Vector3(cos(a1) * 14.0, sin(a1) * 9.0, 0)
		var shade := tin * (0.85 + 0.15 * (k % 2))
		shade.a = 1.0
		MeshUtil.flat_quad(st, [p0 + Vector3(0, 0, -18), p1 + Vector3(0, 0, -18), p1 + Vector3(0, 0, 18), p0 + Vector3(0, 0, 18)], p0 + p1, shade)
		for end: float in [-18.0, 18.0]:
			MeshUtil.tri(st, [Vector3(0, 0, end), p0 + Vector3(0, 0, end), p1 + Vector3(0, 0, end)],
				[Vector3(0, 0, signf(end)), Vector3(0, 0, signf(end)), Vector3(0, 0, signf(end))], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE], tin * 0.7)
	var material: StandardMaterial3D = _paint.duplicate()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := _mesh(st, material)
	var made := 0
	for k in 200:
		if made >= 5:
			break
		var at := _anywhere(_inner.grow(-40.0), 24.0, 1)
		if at == Vector3.INF:
			continue
		_add(mesh, Transform3D(Basis(Vector3.UP, 0.6), at))
		_place(at, 24.0)
		made += 1
	_count("hangars", made)
