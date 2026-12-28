class_name Minimap
extends Control
## Vector track outline with one coloured dot per car.

var track: TrackGenerator
var cars: Array = []
var local_index := 0
var _outline := PackedVector2Array()
var _scale := 1.0
var _origin := Vector2.ZERO

func setup(generator: TrackGenerator, car_list: Array, local: int) -> void:
	track = generator
	cars = car_list
	local_index = local
	custom_minimum_size = Vector2(260, 220)
	size = custom_minimum_size
	var b := track.bounds
	_scale = minf((size.x - 24.0) / maxf(b.size.x, 1.0), (size.y - 24.0) / maxf(b.size.z, 1.0))
	_origin = size * 0.5 - Vector2(b.get_center().x, b.get_center().z) * _scale
	_outline.clear()
	for i in range(0, track.count, 3):
		_outline.append(_map(track.pos[i]))
	_outline.append(_outline[0])

func _map(p: Vector3) -> Vector2:
	return _origin + Vector2(p.x, p.z) * _scale

func _draw() -> void:
	if track == null:
		return
	draw_polyline(_outline, Color(0, 0, 0, 0.6), 8.0, true)
	draw_polyline(_outline, Color(0.92, 0.92, 0.95), 3.0, true)
	draw_circle(_map(track.pos[0]), 4.0, UiKit.RED)
	for i in cars.size():
		if i != local_index:
			draw_circle(_map(cars[i].position), 4.0, RosterData.team_of(cars[i].driver_index)["primary"])
	var me := _map(cars[local_index].position)
	draw_circle(me, 7.0, Color.WHITE)
	draw_circle(me, 5.0, RosterData.team_of(cars[local_index].driver_index)["primary"])
