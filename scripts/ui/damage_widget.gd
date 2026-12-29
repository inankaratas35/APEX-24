class_name DamageWidget
extends Control
## Top view of the car, each zone coloured by its integrity; zones flash when hit.

var car: FormulaCarController
var _last: Array[float] = []
var _flash: Array[float] = []

func setup(target: FormulaCarController) -> void:
	car = target
	custom_minimum_size = Vector2(92, 168)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in DamageModel.COUNT:
		_last.append(car.damage.zones[i])
		_flash.append(0.0)

static func health_color(health: float) -> Color:
	if health > 0.85:
		return Color(0.15, 0.85, 0.35)
	if health > 0.6:
		return Color(1.0, 0.86, 0.15)
	if health > 0.3:
		return Color(1.0, 0.5, 0.08)
	return Color(0.95, 0.08, 0.08)

func refresh(delta: float) -> void:
	var dirty := false
	for i in DamageModel.COUNT:
		if car.damage.zones[i] < _last[i] - 0.001:
			_flash[i] = 1.6
		dirty = dirty or car.damage.zones[i] != _last[i] or _flash[i] > 0.0
		_last[i] = car.damage.zones[i]
		_flash[i] = maxf(_flash[i] - delta, 0.0)
	if dirty:
		queue_redraw()

func _color(zone: int) -> Color:
	var c := health_color(car.damage.zones[zone])
	if _flash[zone] > 0.0 and fmod(_flash[zone], 0.3) > 0.15:
		c = Color.WHITE
	return c

func _zone(rect: Rect2, zone: int) -> void:
	var c := _color(zone)
	draw_rect(rect, Color(c.r, c.g, c.b, 0.55))
	draw_rect(rect, c, false, 1.5)

func _draw() -> void:
	draw_rect(Rect2(0, 0, 92, 168), Color(0.04, 0.05, 0.07, 0.82))
	_zone(Rect2(10, 8, 30, 12), DamageModel.Zone.FRONT_WING_L)
	_zone(Rect2(52, 8, 30, 12), DamageModel.Zone.FRONT_WING_R)
	_zone(Rect2(41, 12, 10, 40), DamageModel.Zone.NOSE)
	_zone(Rect2(8, 28, 16, 28), DamageModel.Zone.WHEEL_FL)
	_zone(Rect2(68, 28, 16, 28), DamageModel.Zone.WHEEL_FR)
	_zone(Rect2(8, 108, 16, 32), DamageModel.Zone.WHEEL_RL)
	_zone(Rect2(68, 108, 16, 32), DamageModel.Zone.WHEEL_RR)
	_zone(Rect2(26, 58, 12, 48), DamageModel.Zone.SIDEPOD_L)
	_zone(Rect2(54, 58, 12, 48), DamageModel.Zone.SIDEPOD_R)
	_zone(Rect2(40, 66, 12, 46), DamageModel.Zone.ENGINE_COVER)
	_zone(Rect2(30, 118, 32, 22), DamageModel.Zone.FLOOR)
	_zone(Rect2(18, 148, 56, 12), DamageModel.Zone.REAR_WING)
