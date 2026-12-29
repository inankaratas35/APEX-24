class_name HudPosition
extends HudCard
## Big running position with the field size and the lap; flashes green or red when it changes.

const LAP_X := 188.0             # left edge of the lap column
const BIG := 54
const SMALL := 22

var place := 0
var field := 24
var lap := 1
var laps := 1
var _flash := 0.0
var _gained := false

func setup() -> void:
	size = Vector2(266, 80)
	slide = Vector2(-48, 0)

func refresh(delta: float, new_place: int, new_field: int, new_lap: int, new_laps: int) -> void:
	if place != 0 and new_place != place:
		_flash = 1.0
		_gained = new_place < place
	place = new_place
	field = new_field
	lap = new_lap
	laps = new_laps
	_flash = maxf(_flash - delta, 0.0)
	animate(delta)
	queue_redraw()

func _place_width() -> float:
	return UiKit.font().get_string_size("P%d" % place, HORIZONTAL_ALIGNMENT_LEFT, -1, BIG).x

## Where the "P12 /24" block ends.
func place_end() -> float:
	return 22.0 + _place_width() + UiKit.font().get_string_size("/%d" % field, HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL).x

func _draw() -> void:
	var change := Color(0.2, 0.95, 0.4) if _gained else Color(1.0, 0.2, 0.15)
	UiKit.slab(self, Rect2(0, 0, size.x, size.y), PLATE.lerp(Color(change, 0.85), _flash))
	draw_rect(Rect2(12, 0, size.x - 12, 3), accent)
	var big := "P%d" % place
	var lift := -6.0 * _flash * (1.0 if _gained else -1.0)
	UiKit.write(self, Vector2(16, 62 + lift), big, BIG)
	UiKit.write(self, Vector2(22 + _place_width(), 62), "/%d" % field, SMALL, Color(0.75, 0.78, 0.84))
	UiKit.write(self, Vector2(LAP_X, 30), Loc.t("lap"), 15, Color(0.75, 0.78, 0.84))
	UiKit.write(self, Vector2(LAP_X, 62), "%d/%d" % [lap, laps], 28, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, size.x - LAP_X - 8)
