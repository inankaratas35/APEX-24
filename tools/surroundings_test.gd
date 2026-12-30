extends Node
## Every other circuit sits in its own country: a horizon instead of a world's edge,
## and the things that place is known for, none of them in the road.
##   godot --headless --path . res://tools/surroundings_test.tscn

# id: [metres the horizon must stand above the circuit, [features it must have]]
const WANT := {
	"schwarzwald": [60.0, ["far_woods", "stadium"]],
	"al_sahra": [15.0, ["floodlights", "tents", "oasis"]],
	"kyoto": [80.0, ["ferris_wheel", "pagoda", "far_woods"]],
	"alps": [220.0, ["chalets", "flowers", "far_woods"]],
	"strada": [25.0, ["old_trees", "old_banking", "far_woods"]],
	"neo_tokyo": [60.0, ["skyline", "bay", "ferris_wheel"]],
	"canyon": [70.0, ["mesas", "tower"]],
	"moorland": [10.0, ["grandstands", "hangars", "camp"]],
	"serra": [60.0, ["houses", "lake", "far_woods"]],
}

var failures := 0

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

func _run() -> void:
	for k in TracksData.TRACKS.size():
		var id := String(TracksData.TRACKS[k]["id"])
		if not WANT.has(id):
			continue
		var t := TrackGenerator.new()
		add_child(t)
		var started := Time.get_ticks_msec()
		t.build(k, true)
		var took := (Time.get_ticks_msec() - started) / 1000.0
		var scenery: SceneryBuilder = t.find_children("*", "SceneryBuilder", true, false)[0]
		var land: Landscape = scenery.landscape
		print("-- ", id)
		_check(land != null, "has a landscape of its own")
		if land == null:
			t.free()
			continue
		var road := 0.0
		for p: Vector3 in t.pos:
			road += p.y
		road /= t.count
		# All the way round, out past where the near ground stops.
		var low := 0
		var top := -INF
		for i in 36:
			var dir := Vector2.from_angle(TAU * i / 36.0)
			var highest := -INF
			for r in range(1, 30):
				var at := Vector2(t.bounds.get_center().x, t.bounds.get_center().z) + dir * (maxf(t.bounds.size.x, t.bounds.size.z) * 0.5 + r * 55.0)
				highest = maxf(highest, land.far_height(at.x, at.y) - road)
			top = maxf(top, highest)
			low += 1 if highest < float(WANT[id][0]) * 0.25 else 0
		_check(top >= float(WANT[id][0]) and low <= 8, "a horizon all round (%.0f m, %d gaps)" % [top, low])
		var missing: Array = (WANT[id][1] as Array).filter(func(name: String) -> bool: return int(land.features.get(name, 0)) <= 0)
		_check(missing.is_empty(), "%s (missing %s)" % [", ".join(WANT[id][1]), missing])
		var in_road := 0
		for f: Dictionary in land.footprints:
			var at: Vector3 = f["pos"]
			var reach: float = f["radius"]
			if t.clearance(at, t.half_width + reach + 2.0) < t.half_width + reach or t.near_pit(at, reach):
				in_road += 1
		_check(land.footprints.size() > 0 and in_road == 0, "nothing in the road or the pits (%d of %d)" % [in_road, land.footprints.size()])
		_check(took < 20.0, "loads in under 20 s (%.1f s)" % took)
		t.free()
	print("SURROUNDINGS TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)
