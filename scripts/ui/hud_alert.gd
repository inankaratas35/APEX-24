class_name HudAlert
extends HudCard
## The one place for big messages.  The HUD hands it the most important one of the moment.

var text := ""
var _colour := Color.WHITE

func setup() -> void:
	size = Vector2(440, 60)
	slide = Vector2(0, -24)

func refresh(delta: float, message: String, colour: Color) -> void:
	wanted = message != ""
	if wanted:
		text = message
		_colour = colour
	elif shown <= 0.0:
		text = ""
	animate(delta)
	if visible:
		queue_redraw()

## What is being said right now; empty when nothing is.
func current() -> String:
	return text if wanted else ""

func _draw() -> void:
	var lines := text.split("\n")
	var height := 40.0 if lines.size() == 1 else 60.0
	UiKit.slab(self, Rect2(0, 0, size.x, height), PLATE)
	draw_rect(Rect2(12, 0, size.x - 12, 3), _colour)
	UiKit.write(self, Vector2(14, 29), lines[0], 25, _colour.lerp(Color.WHITE, 0.45), HORIZONTAL_ALIGNMENT_CENTER, size.x - 28)
	if lines.size() > 1:
		UiKit.write(self, Vector2(14, 52), lines[1], 16, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x - 28)
