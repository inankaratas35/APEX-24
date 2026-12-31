class_name SpeedCluster
extends HudCard
## The dial at the bottom of the screen: gear in the middle with the speed under it, the rev
## arc round them, brake and throttle arcs outside, the ERS store on one wing and DRS and the
## pit limiter on the other.  Shapes come from one shader; only the lettering is drawn here,
## and only when it changes.

const SIZE := Vector2(420, 146)
const CENTRE := Vector2(210, 78)
const REV_LOW := 10200.0
const REV_HIGH := 14800.0
const SHIFT_AT := 0.9            # share of the arc at which to change up
const DIGIT := 22.0              # width of one place of the speed

const GREEN := Color(0.16, 0.93, 0.42)
const PURPLE := Color(0.68, 0.34, 1.0)
const AMBER := Color(1.0, 0.72, 0.08)
const BLUE := Color(0.20, 0.72, 1.0)
const DIM := Color(0.66, 0.69, 0.76)

# What is being shown.
var gear := "1"
var speed := 0
var throttle := 0.0
var brake := 0.0
var ers := 0.0
var ers_state := "idle"          # idle, charge, deploy
var drs_state := "off"           # off, ready, open
var limiter := false
var shift_now := false
var _limit := 0                   # km/h on the limiter badge

var writes := 0                   # how often the lettering has been drawn anew
var _face: ColorRect
var _paint: ShaderMaterial
var _key: Array = []
var _revs := 0.0
var _pulse := 0.0
var _clock := 0.0

func setup(player: FormulaCarController) -> void:
	car = player
	size = SIZE
	slide = Vector2(0, 48)
	_paint = ShaderMaterial.new()
	_paint.shader = preload("res://shaders/speed_dial.gdshader")
	_paint.set_shader_parameter("extent", SIZE)
	_paint.set_shader_parameter("centre", CENTRE)
	_paint.set_shader_parameter("plate", PLATE)
	_face = ColorRect.new()
	_face.size = SIZE
	_face.material = _paint
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.show_behind_parent = true
	add_child(_face)

## The panel the shapes are painted on.
func face() -> ColorRect:
	return _face

func refresh(delta: float, drs_zone: bool) -> void:
	var now := "R" if car.vx < -0.5 else str(car.gear)
	if now != gear:
		_pulse = 1.0
	gear = now
	speed = int(round(car.speed_kmh()))
	throttle = clampf(car.throttle, 0.0, 1.0)
	brake = clampf(car.brake, 0.0, 1.0)
	ers = car.ers
	if car.ers_active:
		ers_state = "deploy"
	elif brake > 0.1 and car.vx > 5.0 and ers < 0.999:
		ers_state = "charge"
	else:
		ers_state = "idle"
	drs_state = "open" if car.drs_open else ("ready" if drs_zone and not car.drs_broken else "off")
	limiter = car.speed_limit > 0.0 and car.speed_limit < 30.0
	_limit = int(round(car.speed_limit * 3.6))
	var share := clampf((car.rpm - REV_LOW) / (REV_HIGH - REV_LOW), 0.0, 1.0)
	_revs = lerpf(_revs, share, clampf(delta * 30.0, 0.0, 1.0))
	shift_now = share > SHIFT_AT
	_pulse = maxf(_pulse - delta * 5.0, 0.0)
	_clock += delta
	animate(delta)
	_show()

## Hands the shapes to the shader, and redraws the lettering if any of it has changed.
func _show() -> void:
	var blink := fmod(_clock, 0.12) < 0.06
	var on := fmod(_clock, 0.5) < 0.3
	_paint.set_shader_parameter("accent", accent)
	_paint.set_shader_parameter("revs", _revs)
	_paint.set_shader_parameter("flash", (1 if blink else 2) if shift_now else 0)
	_paint.set_shader_parameter("brake", brake)
	_paint.set_shader_parameter("throttle", throttle)
	_paint.set_shader_parameter("ers", ers)
	_paint.set_shader_parameter("ers_mode", ["idle", "deploy", "charge"].find(ers_state))
	_paint.set_shader_parameter("drs", ["off", "ready", "open"].find(drs_state))
	_paint.set_shader_parameter("badge", (1 if on else 2) if limiter else 0)
	var key := [gear, speed, int(round(ers * 100.0)), ers_state, drs_state, limiter and on, limiter, _limit,
		shift_now and blink, snappedf(_pulse, 0.05), accent]
	if key != _key:
		_key = key
		writes += 1
		queue_redraw()

## Where each of the three places of the speed is drawn: they never move.
func digit_positions() -> Array:
	return range(3).map(func(i: int) -> float: return CENTRE.x - DIGIT * 1.5 + DIGIT * i)

func _draw() -> void:
	_draw_middle()
	_draw_ers()
	_draw_right()

func _draw_middle() -> void:
	var ink := Color.WHITE.lerp(accent, _pulse)
	if shift_now and fmod(_clock, 0.12) < 0.06:
		ink = PURPLE.lerp(Color.WHITE, 0.45)
	var grown := int(8.0 * sin(_pulse * PI * 0.5))
	UiKit.write(self, Vector2(CENTRE.x - 30.0, 78.0 + grown * 0.4), gear, 54 + grown, ink, HORIZONTAL_ALIGNMENT_CENTER, 60.0)
	# Three places that never move; the ones not yet needed show as faint noughts.
	var text := "%03d" % mini(speed, 999)
	var places := digit_positions()
	var lead := 3 - str(speed).length()
	for i in 3:
		UiKit.write(self, Vector2(places[i], 114), text[i], 36, Color(1, 1, 1, 0.16) if i < lead else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, DIGIT)
	UiKit.write(self, Vector2(CENTRE.x - 30.0, 130), "km/h", 11, DIM, HORIZONTAL_ALIGNMENT_CENTER, 60.0)

func _draw_ers() -> void:
	var colour := AMBER if ers_state == "deploy" else (GREEN.lerp(BLUE, 0.35) if ers_state == "charge" else BLUE)
	UiKit.write(self, Vector2(22, 76), "ERS", 15, DIM)
	UiKit.write(self, Vector2(54, 80), "%d%%" % int(round(ers * 100.0)), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 62.0)
	if ers_state != "idle":
		UiKit.write(self, Vector2(20, 124), Loc.t("ers_deploy" if ers_state == "deploy" else "ers_charge"), 12, colour, HORIZONTAL_ALIGNMENT_LEFT, 104.0)

func _draw_right() -> void:
	var ink := Color(0.02, 0.1, 0.04) if drs_state == "open" else (AMBER if drs_state == "ready" else Color(0.5, 0.52, 0.58))
	UiKit.write(self, Vector2(302, 90), "DRS", 22, ink, HORIZONTAL_ALIGNMENT_CENTER, 92.0)
	if limiter:
		var on := fmod(_clock, 0.5) < 0.3
		UiKit.write(self, Vector2(298, 125), "PIT %d" % _limit, 17, Color.BLACK if on else AMBER, HORIZONTAL_ALIGNMENT_CENTER, 98.0)
