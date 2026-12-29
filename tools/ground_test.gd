extends Node
## Tarmac, grass and the racing-line blocks: tiling textures, rubber where cars go, a faded
## textured verge with short grass beside the road and nowhere on it.
##   godot --headless --path . res://tools/ground_test.tscn

var _failures := 0

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	_failures += 0 if ok else 1

## How much rougher the wrap-around edge of a texture is than its inside (1 = seamless).
func _seam(image: Image) -> float:
	var size := image.get_width()
	var edge := 0.0
	var inside := 0.0
	for k in size:
		edge += absf(image.get_pixel(0, k).r - image.get_pixel(size - 1, k).r) + absf(image.get_pixel(k, 0).g - image.get_pixel(k, size - 1).g)
		inside += absf(image.get_pixel(size / 2, k).r - image.get_pixel(size / 2 - 1, k).r) + absf(image.get_pixel(k, size / 2).g - image.get_pixel(k, size / 2 - 1).g)
	return edge / maxf(inside, 0.001)

func _meshes(root: Node, shader: String) -> Array:
	return root.find_children("*", "MeshInstance3D", true, false).filter(func(n: MeshInstance3D) -> bool:
		var m := n.mesh.surface_get_material(0) as ShaderMaterial
		return m != null and m.shader.resource_path.ends_with(shader))

func _run() -> void:
	Settings.save_path = "user://ground_test.cfg"
	Settings.use_default_assists()
	Settings.preset = 3
	Settings.gfx = Settings.PRESETS[3].duplicate()

	for kind in ["asphalt", "ground"]:
		var seam := _seam(TextureFactory.normal_map(kind).get_image())
		_check(seam < 1.6, "%s normal map tiles without a seam (%.2f)" % [kind, seam])

	var track := TrackGenerator.new()
	add_child(track)
	track.build(0)

	var lines := {}
	var rubber := 0
	var vertices := 0
	for mi: MeshInstance3D in _meshes(track, "asphalt.gdshader"):
		var colors: Variant = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		if colors == null:
			continue
		for c: Color in colors:
			lines[snappedf(c.g, 0.02)] = true
			rubber += 1 if c.r > 0.5 else 0
			vertices += 1
	_check(lines.size() > 8, "the tarmac knows where the racing line runs (%d offsets)" % lines.size())
	_check(rubber > vertices / 50 and rubber < vertices / 2, "heavy rubber only in braking zones (%d of %d)" % [rubber, vertices])
	_check(_meshes(track, "ground.gdshader").size() > 4, "verges and terrain are textured ground")

	var scenery: SceneryBuilder = track.get_children().filter(func(n: Node) -> bool: return n is SceneryBuilder)[0]
	var verge: VergeGrass = scenery.verge
	var chunks := verge.get_children()
	_check(chunks.size() > 20, "short grass beside the road, in %d chunks" % chunks.size())
	var sampled := 0
	var bad := 0
	var total := 0
	for chunk: MultiMeshInstance3D in chunks:
		total += chunk.multimesh.instance_count
	var from := 0.0
	while from < track.length:
		for side in [-1.0, 1.0]:
			var places := verge.spots(from, side)
			for k in range(0, places.size(), 97):
				var at := places[k].origin
				var i := track.nearest_index(at, -1)
				var lat := track.lateral(at, i)
				sampled += 1
				if absf(lat) < track.half_width + 0.1 or (track.pit_u(i * track.step) < TrackGenerator.PIT_LENGTH and lat * track.pit_side > 0.0):
					bad += 1
		from += VergeGrass.CHUNK
	_check(total > 5000 and total < 120000, "%d tufts" % total)
	_check(sampled > 50 and bad == 0, "none on the road or in the pit lane (%d of %d sampled)" % [bad, sampled])
	var first: MultiMeshInstance3D = chunks[0]
	_check(first.visibility_range_end > 20.0 and first.visibility_range_end < 130.0, "drawn only up close (%.0f m)" % first.visibility_range_end)
	var high: int = first.multimesh.visible_instance_count
	Settings.gfx = Settings.PRESETS[2].duplicate()
	scenery.apply_graphics()
	_check(first.multimesh.visible_instance_count < high and first.multimesh.visible_instance_count > 0, "Medium draws fewer (%d, High %d)" % [first.multimesh.visible_instance_count, high])
	Settings.gfx = Settings.PRESETS[0].duplicate()
	scenery.apply_graphics()
	_check(not verge.visible, "Low draws none")

	var grass := scenery._ground_color()
	_check(grass.s < 0.55, "grass is a faded green (saturation %.2f)" % grass.s)

	var line := RacingLineRenderer.new()
	line.build(track)
	var size := line.multimesh.mesh.get_aabb().size
	_check(size.y < 0.01 and size.x < 1.6 and size.z < line.spacing * 0.7, "the guide is flat blocks with gaps (%.1f x %.1f, every %.1f m)" % [size.x, size.z, line.spacing])
	_check(RacingLineRenderer.OPACITY > 0.3 and RacingLineRenderer.OPACITY < 0.7, "the road shows through them")
	line.free()

	print("GROUND TEST: %d failure(s)" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)
