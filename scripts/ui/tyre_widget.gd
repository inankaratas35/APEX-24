class_name TyreWidget
extends Control
## Tyre icon with compound letter, remaining-life bar and temperature.

var car: FormulaCarController

func setup(player: FormulaCarController) -> void:
	car = player
	custom_minimum_size = Vector2(296, 46)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var tyres := car.tyres
	var colour := TireSet.COLORS[tyres.compound]
	var font := ThemeDB.fallback_font
	draw_circle(Vector2(23, 23), 21.0, Color(0.02, 0.02, 0.025))
	draw_arc(Vector2(23, 23), 15.5, 0.0, TAU, 32, colour, 4.0, true)
	draw_string(font, Vector2(12, 30), TireSet.LETTERS[tyres.compound], HORIZONTAL_ALIGNMENT_CENTER, 22, 20, Color.WHITE)
	var wear_colour := Color(0.2, 0.9, 0.35) if tyres.wear < 0.45 else (Color(1.0, 0.78, 0.1) if tyres.wear < TireSet.CRITICAL_WEAR else Color(1.0, 0.2, 0.15))
	draw_string(font, Vector2(54, 16), "%s %d%%" % [Loc.t("wear"), int(round(tyres.wear * 100.0))], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.85, 0.87, 0.9))
	draw_rect(Rect2(54, 23, 236, 9), Color(0.12, 0.13, 0.16))
	draw_rect(Rect2(54, 23, 236.0 * (1.0 - tyres.wear), 9), wear_colour)
	var t := tyres.temperature
	var temp_colour := Color(0.3, 0.6, 1.0) if t < 0.85 else (Color(0.25, 0.9, 0.4) if t < 1.12 else Color(1.0, 0.35, 0.15))
	draw_string(font, Vector2(54, 45), "%d°C" % int(round(t * 95.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, temp_colour)
