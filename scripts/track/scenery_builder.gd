class_name SceneryBuilder
extends Node3D
## Terrain plus biome scenery.  Vegetation, rocks, crowd, fences and poles are all
## MultiMesh instances in spatial chunks; the graphics preset scales how many are drawn.

const WATER := preload("res://shaders/water.gdshader")
const CHUNK_SIZE := 220.0
const MAX_TREES := 32000
const BASE_TREES := 22000.0

var t: TrackGenerator
var _rng := RandomNumberGenerator.new()
var verge := VergeGrass.new()
var _vegetation: Array[MultiMeshInstance3D] = []
var _roadside: Array[MultiMeshInstance3D] = []   # near enough to shade the road
const ROADSIDE := 30.0                           # metres beyond the run-off
var _ranged: Array = []          # [GeometryInstance3D, base visibility range]
var _lamps: Array[OmniLight3D] = []
var forest := Forest.new()
var trackside := Trackside.new()
var crowd := Crowd.new()
var riviera: Riviera                              # Monte Azur's own surroundings
var landscape: Landscape                          # everywhere else's
var fence_points := PackedVector3Array()
var _ground_noise := FastNoiseLite.new()

func build(track: TrackGenerator) -> void:
	t = track
	_rng.seed = hash(String(t.data["id"]))
	_ground_noise.seed = _rng.seed
	_ground_noise.frequency = 0.004
	if String(t.data["id"]) == "monte_azur":
		riviera = Riviera.new()
		riviera.t = t
		riviera._noise.seed = 7
		riviera._noise.frequency = 0.004
	else:
		landscape = Landscape.new()
		landscape.plan(t)
	_build_terrain()
	# Stands and trackside first: the trees keep off them.
	add_child(trackside)
	add_child(crowd)
	trackside.build(t, ground_height)
	_build_grandstands()
	# Before the woods, which keep off whatever it builds.
	if landscape != null:
		add_child(landscape)
		landscape.build(t, ground_height, trackside, crowd, _ground_color())
	add_child(forest)
	_build_vegetation()
	_build_fences_and_poles()
	_build_landmarks()
	if riviera != null:
		add_child(riviera)
		riviera.build(t, ground_height, crowd)
	else:
		# A street circuit has no grass along its walls.
		add_child(verge)
		_build_verge()
	Settings.graphics_changed.connect(apply_graphics)
	apply_graphics()

func apply_graphics() -> void:
	var fraction := clampf(float(Settings.gfx["trees"]) / MAX_TREES, 0.0, 1.0)
	var reach := float(Settings.gfx["draw"])
	var quality := int(Settings.gfx["shadows"])
	for mmi in _vegetation:
		mmi.multimesh.visible_instance_count = int(mmi.multimesh.instance_count * fraction)
		var shadows := quality >= 4 or (quality >= 3 and _roadside.has(mmi))
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if riviera != null:
		riviera.apply(reach)
	for entry in _ranged:
		(entry[0] as GeometryInstance3D).visibility_range_end = float(entry[1]) * reach
	for lamp in _lamps:
		lamp.visible = Settings.gfx["lamps"]
	forest.apply(fraction, reach, float(Settings.gfx["lod"]), quality)
	crowd.apply(reach)
	verge.apply(clampf((float(Settings.gfx["trees"]) - 3000.0) / 13000.0, 0.0, 1.0), reach)

## Short grass belongs to the green places: not tarmac run-offs, and not the deserts.
func _build_verge() -> void:
	if not String(t.data["biome"]) in ["coast", "city", "desert", "canyon"]:
		verge.build(t, Color(0.035, 0.065, 0.022))

## The chunks of plants close enough to the road to throw shadows on it.
func roadside_vegetation() -> Array:
	return _roadside + forest.roadside()

func vegetation() -> Array:
	return _vegetation + forest.all()

func _by_the_road(at: Vector3) -> bool:
	var reach := t.half_width + t._runoff_width() + ROADSIDE
	for i in t.samples_near(at, reach):
		if Vector2(at.x - t.pos[i].x, at.z - t.pos[i].z).length() < reach:
			return true
	return false

# ---------------------------------------------------------------- terrain

func ground_height(x: float, z: float) -> float:
	var p := Vector3(x, 0, z)
	var near := t.samples_near(p, 48.0)
	var lowest := INF
	var closest := INF
	for i in near:
		var d := Vector2(x - t.pos[i].x, z - t.pos[i].z).length()
		closest = minf(closest, d)
		if d < t.half_width + 24.0:
			lowest = minf(lowest, t.pos[i].y - absf(tan(t.bank[i])) * (t.half_width + 2.0))
	var city: bool = t.data["biome"] == "city"
	# The bay bridge section has open water below it.
	if city and t.data.has("bridge") and _over_bay(p):
		return -6.0
	if riviera != null:
		if lowest < INF and not (Riviera.in_water(x, z) and closest > t.half_width + 8.0):
			return lowest - 0.35
		var near_base := 0.0
		var nearest := INF
		for i in range(0, t.count, 12):
			var d := Vector2(x - t.pos[i].x, z - t.pos[i].z).length_squared()
			if d < nearest:
				nearest = d
				near_base = t.pos[i].y
		return riviera.height(x, z, near_base, sqrt(nearest))
	if landscape != null and closest > t.half_width + 30.0 and landscape.wet(x, z):
		# The bay, or the lake's bed.
		return -6.0 if city else landscape.lake_level() - 2.0
	if lowest < INF:
		# Elevated city highway stands on pillars instead of an embankment.
		if city and lowest > 4.0:
			return -0.4
		return lowest - 0.35
	# Far from the road: follow the closest sample on a coarse stride, then add hills.
	var base := 0.0
	var best := INF
	for i in range(0, t.count, 12):
		var d := Vector2(x - t.pos[i].x, z - t.pos[i].z).length_squared()
		if d < best:
			best = d
			base = t.pos[i].y
	var away := clampf((sqrt(best) - 40.0) / 120.0, 0.0, 1.0)
	var relief: float = {"alpine": 60.0, "canyon": 34.0, "jungle": 18.0, "pine": 14.0, "moor": 7.0, "desert": 7.0}.get(t.data["biome"], 3.0)
	return base - 0.8 + (_ground_noise.get_noise_2d(x, z) + 0.35) * relief * away

func _over_bay(p: Vector3) -> bool:
	var a := int(float(t.data["bridge"][0]) * t.count)
	var b := int(float(t.data["bridge"][1]) * t.count)
	for i in range(a, b, 6):
		if Vector2(p.x - t.pos[i].x, p.z - t.pos[i].z).length_squared() < 8100.0:
			return true
	return false

func _ground_color() -> Color:
	match String(t.data["biome"]):
		"desert": return Color(0.55, 0.40, 0.22)
		"canyon": return Color(0.48, 0.19, 0.08)
		"city": return Color(0.05, 0.055, 0.065)
		"coast": return Color(0.30, 0.27, 0.20)
		"alpine": return Color(0.16, 0.21, 0.13)
		"moor": return Color(0.17, 0.19, 0.10)
		"sakura": return Color(0.17, 0.24, 0.12)
		_: return Color(0.09, 0.14, 0.066)

func _build_terrain() -> void:
	var cell := 9.0
	var area := t.bounds.grow(260.0 if riviera == null else 620.0)
	var nx := int(area.size.x / cell) + 1
	var nz := int(area.size.z / cell) + 1
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var heights := PackedFloat32Array()
	heights.resize((nx + 1) * (nz + 1))
	for z in nz + 1:
		for x in nx + 1:
			var px := area.position.x + x * cell
			var pz := area.position.z + z * cell
			var h := ground_height(px, pz)
			heights[z * (nx + 1) + x] = h
	var base := _ground_color()
	for z in nz + 1:
		for x in nx + 1:
			var h := heights[z * (nx + 1) + x]
			verts.append(Vector3(area.position.x + x * cell, h, area.position.z + z * cell))
			var hx := heights[z * (nx + 1) + mini(x + 1, nx)] - heights[z * (nx + 1) + maxi(x - 1, 0)]
			var hz := heights[mini(z + 1, nz) * (nx + 1) + x] - heights[maxi(z - 1, 0) * (nx + 1) + x]
			normals.append(Vector3(-hx, cell * 2.0, -hz).normalized())
			var c := base * (0.85 + 0.3 * _rng.randf())
			if t.data["biome"] == "alpine" and h > 68.0:
				c = Color(0.82, 0.86, 0.92)
			if riviera != null:
				var at := verts[verts.size() - 1]
				var steep := clampf((1.0 - normals[normals.size() - 1].y) * 3.0, 0.0, 1.0)
				c = riviera.colour(at.x, at.z, h, steep) * (0.9 + 0.2 * _rng.randf())
			colors.append(Color(c.r, c.g, c.b, 1.0))
	for z in nz:
		for x in nx:
			var a := z * (nx + 1) + x
			var b := a + 1
			var c := a + nx + 1
			var d := c + 1
			indices.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, RoadBuilder.ground_material(Color.WHITE, 0.3 if t.data["biome"] == "city" else 0.85))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	add_child(mi)

# ---------------------------------------------------------------- instancing helpers

static func _vertex_material(rough: float = 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	return m

static func _cone(st: SurfaceTool, base: float, top: float, r0: float, r1: float, color: Color, sides: int = 7) -> void:
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var slope := (r0 - r1) / maxf(top - base, 0.01)
		var n0 := (d0 + Vector3.UP * slope).normalized()
		var n1 := (d1 + Vector3.UP * slope).normalized()
		MeshUtil.quad(st, [d0 * r0 + Vector3.UP * base, d1 * r0 + Vector3.UP * base, d1 * r1 + Vector3.UP * top, d0 * r1 + Vector3.UP * top],
			[n0, n1, n1, n0], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN], color)

func _plant_mesh(kind: String) -> ArrayMesh:
	var st := MeshUtil.begin()
	var wood := Color(0.17, 0.10, 0.06)
	match kind:
		"pine", "snowpine":
			var leaf := Color(0.035, 0.13, 0.07)
			var tip := Color(0.75, 0.80, 0.85) if kind == "snowpine" else leaf
			_cone(st, 0.0, 2.0, 0.28, 0.22, wood, 5)
			_cone(st, 1.4, 4.8, 2.4, 0.3, leaf)
			_cone(st, 3.4, 6.8, 1.9, 0.2, leaf)
			_cone(st, 5.4, 9.2, 1.3, 0.0, tip)
		"sakura", "broadleaf":
			var leaf := Color(0.95, 0.55, 0.70) if kind == "sakura" else Color(0.07, 0.22, 0.05)
			_cone(st, 0.0, 2.6, 0.32, 0.2, wood, 5)
			_cone(st, 2.0, 3.6, 0.6, 2.8, leaf)
			_cone(st, 3.6, 5.2, 2.8, 2.0, leaf * 1.15)
			_cone(st, 5.2, 6.2, 2.0, 0.0, leaf * 1.25)
		"cypress":
			_cone(st, 0.0, 1.0, 0.2, 0.2, wood, 5)
			_cone(st, 0.8, 3.0, 0.5, 1.0, Color(0.05, 0.16, 0.07))
			_cone(st, 3.0, 8.0, 1.0, 0.0, Color(0.06, 0.19, 0.08))
		"palm":
			_cone(st, 0.0, 6.0, 0.28, 0.16, Color(0.32, 0.22, 0.12), 5)
			for i in 7:
				var dir := Vector3(cos(TAU * i / 7.0), 0, sin(TAU * i / 7.0))
				var side := dir.cross(Vector3.UP) * 0.45
				var hub := Vector3(0, 6.0, 0)
				var mid := hub + dir * 1.6 + Vector3.UP * 0.5
				var end := hub + dir * 3.2 - Vector3.UP * 0.6
				var green := Color(0.10, 0.28, 0.07)
				MeshUtil.tri(st, [hub, mid + side, mid - side], [Vector3.UP, Vector3.UP, Vector3.UP], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE], green)
				MeshUtil.tri(st, [mid + side, end, mid - side], [Vector3.UP, Vector3.UP, Vector3.UP], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE], green)
		"rock":
			_cone(st, -0.2, 0.9, 1.5, 1.1, Color(0.40, 0.25, 0.15), 6)
			_cone(st, 0.9, 1.6, 1.1, 0.0, Color(0.50, 0.32, 0.18), 6)
		"spire":
			_cone(st, 0.0, 5.0, 3.6, 2.6, Color(0.45, 0.15, 0.07), 6)
			_cone(st, 5.0, 10.0, 2.6, 2.2, Color(0.62, 0.24, 0.10), 6)
			_cone(st, 10.0, 13.0, 2.2, 0.4, Color(0.50, 0.18, 0.09), 6)
		_:
			var leaf := Color(0.30, 0.24, 0.08) if t.data["biome"] == "desert" else Color(0.09, 0.19, 0.05)
			_cone(st, 0.0, 0.7, 0.9, 0.8, leaf, 6)
			_cone(st, 0.7, 1.3, 0.8, 0.0, leaf * 1.2, 6)
	var mesh := MeshUtil.commit(st, null, false)
	var mat := _vertex_material()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	return mesh

func _multimesh(mesh: Mesh, transforms: Array, colors: Array, range_end: float, shadows: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	var centre := Vector3.ZERO
	for tr in transforms:
		centre += (tr as Transform3D).origin
	centre /= maxi(transforms.size(), 1)
	for i in transforms.size():
		var tr: Transform3D = transforms[i]
		tr.origin -= centre
		mm.set_instance_transform(i, tr)
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.position = centre
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if range_end > 0.0:
		mmi.visibility_range_end = range_end
		mmi.visibility_range_end_margin = 30.0
		_ranged.append([mmi, range_end])
	add_child(mmi)
	return mmi

## Splits instances into spatial chunks so frustum and distance culling work.
func _scatter(mesh: Mesh, transforms: Array, colors: Array, range_end: float, shadows: bool, vegetation: bool) -> Array[MultiMeshInstance3D]:
	var made: Array[MultiMeshInstance3D] = []
	var chunks := {}
	for i in transforms.size():
		var o: Vector3 = (transforms[i] as Transform3D).origin
		var key := Vector3i(floori(o.x / CHUNK_SIZE), floori(o.z / CHUNK_SIZE), int(vegetation and _by_the_road(o)))
		if not chunks.has(key):
			chunks[key] = [[], []]
		chunks[key][0].append(transforms[i])
		if not colors.is_empty():
			chunks[key][1].append(colors[i])
	for key in chunks:
		var mmi := _multimesh(mesh, chunks[key][0], chunks[key][1], range_end, shadows)
		made.append(mmi)
		if vegetation:
			_vegetation.append(mmi)
			if key.z == 1:
				_roadside.append(mmi)
	return made

# ---------------------------------------------------------------- plants

# Which plants grow in each biome: [kind, share, clearance beyond the wall].
const MIXES := {
	"pine": [["pine", 0.9, 6.0], ["shrub", 0.1, 2.0]],
	"coast": [],                                  # no woods: riviera.gd plants palms and pots
	"desert": [["shrub", 0.7, 6.0], ["rock", 0.25, 6.0], ["palm", 0.05, 8.0]],
	"sakura": [["sakura", 0.6, 6.0], ["broadleaf", 0.25, 6.0], ["shrub", 0.15, 2.0]],
	"alpine": [["snowpine", 0.65, 6.0], ["pine", 0.2, 6.0], ["rock", 0.15, 5.0]],
	"park": [["broadleaf", 0.75, 6.0], ["shrub", 0.25, 2.0]],
	"city": [["shrub", 0.85, 3.0], ["broadleaf", 0.15, 6.0]],
	"canyon": [["shrub", 0.55, 4.0], ["rock", 0.4, 5.0], ["spire", 0.05, 30.0]],
	"moor": [["shrub", 0.8, 3.0], ["rock", 0.12, 6.0], ["broadleaf", 0.08, 12.0]],
	"jungle": [["broadleaf", 0.6, 6.0], ["palm", 0.2, 5.0], ["shrub", 0.2, 2.0]],
}
# The kinds drawn with the modelled trees, and the colour of their leaves.
const MODELS := {"pine": TreeLibrary.PINES, "snowpine": TreeLibrary.PINES, "broadleaf": TreeLibrary.BROADS,
	"sakura": TreeLibrary.BROADS, "cypress": TreeLibrary.CYPRESS, "shrub": TreeLibrary.BUSH}
const TINTS := {"pine": Color(0.20, 0.33, 0.21), "snowpine": Color(0.58, 0.68, 0.66), "broadleaf": Color(0.31, 0.43, 0.18),
	"sakura": Color(0.95, 0.63, 0.74), "cypress": Color(0.18, 0.30, 0.19), "shrub": Color(0.28, 0.37, 0.16)}

## A place for one plant of `kind`, `clear` metres beyond the wall, or null.
func _plant_spot(area: AABB, clear: float, big: bool) -> Variant:
	var x := area.position.x + _rng.randf() * area.size.x
	var z := area.position.z + _rng.randf() * area.size.z
	if _rng.randf() < 0.65:
		var i := _rng.randi() % t.count
		var off := (1.0 if _rng.randf() < 0.5 else -1.0) * (t.half_width + t._runoff_width() * 0.5 + clear + pow(_rng.randf(), 2.0) * 140.0)
		x = t.pos[i].x + t.right[i].x * off + _rng.randf_range(-6.0, 6.0)
		z = t.pos[i].z + t.right[i].z * off + _rng.randf_range(-6.0, 6.0)
	var need := t.half_width + t._runoff_width() + clear
	if t.clearance(Vector3(x, 0, z), need) < need or t.near_pit(Vector3(x, 0, z), 12.0 if big else 9.0):
		return null
	if t.data["biome"] == "coast" and z < t.bounds.position.z - 40.0:
		return null
	if trackside.blocked(x, z) or (landscape != null and landscape.wet(x, z)):
		return null
	return Vector3(x, ground_height(x, z) - 0.1, z)

func _plant_basis() -> Basis:
	var size := _rng.randf_range(0.65, 1.35)
	return Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * _rng.randf_range(0.85, 1.2), size))

## Every modelled tree and bush of this track, in woods with open ground between them, in
## random order: {kind: TreeLibrary index, at, tint, road}.
func plan_trees() -> Array:
	var woods := FastNoiseLite.new()
	woods.seed = _rng.seed + 5
	woods.frequency = 0.011
	var stands := FastNoiseLite.new()      # which variety is commonest where
	stands.seed = _rng.seed + 9
	stands.frequency = 0.02
	var area := t.bounds.grow(230.0)
	var out: Array = []
	for entry in MIXES[String(t.data["biome"])]:
		var kind: String = entry[0]
		if not MODELS.has(kind):
			continue
		var family: Array = MODELS[kind]
		var big := kind != "shrub"
		var base: Color = TINTS[kind]
		if kind == "shrub" and t.data["biome"] in ["desert", "canyon", "moor"]:
			base = Color(0.48, 0.42, 0.22)
		var want := int(MAX_TREES * entry[1])
		var made := 0
		var tries := 0
		while made < want and tries < want * 7:
			tries += 1
			var at: Variant = _plant_spot(area, entry[2], big)
			if at == null:
				continue
			# Bushes spread a little past the edge of each wood; a few trees stand alone.
			if woods.get_noise_2d(at.x, at.z) < (-0.02 if big else -0.2) and _rng.randf() > 0.04:
				continue
			var pick: int = family[posmod(int((stands.get_noise_2d(at.x, at.z) + 1.0) * 7.0), family.size())]
			if _rng.randf() < 0.3:
				pick = family[_rng.randi() % family.size()]
			var shade := _rng.randf_range(0.75, 1.2)
			var tint := Color(base.r * shade * _rng.randf_range(0.88, 1.14), base.g * shade, base.b * shade)
			out.append({"kind": pick, "at": Transform3D(_plant_basis(), at), "tint": tint.srgb_to_linear(), "road": _by_the_road(at)})
			made += 1
	for i in range(out.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var swap: Variant = out[i]
		out[i] = out[j]
		out[j] = swap
	return out

func _build_vegetation() -> void:
	forest.build(plan_trees())
	# Palms, rocks and spires are still simple shapes.
	var area := t.bounds.grow(230.0)
	for entry in MIXES[String(t.data["biome"])]:
		if MODELS.has(entry[0]):
			continue
		var want := int(MAX_TREES * entry[1])
		var transforms: Array = []
		var colors: Array = []
		var tries := 0
		while transforms.size() < want and tries < want * 3:
			tries += 1
			var at: Variant = _plant_spot(area, entry[2], false)
			if at == null:
				continue
			transforms.append(Transform3D(_plant_basis(), at))
			var shade := _rng.randf_range(0.75, 1.15)
			colors.append(Color(shade, shade, shade))
		var mesh := _plant_mesh(entry[0])
		(mesh.surface_get_material(0) as StandardMaterial3D).vertex_color_use_as_albedo = true
		_scatter(mesh, transforms, colors, 750.0, true, true)

func _build_grandstands() -> void:
	var st := MeshUtil.begin()
	var concrete := Color(0.45, 0.46, 0.50)
	for row in 6:
		MeshUtil.box(st, Vector3(row * 1.1, 0.4 + row * 0.6, 0), Vector3(1.1, 0.8 + 0.0, 18.0), Basis.IDENTITY, concrete)
		MeshUtil.box(st, Vector3(row * 1.1, row * 0.3, 0), Vector3(1.1, row * 0.6 + 0.1, 18.0), Basis.IDENTITY, concrete * 0.7)
	MeshUtil.box(st, Vector3(3.0, 7.0, 0), Vector3(7.5, 0.25, 18.4), Basis.IDENTITY, Color(0.12, 0.14, 0.22))
	for z in [-8.8, 0.0, 8.8]:
		MeshUtil.box(st, Vector3(6.4, 3.5, z), Vector3(0.25, 7.0, 0.25), Basis.IDENTITY, concrete)
	var stand := MeshUtil.commit(st, _vertex_material(0.8), false)
	var stands: Array = []
	# [arc length, side] of each block of three.
	var spots: Array = []
	for frac in [0.0, 0.94, 0.04, 0.27, 0.49, 0.71]:
		spots.append([frac * t.length, 1.0])
	for corner in t.corners:
		if bool(corner["heavy"]):
			spots.append([float(corner["start_s"]) - 30.0, -float(corner["dir"])])
	for spot in spots:
		var side: float = spot[1]
		for offset in [-20.0, 0.0, 20.0]:
			var s: float = fposmod(spot[0] + offset, t.length)
			var i := t.index_at(s)
			var wall: float = t.wall_right[i] if side > 0.0 else t.wall_left[i]
			var at := t.point_at(s, side * (wall + 4.0))
			var out := t.right[i] * side
			if t.clearance(at + out * 4.0, t.half_width + 9.0) < t.half_width + 7.0 or t.near_pit(at, 12.0) or trackside.blocked(at.x, at.z):
				continue
			# Local +X climbs away from the track.
			var basis := Basis(Vector3.UP, t.yaw_at(s) + (0.0 if side > 0.0 else PI))
			var tr := Transform3D(basis, Vector3(at.x, t.pos[i].y - 0.3, at.z))
			stands.append(tr)
			var places: Array = []
			var shirts: Array = []
			for row in 6:
				for n in 24:
					if _rng.randf() < 0.82:
						places.append(tr * Transform3D(Basis.IDENTITY, Vector3(row * 1.1, 0.8 + row * 0.6, -8.6 + n * 0.74)))
						shirts.append(Color.from_hsv(_rng.randf(), _rng.randf_range(0.25, 0.85), _rng.randf_range(0.3, 0.95)))
			crowd.add_stand(places, shirts)
			trackside.reserve(at + basis * Vector3(3.0, 0, 0), 13.0)
	if not stands.is_empty():
		_scatter(stand, stands, [], 0.0, true, false)

## Catch fence along both barriers: posts and cables that follow the wall sample by sample,
## so it runs unbroken round any corner and never strays over it.
const FENCE_OFFSET := 0.14       # beyond the barrier's face
const FENCE_POST_EVERY := 6.0
const FENCE_CHUNK := 40          # samples to a piece

## The foot of the fence at sample i: on the chord the wall itself is drawn along.
func fence_foot(i: int, side: float) -> Vector3:
	var walls := t.wall_left if side < 0.0 else t.wall_right
	var across := clampf(walls[i], 0.0, t.half_width + 2.0) * side
	return t.pos[i] + t.right[i] * side * (walls[i] + FENCE_OFFSET) + Vector3.UP * (across * tan(t.bank[i]))

func _build_fences() -> void:
	var steel := Color(0.35, 0.36, 0.38)
	var material := _vertex_material(0.6)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var from := 0
	while from < t.count:
		var to := mini(from + FENCE_CHUNK, t.count)
		var st := MeshUtil.begin()
		for i in range(from, to):
			var j := (i + 1) % t.count
			var s := i * t.step
			if t.in_tunnel(s) or t.in_tunnel(s + t.step):
				continue
			for side in [-1.0, 1.0]:
				var a := fence_foot(i, side)
				var b := fence_foot(j, side)
				var inward: Vector3 = -t.right[i] * side
				for h: float in [1.4, 1.9, 2.4, 2.75]:
					var low := Vector3.UP * (h - 0.0125)
					var high := Vector3.UP * (h + 0.0125)
					MeshUtil.flat_quad(st, [a + low, b + low, b + high, a + high], inward, steel)
				# A post wherever this stretch passes a multiple of the spacing.
				var next := ceilf(s / FENCE_POST_EVERY) * FENCE_POST_EVERY
				while next < s + t.step:
					var at := a.lerp(b, (next - s) / t.step)
					fence_points.append(at)
					MeshUtil.box(st, at + Vector3.UP * 1.9, Vector3(0.09, 1.8, 0.09), Basis(Vector3.UP, t.yaw_at(next)), steel)
					next += FENCE_POST_EVERY
		var mesh := MeshUtil.commit(st, material, false)
		if mesh.get_surface_count() > 0:
			var mi := MeshInstance3D.new()
			mi.name = "Fence%d" % from
			mi.layers = RearMirror.UNSEEN
			mi.mesh = mesh
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			# Measured from the piece's middle, so half its length is added.
			_ranged.append([mi, 260.0 + FENCE_CHUNK * t.step * 0.5])
		from = to

func _build_fences_and_poles() -> void:
	_build_fences()
	var steel := Color(0.35, 0.36, 0.38)
	var night_track: bool = t.floodlit or t.data["biome"] == "city"
	var pole := MeshUtil.begin()
	MeshUtil.box(pole, Vector3(0, 6.0, 0), Vector3(0.22, 12.0, 0.22), Basis.IDENTITY, steel)
	MeshUtil.box(pole, Vector3(-0.8, 12.0, 0), Vector3(1.8, 0.2, 0.3), Basis.IDENTITY, steel)
	var pole_mesh := MeshUtil.commit(pole, _vertex_material(0.5), false)
	var lamp := BoxMesh.new()
	lamp.size = Vector3(0.9, 0.14, 0.55)
	lamp.material = RoadBuilder.flat_material(Color(1.0, 0.96, 0.85), 0.3, 0.0, 6.0 if night_track else 0.3)
	var poles: Array = []
	var lamps: Array = []
	var spacing := 42.0 if night_track else 55.0
	var k := 0
	var s := 10.0
	while s < t.length:
		var i := t.index_at(s)
		var side := 1.0 if k % 2 == 0 else -1.0
		var w := t.wall_left[i] if side < 0.0 else t.wall_right[i]
		var at := t.point_at(s, side * (w + 1.0))
		at.y = t.pos[i].y
		var yaw := t.yaw_at(s) + (0.0 if side > 0.0 else PI)
		var tr := Transform3D(Basis(Vector3.UP, yaw), at)
		if not t.in_tunnel(s) and not t.near_pit(at, 1.5) and t.clearance(at, t.half_width + 2.0) > t.half_width + 0.5 \
				and not t.over_another_stretch(at, i, 0.3, 12.0) and not t.over_another_stretch(tr * Vector3(-1.5, 0, 0), i, 0.6, 12.0):
			poles.append(tr)
			lamps.append(tr * Transform3D(Basis.IDENTITY, Vector3(-1.5, 11.85, 0)))
			if night_track:
				var light := OmniLight3D.new()
				light.position = tr * Vector3(-4.0, 10.0, 0)
				light.omni_range = 38.0
				light.light_energy = 6.0
				light.omni_attenuation = 0.8
				light.light_color = Color(0.45, 0.75, 1.0) if t.data["biome"] == "city" and k % 2 == 0 else Color(1.0, 0.93, 0.82)
				light.distance_fade_enabled = true
				light.distance_fade_begin = 220.0
				light.distance_fade_length = 60.0
				add_child(light)
				_lamps.append(light)
		k += 1
		s += spacing
	_scatter(pole_mesh, poles, [], 500.0, false, false)
	_scatter(lamp, lamps, [], 900.0, false, false)

func _build_landmarks() -> void:
	match String(t.data["biome"]):
		"city":
			_buildings(620, Vector2(10, 22), Vector2(14, 70), [Color(0.05, 0.06, 0.09), Color(0.08, 0.07, 0.11)], 3.5)
			var water := ShaderMaterial.new()
			water.shader = WATER
			water.set_shader_parameter("ripple_normal", TextureFactory.normal_map("ripple"))
			var plane := PlaneMesh.new()
			plane.size = Vector2(3000, 3000)
			plane.material = water
			var mi := MeshInstance3D.new()
			mi.mesh = plane
			mi.position = Vector3(t.bounds.get_center().x, -2.4, t.bounds.get_center().z)
			add_child(mi)
	_build_tunnel()
	_build_bridge_supports()

## Instanced buildings; `neon` > 0 adds glowing window bands.
func _buildings(count_wanted: int, footprint: Vector2, heights: Vector2, palette: Array, neon: float) -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var mat := _vertex_material(0.35 if neon > 0.0 else 0.85)
	if neon > 0.0:
		# A city's own glow: without it a tower at night is only its window bands.
		mat.emission_enabled = true
		mat.emission = Color(0.045, 0.06, 0.12)
	box.material = mat
	var band := BoxMesh.new()
	band.size = Vector3.ONE
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(neon, neon, neon) if neon > 0.0 else Color.WHITE
	band.material = bm
	var area := t.bounds.grow(200.0)
	var walls: Array = []
	var colors: Array = []
	var bands: Array = []
	var band_colors: Array = []
	var tries := 0
	while walls.size() < count_wanted and tries < count_wanted * 5:
		tries += 1
		var x := area.position.x + _rng.randf() * area.size.x
		var z := area.position.z + _rng.randf() * area.size.z
		var w := _rng.randf_range(footprint.x, footprint.y)
		var h := _rng.randf_range(heights.x, heights.y)
		var need := t.half_width + 6.0 + w
		if t.clearance(Vector3(x, 0, z), need) < need or t.near_pit(Vector3(x, 0, z), 9.0 + w) \
				or (landscape != null and (landscape.wet(x, z) or trackside.blocked(x, z))):
			continue
		var gy := ground_height(x, z)
		walls.append(Transform3D(Basis().scaled(Vector3(w, h, w)), Vector3(x, gy + h * 0.5, z)))
		colors.append(palette[_rng.randi() % palette.size()])
		var floors := int(h / 6.0)
		for f in floors:
			if neon > 0.0 and _rng.randf() > 0.55:
				continue
			bands.append(Transform3D(Basis().scaled(Vector3(w + 0.15, 0.5 if neon > 0.0 else 1.0, w + 0.15)), Vector3(x, gy + 3.0 + f * 6.0, z)))
			var lit := Color.from_hsv([0.52, 0.87, 0.11, 0.6][_rng.randi() % 4], 0.8, _rng.randf_range(0.5, 1.0))
			band_colors.append(lit if neon > 0.0 else Color(0.16, 0.22, 0.30))
	_scatter(box, walls, colors, 0.0, false, false)
	_scatter(band, bands, band_colors, 650.0, false, false)

## Tiled walls, a dark roof and two rows of lamps.  The light is painted on, so the
## inside reads the same whatever the sun is doing; on a coast the sea side has arches.
func _build_tunnel() -> void:
	if t.tunnel_range.is_empty():
		return
	var st := MeshUtil.begin()
	var lamp_mat := RoadBuilder.flat_material(Color(1.0, 0.86, 0.55), 0.5, 0.0, 5.0)
	var open_side := Riviera.seaward(t) if t.data["biome"] == "coast" else 0.0
	var from: float = t.tunnel_range[0]
	var to: float = t.tunnel_range[1]
	var lower := Color(0.16, 0.19, 0.26)
	var stripe := Color(0.62, 0.10, 0.08)
	var tile := Color(0.56, 0.49, 0.38)
	var roof := Color(0.13, 0.12, 0.11)
	var s := from
	var n := 0
	while s < to:
		var end := minf(s + 4.0, to)
		var i := t.index_at(s)
		var j := t.index_at(end)
		var wi := maxf(t.wall_left[i], t.wall_right[i]) + 0.6
		var wj := maxf(t.wall_left[j], t.wall_right[j]) + 0.6
		# Brightest under each pair of lamps.
		var glow := 1.0 if n % 3 == 0 else 0.72
		var arches := open_side != 0.0 and s > lerpf(from, to, 0.45) and s < to - 16.0 and n % 3 != 0
		for side: float in [-1.0, 1.0]:
			var bands := [[0.0, 1.1, lower], [1.1, 1.35, stripe], [1.35, 3.9, tile], [3.9, 4.6, tile * 0.7]]
			for band: Array in bands:
				if arches and side == open_side and band[0] == 1.35:
					continue
				var c: Color = band[2] * (glow if n % 2 == 0 else glow * 0.93)
				c.a = 1.0
				MeshUtil.flat_quad(st, [_tunnel_point(i, side * wi, band[0]), _tunnel_point(i, side * wi, band[1]), _tunnel_point(j, side * wj, band[1]), _tunnel_point(j, side * wj, band[0])], -t.right[i] * side, c)
			var shoulder := tile * 0.55 * glow
			shoulder.a = 1.0
			MeshUtil.flat_quad(st, [_tunnel_point(i, side * wi, 4.6), _tunnel_point(i, side * wi * 0.62, 6.3), _tunnel_point(j, side * wj * 0.62, 6.3), _tunnel_point(j, side * wj, 4.6)], Vector3.DOWN, shoulder)
			var lamp := RoadBuilderBox.add(self, _tunnel_point(i, side * wi * 0.66, 6.02), Vector3(0.45, 0.12, 2.2), lamp_mat)
			lamp.rotation.y = t.yaw_at(s)
		MeshUtil.flat_quad(st, [_tunnel_point(i, -wi * 0.62, 6.3), _tunnel_point(i, wi * 0.62, 6.3), _tunnel_point(j, wj * 0.62, 6.3), _tunnel_point(j, -wj * 0.62, 6.3)], Vector3.DOWN, roof * glow)
		if n % 6 == 0:
			var omni := OmniLight3D.new()
			omni.position = _tunnel_point(i, 0.0, 5.0)
			omni.omni_range = 20.0
			omni.light_energy = 1.4
			omni.light_color = Color(1.0, 0.80, 0.50)
			add_child(omni)
		s += 4.0
		n += 1
	var mat := _vertex_material(1.0)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_is_srgb = true
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.commit(st, mat, false)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(mi)

func _tunnel_point(i: int, across: float, up: float) -> Vector3:
	return t.pos[i] + t.right[i] * across + Vector3.UP * up

func _build_bridge_supports() -> void:
	var concrete := RoadBuilder.flat_material(Color(0.42, 0.43, 0.46), 0.8)
	for i in range(0, t.count, 8):
		var p := t.pos[i]
		# The city's highway stands on pillars; elsewhere only a crossing needs them.
		var city: bool = t.data["biome"] == "city"
		if (city and p.y < 5.0) or (not city and not t.over_the_road(i) and not t.over_the_road(posmod(i - 8, t.count)) and not t.over_the_road((i + 8) % t.count)):
			continue
		# Leave the road passing underneath clear.
		var blocked := false
		for side in [-1.0, 1.0]:
			var foot: Vector3 = p + t.right[i] * side * (t.half_width + 0.5)
			for j in t.samples_near(foot, t.half_width + 3.0):
				if p.y - t.pos[j].y > 3.0 and Vector2(foot.x - t.pos[j].x, foot.z - t.pos[j].z).length() < t.half_width + 2.0:
					blocked = true
		if blocked or t.pit_u(i * t.step) < TrackGenerator.PIT_LENGTH:
			continue
		for side in [-1.0, 1.0]:
			var at: Vector3 = p + t.right[i] * side * (t.half_width + 0.5)
			RoadBuilderBox.add(self, Vector3(at.x, p.y * 0.5 - 1.0, at.z), Vector3(1.0, p.y + 1.4, 1.0), concrete)
		var deck := RoadBuilderBox.add(self, p + Vector3.DOWN * 0.8, Vector3(t.half_width * 2.0 + 3.0, 0.7, t.step * 8.5), concrete)
		deck.rotation.y = t.yaw_at(i * t.step)
