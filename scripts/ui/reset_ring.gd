class_name ResetRing
extends Control
## The ring that fills while the back-to-track button is held, and the wait for a gap.

const RADIUS := 34.0

var _amount := 0.0
var _waiting := false
var _label: Label

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(520, 116)
	visible = false
	_label = UiKit.label("", 18)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(0, RADIUS * 2.0 + 14.0)
	_label.size = Vector2(520, 28)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	add_child(_label)

func show_state(amount: float, waiting: bool) -> void:
	_amount = amount
	_waiting = waiting
	visible = amount > 0.0 or waiting
	if not visible:
		return
	_label.text = Loc.t("reset_waiting" if waiting else "reset_hold")
	queue_redraw()

func _draw() -> void:
	var centre := Vector2(size.x * 0.5, RADIUS + 6.0)
	draw_circle(centre, RADIUS + 6.0, Color(0.03, 0.04, 0.06, 0.66))
	draw_arc(centre, RADIUS, 0.0, TAU, 48, Color(1, 1, 1, 0.18), 7.0, true)
	var fill := 1.0 if _waiting else _amount
	draw_arc(centre, RADIUS, -PI * 0.5, -PI * 0.5 + TAU * fill, 48, Color(0.45, 0.85, 1.0) if _waiting else Color(1.0, 0.82, 0.1), 7.0, true)
