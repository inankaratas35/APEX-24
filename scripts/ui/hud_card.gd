class_name HudCard
extends Control
## A part of the HUD that slides in when it is wanted and away when it is not.

const SPEED := 1.0 / 0.2        # in and out in a fifth of a second
const PLATE := Color(0.03, 0.04, 0.06, 0.66)

var car: FormulaCarController
var accent := Color.WHITE
var wanted := false
var shown := 0.0
var home := Vector2.ZERO
var slide := Vector2(48, 0)     # where it comes from

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	modulate.a = 0.0

func animate(delta: float) -> void:
	shown = move_toward(shown, 1.0 if wanted else 0.0, delta * SPEED)
	var eased := smoothstep(0.0, 1.0, shown)
	visible = shown > 0.0
	modulate.a = eased
	position = home + slide * (1.0 - eased)
