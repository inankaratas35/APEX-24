class_name TyreWidget
extends HudCard
## Tyre card.  It comes when the tyres need attention (worn past 60%, punctured, or wrong for
## the weather), shrinks after a few seconds unless the trouble is serious, and stays up all
## the time on the full HUD.

const OPEN := Vector2(190, 70)
const ICON := Vector2(48, 48)
const WORN := 0.6
const HOLD := 4.0

var _reason := ""
var _hold := 0.0
var _always := false

func setup(player: FormulaCarController) -> void:
	car = player
	size = OPEN

func _punctured() -> bool:
	for wheel in range(DamageModel.Zone.WHEEL_FL, DamageModel.Zone.WHEEL_RR + 1):
		if car.damage.punctured(wheel):
			return true
	return false

## What is the matter, if anything.
func _trouble() -> String:
	var compound := car.tyres.compound
	if _punctured():
		return "tyre_puncture"
	if TireSet.is_slick(compound) and car.wetness > 0.3:
		return "tyre_need_wet"
	if (compound == TireSet.Compound.WET and car.wetness < 0.3) or (compound == TireSet.Compound.INTER and car.wetness < 0.15):
		return "tyre_need_dry"
	if car.tyres.wear > WORN:
		return "tyre_worn"
	return ""

func _serious() -> bool:
	return _reason == "tyre_puncture" or car.tyres.wear > TireSet.CRITICAL_WEAR

func expanded() -> bool:
	return wanted and (_always or _serious() or _hold > 0.0)

func headline() -> String:
	var wear := int(round(car.tyres.wear * 100.0))
	if _reason == "":
		return Loc.t("tyre_wear") % wear
	return Loc.t("tyre_worn") % wear if _reason == "tyre_worn" else Loc.t(_reason)

func refresh(delta: float, always: bool) -> void:
	_always = always
	_hold = maxf(_hold - delta, 0.0)
	var reason := _trouble()
	if reason != _reason and reason != "":
		_hold = HOLD
	_reason = reason
	wanted = always or reason != ""
	size = OPEN if expanded() or not wanted else ICON
	animate(delta)
	if visible:
		queue_redraw()

func _compound(at: Vector2) -> void:
	var colour: Color = TireSet.COLORS[car.tyres.compound]
	draw_circle(at, 19.0, Color(0.02, 0.02, 0.025))
	draw_arc(at, 14.0, 0.0, TAU, 32, colour, 4.0, true)
	UiKit.write(self, at + Vector2(-12, 7), TireSet.LETTERS[car.tyres.compound], 19, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 22)

func _draw() -> void:
	UiKit.slab(self, Rect2(Vector2.ZERO, size), PLATE, 8.0)
	_compound(size * 0.5 if not expanded() else Vector2(30, 36))
	var wear := car.tyres.wear
	var warn := Color(0.25, 0.95, 0.4) if _reason == "" else (Color(0.95, 0.12, 0.1) if _serious() else Color(1.0, 0.78, 0.1))
	if not expanded():
		draw_circle(Vector2(size.x - 9, 9), 7.0, warn)
		UiKit.write(self, Vector2(size.x - 13, 14), "!", 13, Color.BLACK)
		return
	UiKit.write(self, Vector2(56, 24), headline(), 16, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, size.x - 64)
	draw_rect(Rect2(56, 34, 122, 7), Color(1, 1, 1, 0.16))
	draw_rect(Rect2(56, 34, 122.0 * (1.0 - wear), 7), Color(0.25, 0.95, 0.4) if wear < 0.45 else (Color(1.0, 0.78, 0.1) if wear < TireSet.CRITICAL_WEAR else Color(1.0, 0.2, 0.15)))
	var t := car.tyres.temperature
	var heat := Color(0.35, 0.65, 1.0) if t < 0.85 else (Color(0.3, 0.95, 0.45) if t < 1.12 else Color(1.0, 0.4, 0.2))
	UiKit.write(self, Vector2(56, 60), "%d°C" % int(round(t * 95.0)), 14, heat)
