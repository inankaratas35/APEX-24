extends Node
## The circuits are real size and drivable: official length, no kinks, road width, direction,
## no part of the lap running into another one except Suzuka's bridge.
##   godot --headless --path . res://tools/track_test.tscn

## id -> [official metres, turns counter-clockwise, narrowest width, widest width, real laps, lap seconds]
const EXPECTED := {
	"monte_azur": [3337.0, false, 9.0, 12.5, 78, 74.0],
	"schwarzwald": [4574.0, false, 12.0, 15.0, 67, 76.0],
	"al_sahra": [5412.0, false, 12.0, 15.0, 57, 93.0],
	"kyoto": [5807.0, false, 12.0, 15.0, 53, 92.0],
	"alps": [4318.0, false, 12.0, 15.0, 71, 67.0],
	"strada": [5793.0, false, 12.0, 15.0, 53, 82.0],
	"neo_tokyo": [4928.0, true, 12.0, 15.0, 62, 95.0],
	"canyon": [5514.0, true, 12.0, 15.0, 56, 97.0],
	"moorland": [5891.0, false, 12.0, 15.0, 52, 89.0],
	"serra": [4309.0, true, 12.0, 15.0, 71, 72.0],
}

var failures := 0

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	if not ok:
		failures += 1

func _ready() -> void:
	for index in TracksData.TRACKS.size():
		_track(index)
	_surfaces()
	print("track_test: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)

func _track(index: int) -> void:
	var started := Time.get_ticks_msec()
	var t := TrackGenerator.new()
	add_child(t)
	t.build(index, false)
	if t.count == 0:
		_check(false, "track %d builds" % index)
		return
	var id: String = t.data["id"]
	var want: Array = EXPECTED[id]
	print("%s: %.0f m, %d samples, built in %d ms" % [id, t.length, t.count, Time.get_ticks_msec() - started])
	_check(absf(t.length - want[0]) / float(want[0]) < 0.01, "length within 1%% of %.0f m" % want[0])
	_check(int(t.data.get("laps_real", 0)) == want[4] and is_equal_approx(float(t.data.get("lap_time", 0.0)), want[5]), "real laps and target lap time")

	var kink := 0.0
	var narrow := INF
	var wide := 0.0
	var area := 0.0
	for i in t.count:
		var j := (i + 1) % t.count
		kink = maxf(kink, Vector2(t.tangent[i].x, t.tangent[i].z).angle_to(Vector2(t.tangent[j].x, t.tangent[j].z)))
		kink = maxf(kink, -Vector2(t.tangent[i].x, t.tangent[i].z).angle_to(Vector2(t.tangent[j].x, t.tangent[j].z)))
		var width := t.half(i) * 2.0
		narrow = minf(narrow, width)
		wide = maxf(wide, width)
		area += t.pos[i].x * -t.pos[j].z - t.pos[j].x * -t.pos[i].z
	_check(kink < 0.45, "no kinks: worst turn between samples %.2f rad" % kink)
	_check(narrow >= want[2] - 0.05 and wide <= want[3] + 0.05, "width %.1f - %.1f m" % [narrow, wide])
	if id == "monte_azur":
		_check(narrow <= 10.0, "Monaco narrows to %.1f m" % narrow)
	_check((area > 0.0) == want[1], "runs %s" % ("counter-clockwise" if want[1] else "clockwise"))

	# Another part of the lap within touching distance must be well above or below.
	var overlaps := 0
	var crossings := 0
	for i in range(0, t.count, 2):
		for j in t.samples_near(t.pos[i], 20.0):
			if t.arc_distance(i, j) < 80.0:
				continue
			var flat := Vector2(t.pos[i].x - t.pos[j].x, t.pos[i].z - t.pos[j].z).length()
			if flat < 2.0:
				crossings += 1
			if flat < t.half(i) + t.half(j) and absf(t.pos[i].y - t.pos[j].y) < 4.5:
				overlaps += 1
	_check(overlaps == 0, "no part of the lap runs into another (%d samples)" % overlaps)
	if id == "kyoto":
		_check(crossings > 0, "the figure of eight crosses itself on a bridge")

	var first: Dictionary = {}
	for corner in t.corners:
		if first.is_empty() or float(corner["start_s"]) < float(first["start_s"]):
			first = corner
	_check(float(first["start_s"]) > 100.0, "the grid has a run to turn one (%.0f m)" % float(first["start_s"]))
	var bend := 0.0
	for slot in 24:
		bend = maxf(bend, absf(t.curvature[t.index_at(t.grid_slot(slot)["s"])]))
	_check(bend < 0.008, "the grid is on a straight (tightest radius %.0f m)" % (1.0 / maxf(bend, 0.0001)))
	t.free()

## Metres a car loses coasting for a second at 60 m/s with its wheels `beyond` the road edge.
func _coast(t: TrackGenerator, i: int, side: float, beyond: float) -> float:
	var car := FormulaCarController.new()
	add_child(car)
	car.setup(0, t, true, false)
	car.place(t.point_at(i * t.step, side * (t.half(i) + beyond)), t.yaw_at(i * t.step))
	car.vx = 60.0
	for n in 30:
		car.step(1.0 / 60.0)
	var lost := 60.0 - car.speed()
	car.free()
	return lost

## A stretch of 120 m with the given run-off and room to run on it: [sample, side] or [].
func _stretch(t: TrackGenerator, kind: int) -> Array:
	for i in range(0, t.count, 5):
		for side in [-1.0, 1.0]:
			var walls := t.wall_left if side < 0.0 else t.wall_right
			var kinds := t.runoff_left if side < 0.0 else t.runoff_right
			var ok := true
			var room := 8.0 if kind == TrackGenerator.Runoff.GRASS else 12.0
			for n in 12:
				var j := (i + n) % t.count
				ok = ok and int(kinds[j]) == kind and walls[j] > t.half(j) + room and absf(t.curvature[j]) < 0.006 and not t.near_pit(t.pos[j], 30.0)
			if ok:
				return [i, side]
	return []

func _surfaces() -> void:
	var gravel_track := TrackGenerator.new()
	add_child(gravel_track)
	gravel_track.build(0, false)     # gravel traps
	var tarmac_track := TrackGenerator.new()
	add_child(tarmac_track)
	tarmac_track.build(2, false)     # tarmac run-off
	var grass := _stretch(gravel_track, TrackGenerator.Runoff.GRASS)
	var gravel := _stretch(gravel_track, TrackGenerator.Runoff.GRAVEL)
	var tarmac := _stretch(tarmac_track, TrackGenerator.Runoff.TARMAC)
	_check(not grass.is_empty() and not gravel.is_empty() and not tarmac.is_empty(), "grass, gravel and tarmac run-offs exist")
	if grass.is_empty() or gravel.is_empty() or tarmac.is_empty():
		return
	var on_grass := _coast(gravel_track, grass[0], grass[1], 5.0)
	var in_gravel := _coast(gravel_track, gravel[0], gravel[1], 7.0)
	var on_tarmac := _coast(tarmac_track, tarmac[0], tarmac[1], 7.0)
	print("  coasting from 60 m/s loses: tarmac %.1f, grass %.1f, gravel %.1f m/s" % [on_tarmac, on_grass, in_gravel])
	_check(in_gravel > on_grass + 1.0 and on_grass > on_tarmac + 0.5, "gravel slows most, tarmac least")
	_check(gravel_track.runoff_at(gravel[0], gravel[1] * (gravel_track.half(gravel[0]) + 2.0)) == TrackGenerator.Runoff.TARMAC, "a tarmac strip parts the kerb from the gravel")
