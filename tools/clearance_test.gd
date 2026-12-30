extends Node
## Nothing built beside the road may reach into the space over it and its kerbs, from the
## ground to 4 m, on any circuit; and the wall that stops a car is where the wall is drawn.
##   godot --path . res://tools/clearance_test.tscn [-- <track> ...]
## Needs a real renderer (not --headless): instance transforms are read back from it.
## Every mesh the track builds is taken apart into triangles and cut against the road's
## own quads, so a long panel whose corners are both clear is still caught in the middle.

const CELL := 8.0
const LOW := 0.08        # below this it is paint or a kerb
const HIGH := 4.0
const MARGIN := 0.05

var _failures := 0
var _track: TrackGenerator
var _grid: Dictionary = {}          # cell -> PackedInt32Array of road triangles
var _ground: Array = []             # [a, b, c] road-surface triangles
var _sample := PackedInt32Array()   # which track sample each of those belongs to
var _span: Dictionary = {}          # cell -> Vector2(lowest, highest) road height
var _hits: Dictionary = {}          # "what @ 20 m" -> {count, worst}
var _scanned := 0

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	_failures += 0 if ok else 1

## The road's surface at sample i, `d` metres from the middle.
func _on_road(i: int, d: float) -> Vector3:
	var across := clampf(d, -_track.half_width - 2.0, _track.half_width + 2.0)
	return _track.pos[i] + _track.right[i] * d + Vector3.UP * (across * tan(_track.bank[i]))

## Lines along the protected space at sample i, cut where the road mesh itself is: the edge
## (the kerb, or the wall if closer), the road's edge, its quarters and its middle.
func _lines(i: int) -> PackedVector3Array:
	var half := _track.half(i)
	var left := minf(half + TrackGenerator.KERB, _track.wall_left[i]) - MARGIN
	var right := minf(half + TrackGenerator.KERB, _track.wall_right[i]) - MARGIN
	var out := PackedVector3Array()
	for d: float in [-left, -half, -half * 0.5, 0.0, half * 0.5, half, right]:
		out.append(_on_road(i, d))
	return out

func _build_corridor() -> void:
	_grid.clear()
	_ground.clear()
	_sample.clear()
	_span.clear()
	for i in _track.count:
		var j := (i + 1) % _track.count
		var here := _lines(i)
		var next := _lines(j)
		var triangles: Array = []
		for k in here.size() - 1:
			triangles.append([here[k], here[k + 1], next[k + 1]])
			triangles.append([here[k], next[k + 1], next[k]])
		for tri: Array in triangles:
			var index := _ground.size()
			_ground.append(tri)
			_sample.append(i)
			var a: Vector3 = tri[0]
			var b: Vector3 = tri[1]
			var c: Vector3 = tri[2]
			for x in range(floori(minf(a.x, minf(b.x, c.x)) / CELL), floori(maxf(a.x, maxf(b.x, c.x)) / CELL) + 1):
				for z in range(floori(minf(a.z, minf(b.z, c.z)) / CELL), floori(maxf(a.z, maxf(b.z, c.z)) / CELL) + 1):
					var key := Vector2i(x, z)
					if not _grid.has(key):
						_grid[key] = PackedInt32Array()
						_span[key] = Vector2(INF, -INF)
					_grid[key].append(index)
					_span[key] = Vector2(minf(_span[key].x, minf(a.y, minf(b.y, c.y))), maxf(_span[key].y, maxf(a.y, maxf(b.y, c.y))))

## Could anything inside this box reach the protected space?
func _near_road(low: Vector3, high: Vector3) -> bool:
	var from := Vector2i(floori(low.x / CELL), floori(low.z / CELL))
	var to := Vector2i(floori(high.x / CELL), floori(high.z / CELL))
	if (to.x - from.x + 1) * (to.y - from.y + 1) > 4000:
		return true
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			var span: Variant = _span.get(Vector2i(x, z))
			if span != null and high.y > span.x + LOW and low.y < span.y + HIGH:
				return true
	return false

## Keeps the part of `points` on the inner side of the vertical plane through a -> b.
func _cut(points: PackedVector3Array, a: Vector3, b: Vector3, turn: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := points.size()
	for k in n:
		var p := points[k]
		var q := points[(k + 1) % n]
		var dp := turn * ((b.x - a.x) * (p.z - a.z) - (b.z - a.z) * (p.x - a.x))
		var dq := turn * ((b.x - a.x) * (q.z - a.z) - (b.z - a.z) * (q.x - a.x))
		if dp >= 0.0:
			out.append(p)
		if (dp >= 0.0) != (dq >= 0.0):
			out.append(p.lerp(q, dp / (dp - dq)))
	return out

func _triangle(a: Vector3, b: Vector3, c: Vector3, what: String, allowed_from: float) -> void:
	_scanned += 1
	var low := a.min(b).min(c)
	var high := a.max(b).max(c)
	if not _near_road(low, high):
		return
	var from := Vector2i(floori(low.x / CELL), floori(low.z / CELL))
	var to := Vector2i(floori(high.x / CELL), floori(high.z / CELL))
	var seen := {}
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			for index: int in _grid.get(Vector2i(x, z), PackedInt32Array()):
				if seen.has(index):
					continue
				seen[index] = true
				_against(a, b, c, index, what, allowed_from)

func _against(a: Vector3, b: Vector3, c: Vector3, index: int, what: String, allowed_from: float) -> void:
	var tri: Array = _ground[index]
	var g0: Vector3 = tri[0]
	var g1: Vector3 = tri[1]
	var g2: Vector3 = tri[2]
	var area := (g1.x - g0.x) * (g2.z - g0.z) - (g1.z - g0.z) * (g2.x - g0.x)
	if absf(area) < 0.01:
		return
	var turn := signf(area)
	var points := PackedVector3Array([a, b, c])
	for edge in [[g0, g1], [g1, g2], [g2, g0]]:
		points = _cut(points, edge[0], edge[1], turn)
		if points.is_empty():
			return
	var lowest := INF
	var highest := -INF
	var at := Vector3.ZERO
	var inside := false
	for p in points:
		# Height of the road under the point, on this road triangle's own plane.
		var u := ((p.x - g0.x) * (g2.z - g0.z) - (p.z - g0.z) * (g2.x - g0.x)) / area
		var v := ((g1.x - g0.x) * (p.z - g0.z) - (g1.z - g0.z) * (p.x - g0.x)) / area
		var over := p.y - (g0.y + u * (g1.y - g0.y) + v * (g2.y - g0.y))
		lowest = minf(lowest, over)
		highest = maxf(highest, over)
		if over > LOW and over < HIGH and over < allowed_from:
			inside = true
			at = p
	if not inside and lowest <= LOW and highest >= HIGH:
		inside = true
		at = points[0]
	if inside:
		var i := _sample[index]
		var s := i * _track.step
		var key := "%s near s %d" % [what, int(s / 20.0) * 20]
		if not _hits.has(key):
			_hits[key] = {"count": 0, "lateral": _track.lateral(at, i), "over": at.y - _track.pos[i].y, "half": _track.half(i)}
		_hits[key]["count"] += 1

func _mesh(mesh: Mesh, tr: Transform3D, what: String, allowed_from: float) -> void:
	if mesh == null:
		return
	var box := tr * mesh.get_aabb()
	if not _near_road(box.position, box.end):
		return
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		var moved := tr * vertices
		if indices != null and not (indices as PackedInt32Array).is_empty():
			var list: PackedInt32Array = indices
			for k in range(0, list.size() - 2, 3):
				_triangle(moved[list[k]], moved[list[k + 1]], moved[list[k + 2]], what, allowed_from)
		else:
			for k in range(0, moved.size() - 2, 3):
				_triangle(moved[k], moved[k + 1], moved[k + 2], what, allowed_from)

## Which builder a node belongs to, for the report.
func _owner_of(node: Node) -> String:
	var parts: Array[String] = []
	var n := node
	while n != null and n != _track:
		var script: Script = n.get_script()
		if script != null and script.get_global_name() != &"":
			parts.push_front(String(script.get_global_name()))
		elif not String(n.name).begins_with("@"):
			parts.push_front(String(n.name))
		n = n.get_parent()
	return "/".join(parts)

func _scan(node: Node, unmoved: bool) -> void:
	# A deck carried over another part of the lap is meant to be there, from 3 m up.
	var allowed_from := 3.0 if node.has_meta("overpass") else INF
	if node is MultiMeshInstance3D:
		var mm := (node as MultiMeshInstance3D).multimesh
		var base := (node as Node3D).global_transform
		var what := "%s (instances of %s)" % [_owner_of(node), str((mm.mesh.get_aabb().size if mm.mesh else Vector3.ZERO).snappedf(0.1))]
		for k in mm.instance_count:
			var tr := mm.get_instance_transform(k)
			if tr != Transform3D.IDENTITY:
				unmoved = false
			_mesh(mm.mesh, base * tr, what, allowed_from)
	elif node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var what := "%s (mesh %s)" % [_owner_of(node), str((mi.mesh.get_aabb().size if mi.mesh else Vector3.ZERO).snappedf(0.1))]
		_mesh(mi.mesh, mi.global_transform, what, allowed_from)
	elif node is Label3D:
		var l := node as Label3D
		var box := l.get_aabb()
		var a := l.global_transform * box.position
		var b := l.global_transform * Vector3(box.end.x, box.position.y, box.position.z)
		var c := l.global_transform * box.end
		var d := l.global_transform * Vector3(box.position.x, box.end.y, box.position.z)
		_triangle(a, b, c, "label " + l.text, INF)
		_triangle(a, c, d, "label " + l.text, INF)
	for child in node.get_children():
		_scan(child, unmoved)

## The car's flank stops where the wall is drawn, between the samples too.
func _walls() -> void:
	var worst := 0.0
	var where := ""
	var s := 0.0
	while s < _track.length:
		for side: float in [-1.0, 1.0]:
			if _track.pit_u(s) < TrackGenerator.PIT_LENGTH and side == _track.pit_side:
				continue
			var drawn := _track.wall_at(s, side)
			var p := _track.point_at(s, side * (drawn - 1.5))
			var i := _track.nearest_index(p, _track.index_at(s))
			var limits := _track.lateral_limits(i, side * (drawn - 1.5), s)
			var stops := (limits.y if side > 0.0 else -limits.x) + 0.95
			if absf(stops - drawn) > worst:
				worst = absf(stops - drawn)
				where = "s %d side %d: drawn %.2f, stops %.2f" % [int(s), int(side), drawn, stops]
		s += 1.0
	_check(worst <= 0.1, "wall struck where it is drawn (worst %.2f m%s)" % [worst, "" if worst <= 0.1 else ", " + where])
	# The pit wall is 0.32 m thick: the flank meets its face, not its middle.
	var u := TrackGenerator.PIT_TAPER + 8.0
	var limits_track := _track.lateral_limits(_track.index_at(_track.pit_s(u)), _track.pit_side * (_track.half_width - 1.0), _track.pit_s(u))
	var flank := (limits_track.y if _track.pit_side > 0.0 else -limits_track.x) + 0.95
	var face := _track.half_width + TrackGenerator.PIT_WALL_OFFSET - 0.16
	_check(absf(flank - face) <= 0.1, "pit wall struck at its face (%.2f, face %.2f)" % [flank, face])

func _run() -> void:
	Settings.save_path = "user://clearance_test.cfg"
	Settings.use_default_assists()
	Settings.preset = 4
	Settings.gfx = Settings.PRESETS[4].duplicate()
	var tracks: Array = Array(OS.get_cmdline_user_args()).map(func(v: String) -> int: return int(v))
	if tracks.is_empty():
		tracks = range(TracksData.TRACKS.size())
	for index: int in tracks:
		_track = TrackGenerator.new()
		add_child(_track)
		_track.build(index)
		var panels := FlagPanels.new()
		_track.add_child(panels)
		panels.build(_track)
		await get_tree().process_frame
		await get_tree().process_frame
		_build_corridor()
		_hits.clear()
		_scanned = 0
		_scan(_track, true)
		var id: String = _track.data["id"]
		print(id)
		_check(_scanned > 100000, "%d triangles looked at" % _scanned)
		var keys := _hits.keys()
		keys.sort_custom(func(a: String, b: String) -> bool: return _hits[a]["count"] > _hits[b]["count"])
		for key: String in keys.slice(0, 40):
			var hit: Dictionary = _hits[key]
			print("       %s: lateral %.2f of half %.2f, %.2f m up, %d triangles" % [key, hit["lateral"], hit["half"], hit["over"], hit["count"]])
		_check(_hits.is_empty(), "%s: nothing over the road or kerbs (%d places)" % [id, _hits.size()])
		_walls()
		_track.free()
		await get_tree().process_frame
	print("CLEARANCE TEST: %d failure(s)" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)
