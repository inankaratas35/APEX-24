class_name FlagChip
extends Control
## What is being flown right now, as a little flag with its words beside it.

const CLOTH := Vector2(34, 24)
const COLOURS := {"yellow": Color(1.0, 0.82, 0.05), "double": Color(1.0, 0.82, 0.05), "green": Color(0.1, 0.8, 0.3),
	"red": Color(0.95, 0.1, 0.08), "blue": Color(0.12, 0.42, 1.0), "sc": Color(1.0, 0.6, 0.05), "warn": Color.WHITE, "chequered": Color.WHITE}

var kind := ""
var text := ""
var _clock := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(360, 34)
	size = custom_minimum_size
	visible = false

func show_flag(what: String, words: String, delta: float) -> void:
	visible = what != ""
	if not visible:
		return
	_clock += delta
	kind = what
	text = words
	queue_redraw()

func _draw() -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var left := (size.x - width - CLOTH.x - 24.0) * 0.5
	draw_style_box(UiKit.box(Color(0.04, 0.05, 0.07, 0.86), 6, 0), Rect2(left, 0, width + CLOTH.x + 24.0, 34))
	var cloth := Rect2(Vector2(left + 6.0, 5.0), CLOTH)
	var lit := kind != "yellow" and kind != "double" and kind != "sc" or fmod(_clock, 0.7) < 0.5
	var colour: Color = COLOURS.get(kind, Color.WHITE)
	draw_rect(cloth, colour if lit else colour.darkened(0.7))
	if kind == "double":
		draw_rect(Rect2(cloth.position + Vector2(CLOTH.x * 0.5 - 1.0, 0), Vector2(2.0, CLOTH.y)), Color.BLACK)
	elif kind == "warn":
		draw_colored_polygon(PackedVector2Array([cloth.position + Vector2(0, CLOTH.y), cloth.position + Vector2(CLOTH.x, 0), cloth.end]), Color.BLACK)
	elif kind == "chequered":
		for x in 4:
			for y in 3:
				if (x + y) % 2 == 0:
					draw_rect(Rect2(cloth.position + Vector2(x * CLOTH.x / 4.0, y * CLOTH.y / 3.0), Vector2(CLOTH.x / 4.0, CLOTH.y / 3.0)), Color.BLACK)
	elif kind == "sc":
		draw_string(font, cloth.position + Vector2(6.0, 18.0), "SC", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.BLACK)
	draw_string(font, Vector2(left + CLOTH.x + 16.0, 23.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
