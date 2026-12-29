class_name Standings
extends HudCard
## Timing tower: you and two either side, or the whole field at the press of a key.

const WIDTH := 210.0

var full := false
var _order: Array = []
var _rows: Array = []
var _texts: Array = []           # [code, colour, gap] per row shown
var _local := 0
var _codes: Array[String] = []   # per car, fixed for the race
var _colours: Array[Color] = []

func setup(cars: Array, local: int) -> void:
	_local = local
	slide = Vector2(-48, 0)
	for car: FormulaCarController in cars:
		_codes.append(GameState.code_of(car.driver_index))
		_colours.append(GameState.colour_of(car.driver_index))

## Indices into the running order of the rows on screen.
func rows() -> Array:
	return _rows

func row_height() -> float:
	return 20.0 if full else 26.0

func refresh(delta: float, director: RaceDirector, cars: Array) -> void:
	_order = director.order()
	var me := _order.find(_local)
	if full:
		_rows = range(_order.size())
	else:
		var first := clampi(me - 2, 0, maxi(_order.size() - 5, 0))
		_rows = range(first, mini(first + 5, _order.size()))
	_texts.clear()
	# Near you the gap is to you; in the full list it is to the leader.
	var reference: int = _order[0] if full else _local
	var pace := maxf(cars[reference].speed(), 40.0)
	for rank: int in _rows:
		var i: int = _order[rank]
		var gap := (director.progress(reference) - director.progress(i)) / pace
		var text := "" if i == reference else "%+.1f" % gap
		_texts.append([_codes[i], _colours[i], text])
	size = Vector2(WIDTH, _rows.size() * row_height())
	animate(delta)
	queue_redraw()

func _draw() -> void:
	var height := row_height()
	var text := 15 if full else 18
	for k in _rows.size():
		var y := k * height
		var mine: bool = _order[_rows[k]] == _local
		UiKit.slab(self, Rect2(0, y + 1, WIDTH, height - 2), Color(accent, 0.55) if mine else PLATE, 6.0)
		var base := y + height - (5.0 if full else 7.0)
		UiKit.write(self, Vector2(8, base), str(_rows[k] + 1), text, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 26)
		draw_colored_polygon(PackedVector2Array([Vector2(44, y + 4), Vector2(49, y + 4), Vector2(46, y + height - 4), Vector2(41, y + height - 4)]), _texts[k][1])
		UiKit.write(self, Vector2(56, base), _texts[k][0], text)
		UiKit.write(self, Vector2(122, base), _texts[k][2], text, Color(0.82, 0.85, 0.9), HORIZONTAL_ALIGNMENT_RIGHT, 78)
