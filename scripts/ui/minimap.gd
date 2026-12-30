class_name Minimap
extends Control
## Vector track outline with one coloured dot per car.

var track: TrackGenerator
var cars: Array = []
var local_index := 0
var _outline := PackedVector2Array()
var _pit := PackedVector2Array()
var _colours: Array[Color] = []      # looked up once: designs do not change mid-race
var _scale := 1.0
var _origin := Vector2.ZERO
var everyone := false               # full HUD: the whole field, not just those close by
var accent := Color.WHITE
var control: RaceControl
const NEARBY := 220.0               # metres along the lap

func setup(generator: TrackGenerator, car_list: Array, local: int) -> void:
	track = generator
	cars = car_list
	local_index = local
	_colours.clear()
	for car: FormulaCarController in cars:
		_colours.append(GameState.colour_of(car.driver_index))
	custom_minimum_size = Vector2(220, 180)
	size = custom_minimum_size
	var b := track.bounds
	_scale = minf((size.x - 24.0) / maxf(b.size.x, 1.0), (size.y - 24.0) / maxf(b.size.z, 1.0))
	_origin = size * 0.5 - Vector2(b.get_center().x, b.get_center().z) * _scale
	_outline.clear()
	for i in range(0, track.count, 3):
		_outline.append(_map(track.pos[i]))
	_outline.append(_outline[0])
	# The pit lane runs a few metres from the road: push it clear so it shows at this scale.
	_pit.clear()
	var u := 0.0
	while u <= TrackGenerator.PIT_LENGTH:
		var i := track.index_at(track.pit_start + u)
		var away := Vector2(track.right[i].x, track.right[i].z).normalized() * track.pit_side
		var open := clampf(minf(u / TrackGenerator.PIT_TAPER, (TrackGenerator.PIT_LENGTH - u) / TrackGenerator.PIT_EXIT_TAPER), 0.0, 1.0)
		_pit.append(_map(track.pos[i]) + away * 9.0 * open)
		u += 10.0

func _map(p: Vector3) -> Vector2:
	return _origin + Vector2(p.x, p.z) * _scale

func _draw() -> void:
	if track == null:
		return
	draw_polyline(_outline, Color(0, 0, 0, 0.45), 5.0, true)
	draw_polyline(_outline, Color(0.92, 0.92, 0.95, 0.9), 2.0, true)
	# Flagged sectors are painted over the outline.
	if control != null:
		for sector in 3:
			if control.flags[sector] == RaceControl.Flag.NONE and control.phase == RaceControl.Phase.GREEN:
				continue
			var from := _outline.size() * sector / 3
			var to := mini(_outline.size() * (sector + 1) / 3 + 1, _outline.size())
			draw_polyline(_outline.slice(from, to), Color(1.0, 0.82, 0.05), 3.5, true)
		if control.safety_car.active:
			draw_circle(_map(track.point_at(control.safety_car.s, control.safety_car.lateral)), 5.0, Color(1.0, 0.55, 0.0))
	draw_circle(_map(track.pos[0]), 4.0, UiKit.RED)
	draw_polyline(_pit, Color(0, 0, 0, 0.5), 4.0, true)
	draw_polyline(_pit, Color(0.1, 0.9, 1.0), 2.0, true)
	var mid := _pit[_pit.size() / 2]
	var away := (mid - _map(track.pos[track.index_at(track.pit_start + TrackGenerator.PIT_LENGTH * 0.5)])).normalized()
	var at := (mid + away * 17.0 + Vector2(-13.0, 5.0)).clamp(Vector2(2, 14), size - Vector2(30, 4))
	var font := get_theme_default_font()
	draw_string_outline(font, at, "PIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color.BLACK)
	draw_string(font, at, "PIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.3, 0.95, 1.0))
	var mine: FormulaCarController = cars[local_index]
	for i in cars.size():
		var apart := absf(wrapf(cars[i].s - mine.s, -track.length * 0.5, track.length * 0.5))
		if i != local_index and (everyone or apart < NEARBY):
			draw_circle(_map(cars[i].position), 3.5, _colours[i])
	var me := _map(mine.position)
	draw_circle(me, 7.5, Color.WHITE)
	draw_circle(me, 5.5, accent)
