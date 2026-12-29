class_name DamageWidget
extends HudCard
## Nothing while the car is whole.  A hit slides in a top view of the car with the hurt part
## lit and named, which shrinks to a warning sign after a few seconds.  Heavy damage stays up
## and calls the car in; a repair is confirmed before the card leaves.  Colour is never the
## only cue: hurt parts are hatched, and the sign and the words say how bad it is.

const OPEN := Vector2(190, 232)
const ICON := Vector2(48, 48)
const HURT := 0.85               # integrity below which a part counts as damaged
const HOLD := 4.0                # seconds the card stays open after a hit
const CONFIRM := 2.5
const PART_KEYS := ["part_front_wing", "part_front_wing", "part_nose", "part_rear_wing", "part_sidepod", "part_sidepod",
	"part_cover", "part_floor", "part_suspension", "part_suspension", "part_suspension", "part_suspension"]
## Zones on a 92 x 168 top view.
const SHAPES: Array[Rect2] = [Rect2(10, 8, 30, 12), Rect2(52, 8, 30, 12), Rect2(41, 12, 10, 40), Rect2(18, 148, 56, 12),
	Rect2(26, 58, 12, 48), Rect2(54, 58, 12, 48), Rect2(40, 66, 12, 46), Rect2(30, 118, 32, 22),
	Rect2(8, 28, 16, 28), Rect2(68, 28, 16, 28), Rect2(8, 108, 16, 32), Rect2(68, 108, 16, 32)]

var _last: Array[float] = []
var _hit := 0.0
var _confirm := 0.0
var _was_damaged := false
var _clock := 0.0

func setup(target: FormulaCarController) -> void:
	car = target
	_last.assign(car.damage.zones)
	size = OPEN

static func health_color(health: float) -> Color:
	if health > HURT:
		return Color(0.15, 0.85, 0.35)
	if health > 0.6:
		return Color(1.0, 0.86, 0.15)
	if health > 0.3:
		return Color(1.0, 0.5, 0.08)
	return Color(0.95, 0.08, 0.08)

func _damaged() -> bool:
	return car.damage.zones.any(func(h: float) -> bool: return h < HURT)

func _heavy() -> bool:
	return car.damage.needs_repair()

func expanded() -> bool:
	return wanted and (_heavy() or _hit > 0.0 or _confirm > 0.0)

func box_call() -> bool:
	return _heavy() and car.damage_mode >= DamageModel.Mode.STANDARD

func repaired() -> bool:
	return _confirm > 0.0

func _worst() -> int:
	var worst := 0
	for i in DamageModel.COUNT:
		if car.damage.zones[i] < car.damage.zones[worst]:
			worst = i
	return worst

## "FRONT WING DAMAGED", plus how many other parts are hurt too.
func headline() -> String:
	if _confirm > 0.0:
		return Loc.t("repaired")
	if not _damaged():
		return ""
	var worst := _worst()
	var others := {}
	for i in DamageModel.COUNT:
		if car.damage.zones[i] < HURT and PART_KEYS[i] != PART_KEYS[worst]:
			others[PART_KEYS[i]] = true
	var text: String = Loc.t("part_gone" if car.damage.gone(worst) else "part_damaged") % Loc.t(PART_KEYS[worst])
	return text + ("" if others.is_empty() else "  +%d" % others.size())

func refresh(delta: float) -> void:
	_clock += delta
	_hit = maxf(_hit - delta, 0.0)
	_confirm = maxf(_confirm - delta, 0.0)
	for i in DamageModel.COUNT:
		if car.damage.zones[i] < _last[i] - 0.02 and car.damage.zones[i] < HURT:
			_hit = HOLD
			_confirm = 0.0
		_last[i] = car.damage.zones[i]
	var damaged := _damaged()
	if _was_damaged and not damaged:
		_confirm = CONFIRM
		_hit = 0.0
	_was_damaged = damaged
	wanted = car.damage_mode != DamageModel.Mode.OFF and (damaged or _confirm > 0.0)
	size = OPEN if expanded() or not wanted else ICON
	animate(delta)
	if visible:
		queue_redraw()

## Warning sign: a triangle with a mark, doubled for heavy damage.
func _sign(at: Vector2, scale_by: float, colour: Color) -> void:
	var tri := PackedVector2Array([at + Vector2(0, -13) * scale_by, at + Vector2(14, 11) * scale_by, at + Vector2(-14, 11) * scale_by])
	draw_colored_polygon(tri, colour)
	var marks: Array = [-3.0, 3.0] if _heavy() else [0.0]
	for x: float in marks:
		draw_line(at + Vector2(x, -5) * scale_by, at + Vector2(x, 3) * scale_by, Color.BLACK, 2.6 * scale_by)
		draw_circle(at + Vector2(x, 7.5) * scale_by, 1.6 * scale_by, Color.BLACK)

func _tick_mark(at: Vector2, scale_by: float) -> void:
	draw_polyline(PackedVector2Array([at + Vector2(-10, 0) * scale_by, at + Vector2(-3, 8) * scale_by, at + Vector2(12, -9) * scale_by]),
		Color(0.2, 1.0, 0.45), 4.5 * scale_by, true)

func _draw() -> void:
	var colour := Color(0.2, 1.0, 0.45) if _confirm > 0.0 else health_color(car.damage.zones[_worst()])
	UiKit.slab(self, Rect2(Vector2.ZERO, size), PLATE, 8.0)
	if not expanded():
		_sign(size * 0.5, 1.2, colour)
		return
	draw_rect(Rect2(8, 0, size.x - 8, 3), colour)
	UiKit.write(self, Vector2(8, 24), headline(), 17, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x - 16)
	var origin := Vector2((size.x - 92.0) * 0.5, 34.0)
	for i in DamageModel.COUNT:
		var rect := Rect2(origin + SHAPES[i].position, SHAPES[i].size)
		var health := car.damage.zones[i]
		if health >= HURT:
			draw_rect(rect, Color(1, 1, 1, 0.16))
			continue
		var c := health_color(health)
		# The critical part pulses slowly.
		var pulse := 0.6 + 0.4 * sin(_clock * 4.0) if health < 0.4 else 1.0
		draw_rect(rect, Color(c, 0.45 * pulse))
		draw_rect(rect, Color(c, pulse), false, 2.0)
		var step := 6.0
		var d := step
		while d < rect.size.x + rect.size.y:
			var a := rect.position + Vector2(minf(d, rect.size.x), maxf(d - rect.size.x, 0.0))
			var b := rect.position + Vector2(maxf(d - rect.size.y, 0.0), minf(d, rect.size.y))
			draw_line(a, b, Color(c, pulse), 1.5)
			d += step
	if _confirm > 0.0:
		_tick_mark(Vector2(size.x * 0.5, 215.0), 1.2)
	elif box_call():
		UiKit.slab(self, Rect2(12, 206, size.x - 24, 22), Color(0.88, 0.05, 0.05, 0.75 + 0.25 * sin(_clock * 5.0)), 8.0)
		_sign(Vector2(30, 217), 0.62, Color.WHITE)
		UiKit.write(self, Vector2(44, 223), Loc.t("box_now"), 17, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x - 60)
	else:
		_sign(Vector2(size.x * 0.5, 218.0), 0.85, colour)
