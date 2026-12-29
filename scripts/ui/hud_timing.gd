class_name HudTiming
extends HudCard
## Full HUD: running lap, best lap and the three sectors.  The same card, one line high,
## flashes up a sector time as it is set on the simple HUD.

var lines: Array = []            # [left text, right text] pairs

func setup() -> void:
	slide = Vector2(-48, 0)

func refresh(delta: float, show_lines: Array) -> void:
	wanted = not show_lines.is_empty()
	if wanted:
		lines = show_lines
		size = Vector2(210, 8 + 22 * lines.size())
	animate(delta)
	if visible:
		queue_redraw()

func _draw() -> void:
	UiKit.slab(self, Rect2(Vector2.ZERO, size), PLATE, 6.0)
	for k in lines.size():
		var y := 21 + 22 * k
		UiKit.write(self, Vector2(10, y), lines[k][0], 15, Color(0.75, 0.78, 0.84), HORIZONTAL_ALIGNMENT_LEFT, 96)
		UiKit.write(self, Vector2(104, y), lines[k][1], 16, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 96)
