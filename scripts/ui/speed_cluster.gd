class_name SpeedCluster
extends HudCard
## The dial at the bottom of the screen: gear in the middle with the speed under it, the rev
## arc round them, brake and throttle arcs outside, the ERS store on one wing and DRS and the
## pit limiter on the other.

const SIZE := Vector2(420, 146)
const CENTRE := Vector2(210, 78)
const DISC := 66.0
const REV_RADIUS := 58.0
const REV_FROM := 150.0          # degrees, clockwise from the right
const REV_SWEEP := 240.0
const PEDAL_RADIUS := 76.0
const REV_LOW := 10200.0
const REV_HIGH := 14800.0
const SHIFT_AT := 0.9            # share of the arc at which to change up
const DIGIT := 22.0              # width of one place of the speed

const GREEN := Color(0.16, 0.93, 0.42)
const RED := Color(1.0, 0.20, 0.16)
const YELLOW := Color(1.0, 0.86, 0.12)
const PURPLE := Color(0.68, 0.34, 1.0)
const AMBER := Color(1.0, 0.72, 0.08)
const BLUE := Color(0.20, 0.72, 1.0)
const FAINT := Color(1.0, 1.0, 1.0, 0.13)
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

var _revs := 0.0
var _pulse := 0.0
var _clock := 0.0

func setup(player: FormulaCarController) -> void:
	car = player
	size = SIZE
	slide = Vector2(0, 48)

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
	queue_redraw()

## Where each of the three places of the speed is drawn: they never move.
func digit_positions() -> Array:
	return range(3).map(func(i: int) -> float: return CENTRE.x - DIGIT * 1.5 + DIGIT * i)

## Green, through red, to purple at the top of the arc.
static func rev_colour(t: float) -> Color:
	if t < 0.6:
		return GREEN.lerp(YELLOW, smoothstep(0.42, 0.6, t))
	if t < 0.76:
		return YELLOW.lerp(RED, smoothstep(0.62, 0.76, t))
	return RED.lerp(PURPLE, smoothstep(0.78, 0.92, t))

func _point(radius: float, degrees: float) -> Vector2:
	var a := deg_to_rad(degrees)
	return CENTRE + Vector2(cos(a), sin(a)) * radius

## A smooth arc with rounded ends; `colour` maps 0..1 along it.
func _arc(radius: float, from: float, to: float, width: float, colour: Callable) -> void:
	var steps := maxi(int(absf(to - from) / 4.0), 2)
	var points := PackedVector2Array()
	var colours := PackedColorArray()
	for i in steps + 1:
		var f := float(i) / steps
		points.append(_point(radius, lerpf(from, to, f)))
		colours.append(colour.call(f))
	draw_polyline_colors(points, colours, width, true)
	draw_circle(points[0], width * 0.5, colours[0])
	draw_circle(points[points.size() - 1], width * 0.5, colours[colours.size() - 1])

func _draw() -> void:
	UiKit.slab(self, Rect2(0, 52, 160, 88), PLATE, 14.0)
	UiKit.slab(self, Rect2(260, 52, 160, 88), PLATE, 14.0)
	draw_circle(CENTRE, DISC + 1.5, Color(accent, 0.55))
	draw_circle(CENTRE, DISC, Color(0.035, 0.042, 0.062, 0.92))
	_draw_revs()
	_draw_pedals()
	_draw_middle()
	_draw_ers()
	_draw_right()

func _draw_revs() -> void:
	_arc(REV_RADIUS, REV_FROM, REV_FROM + REV_SWEEP, 8.0, func(_f: float) -> Color: return Color(0.17, 0.18, 0.23))
	if shift_now:
		var flash := Color.WHITE if fmod(_clock, 0.12) < 0.06 else PURPLE
		_arc(REV_RADIUS, REV_FROM, REV_FROM + REV_SWEEP, 9.0, func(_f: float) -> Color: return flash)
	elif _revs > 0.01:
		var reach := _revs
		_arc(REV_RADIUS, REV_FROM, REV_FROM + REV_SWEEP * reach, 8.0, func(f: float) -> Color: return rev_colour(f * reach))
	# Marks that split the arc, so its length can be read.
	for k in range(1, 10):
		var at := REV_FROM + REV_SWEEP * k / 10.0
		draw_line(_point(REV_RADIUS - 4.5, at), _point(REV_RADIUS + 4.5, at), Color(0.035, 0.042, 0.062, 0.9), 1.5, true)

## Brake on the left, throttle on the right, both filling from the bottom up.
func _draw_pedals() -> void:
	_arc(PEDAL_RADIUS, 142.0, 232.0, 7.0, func(_f: float) -> Color: return Color(0.05, 0.06, 0.08, 0.8))
	_arc(PEDAL_RADIUS, 38.0, -52.0, 7.0, func(_f: float) -> Color: return Color(0.05, 0.06, 0.08, 0.8))
	if brake > 0.01:
		_arc(PEDAL_RADIUS, 142.0, 142.0 + 90.0 * brake, 7.0, func(_f: float) -> Color: return RED)
	if throttle > 0.01:
		_arc(PEDAL_RADIUS, 38.0, 38.0 - 90.0 * throttle, 7.0, func(_f: float) -> Color: return GREEN)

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
	var bar := Rect2(20, 90, 100, 12)
	draw_rect(bar, FAINT)
	var full := bar.size.x * ers
	draw_rect(Rect2(bar.position, Vector2(full, bar.size.y)), colour)
	if ers_state != "idle":
		# Stripes run out of the store when it is spent, into it when it fills.
		var drift := fposmod(_clock * (-42.0 if ers_state == "deploy" else 42.0), 14.0)
		var x := drift - 14.0
		while x < full:
			var a := clampf(x, 0.0, full)
			var b := clampf(x + 6.0, 0.0, full)
			if b - a > 0.5:
				draw_colored_polygon(PackedVector2Array([bar.position + Vector2(a, 0), bar.position + Vector2(b, 0),
					bar.position + Vector2(maxf(b - 5.0, 0.0), bar.size.y), bar.position + Vector2(maxf(a - 5.0, 0.0), bar.size.y)]), Color(1, 1, 1, 0.45))
			x += 14.0
		UiKit.write(self, Vector2(20, 124), Loc.t("ers_deploy" if ers_state == "deploy" else "ers_charge"), 12, colour, HORIZONTAL_ALIGNMENT_LEFT, 104.0)

func _draw_right() -> void:
	var tag := Rect2(302, 66, 92, 32)
	match drs_state:
		"open":
			UiKit.slab(self, tag.grow(3.0), Color(GREEN, 0.35), 9.0)
			UiKit.slab(self, tag, GREEN, 8.0)
			UiKit.write(self, Vector2(tag.position.x, tag.position.y + 24), "DRS", 22, Color(0.02, 0.1, 0.04), HORIZONTAL_ALIGNMENT_CENTER, tag.size.x)
		"ready":
			var beat := 0.65 + 0.35 * sin(_clock * 9.0)
			UiKit.slab(self, tag, Color(AMBER, beat), 8.0)
			UiKit.slab(self, tag.grow(-3.0), Color(0.07, 0.07, 0.05), 7.0)
			UiKit.write(self, Vector2(tag.position.x, tag.position.y + 24), "DRS", 22, AMBER, HORIZONTAL_ALIGNMENT_CENTER, tag.size.x)
		_:
			UiKit.slab(self, tag, FAINT, 8.0)
			UiKit.write(self, Vector2(tag.position.x, tag.position.y + 24), "DRS", 22, Color(0.5, 0.52, 0.58), HORIZONTAL_ALIGNMENT_CENTER, tag.size.x)
	if limiter:
		var on := fmod(_clock, 0.5) < 0.3
		var badge := Rect2(298, 106, 98, 26)
		UiKit.slab(self, badge, AMBER if on else Color(0.35, 0.26, 0.05), 7.0)
		UiKit.write(self, Vector2(badge.position.x, badge.position.y + 19), "PIT %d" % _limit, 17,
			Color.BLACK if on else AMBER, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x)
