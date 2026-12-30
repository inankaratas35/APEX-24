extends Node
## Trees and trackside: modelled plants in forest clusters with three levels of detail, clear of
## the road, run-offs and pit lane; advert boards, barriers, a bridge, tents, bales and a crowd.
##   godot --headless --path . res://tools/scenery_test.tscn

var _failures := 0

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	_failures += 0 if ok else 1

func _triangles(mesh: Mesh) -> int:
	var arrays := mesh.surface_get_arrays(0)
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	return ((indices as PackedInt32Array).size() if indices != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3

## Lateral distance of `p` from the road centre, and the barrier distance on that side.
func _beside(track: TrackGenerator, p: Vector3) -> Vector2:
	var i := track.nearest_index(p, -1)
	var lat := track.lateral(p, i)
	return Vector2(absf(lat), track.wall_left[i] if lat < 0.0 else track.wall_right[i])

func _run() -> void:
	Settings.save_path = "user://scenery_test.cfg"
	Settings.use_default_assists()
	Settings.preset = 3
	Settings.gfx = Settings.PRESETS[3].duplicate()

	var heights := {}
	for index in TreeLibrary.NAMES.size():
		var near := TreeLibrary.mesh(index, "near")
		var mid := TreeLibrary.mesh(index, "mid")
		var a := _triangles(near)
		var b := _triangles(mid)
		_check(a >= 100 and a <= 2000 and b * 2 < a, "%s: %d triangles near, %d mid" % [TreeLibrary.NAMES[index], a, b])
		heights[snappedf(TreeLibrary.size(index).y, 0.3)] = true
	_check(TreeLibrary.NAMES.size() == 8 and heights.size() >= 5, "eight plants of different heights (%d)" % heights.size())

	var track := TrackGenerator.new()
	add_child(track)
	track.build(0)
	var scenery: SceneryBuilder = track.get_children().filter(func(n: Node) -> bool: return n is SceneryBuilder)[0]

	var spots: Array = scenery.plan_trees()
	var edge := track.half_width + track._runoff_width()
	var bad := 0
	var cells := {}
	for k in spots.size():
		var spot: Dictionary = spots[k]
		var at: Vector3 = (spot["at"] as Transform3D).origin
		if int(spot["kind"]) != 7:
			var cell := Vector2i(floori(at.x / 60.0), floori(at.z / 60.0))
			cells[cell] = int(cells.get(cell, 0)) + 1
		if k % 41 == 0 and (track.clearance(at, edge + 3.0) < edge + 1.5 or track.near_pit(at, 6.0)):
			bad += 1
	_check(spots.size() > 8000, "%d plants" % spots.size())
	_check(bad == 0, "none on the road, run-off or pit lane (%d)" % bad)
	var area := track.bounds.grow(230.0)
	# Only squares well away from the road, where nothing but the planting decides.
	var counts: Array[float] = []
	for x in range(ceili(area.position.x / 60.0), floori(area.end.x / 60.0)):
		for z in range(ceili(area.position.z / 60.0), floori(area.end.z / 60.0)):
			if track.clearance(Vector3(x * 60.0 + 30.0, 0, z * 60.0 + 30.0), 100.0) >= 100.0:
				counts.append(float(cells.get(Vector2i(x, z), 0)))
	var mean := 0.0
	for count in counts:
		mean += count / counts.size()
	var variance := 0.0
	for count in counts:
		variance += pow(count - mean, 2.0) / counts.size()
	_check(variance / mean > 4.0, "trees stand in woods with gaps between (spread %.1f, even scatter is 1)" % (variance / mean))

	var forest: Forest = scenery.forest
	_check(forest.chunks.size() > 40, "forest in %d chunks" % forest.chunks.size())
	var chunk: Dictionary = forest.chunks[0]
	var near: MultiMeshInstance3D = chunk["near"].values()[0]
	var mid: MultiMeshInstance3D = chunk["mid"].values()[0]
	var far: MultiMeshInstance3D = chunk["far"]
	_check(near.visibility_range_end > 40.0 and mid.visibility_range_begin == near.visibility_range_end, "mid model takes over from near at %.0f m" % near.visibility_range_end)
	_check(far.visibility_range_begin == mid.visibility_range_end and far.visibility_range_end > mid.visibility_range_end, "billboard beyond %.0f m, to %.0f m" % [far.visibility_range_begin, far.visibility_range_end])
	var modelled := 0
	for mmi: MultiMeshInstance3D in chunk["near"].values():
		modelled += mmi.multimesh.visible_instance_count
	_check(far.multimesh.visible_instance_count == modelled and modelled > 0, "the same trees at every distance (%d)" % modelled)
	_check(far.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "billboards cast no shadow")

	var trackside: Trackside = scenery.trackside
	for part in ["Boards", "Barriers", "Bridge", "HayBales", "Tents"]:
		_check(trackside.has_node(part), "%s beside the road" % part)
	var inside := 0
	var sampled := 0
	for part in ["Boards", "Barriers", "HayBales", "Tents"]:
		if not trackside.has_node(part):
			continue
		var vertices: PackedVector3Array = (trackside.get_node(part) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for k in range(0, vertices.size(), 61):
			var beside := _beside(track, vertices[k])
			sampled += 1
			# The barrier widens smoothly; a nearest-sample reading is out by up to this.
			if beside.x < beside.y - 0.5:
				inside += 1
	_check(sampled > 50 and inside == 0, "all of it at or behind the barrier (%d of %d inside)" % [inside, sampled])
	if trackside.has_node("Bridge"):
		var deck: AABB = (trackside.get_node("Bridge") as MeshInstance3D).get_meta("deck")
		var road := track.pos[track.nearest_index(deck.get_center(), -1)].y
		_check(deck.position.y - road > 4.5, "the bridge clears the road by %.1f m" % (deck.position.y - road))

	var crowd: Crowd = scenery.crowd
	_check(crowd.people > 500, "%d in the stands" % crowd.people)
	var person := crowd.person_mesh()
	var size := person.get_aabb().size
	_check(size.y > 1.1 and size.y < 2.0 and size.x < 0.8 and _triangles(person) > 40, "people shaped, not boxes (%.1f m, %d triangles)" % [size.y, _triangles(person)])
	var stand_near: MultiMeshInstance3D = crowd.get_child(0)
	var stand_far: MultiMeshInstance3D = crowd.get_child(1)
	_check(stand_near.visibility_range_end > 0.0 and stand_far.visibility_range_begin == stand_near.visibility_range_end, "flat cut-outs beyond %.0f m" % stand_near.visibility_range_end)

	print("SCENERY TEST: %d failure(s)" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)
