class_name SpeedCluster
extends HudCard
## Gear, speed and the curved rev lights in one piece, with the ERS store and a DRS tag.

const LEDS := 15

var _gear := "1"
var _speed := 0
var _revs := 0.0
var _ers := 0.0
var _drs := 0                    # 0 none, 1 in the zone, 2 open
var _pulse := 0.0
var _clock := 0.0

func setup(player: FormulaCarController) -> void:
	car = player
	size = Vector2(320, 128)
	slide = Vector2(0, 48)

func refresh(delta: float, drs_zone: bool) -> void:
	var gear := "R" if car.vx < -0.5 else str(car.gear)
	if gear != _gear:
		_pulse = 1.0
	_gear = gear
	_speed = int(round(car.speed_kmh()))
	_revs = clampf((car.rpm - 10200.0) / 4600.0, 0.0, 1.0)
	_ers = car.ers
	_drs = 2 if car.drs_open else (1 if drs_zone else 0)
	_pulse = maxf(_pulse - delta * 5.0, 0.0)
	_clock += delta
	animate(delta)
	queue_redraw()

func _draw() -> void:
	UiKit.slab(self, Rect2(18, 46, 284, 82), PLATE, 16.0)
	# Rev lights on an arc over the plate; all of them blink at the limiter.
	var centre := Vector2(160, 214)
	var lit := int(_revs * LEDS)
	var limit := _revs > 0.97 and fmod(_clock, 0.14) > 0.07
	for i in LEDS:
		var a := -PI * 0.5 + lerpf(-0.66, 0.66, i / float(LEDS - 1))
		var out := Vector2(cos(a), sin(a))
		var on := Color(0.15, 1.0, 0.35) if i < 5 else (Color(1.0, 0.18, 0.12) if i < 10 else Color(0.42, 0.45, 1.0))
		var colour := on if i < lit else Color(0.0, 0.0, 0.0, 0.5)
		if limit:
			colour = Color.WHITE
		draw_line(centre + out * 178.0, centre + out * 193.0, colour, 11.0)
	var gear_size := 66 + int(14.0 * _pulse)
	UiKit.write(self, Vector2(34, 114 + 5.0 * _pulse), _gear, gear_size, accent.lerp(Color.WHITE, _pulse), HORIZONTAL_ALIGNMENT_CENTER, 62)
	UiKit.write(self, Vector2(100, 104), str(_speed), 50, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 112)
	UiKit.write(self, Vector2(220, 104), "km/h", 15, Color(0.75, 0.78, 0.84))
	draw_rect(Rect2(108, 114, 160, 5), Color(1, 1, 1, 0.16))
	draw_rect(Rect2(108, 114, 160.0 * _ers, 5), Color(0.15, 0.85, 1.0))
	if _drs > 0:
		var tag := Rect2(226, 56, 58, 22)
		if _drs == 2:
			draw_rect(tag.grow(3.0), Color(0.2, 1.0, 0.45, 0.3))
		UiKit.slab(self, tag, Color(0.15, 0.95, 0.4) if _drs == 2 else Color(1.0, 0.82, 0.1, 0.25), 5.0)
		UiKit.write(self, Vector2(tag.position.x, tag.position.y + 17), "DRS", 16, Color.BLACK if _drs == 2 else Color(1.0, 0.86, 0.2), HORIZONTAL_ALIGNMENT_CENTER, tag.size.x)
