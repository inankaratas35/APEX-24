class_name AIDriverController
extends RefCounted
## Racing-line follower with overtaking, side-by-side avoidance and wet braking.

const PACE := [0.86, 0.93, 1.0]

var car: FormulaCarController
var pace := 0.93
var _offset := 0.0
var _stuck := 0.0
var _reaction := 0.25
var _go_time := 0.0

func _init(target: FormulaCarController, difficulty: int) -> void:
	car = target
	var skill := float(RosterData.driver(car.driver_index)["skill"])
	pace = PACE[clampi(difficulty, 0, 2)] * (1.0 - (1.0 - skill) * 0.8)
	_reaction = 0.12 + fposmod(car.driver_index * 0.137, 0.3)

func update(cars: Array, dt: float, racing: bool) -> void:
	var track := car.track
	if not racing:
		car.throttle = 0.0
		car.brake = 1.0
		car.steer_input = 0.0
		_go_time = 0.0
		return
	_go_time += dt
	if _go_time < _reaction:
		return
	var v := car.speed()
	var look := 8.0 + v * 0.30
	var ahead_i := track.index_at(car.s + look)
	var line_d := track.line[ahead_i]
	var desired := 0.0
	var follow_speed := INF
	var limit := track.half_width - 1.15

	for other in cars:
		if other == car:
			continue
		var gap: float = fposmod(other.s - car.s + track.length * 0.5, track.length) - track.length * 0.5
		if gap < -6.0 or gap > 32.0:
			continue
		var side: float = other.lateral - car.lateral
		# Never arrive faster than the car directly ahead can be slowed to.
		if gap > 0.0 and absf(side) < 2.1:
			var room := maxf(gap - 6.5, 0.0)
			follow_speed = minf(follow_speed, sqrt(other.speed() * other.speed() + 2.0 * 11.0 * room) - (2.0 if gap < 6.5 else 0.0))
		if gap > 4.0:
			# Closing on the car ahead: move to the freer side.
			if absf(other.lateral - (line_d + _offset)) < 2.4 and other.speed() < v + 6.0:
				var pass_d: float = other.lateral - 2.9 if other.lateral > 0.0 else other.lateral + 2.9
				desired = clampf(pass_d, -limit, limit) - line_d
		elif absf(side) < 2.8:
			desired = clampf(car.lateral - signf(side + 0.001) * 1.6, -limit, limit) - line_d

	_offset = move_toward(_offset, desired, dt * 4.5)
	var target_d := clampf(line_d + _offset, -limit, limit)
	var target := track.point_at(car.s + look, target_d)
	var to := target - car.position
	var angle := atan2(to.dot(car.side()), to.dot(car.forward()))
	var distance := maxf(Vector2(to.x, to.z).length(), 3.0)
	var delta := atan(2.0 * 3.5 * sin(angle) / distance)
	car.steer_input = clampf(delta / FormulaCarController.max_steer_at(car.vx, car.wetness) * 1.05, -1.0, 1.0)

	var wet_factor := lerpf(1.0, 0.80, car.wetness)
	var want := track.line_speed[track.index_at(car.s + 3.0 + v * 0.16)] * pace * wet_factor * (0.5 + 0.5 * car.perf)
	want = minf(want, follow_speed)
	if absf(car.lateral) > track.half_width:
		want = minf(want, 32.0)
	if absf(angle) > 0.7:
		want = minf(want, 16.0)
	var error := want - v
	if error > 0.0:
		car.throttle = clampf(0.35 + error * 0.3, 0.0, 1.0)
		car.brake = 0.0
	else:
		car.throttle = 0.25 if error > -1.5 else 0.0
		car.brake = 0.0 if error > -1.5 else clampf(-error * 0.14, 0.0, 1.0)
	var straight := absf(track.curvature[ahead_i]) < 0.003
	car.drs_request = straight
	car.ers_request = straight and car.ers > 0.35

	_stuck = _stuck + dt if v < 2.0 else 0.0
	if _stuck > 2.5:
		_stuck = 0.0
		car.reset_to_track()
