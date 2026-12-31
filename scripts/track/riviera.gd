class_name Riviera
extends Node3D
## Monte Azur's surroundings: a harbour full of yachts inside the lap, a town stacked up the
## hillside behind it, rock above that, and the sights of a street race in order.
## Everything here is our own design; nothing is named after a real business.

const SEA := preload("res://shaders/sea.gdshader")
const GLASS := preload("res://shaders/window_glass.gdshader")
const DETAIL_LOD := 62.0      # inside this a roadside block shows its windows and balconies
const SEA_LEVEL := 1.0
const BED := -4.0
const CHUNK := 220.0
const NEAR_LOD := 240.0
## The water, in the circuit's own metres: the coast from the north-east round the harbour
## and out again to the south.  Everything inside is sea.
const COAST: Array[Vector2] = [Vector2(470, -1500), Vector2(465, -420), Vector2(455, -300), Vector2(425, -190), Vector2(360, -90),
	Vector2(265, -25), Vector2(165, 12), Vector2(60, 18), Vector2(-45, 38), Vector2(-143, 50), Vector2(-215, 66), Vector2(-226, 110),
	Vector2(-222, 150), Vector2(-205, 215), Vector2(-168, 255), Vector2(-168, 345), Vector2(-200, 405), Vector2(-160, 470),
	Vector2(-115, 520), Vector2(-95, 600), Vector2(-105, 1800)]
const EAST := 1900.0
const WALLS := [Color(0.94, 0.86, 0.70), Color(0.96, 0.94, 0.88), Color(0.92, 0.66, 0.50), Color(0.95, 0.80, 0.55),
	Color(0.84, 0.50, 0.36), Color(0.94, 0.74, 0.66), Color(0.74, 0.83, 0.84), Color(0.97, 0.88, 0.62), Color(0.90, 0.86, 0.78)]
const ROOFS := [Color(0.72, 0.33, 0.20), Color(0.60, 0.28, 0.20), Color(0.55, 0.55, 0.56), Color(0.80, 0.50, 0.30)]

var t: TrackGenerator
var buildings: Array = []        # {pos, radius}
var landmarks: Dictionary = {}   # name -> position
var yachts := 0
var piers := 0
var palms := 0
var watchers := 0
var sea_side := 0.0              # +1 or -1: which side of the tunnel looks at the water
var glass: ShaderMaterial        # every window in town
var street_places: Array = []    # where the roadside blocks with real fronts stand
var street_meshes: Array = []    # their models
var _panes: SurfaceTool          # glazing being gathered for the model under construction
var _pane := 0                   # and the number of its next window
var _rng := RandomNumberGenerator.new()
var _ground: Callable
var _crowd: Crowd
var _noise := FastNoiseLite.new()
var _taken: Array = []           # [x, z, radius] already built on
var _grid: Dictionary = {}       # coarse cells -> entries of _taken, for quick lookups
var _paint: StandardMaterial3D
var _ranged: Array = []

# ------------------------------------------------------------------ the lie of the land

static func _water_polygon() -> PackedVector2Array:
	var out := PackedVector2Array(COAST)
	out.append(Vector2(EAST, 1800))
	out.append(Vector2(EAST, -1500))
	return out

static var _polygon := PackedVector2Array()

static func in_water(x: float, z: float) -> bool:
	if _polygon.is_empty():
		_polygon = _water_polygon()
	return Geometry2D.is_point_in_polygon(Vector2(x, z), _polygon)

## Metres to the water's edge, from either side.
static func shore_distance(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := INF
	for i in COAST.size() - 1:
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, COAST[i], COAST[i + 1]).distance_squared_to(p))
	return sqrt(best)

## Which side of the tunnel the sea is on.
static func seaward(track: TrackGenerator) -> float:
	if track.tunnel_range.is_empty():
		return 0.0
	var score := 0.0
	var s: float = track.tunnel_range[0]
	while s < track.tunnel_range[1]:
		var right := track.point_at(s, 80.0)
		var left := track.point_at(s, -80.0)
		score += (1.0 if in_water(right.x, right.z) else 0.0) - (1.0 if in_water(left.x, left.z) else 0.0)
		s += 10.0
	return 1.0 if score >= 0.0 else -1.0

## Ground level away from the road: the sea bed, or the hill climbing inland.
func height(x: float, z: float, road_level: float, road_distance: float) -> float:
	if in_water(x, z):
		return BED
	var inland := shore_distance(x, z)
	var hill := clampf((inland - 45.0) * 0.17, 0.0, 62.0)
	# Bare rock stands up behind the town.
	var west := smoothstep(330.0, 640.0, inland)
	hill += west * (130.0 + _noise.get_noise_2d(x, z) * 110.0 + _noise.get_noise_2d(x * 3.1, z * 3.1) * 35.0)
	var near := maxf(road_level - 0.6, 2.4)
	return lerpf(near, maxf(near, hill), smoothstep(t.half_width + 24.0, t.half_width + 85.0, road_distance))

func colour(x: float, z: float, h: float, steep: float) -> Color:
	var paving := Color(0.25, 0.23, 0.20)
	if h > 95.0 or steep > 0.55:
		var rock := Color(0.40, 0.33, 0.26).lerp(Color(0.50, 0.44, 0.36), _noise.get_noise_2d(x * 5.0, z * 5.0) * 0.5 + 0.5)
		return rock.lerp(Color(0.14, 0.20, 0.09), smoothstep(0.05, 0.45, _noise.get_noise_2d(x * 2.0 + 300.0, z * 2.0)) * (1.0 - steep))
	# Terraced gardens between the blocks.
	if h > 8.0 and _noise.get_noise_2d(x * 6.0, z * 6.0 + 90.0) > 0.18:
		return Color(0.15, 0.22, 0.09)
	return paving

## Sight model: the eye opens up in the dark, and on the way out takes a moment to close.
static func adapt(eye: float, inside: bool, delta: float) -> float:
	return move_toward(eye, 1.55 if inside else 1.0, delta * (0.9 if inside else 0.28))

# ------------------------------------------------------------------ building it all

func build(track: TrackGenerator, ground: Callable, crowd: Crowd) -> void:
	t = track
	_ground = ground
	_crowd = crowd
	_rng.seed = hash("riviera")
	_noise.seed = 7
	_noise.frequency = 0.004
	_paint = StandardMaterial3D.new()
	_paint.vertex_color_use_as_albedo = true
	_paint.roughness = 0.75
	_paint.vertex_color_is_srgb = true        # colours here are written as they should look
	glass = ShaderMaterial.new()
	glass.shader = GLASS
	glass.set_shader_parameter("night", 1.0 if track.floodlit else 0.0)
	_sea()
	sea_side = seaward(t)
	_quays()
	_casino()
	_hairpin_hotel()
	_tunnel_hotel()
	_pool()
	_rascasse()
	_harbour()
	_beach()
	_town()
	_planting()

func apply(reach: float) -> void:
	for entry: Array in _ranged:
		var mmi: GeometryInstance3D = entry[0]
		if entry[1] > 0.0:
			mmi.visibility_range_end = entry[1] * reach
		if entry[2] > 0.0:
			mmi.visibility_range_begin = entry[2] * reach

# -- helpers -----------------------------------------------------------

func _take(at: Vector3, radius: float) -> void:
	var entry := [at.x, at.z, radius]
	_taken.append(entry)
	var key := Vector2i(floori(at.x / 40.0), floori(at.z / 40.0))
	if not _grid.has(key):
		_grid[key] = []
	_grid[key].append(entry)

func _free(x: float, z: float, radius: float) -> bool:
	var cell := Vector2i(floori(x / 40.0), floori(z / 40.0))
	for dx in [-2, -1, 0, 1, 2]:
		for dz in [-2, -1, 0, 1, 2]:
			for entry: Array in _grid.get(cell + Vector2i(dx, dz), []):
				var apart: float = entry[2] + radius
				if (x - entry[0]) * (x - entry[0]) + (z - entry[1]) * (z - entry[1]) < apart * apart:
					return false
	return true

## Is anything standing within `reach` of this point?
func something_within(at: Vector3, reach: float) -> bool:
	return not _free(at.x, at.z, reach)

## Clear of the road, the pits and the sea for something this wide.
func _clear(x: float, z: float, radius: float) -> bool:
	var at := Vector3(x, 0, z)
	if in_water(x, z) or shore_distance(x, z) < radius + 3.0:
		return false
	var need := t.half_width + radius + 3.0
	return t.clearance(at, need + 1.0) >= need and not t.near_pit(at, radius + 4.0)

func _mesh(st: SurfaceTool, material: Material = null) -> ArrayMesh:
	return MeshUtil.commit(st, material if material != null else _paint, false)

func _add(mesh: Mesh, tr: Transform3D, shadows: bool = true, range_end: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = tr
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if range_end > 0.0:
		_ranged.append([mi, range_end, 0.0])
	add_child(mi)
	return mi

## Many of one thing, cut into blocks of ground so the far ones are not drawn.
func _scatter(mesh: Mesh, places: Array, colours: Array, range_end: float, range_begin: float, shadows: bool) -> void:
	var blocks := {}
	for i in places.size():
		var o: Vector3 = (places[i] as Transform3D).origin
		var key := Vector2i(floori(o.x / CHUNK), floori(o.z / CHUNK))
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
		var centre := Vector3((key.x + 0.5) * CHUNK, 0.0, (key.y + 0.5) * CHUNK)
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
		if range_end > 0.0 or range_begin > 0.0:
			mmi.visibility_range_end = range_end
			mmi.visibility_range_begin = range_begin
			_ranged.append([mmi, range_end, range_begin])
		add_child(mmi)

## Shadows without the thing itself: a stand-in for a model too fine to draw twice.
func _shadow_only(mesh: Mesh, places: Array, range_end: float) -> void:
	_scatter(mesh, places, [], range_end, 0.0, true)
	var seen := get_child_count() - 1
	while seen >= 0:
		var node := get_child(seen) as MultiMeshInstance3D
		if node == null or node.multimesh.mesh != mesh:
			break
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		seen -= 1

func _people(places: Array) -> void:
	if _crowd == null or places.is_empty():
		return
	var shirts: Array = []
	for i in places.size():
		shirts.append(Color.from_hsv(_rng.randf(), _rng.randf_range(0.2, 0.85), _rng.randf_range(0.35, 0.95)))
	_crowd.add_stand(places, shirts)
	watchers += places.size()

static func _box(st: SurfaceTool, at: Vector3, size: Vector3, color: Color, basis: Basis = Basis.IDENTITY) -> void:
	MeshUtil.box(st, at, size, basis, color)

## A tapered many-sided drum: towers, domes, masts, fountains.
static func _drum(st: SurfaceTool, at: Vector3, bottom: float, top: float, r0: float, r1: float, color: Color, sides: int = 10) -> void:
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var slope := (r0 - r1) / maxf(top - bottom, 0.01)
		var n0 := (d0 + Vector3.UP * slope).normalized()
		var n1 := (d1 + Vector3.UP * slope).normalized()
		MeshUtil.quad(st, [at + d0 * r0 + Vector3.UP * bottom, at + d1 * r0 + Vector3.UP * bottom, at + d1 * r1 + Vector3.UP * top, at + d0 * r1 + Vector3.UP * top],
			[n0, n1, n1, n0], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN], color)

static func _dome(st: SurfaceTool, at: Vector3, radius: float, height_: float, color: Color) -> void:
	for k in 5:
		var a0 := PI * 0.5 * k / 5.0
		var a1 := PI * 0.5 * (k + 1) / 5.0
		_drum(st, at, sin(a0) * height_, sin(a1) * height_, cos(a0) * radius, cos(a1) * radius, color, 14)

# -- sea and quays -----------------------------------------------------

## Turquoise in the shallows, deep blue further out.
func _sea() -> void:
	var material := ShaderMaterial.new()
	material.shader = SEA
	material.set_shader_parameter("ripple_normal", TextureFactory.normal_map("ripple"))
	var cell := 10.0
	var st := MeshUtil.begin()
	var x := -240.0
	while x < 760.0:
		var z := -700.0
		while z < 900.0:
			if in_water(x + cell * 0.5, z + cell * 0.5) or shore_distance(x + cell * 0.5, z + cell * 0.5) < cell:
				var corners: Array = []
				var shade: Array = []
				for c: Vector2 in [Vector2(x, z), Vector2(x + cell, z), Vector2(x + cell, z + cell), Vector2(x, z + cell)]:
					corners.append(Vector3(c.x, SEA_LEVEL, c.y))
					shade.append(Color(clampf(shore_distance(c.x, c.y) / 70.0, 0.0, 1.0), 0, 0))
				for k: int in [0, 1, 2, 0, 2, 3]:
					st.set_color(shade[k])
					st.set_normal(Vector3.UP)
					st.add_vertex(corners[k])
			z += cell
		x += cell
	_add(st.commit(), Transform3D.IDENTITY, false).material_override = material
	# And on to the horizon.
	var far := PlaneMesh.new()
	far.size = Vector2(5000.0, 5000.0)
	var deep: ShaderMaterial = material.duplicate()
	deep.set_shader_parameter("open_sea", 1.0)
	_add(far, Transform3D(Basis.IDENTITY, Vector3(1500.0, SEA_LEVEL - 0.35, 0.0)), false).material_override = deep

## A stone wall with a pale coping wherever town meets water.
func _quays() -> void:
	var st := MeshUtil.begin()
	for i in COAST.size() - 1:
		var a := COAST[i]
		var b := COAST[i + 1]
		if minf(a.y, b.y) < -430.0 and maxf(a.y, b.y) <= -300.0:
			continue        # the beach, not a wall
		var along := b - a
		var yaw := atan2(along.x, along.y)
		var mid := (a + b) * 0.5
		var long := minf(along.length(), 1200.0)
		var basis := Basis(Vector3.UP, yaw)
		_box(st, Vector3(mid.x, -0.7, mid.y), Vector3(1.4, 6.4, long + 1.0), Color(0.47, 0.42, 0.34), basis)
		_box(st, Vector3(mid.x, 2.6, mid.y), Vector3(2.2, 0.3, long + 1.0), Color(0.78, 0.74, 0.66), basis)
		# Bollards along the edge.
		if long < 400.0:
			for k in int(long / 7.0):
				var p := a + along.normalized() * (k * 7.0 + 3.0)
				_drum(st, Vector3(p.x, 0, p.y), 2.7, 3.25, 0.16, 0.20, Color(0.10, 0.10, 0.12), 6)
	_add(_mesh(st), Transform3D.IDENTITY)

# -- the harbour -------------------------------------------------------

## A motor yacht, bow towards -Z, waterline at the origin.
func _yacht(length: float, beam: float, decks: int) -> ArrayMesh:
	var st := MeshUtil.begin()
	var white := Color(0.94, 0.95, 0.96)
	var glass := Color(0.05, 0.08, 0.12)
	var teak := Color(0.52, 0.35, 0.18)
	var navy := Color(0.04, 0.07, 0.16)
	var half := length * 0.5
	# Hull: stations from bow to stern.
	var stations := [[-half, 0.02], [-half * 0.72, 0.55], [-half * 0.30, 0.92], [half * 0.25, 1.0], [half, 0.86]]
	var deck_y := 0.9 + length * 0.035
	for k in stations.size() - 1:
		var z0: float = stations[k][0]
		var z1: float = stations[k + 1][0]
		var w0: float = stations[k][1] * beam * 0.5
		var w1: float = stations[k + 1][1] * beam * 0.5
		for side: float in [-1.0, 1.0]:
			var out := Vector3(side, -0.2, 0)
			MeshUtil.flat_quad(st, [Vector3(side * w0, deck_y, z0), Vector3(side * w1, deck_y, z1), Vector3(side * w1 * 0.7, -0.3, z1), Vector3(side * w0 * 0.7, -0.3, z0)], out, white)
			MeshUtil.flat_quad(st, [Vector3(side * w0 * 1.01, 0.42, z0), Vector3(side * w1 * 1.01, 0.42, z1), Vector3(side * w1 * 0.75, -0.1, z1), Vector3(side * w0 * 0.75, -0.1, z0)], out, navy)
		MeshUtil.flat_quad(st, [Vector3(-w0, deck_y, z0), Vector3(w0, deck_y, z0), Vector3(w1, deck_y, z1), Vector3(-w1, deck_y, z1)], Vector3.UP, teak)
	var sw := beam * 0.43
	MeshUtil.flat_quad(st, [Vector3(-sw, deck_y, half), Vector3(sw, deck_y, half), Vector3(sw * 0.7, -0.3, half), Vector3(-sw * 0.7, -0.3, half)], Vector3.BACK, white)
	# Superstructure, each tier shorter than the one below, with a band of windows.
	var y := deck_y
	var from := -length * 0.18
	var to := length * 0.30
	for k in decks:
		var width := beam * (0.72 - k * 0.1)
		_box(st, Vector3(0, y + 0.30, (from + to) * 0.5), Vector3(width, 0.6, to - from), white)
		_box(st, Vector3(0, y + 0.90, (from + to) * 0.5 + 0.15), Vector3(width * 0.94, 0.6, (to - from) * 0.92), glass)
		_box(st, Vector3(0, y + 1.28, (from + to) * 0.5 + 0.5), Vector3(width * 1.04, 0.16, (to - from) * 1.04), white)
		y += 1.36
		from += length * 0.07
		to -= length * 0.03
	_drum(st, Vector3(0, 0, (from + to) * 0.5), y, y + length * 0.14, 0.12, 0.04, white, 6)
	_box(st, Vector3(0, y + 0.5, (from + to) * 0.5), Vector3(beam * 0.4, 0.14, 0.5), white)
	# Guard rail round the bow.
	for side: float in [-1.0, 1.0]:
		_box(st, Vector3(side * beam * 0.2, deck_y + 0.75, -half * 0.55), Vector3(0.05, 0.05, half * 0.75), Color(0.6, 0.62, 0.66), Basis(Vector3.UP, side * -0.3))
	return _mesh(st)

func _harbour() -> void:
	var sizes := [[15.0, 4.6, 1], [23.0, 6.2, 2], [36.0, 8.4, 3]]
	var fleets: Array = [[], [], []]
	var tints: Array = [[], [], []]
	var crew: Array = []
	var moor := func(kind: int, at: Vector3, yaw: float) -> void:
		var tr := Transform3D(Basis(Vector3.UP, yaw), at)
		fleets[kind].append(tr)
		tints[kind].append([Color.WHITE, Color.WHITE, Color.WHITE, Color(0.86, 0.90, 1.0), Color(1.0, 0.95, 0.86)][_rng.randi() % 5])
		yachts += 1
		var length: float = sizes[kind][0]
		if _rng.randf() < 0.6:
			for n in _rng.randi_range(2, 7):
				var deck := 0.9 + length * 0.035
				crew.append(tr * Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(_rng.randf_range(-1.2, 1.2), deck, length * 0.5 - 1.2 - _rng.randf() * length * 0.16)))
	# Jetties running out from the west quay, boats on both sides.
	var st := MeshUtil.begin()
	for z: float in [105.0, 165.0, 225.0, 390.0, 450.0, 510.0]:
		var start := -215.0
		while not in_water(start, z) and start < 200.0:
			start += 2.0
		var end := 110.0 if z < 300.0 else 130.0
		_box(st, Vector3((start + end) * 0.5, 1.55, z), Vector3(end - start, 0.35, 3.2), Color(0.55, 0.45, 0.33))
		for k in int((end - start) / 14.0):
			_drum(st, Vector3(start + 7.0 + k * 14.0, 0, z), -2.0, 1.5, 0.3, 0.3, Color(0.2, 0.16, 0.12), 6)
		piers += 1
		for side: float in [-1.0, 1.0]:
			var x := start + 9.0
			while x < end - 4.0:
				var kind := 0 if _rng.randf() < 0.62 else 1
				var length: float = sizes[kind][0]
				moor.call(kind, Vector3(x, SEA_LEVEL, z + side * (length * 0.5 + 2.2)), 0.0 if side > 0.0 else PI)
				x += float(sizes[kind][1]) + _rng.randf_range(1.4, 3.0)
	_add(_mesh(st), Transform3D.IDENTITY)
	# Stern-to along the quay of the chicane, where everyone can see them.
	for i in range(1, 9):
		var a := COAST[i + 1]
		var b := COAST[i]
		if a.x < -230.0 or b.x > 190.0 or maxf(a.y, b.y) > 80.0:
			continue
		var along := (b - a).normalized()
		var sea := Vector2(-along.y, along.x)
		if not in_water((a.x + b.x) * 0.5 + sea.x * 6.0, (a.y + b.y) * 0.5 + sea.y * 6.0):
			sea = -sea
		var d := 6.0
		while d < a.distance_to(b) - 5.0:
			var kind := 1 if _rng.randf() < 0.7 else 0
			var at := a + along * d + sea * (float(sizes[kind][0]) * 0.5 + 2.0)
			if _free(at.x, at.y, 4.0) and at.y < 92.0:
				moor.call(kind, Vector3(at.x, SEA_LEVEL, at.y), atan2(-sea.x, -sea.y) + PI)
			d += float(sizes[kind][1]) + 2.2
	# The big ones anchored out in the roads.
	var placed := 0
	var tries := 0
	while placed < 14 and tries < 400:
		tries += 1
		var x := _rng.randf_range(190.0, 620.0)
		var z := _rng.randf_range(20.0, 560.0)
		if in_water(x, z) and shore_distance(x, z) > 45.0 and _free(x, z, 30.0):
			moor.call(2, Vector3(x, SEA_LEVEL, z), _rng.randf_range(-0.5, 0.5))
			_take(Vector3(x, 0, z), 30.0)
			placed += 1
	for kind in 3:
		var size: Array = sizes[kind]
		_scatter(_yacht(size[0], size[1], size[2]), fleets[kind], tints[kind], 0.0, 0.0, false)
	# Spectators in one lot per stretch of harbour.
	var lots := {}
	for tr: Transform3D in crew:
		var key := Vector2i(floori(tr.origin.x / 120.0), floori(tr.origin.z / 120.0))
		if not lots.has(key):
			lots[key] = []
		lots[key].append(tr)
	for key: Vector2i in lots:
		_people(lots[key])
	# The breakwater and its light.
	var mole := MeshUtil.begin()
	_box(mole, Vector3(165.0, 0.2, 330.0), Vector3(9.0, 3.4, 420.0), Color(0.60, 0.56, 0.48))
	_drum(mole, Vector3(165.0, 0, 118.0), 1.9, 11.0, 2.4, 1.5, Color(0.95, 0.94, 0.9))
	_drum(mole, Vector3(165.0, 0, 118.0), 11.0, 13.2, 1.9, 1.9, Color(0.75, 0.10, 0.06))
	_dome(mole, Vector3(165.0, 13.2, 118.0), 2.0, 1.6, Color(0.75, 0.10, 0.06))
	_add(_mesh(mole), Transform3D.IDENTITY)

func _beach() -> void:
	var st := MeshUtil.begin()
	var z := -900.0
	while z < -310.0:
		var x := 470.0 - maxf(z + 420.0, 0.0) * 0.13
		_box(st, Vector3(x - 8.0, 1.0, z), Vector3(22.0, 0.5, 10.5), Color(0.86, 0.74, 0.50), Basis(Vector3.FORWARD, -0.07))
		for k in 2:
			var at := Vector3(x - 14.0 + k * 8.0, 1.6, z + _rng.randf_range(-3.0, 3.0))
			if t.clearance(at, t.half_width + 6.0) >= t.half_width + 5.0:
				_drum(st, at, 0.0, 1.9, 0.05, 0.05, Color(0.9, 0.9, 0.9), 5)
				_drum(st, at, 1.7, 2.3, 1.5, 0.05, [Color(0.85, 0.12, 0.08), Color(0.95, 0.95, 0.92), Color(0.06, 0.25, 0.62)][_rng.randi() % 3], 8)
		z += 10.0
	_add(_mesh(st), Transform3D.IDENTITY)

# -- the sights --------------------------------------------------------

## A free spot beside the road at `s`, on whichever side has room.
func _beside(s: float, radius: float, prefer: float) -> Vector3:
	for off: float in [6.0, 14.0, 24.0, 36.0, 50.0]:
		for side: float in [prefer, -prefer]:
			for slide: float in [0.0, -25.0, 25.0, -50.0, 50.0]:
				var at := t.point_at(s + slide, side * (t.half_width + radius + off))
				if _clear(at.x, at.z, radius) and _free(at.x, at.z, radius):
					at.y = _ground.call(at.x, at.z)
					return at
	return Vector3.INF

## Turns local -Z (a building's front) towards the road at `s`.
func _facing(at: Vector3, s: float) -> Basis:
	var to := t.point_at(s, 0.0) - at
	return Basis(Vector3.UP, atan2(-to.x, -to.z))

func _casino() -> void:
	var s := 860.0
	var at := _beside(s, 24.0, -1.0)
	if at == Vector3.INF:
		return
	var st := MeshUtil.begin()
	var cream := Color(0.96, 0.89, 0.70)
	var stone := Color(0.90, 0.86, 0.76)
	var copper := Color(0.16, 0.52, 0.46)
	var glass := Color(0.08, 0.11, 0.16)
	var gold := Color(0.85, 0.62, 0.18)
	_box(st, Vector3(0, -6.0, 0), Vector3(40.0, 12.0, 22.0), stone)
	_box(st, Vector3(0, 6.0, 0), Vector3(38.0, 12.0, 20.0), cream)
	_box(st, Vector3(0, 12.4, 0), Vector3(40.0, 0.8, 22.0), stone)
	for floor_ in 2:
		for k in 11:
			var x := -16.5 + k * 3.3
			_box(st, Vector3(x, 3.0 + floor_ * 5.0, -10.05), Vector3(1.7, 3.0, 0.2), glass)
			_dome(st, Vector3(x, 4.5 + floor_ * 5.0, -10.0), 0.85, 0.75, glass)
			_box(st, Vector3(x + 1.65, 3.6 + floor_ * 5.0, -10.3), Vector3(0.5, 4.6, 0.5), stone)
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(side * 17.0, 0, -7.0)
		_drum(st, foot, 0.0, 19.0, 4.2, 4.0, cream, 8)
		_drum(st, foot, 19.0, 20.0, 4.6, 4.6, stone, 8)
		_dome(st, foot + Vector3.UP * 20.0, 4.0, 5.0, copper)
		_drum(st, foot, 24.8, 28.0, 0.2, 0.02, gold, 6)
	_drum(st, Vector3(0, 0, 0), 12.8, 16.0, 6.5, 6.5, cream, 14)
	_dome(st, Vector3(0, 16.0, 0), 6.3, 6.0, copper)
	_drum(st, Vector3.ZERO, 21.8, 25.0, 0.3, 0.03, gold, 6)
	# Entrance canopy and steps.
	_box(st, Vector3(0, 4.4, -12.0), Vector3(12.0, 0.4, 4.2), copper)
	for k in 3:
		_box(st, Vector3(0, 0.15 + k * 0.28, -12.6 + k * 0.7), Vector3(13.0 - k, 0.3, 3.0 - k * 0.7), stone)
	# The square's fountain, ringed by palms (planted with the rest).
	_drum(st, Vector3(0, 0, -18.0), -0.4, 0.8, 5.0, 4.8, stone, 18)
	_drum(st, Vector3(0, 0, -18.0), 0.55, 0.65, 4.6, 4.6, Color(0.1, 0.45, 0.6), 18)
	_drum(st, Vector3(0, 0, -18.0), 0.6, 2.6, 0.5, 0.3, stone, 8)
	_drum(st, Vector3(0, 0, -18.0), 2.6, 3.0, 1.6, 1.9, stone, 12)
	var tr := Transform3D(_facing(at, s), at)
	_add(_mesh(st), tr)
	_sign("PALAIS AZUR", tr * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 11.2, -10.4)), 2.2, gold)
	landmarks["casino"] = at
	_take(at, 25.0)

func _sign(words: String, tr: Transform3D, size: float, colour_: Color) -> void:
	var label := Label3D.new()
	label.text = words
	label.font_size = 96
	label.pixel_size = size / 96.0
	label.modulate = colour_
	label.outline_size = 8
	label.outline_modulate = Color(0.08, 0.05, 0.02)
	label.transform = tr
	label.visibility_range_end = 400.0
	add_child(label)

## A curved hotel hugging the outside of the slowest corner.
func _hairpin_hotel() -> void:
	var tightest := 0
	for i in t.count:
		if absf(t.curvature[i]) > absf(t.curvature[tightest]):
			tightest = i
	var s := tightest * t.step
	var out := -signf(t.curvature[tightest])
	var centre := t.point_at(s, 0.0)
	var front: Vector3 = t.right[tightest] * out
	var st := MeshUtil.begin()
	var wall := Color(0.95, 0.93, 0.88)
	var glass := Color(0.07, 0.10, 0.15)
	var awning := Color(0.72, 0.07, 0.09)
	var built := 0
	var people: Array = []
	for k in 9:
		var angle := (k - 4) * 0.24
		var dir := front.rotated(Vector3.UP, angle)
		var reach := t.half_width + 12.0
		var at := centre + dir * reach
		while reach < 60.0 and not (_clear(at.x, at.z, 4.6) and t.clearance(at, t.half_width + 8.0) >= t.half_width + 7.0):
			reach += 2.0
			at = centre + dir * reach
		if not _clear(at.x, at.z, 4.6):
			continue
		at.y = centre.y - 0.4
		var basis := Basis(Vector3.UP, atan2(dir.x, dir.z))      # local -Z looks back at the corner
		var tr := Transform3D(basis, at)
		var tall := 17.0 + (k % 2) * 3.0
		_box(st, tr * Vector3(0, tall * 0.5 - 5.0, 0), Vector3(8.6, tall + 10.0, 8.0), wall, basis)
		for f in range(1, int(tall / 3.4) + 1):
			var y := f * 3.4
			_box(st, tr * Vector3(0, y - 1.6, -4.02), Vector3(7.0, 2.1, 0.12), glass, basis)
			# Guests at the back and the ends get windows too.
			_box(st, tr * Vector3(0, y - 1.6, 4.03), Vector3(6.8, 1.5, 0.08), glass, basis)
			_box(st, tr * Vector3(0, y - 1.6, 0), Vector3(8.68, 1.5, 4.6), glass, basis)
			_box(st, tr * Vector3(0, y - 2.75, -4.6), Vector3(8.6, 0.18, 1.3), wall, basis)
			_box(st, tr * Vector3(0, y - 2.15, -5.2), Vector3(8.6, 0.9, 0.05), Color(0.30, 0.45, 0.55), basis)
			if f % 2 == 1:
				_box(st, tr * Vector3(0, y - 0.45, -4.6), Vector3(6.0, 0.10, 1.2), awning, basis * Basis(Vector3.RIGHT, -0.25))
			for n in 3:
				if _rng.randf() < 0.55:
					people.append(tr * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-2.6 + n * 2.6, y - 2.66, -4.8)))
		_box(st, tr * Vector3(0, tall + 0.4, 0), Vector3(9.0, 0.8, 8.4), Color(0.62, 0.30, 0.20), basis)
		_take(at, 6.0)
		buildings.append({"pos": at, "radius": 4.6})
		built += 1
		if k == 4:
			_sign("BELVEDERE", tr * Transform3D(Basis(Vector3.UP, PI), Vector3(0, tall + 2.2, -4.2)), 2.0, Color(0.95, 0.75, 0.25))
			landmarks["hairpin_hotel"] = at
	if built > 0:
		if not landmarks.has("hairpin_hotel"):
			landmarks["hairpin_hotel"] = centre + front * 20.0
		_add(_mesh(st), Transform3D.IDENTITY)
		_people(people)

## A long stepped hotel standing on the tunnel, which is why it is a tunnel.
func _tunnel_hotel() -> void:
	if t.tunnel_range.is_empty():
		return
	var st := MeshUtil.begin()
	var wall := Color(0.90, 0.86, 0.78)
	var glass := Color(0.07, 0.11, 0.17)
	var s: float = t.tunnel_range[0] + 12.0
	var n := 0
	while s < t.tunnel_range[1] - 12.0:
		var i := t.index_at(s)
		var basis := Basis(Vector3.UP, t.yaw_at(s))
		var width := t.half_width * 2.0 + 9.0
		var at := t.pos[i] + Vector3.UP * 6.9
		_box(st, at + Vector3.UP * 0.3, Vector3(width + 2.0, 0.6, 24.6), Color(0.72, 0.68, 0.60), basis)
		for f in 4:
			var w := width - f * 2.6
			var y := 1.9 + f * 3.2
			_box(st, at + Vector3.UP * y, Vector3(w, 2.7, 22.0 - (n % 3) * 1.5), wall, basis)
			_box(st, at + Vector3.UP * (y + 0.1), Vector3(w + 0.12, 1.5, 19.0 - (n % 3) * 1.5), glass, basis)
			_box(st, at + Vector3.UP * (y + 1.45), Vector3(w + 1.4, 0.22, 23.0 - (n % 3) * 1.5), wall, basis)
		if not landmarks.has("tunnel_hotel"):
			landmarks["tunnel_hotel"] = at
		s += 25.0
		n += 1
		_take(at, 11.0)
	_add(_mesh(st), Transform3D.IDENTITY)

func _pool() -> void:
	var centre := Vector3(-197.0, 2.4, 300.0)
	var st := MeshUtil.begin()
	var tile := Color(0.92, 0.93, 0.90)
	_box(st, centre + Vector3(0, -2.0, 0), Vector3(46.0, 4.6, 86.0), Color(0.55, 0.50, 0.42))
	_box(st, centre + Vector3(0, 0.45, 0), Vector3(44.0, 0.3, 84.0), tile)
	_box(st, centre + Vector3(2.0, 0.66, 0), Vector3(22.0, 0.14, 52.0), Color(0.03, 0.55, 0.72))
	for k in 6:
		_box(st, centre + Vector3(2.0, 0.75, -20.0 + k * 8.0), Vector3(22.0, 0.03, 0.25), tile)
	# Diving tower, loungers, parasols, changing rooms.
	_box(st, centre + Vector3(2.0, 4.0, 31.0), Vector3(1.6, 7.0, 1.6), tile)
	_box(st, centre + Vector3(2.0, 7.6, 28.6), Vector3(3.2, 0.25, 5.0), tile)
	for k in 14:
		var side := -1.0 if k % 2 == 0 else 1.0
		var at := centre + Vector3(side * 15.0 + 2.0, 0.6, -30.0 + (k / 2) * 9.5)
		_box(st, at + Vector3(0, 0.35, 0), Vector3(0.8, 0.14, 2.0), Color(0.92, 0.80, 0.22))
		_drum(st, at + Vector3(1.4 * side, 0, 0), 0.0, 2.2, 0.05, 0.05, tile, 5)
		_drum(st, at + Vector3(1.4 * side, 0, 0), 2.0, 2.6, 1.7, 0.05, Color(0.04, 0.22, 0.60), 8)
	_box(st, centre + Vector3(0, 2.2, -38.0), Vector3(30.0, 3.2, 6.0), Color(0.95, 0.93, 0.86))
	_box(st, centre + Vector3(0, 4.0, -38.0), Vector3(31.0, 0.4, 7.0), Color(0.06, 0.26, 0.55))
	_add(_mesh(st), Transform3D.IDENTITY)
	var people: Array = []
	for k in 60:
		people.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), centre + Vector3(_rng.randf_range(-19.0, -11.0), 0.6, _rng.randf_range(-30.0, 36.0))))
	_people(people)
	landmarks["pool"] = centre
	_take(centre, 32.0)
	_take(centre + Vector3(0, 0, -30.0), 26.0)
	_take(centre + Vector3(0, 0, 30.0), 26.0)

## The bar that gives the last corners their name, with its terrace full.
func _rascasse() -> void:
	var s := t.length * 0.90
	var at := _beside(s, 8.0, 1.0)
	if at == Vector3.INF:
		return
	var st := MeshUtil.begin()
	_box(st, Vector3(0, -3.0, 0), Vector3(14.0, 6.0, 11.0), Color(0.55, 0.50, 0.42))
	_box(st, Vector3(0, 2.0, 0), Vector3(13.0, 4.0, 10.0), Color(0.93, 0.80, 0.58))
	_box(st, Vector3(0, 1.6, -5.05), Vector3(11.0, 2.4, 0.15), Color(0.08, 0.11, 0.16))
	_box(st, Vector3(0, 3.5, -6.2), Vector3(14.0, 0.16, 3.0), Color(0.75, 0.08, 0.06), Basis(Vector3.RIGHT, -0.2))
	_box(st, Vector3(0, 4.15, 0), Vector3(14.0, 0.3, 11.0), Color(0.70, 0.32, 0.18))
	_box(st, Vector3(0, 4.9, -5.4), Vector3(14.0, 1.1, 0.08), Color(0.30, 0.45, 0.55))
	var tr := Transform3D(_facing(at, s), at)
	_add(_mesh(st), tr)
	_sign("LA RAIE", tr * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 3.0, -7.8)), 1.3, Color(0.97, 0.92, 0.80))
	var people: Array = []
	for k in 26:
		people.append(tr * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(_rng.randf_range(-6.0, 6.0), 4.3, _rng.randf_range(-5.0, 2.0))))
	_people(people)
	landmarks["rascasse"] = at
	_take(at, 9.0)

# -- the town ----------------------------------------------------------

# -- glazing -----------------------------------------------------------

func _begin_panes() -> void:
	_panes = MeshUtil.begin()
	_pane = 0

## A pane of glass, numbered so that its lamp can be on while the next one's is off.  Only
## its outer face is made: it faces away from the house along its thinnest side.
func _glaze(at: Vector3, size: Vector3) -> void:
	_panes.set_uv2(Vector2(_pane, 0))
	_pane += 1
	var out := Vector3(signf(at.x), 0, 0) if size.x < size.z else Vector3(0, 0, signf(at.z))
	var across := Vector3(0, 0, size.z * 0.5) if size.x < size.z else Vector3(size.x * 0.5, 0, 0)
	var up := Vector3(0, size.y * 0.5, 0)
	var face := at + out * minf(size.x, size.z) * 0.5
	MeshUtil.flat_quad(_panes, [face - across - up, face + across - up, face + across + up, face - across + up], out, Color.WHITE)

## The painted model with its glazing as a second surface.
func _glazed(st: SurfaceTool) -> ArrayMesh:
	var mesh := _mesh(st)
	if _pane > 0:
		_panes.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, glass)
	return mesh

# -- roadside blocks ----------------------------------------------------

## A wall in the plane z, facing -Z or +Z, with rectangular openings [x0, x1, y0, y1] left out.
static func _pierced(st: SurfaceTool, z: float, out: float, x0: float, x1: float, y0: float, y1: float, holes: Array, color: Color) -> void:
	var xs := [x0, x1]
	for h: Array in holes:
		xs.append(h[0])
		xs.append(h[1])
	xs.sort()
	for i in xs.size() - 1:
		var left: float = xs[i]
		var right: float = xs[i + 1]
		if right - left < 0.001:
			continue
		var mid := (left + right) * 0.5
		var gaps := holes.filter(func(h: Array) -> bool: return mid > h[0] and mid < h[1])
		gaps.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
		var low := y0
		for h: Array in gaps + [[0.0, 0.0, y1, y1]]:
			var top: float = h[2]
			if top - low > 0.001:
				MeshUtil.flat_quad(st, [Vector3(left, low, z), Vector3(right, low, z), Vector3(right, top, z), Vector3(left, top, z)], Vector3(0, 0, out), color)
			low = maxf(low, h[3])

## The sides of an opening, going `depth` into the wall.
static func _reveal(st: SurfaceTool, hole: Array, z: float, depth: float, color: Color) -> void:
	var x0: float = hole[0]
	var x1: float = hole[1]
	var y0: float = hole[2]
	var y1: float = hole[3]
	var back := z + depth
	MeshUtil.flat_quad(st, [Vector3(x0, y0, z), Vector3(x0, y0, back), Vector3(x0, y1, back), Vector3(x0, y1, z)], Vector3.RIGHT, color)
	MeshUtil.flat_quad(st, [Vector3(x1, y0, z), Vector3(x1, y0, back), Vector3(x1, y1, back), Vector3(x1, y1, z)], Vector3.LEFT, color)
	MeshUtil.flat_quad(st, [Vector3(x0, y1, z), Vector3(x1, y1, z), Vector3(x1, y1, back), Vector3(x0, y1, back)], Vector3.DOWN, color)
	MeshUtil.flat_quad(st, [Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y0, back), Vector3(x0, y0, back)], Vector3.UP, color)

## A louvred shutter thrown open beside its window.
static func _shutter(st: SurfaceTool, x: float, y0: float, y1: float, z: float, color: Color) -> void:
	MeshUtil.box(st, Vector3(x, (y0 + y1) * 0.5, z - 0.035), Vector3(0.52, y1 - y0, 0.05), Basis.IDENTITY, color)
	var rung := y0 + 0.14
	while rung < y1 - 0.08:
		MeshUtil.flat_quad(st, [Vector3(x - 0.21, rung, z - 0.063), Vector3(x + 0.21, rung, z - 0.063),
			Vector3(x + 0.21, rung + 0.06, z - 0.063), Vector3(x - 0.21, rung + 0.06, z - 0.063)], Vector3(0, 0, -1), color.darkened(0.35))
		rung += 0.16

## A slab on brackets with an iron railing: posts, a handrail and upright bars.
static func _balcony(st: SurfaceTool, x: float, y: float, z: float, width: float, trim: Color) -> void:
	var iron := Color(0.10, 0.11, 0.13)
	MeshUtil.box(st, Vector3(x, y - 0.07, z - 0.6), Vector3(width, 0.14, 1.2), Basis.IDENTITY, trim)
	for side: float in [-1.0, 1.0]:
		MeshUtil.box(st, Vector3(x + side * (width * 0.5 - 0.3), y - 0.3, z - 0.25), Vector3(0.14, 0.32, 0.5), Basis.IDENTITY, trim.darkened(0.12))
		MeshUtil.box(st, Vector3(x + side * (width * 0.5 - 0.02), y + 1.0, z - 0.6), Vector3(0.04, 0.05, 1.2), Basis.IDENTITY, iron)
	MeshUtil.box(st, Vector3(x, y + 1.0, z - 1.17), Vector3(width, 0.06, 0.06), Basis.IDENTITY, iron)
	MeshUtil.box(st, Vector3(x, y + 0.12, z - 1.17), Vector3(width, 0.04, 0.04), Basis.IDENTITY, iron)
	var bars := int(width / 0.3)
	for i in bars + 1:
		var bx := x - width * 0.5 + 0.02 + i * (width - 0.04) / bars
		MeshUtil.flat_quad(st, [Vector3(bx - 0.012, y, z - 1.18), Vector3(bx + 0.012, y, z - 1.18),
			Vector3(bx + 0.012, y + 1.0, z - 1.18), Vector3(bx - 0.012, y + 1.0, z - 1.18)], Vector3(0, 0, -1), iron)

## A house as seen from the street: shop or doorway below, then floors of recessed windows
## with sills, shutters and balconies.  `style` picks the arrangement, the roof, the colours.
func _street_block(floors: int, roof: Color, style: int) -> ArrayMesh:
	var st := MeshUtil.begin()
	_begin_panes()
	var wall := Color.WHITE
	var trim := Color(0.90, 0.88, 0.82)
	var shutters: Color = [Color(0.16, 0.36, 0.30), Color(0.20, 0.32, 0.52), Color(0.50, 0.22, 0.16), Color(0.82, 0.80, 0.72)][style % 4]
	var canvas: Color = [Color(0.74, 0.10, 0.10), Color(0.10, 0.35, 0.60), Color(0.12, 0.45, 0.30), Color(0.86, 0.55, 0.10)][(style + 1) % 4]
	var w := 13.0
	var d := 10.0
	var front := -d * 0.5
	var tall := floors * 3.2

	# Footing and the three plainer walls.
	_box(st, Vector3(0, -6.0, 0), Vector3(w, 12.0, d), wall.darkened(0.12))
	for side: float in [-1.0, 1.0]:
		MeshUtil.flat_quad(st, [Vector3(side * w * 0.5, 0, front), Vector3(side * w * 0.5, 0, -front),
			Vector3(side * w * 0.5, tall, -front), Vector3(side * w * 0.5, tall, front)], Vector3(side, 0, 0), wall)
		for f in floors:
			for z: float in [-2.2, 2.0]:
				var y := f * 3.2 + 1.75
				_box(st, Vector3(side * (w * 0.5 + 0.02), y, z), Vector3(0.06, 1.8, 1.35), trim)
				_glaze(Vector3(side * (w * 0.5 + 0.05), y, z), Vector3(0.05, 1.56, 1.1))
				_box(st, Vector3(side * (w * 0.5 + 0.08), y, z), Vector3(0.04, 1.56, 0.07), trim)
				_box(st, Vector3(side * (w * 0.5 + 0.10), y - 0.95, z), Vector3(0.22, 0.10, 1.5), trim)
	MeshUtil.flat_quad(st, [Vector3(-w * 0.5, 0, -front), Vector3(w * 0.5, 0, -front), Vector3(w * 0.5, tall, -front), Vector3(-w * 0.5, tall, -front)], Vector3.BACK, wall.darkened(0.06))
	for f in floors:
		for x: float in [-3.6, 0.0, 3.6]:
			_glaze(Vector3(x, f * 3.2 + 1.7, -front + 0.02), Vector3(1.2, 1.5, 0.05))

	# The front, pierced for its windows, door and shop.
	var holes: Array = []
	var door_at: float = [-4.6, 4.6, 0.0, 4.6][style % 4]
	holes.append([door_at - 0.75, door_at + 0.75, 0.0, 2.55])
	var shops: Array = [[-2.9, 5.6]] if door_at < -1.0 else ([[2.9, 5.6]] if door_at > 1.0 else [[-3.65, 4.4], [3.65, 4.4]])
	if door_at < -1.0:
		shops.append([3.55, 4.6])
	elif door_at > 1.0:
		shops = [[-3.55, 4.6], [1.15, 4.0]]
	for shop: Array in shops:
		holes.append([shop[0] - shop[1] * 0.5, shop[0] + shop[1] * 0.5, 0.35, 2.55])
	var bays: Array = [-4.2, 0.0, 4.2] if style % 3 != 2 else [-4.6, -1.55, 1.55, 4.6]
	var wide := 1.45 if bays.size() == 3 else 1.15
	for f in range(1, floors):
		for x: float in bays:
			holes.append([x - wide * 0.5, x + wide * 0.5, f * 3.2 + 0.06, f * 3.2 + 2.45])
	_pierced(st, front, -1.0, -w * 0.5, w * 0.5, 0.0, tall, holes, wall)

	for hole: Array in holes:
		var cx: float = (hole[0] + hole[1]) * 0.5
		var cy: float = (hole[2] + hole[3]) * 0.5
		var hw: float = hole[1] - hole[0]
		var hh: float = hole[3] - hole[2]
		_reveal(st, hole, front, 0.24, trim.darkened(0.08))
		if hole[2] == 0.0:
			# The street door: panelled wood, a fanlight and a brass handle.
			_box(st, Vector3(cx, 1.05, front + 0.2), Vector3(hw, 2.1, 0.06), Color(0.34, 0.19, 0.10))
			for px: float in [-0.34, 0.34]:
				for py: float in [0.55, 1.5]:
					_box(st, Vector3(cx + px, py, front + 0.16), Vector3(0.5, 0.7, 0.03), Color(0.42, 0.25, 0.13))
			_box(st, Vector3(cx + 0.55, 1.05, front + 0.14), Vector3(0.08, 0.08, 0.05), Color(0.80, 0.62, 0.22))
			_glaze(Vector3(cx, 2.33, front + 0.22), Vector3(hw, 0.44, 0.04))
		else:
			_glaze(Vector3(cx, cy, front + 0.23), Vector3(hw, hh, 0.03))
			# Frame, mullion and transom.
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(cx + side * (hw * 0.5 - 0.035), cy, front + 0.19), Vector3(0.07, hh, 0.05), trim)
			_box(st, Vector3(cx, hole[3] - 0.035, front + 0.19), Vector3(hw, 0.07, 0.05), trim)
			_box(st, Vector3(cx, hole[2] + 0.035, front + 0.19), Vector3(hw, 0.07, 0.05), trim)
			if hw < 2.0:
				_box(st, Vector3(cx, cy, front + 0.19), Vector3(0.05, hh, 0.04), trim)
				_box(st, Vector3(cx, hole[2] + hh * 0.72, front + 0.19), Vector3(hw, 0.05, 0.04), trim)
				# Lintel over the opening.
				_box(st, Vector3(cx, hole[3] + 0.1, front - 0.03), Vector3(hw + 0.3, 0.16, 0.1), trim)
			else:
				var x: float = hole[0] + 1.35
				while x < hole[1] - 0.6:
					_box(st, Vector3(x, cy, front + 0.19), Vector3(0.07, hh, 0.05), Color(0.14, 0.15, 0.17))
					x += 1.35

	# Upper floors: balconies, sills and shutters, arranged by the style.
	for f in range(1, floors):
		var y := f * 3.2
		var long_one: bool = style % 3 == 1 and f % 2 == 1
		if long_one:
			_balcony(st, 0.0, y, front, w - 0.6, trim)
		for i in bays.size():
			var x: float = bays[i]
			var own: bool = not long_one and (style % 3 == 0 or (i + f + style) % 2 == 0)
			if own:
				_balcony(st, x, y, front, wide + 0.9, trim)
			elif not long_one:
				_box(st, Vector3(x, y + 0.0, front - 0.07), Vector3(wide + 0.3, 0.12, 0.2), trim)
			if not long_one and bays.size() == 3 and (style + i + f) % 4 != 3:
				for side: float in [-1.0, 1.0]:
					_shutter(st, x + side * (wide * 0.5 + 0.34), y + 0.1, y + 2.42, front, shutters)
		_box(st, Vector3(0, y - 0.16, front - 0.05), Vector3(w + 0.1, 0.16, 0.12), trim)

	# The shop: signboard and a striped awning with its hanging edge.
	for shop: Array in shops:
		var sx: float = shop[0]
		var sw: float = shop[1] + 0.3
		_box(st, Vector3(sx, 2.95, front - 0.04), Vector3(sw, 0.32, 0.08), canvas.darkened(0.45))
		var strips := int(sw / 0.42)
		for k in strips:
			var x0 := sx - sw * 0.5 + k * sw / strips
			var x1 := x0 + sw / strips
			var colour := canvas if k % 2 == 0 else Color(0.94, 0.92, 0.86)
			var lean := Vector3(0, 0.84, -0.55)
			MeshUtil.flat_quad(st, [Vector3(x0, 2.78, front - 0.02), Vector3(x1, 2.78, front - 0.02), Vector3(x1, 2.30, front - 1.35), Vector3(x0, 2.30, front - 1.35)], lean, colour)
			MeshUtil.flat_quad(st, [Vector3(x0, 2.775, front - 0.02), Vector3(x1, 2.775, front - 0.02), Vector3(x1, 2.295, front - 1.35), Vector3(x0, 2.295, front - 1.35)], -lean, colour.darkened(0.35))
			MeshUtil.flat_quad(st, [Vector3(x0, 2.08, front - 1.35), Vector3(x1, 2.08, front - 1.35), Vector3(x1, 2.30, front - 1.35), Vector3(x0, 2.30, front - 1.35)], Vector3(0, 0, -1), colour)

	# Cornice and one of four roofs.
	_box(st, Vector3(0, tall + 0.14, 0), Vector3(w + 0.6, 0.28, d + 0.6), trim)
	var top := tall + 0.28
	match style % 4:
		0, 1:
			# Tiled hip with chimneys and, on one of them, dormers.
			for side: float in [-1.0, 1.0]:
				MeshUtil.flat_quad(st, [Vector3(-w * 0.5, top, side * d * 0.5), Vector3(w * 0.5, top, side * d * 0.5), Vector3(w * 0.32, top + 2.0, 0), Vector3(-w * 0.32, top + 2.0, 0)], Vector3(0, 1, side * 0.5), roof)
				MeshUtil.flat_quad(st, [Vector3(side * w * 0.5, top, -d * 0.5), Vector3(side * w * 0.5, top, d * 0.5), Vector3(side * w * 0.32, top + 2.0, 0), Vector3(side * w * 0.32, top + 2.0, 0)], Vector3(side * 0.5, 1, 0), roof.darkened(0.1))
			_box(st, Vector3(-3.2, top + 1.7, 0.8), Vector3(0.6, 1.6, 0.9), wall.darkened(0.15))
			_box(st, Vector3(2.6, top + 1.8, -0.4), Vector3(0.5, 1.2, 0.7), wall.darkened(0.15))
			if style % 4 == 1:
				for x: float in [-2.4, 2.4]:
					_box(st, Vector3(x, top + 0.95, front + 1.5), Vector3(1.4, 1.2, 1.6), wall)
					_glaze(Vector3(x, top + 0.95, front + 0.69), Vector3(0.9, 0.8, 0.04))
					_box(st, Vector3(x, top + 1.66, front + 1.45), Vector3(1.7, 0.2, 2.0), roof.darkened(0.15))
		2:
			# Flat roof: parapet, stair head, water tank and plant.
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(0, top + 0.45, side * (d * 0.5 + 0.15)), Vector3(w + 0.5, 0.9, 0.2), wall)
				_box(st, Vector3(side * (w * 0.5 + 0.15), top + 0.45, 0), Vector3(0.2, 0.9, d + 0.3), wall)
			_box(st, Vector3(-3.4, top + 1.2, 1.6), Vector3(2.8, 2.4, 2.8), wall)
			_box(st, Vector3(-3.4, top + 2.5, 1.6), Vector3(3.1, 0.2, 3.1), roof)
			_drum(st, Vector3(3.6, top, 1.8), 0.0, 1.5, 0.9, 0.9, Color(0.55, 0.57, 0.60), 12)
			for k in 3:
				_box(st, Vector3(0.2 + k * 1.3, top + 0.35, -1.6), Vector3(0.9, 0.7, 0.8), Color(0.62, 0.64, 0.66))
		3:
			# Roof terrace under a timber pergola, with pots.
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(0, top + 0.5, side * (d * 0.5 + 0.12)), Vector3(w + 0.4, 0.08, 0.08), Color(0.10, 0.11, 0.13))
				_box(st, Vector3(side * (w * 0.5 + 0.12), top + 0.5, 0), Vector3(0.08, 0.08, d + 0.2), Color(0.10, 0.11, 0.13))
			for px: float in [-4.5, -0.5]:
				for pz: float in [-2.5, 1.5]:
					_box(st, Vector3(px, top + 1.2, pz), Vector3(0.14, 2.4, 0.14), Color(0.42, 0.28, 0.16))
			var beam := -4.8
			while beam < 0.0:
				_box(st, Vector3(beam, top + 2.45, -0.5), Vector3(0.14, 0.1, 4.8), Color(0.48, 0.33, 0.19))
				beam += 0.55
			for pot in 6:
				var at := Vector3(1.0 + (pot % 3) * 1.8, top + 0.25, -2.8 + (pot / 3) * 4.4)
				_box(st, at, Vector3(0.6, 0.5, 0.6), Color(0.66, 0.34, 0.22))
				_dome(st, at + Vector3(0, 0.25, 0), 0.45, 0.6, Color(0.20, 0.40, 0.18))
	return _glazed(st)

# -- the town ----------------------------------------------------------

## A window seen from further off: glass that can light up on a night track, plain paint by
## day, when a second surface would only cost a draw.
func _window(st: SurfaceTool, at: Vector3, size: Vector3) -> void:
	if t.floodlit:
		_glaze(at, size)
		return
	var out := Vector3(signf(at.x), 0, 0) if size.x < size.z else Vector3(0, 0, signf(at.z))
	var across := Vector3(0, 0, size.z * 0.5) if size.x < size.z else Vector3(size.x * 0.5, 0, 0)
	var up := Vector3(0, size.y * 0.5, 0)
	var face := at + out * minf(size.x, size.z) * 0.5
	MeshUtil.flat_quad(st, [face - across - up, face + across - up, face + across + up, face - across + up], out, Color(0.20, 0.25, 0.33))

## An apartment block for the middle distance and beyond: front (-Z) with balconies.
func _block(floors: int, near: bool, roof: Color) -> ArrayMesh:
	var st := MeshUtil.begin()
	_begin_panes()
	var wall := Color.WHITE
	var trim := Color(0.86, 0.84, 0.80)
	var w := 13.0
	var d := 10.0
	var tall := floors * 3.2
	# Deep footing, so a block on a slope never floats.
	_box(st, Vector3(0, tall * 0.5 - 6.0, 0), Vector3(w, tall + 12.0, d), wall)
	_box(st, Vector3(0, tall + 0.25, 0), Vector3(w + 0.5, 0.5, d + 0.5), roof)
	if roof.r > 0.58:
		# A low tiled hip on the warm-roofed ones.
		for side: float in [-1.0, 1.0]:
			MeshUtil.flat_quad(st, [Vector3(-w * 0.5, tall + 0.5, side * d * 0.5), Vector3(w * 0.5, tall + 0.5, side * d * 0.5), Vector3(w * 0.3, tall + 2.2, 0), Vector3(-w * 0.3, tall + 2.2, 0)], Vector3(0, 1, side), roof)
			MeshUtil.flat_quad(st, [Vector3(side * w * 0.5, tall + 0.5, -d * 0.5), Vector3(side * w * 0.5, tall + 0.5, d * 0.5), Vector3(side * w * 0.3, tall + 2.2, 0), Vector3(side * w * 0.3, tall + 2.2, 0)], Vector3(side, 1, 0), roof * 0.9)
	for f in floors:
		var y := f * 3.2 + 1.6
		if near:
			for n in 3:
				var x := -4.2 + n * 4.2
				_box(st, Vector3(x, y, -d * 0.5 - 0.02), Vector3(2.4, 2.25, 0.05), trim)
				_window(st, Vector3(x, y, -d * 0.5 - 0.05), Vector3(2.1, 2.05, 0.05))
				_window(st, Vector3(x, y, d * 0.5 + 0.03), Vector3(1.5, 1.5, 0.08))
			for side: float in [-1.0, 1.0]:
				_window(st, Vector3(side * (w * 0.5 + 0.03), y, -d * 0.16), Vector3(0.08, 1.5, d * 0.26))
				_window(st, Vector3(side * (w * 0.5 + 0.03), y, d * 0.20), Vector3(0.08, 1.5, d * 0.22))
			_box(st, Vector3(0, y - 1.25, -d * 0.5 - 0.6), Vector3(w - 0.4, 0.16, 1.2), trim)
			_box(st, Vector3(0, y - 0.72, -d * 0.5 - 1.17), Vector3(w - 0.4, 0.90, 0.05), Color(0.36, 0.50, 0.58))
		else:
			# Rows of small windows, so that at night the hillside is speckled, not striped.
			for n in 4:
				for side: float in [-1.0, 1.0]:
					_window(st, Vector3(-4.6 + n * 3.07, y, side * (d * 0.5 + 0.02)), Vector3(1.7, 1.3, 0.04))
			for side: float in [-1.0, 1.0]:
				_window(st, Vector3(side * (w * 0.5 + 0.02), y, 0), Vector3(0.04, 1.3, d * 0.6))
	if near and roof.r <= 0.58:
		_box(st, Vector3(-2.5, tall + 1.3, 1.0), Vector3(3.2, 1.8, 3.0), trim)
		_box(st, Vector3(3.0, tall + 0.85, -1.0), Vector3(2.0, 0.7, 2.6), Color(0.5, 0.5, 0.52))
	return _glazed(st)

## Blocks in terraces over every bit of free land within sight of the road.
func _town() -> void:
	var floors := [3, 4, 6, 8]
	var places: Array = []       # one list per height and roof
	var tints: Array = []
	for i in floors.size() * ROOFS.size():
		places.append([])
		tints.append([])
	# Roadside blocks: four styles in two heights.
	var fronts: Array = []
	var front_tints: Array = []
	for i in 8:
		fronts.append([])
		front_tints.append([])
	var balconies := {}
	var bushes: Array = []
	var area := t.bounds.grow(360.0)
	var pitch := 18.0
	var z := area.position.z
	var row := 0
	while z < area.end.z:
		var x := area.position.x + (row % 2) * pitch * 0.5
		row += 1
		while x < area.end.x:
			var px := x + _rng.randf_range(-6.0, 6.0)
			var pz := z + _rng.randf_range(-6.0, 6.0)
			x += pitch
			var far_from_road := t.clearance(Vector3(px, 0, pz), 420.0)
			if far_from_road >= 420.0:
				continue
			var scale_ := _rng.randf_range(0.72, 1.18)
			var radius := 7.4 * scale_
			if not _clear(px, pz, radius) or not _free(px, pz, radius * 0.82):
				continue
			var h: float = _ground.call(px, pz)
			if h > 100.0:
				continue
			# Now and then a garden instead: it breaks the town into quarters.
			if far_from_road > 60.0 and _noise.get_noise_2d(px * 7.0, pz * 7.0 + 500.0) > 0.22:
				for k in 9:
					var bx := px + _rng.randf_range(-7.0, 7.0)
					var bz := pz + _rng.randf_range(-7.0, 7.0)
					bushes.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU) * Basis().scaled(Vector3.ONE * _rng.randf_range(1.2, 2.8)), Vector3(bx, float(_ground.call(bx, bz)) - 0.2, bz)))
				_take(Vector3(px, h, pz), radius)
				continue
			# Fronts look downhill to the sea.
			var down := Vector2(float(_ground.call(px + 6.0, pz)) - float(_ground.call(px - 6.0, pz)), float(_ground.call(px, pz + 6.0)) - float(_ground.call(px, pz - 6.0)))
			var yaw := atan2(down.x, down.y) if down.length() > 0.6 else atan2(px, pz - 280.0)
			yaw += _rng.randf_range(-0.22, 0.22)
			# Low ones by the road, so the hill behind is seen over them.
			var near_road := far_from_road < 60.0
			var high := _noise.get_noise_2d(px * 4.0 - 200.0, pz * 4.0)
			var storey := _rng.randi_range(0, 1) if near_road else clampi(int((high + 0.45) * 3.2) + _rng.randi_range(0, 1), 0, 3)
			var kind := storey * ROOFS.size() + _rng.randi() % ROOFS.size()
			if near_road:
				# By the road a house turns its front to the street.
				var road: Vector3 = t.pos[t.nearest_index(Vector3(px, h, pz), -1)]
				yaw = atan2(px - road.x, pz - road.z) + _rng.randf_range(-0.05, 0.05)
			var basis := Basis(Vector3.UP, yaw) * Basis().scaled(Vector3(scale_, scale_, scale_))
			var tr := Transform3D(basis, Vector3(px, h - 0.2, pz))
			var tint: Color = WALLS[_rng.randi() % WALLS.size()]
			if near_road:
				var which := storey * 4 + _rng.randi() % 4
				fronts[which].append(tr)
				front_tints[which].append(tint)
				street_places.append(tr)
			else:
				places[kind].append(tr)
				tints[kind].append(tint)
			var at := Vector3(px, h, pz)
			buildings.append({"pos": at, "radius": radius})
			_take(at, radius * 0.82)
			if far_from_road < 45.0:
				var key := Vector2i(floori(px / 120.0), floori(pz / 120.0))
				if not balconies.has(key):
					balconies[key] = []
				for f in range(1, int(floors[storey])):
					if _rng.randf() < 0.5:
						balconies[key].append(tr * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(_rng.randf_range(-5.0, 5.0), f * 3.2 + 0.02, -5.6)))
		z += pitch
	# Far off a street house is one more plain block: they share those batches, which saves draws.
	var far_places: Array = places.map(func(list: Array) -> Array: return list.duplicate())
	var far_tints: Array = tints.map(func(list: Array) -> Array: return list.duplicate())
	for which in fronts.size():
		var same_kind := (which / 4) * ROOFS.size() + which % 4
		far_places[same_kind].append_array(fronts[which])
		far_tints[same_kind].append_array(front_tints[which])
	for which in fronts.size():
		if fronts[which].is_empty():
			continue
		var tall: int = floors[which / 4]
		var roof: Color = ROOFS[which % ROOFS.size()]
		var fine := _street_block(tall, roof, which % 4 + 4 * (which / 4))
		var plain := _block(tall, false, roof)
		street_meshes.append(fine)
		# Close up the fine front, which leaves the shadow to the plain block: it is far cheaper.
		_scatter(fine, fronts[which], front_tints[which], DETAIL_LOD, 0.0, false)
		_shadow_only(plain, fronts[which], DETAIL_LOD)
		_scatter(_block(tall, true, roof), fronts[which], front_tints[which], NEAR_LOD, DETAIL_LOD, true)
	for kind in places.size():
		if far_places[kind].is_empty():
			continue
		var tall: int = floors[kind / ROOFS.size()]
		var roof: Color = ROOFS[kind % ROOFS.size()]
		if not places[kind].is_empty():
			_scatter(_block(tall, true, roof), places[kind], tints[kind], NEAR_LOD, 0.0, true)
		_scatter(_block(tall, false, roof), far_places[kind], far_tints[kind], 0.0, NEAR_LOD, false)
	_scatter(_bush(), bushes, [], 500.0, 0.0, false)
	for key: Vector2i in balconies:
		_people(balconies[key])

func _bush() -> ArrayMesh:
	var st := MeshUtil.begin()
	_dome(st, Vector3.ZERO, 1.3, 1.5, Color(0.20, 0.36, 0.14))
	_dome(st, Vector3(0.9, 0, 0.5), 0.8, 1.0, Color(0.26, 0.44, 0.16))
	return _mesh(st)

# -- palms and planters ------------------------------------------------

func _palm() -> ArrayMesh:
	var st := MeshUtil.begin()
	var bark := Color(0.30, 0.20, 0.11)
	var lean := Vector3.ZERO
	for k in 6:
		_drum(st, lean, k * 1.1, (k + 1) * 1.1 + 0.05, 0.27 - k * 0.022, 0.25 - k * 0.022, bark * (1.0 + (k % 2) * 0.25), 7)
		lean.x += 0.04 * k * 0.5
	var crown := lean + Vector3.UP * 6.6
	_dome(st, crown - Vector3.UP * 0.2, 0.45, 0.6, Color(0.24, 0.30, 0.08))
	for i in 9:
		var turn := TAU * i / 9.0 + (i % 2) * 0.2
		var dir := Vector3(cos(turn), 0, sin(turn))
		var side := dir.cross(Vector3.UP)
		var from := crown
		var green := Color(0.09, 0.27, 0.07) * (1.0 + (i % 3) * 0.14)
		for k in 4:
			var reach := (k + 1) * 0.85
			var to := crown + dir * reach + Vector3.UP * (0.9 * sin(reach * 0.9) - 0.17 * reach * reach * 0.6)
			var w0 := 0.62 * (1.0 - k / 4.6)
			var w1 := 0.62 * (1.0 - (k + 1) / 4.6)
			MeshUtil.flat_quad(st, [from - side * w0 - Vector3.UP * w0 * 0.35, from, to, to - side * w1 - Vector3.UP * w1 * 0.35], Vector3.UP, green)
			MeshUtil.flat_quad(st, [from, from + side * w0 - Vector3.UP * w0 * 0.35, to + side * w1 - Vector3.UP * w1 * 0.35, to], Vector3.UP, green * 0.86)
			from = to
	var material: StandardMaterial3D = _paint.duplicate()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mesh(st, material)

func _planter() -> ArrayMesh:
	var st := MeshUtil.begin()
	_drum(st, Vector3.ZERO, 0.0, 0.7, 0.55, 0.75, Color(0.66, 0.30, 0.18), 8)
	_dome(st, Vector3(0, 0.6, 0), 0.78, 0.8, Color(0.10, 0.25, 0.07))
	for k in 7:
		var a := TAU * k / 7.0
		_dome(st, Vector3(cos(a) * 0.45, 0.95 + (k % 2) * 0.2, sin(a) * 0.45), 0.14, 0.14, Color(0.85, 0.10, 0.35))
	return _mesh(st)

## Palms along the water and round the square, pots along the barriers.  No woods.
func _planting() -> void:
	var trees: Array = []
	var pots: Array = []
	for i in COAST.size() - 1:
		var a := COAST[i]
		var b := COAST[i + 1]
		var d := 8.0
		while d < minf(a.distance_to(b), 700.0):
			var along := (b - a).normalized()
			var land := Vector2(-along.y, along.x)
			if in_water(a.x + along.x * d + land.x * 5.0, a.y + along.y * d + land.y * 5.0):
				land = -land
			var p := a + along * d + land * 4.5
			d += 13.0
			var at := Vector3(p.x, 0, p.y)
			if t.clearance(at, t.half_width + 4.0) < t.half_width + 3.0 or t.near_pit(at, 3.0):
				continue
			at.y = float(_ground.call(p.x, p.y)) - 0.1
			if at.y > SEA_LEVEL:
				trees.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU) * Basis().scaled(Vector3.ONE * _rng.randf_range(0.85, 1.2)), at))
	if landmarks.has("casino"):
		for k in 14:
			var a := TAU * k / 14.0
			var at: Vector3 = landmarks["casino"] + Vector3(cos(a) * 26.0, 0, sin(a) * 26.0)
			if t.clearance(at, t.half_width + 4.0) >= t.half_width + 3.0:
				at.y = _ground.call(at.x, at.z)
				trees.append(Transform3D(Basis(Vector3.UP, a), at))
	var s := 0.0
	while s < t.length:
		for side: float in [-1.0, 1.0]:
			if t.in_tunnel(s):
				continue
			var i := t.index_at(s)
			var wall := t.wall_at(s, side)
			var at := t.point_at(s, side * (wall + 2.2))
			if t.near_pit(at, 3.0) or t.clearance(at, wall + 1.5) < wall + 0.8 or in_water(at.x, at.z):
				continue
			at.y = t.pos[i].y - 0.35
			if _rng.randf() < 0.16:
				trees.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), at))
			elif _rng.randf() < 0.45:
				pots.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), at))
		s += 9.0
	palms = trees.size()
	_scatter(_palm(), trees, [], 700.0, 0.0, true)
	_scatter(_planter(), pots, [], 260.0, 0.0, false)
