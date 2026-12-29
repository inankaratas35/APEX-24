class_name TurnIndicator
extends Control
## Rally-style warning of the next corner: which way, how sharp, how far.

const REACH := 140.0
const SHRINK := 0.6                 # drawn on a 140 x 132 board, shown smaller

var race: Node
var corner: Dictionary = {}

func setup(race_node: Node) -> void:
	race = race_node
	custom_minimum_size = Vector2(140, 132) * SHRINK
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func refresh() -> void:
	var car: FormulaCarController = race.local_car()
	corner = race.track.next_corner(car.s, REACH) if Settings.turn_icon and car.pit_state == PitSystem.State.NONE else {}
	visible = not corner.is_empty()
	queue_redraw()

func _draw() -> void:
	if corner.is_empty():
		return
	var color := Color(1.0, 0.16, 0.12) if int(corner["level"]) == TrackGenerator.SHARP else Color(1.0, 0.82, 0.05)
	var board := Vector2(140, 132)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * SHRINK)
	UiKit.slab(self, Rect2(Vector2.ZERO, board), HudCard.PLATE, 16.0)
	var d := float(corner["dir"])
	# A road that goes up and bends away; the harder the corner, the further it bends.
	var bend := deg_to_rad(clampf(rad_to_deg(float(corner["angle"])), 45.0, 135.0))
	var base := Vector2(board.x * 0.5 - d * 24.0, 92.0)
	var points := PackedVector2Array([base, base + Vector2(0, -28)])
	var centre := base + Vector2(d * 26.0, -28)
	for k in range(1, 9):
		var a := bend * k / 8.0
		points.append(centre + Vector2(-d * cos(a) * 26.0, -sin(a) * 26.0))
	var heading := Vector2(d * sin(bend), -cos(bend))
	var end := points[points.size() - 1] + heading * 14.0
	points.append(end)
	draw_polyline(points, color, 12.0, true)
	var side := heading.orthogonal()
	draw_colored_polygon(PackedVector2Array([end + heading * 20.0, end + side * 15.0, end - side * 15.0]), color)
	var metres := int(corner["distance"])
	var text := "%d m" % (int(round(metres / 10.0)) * 10) if metres > 4 else "●"
	UiKit.write(self, Vector2(0, 124), text, 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, board.x)
