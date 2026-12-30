class_name AIDriverController
extends RefCounted
## Racing-line follower with overtaking, side-by-side avoidance and wet braking.

const PACE := [0.895, 0.97, 1.0]
const CAUTIOUS_FOR := 25.0       # seconds from the lights in which the pack is given room
const ALONGSIDE := 7.0            # metres ahead within which a car going past still needs room
const OVERLAP := 5.5             # and metres behind: one car length
const YIELD_RATE := 3.0          # m/s across the road when making room to be lapped
const YIELD_BY := 7.0            # how much slower than the car behind it then goes, m/s
const BACK_OUT_BY := 12.0        # and by how much when a corner catches them side by side
const YIELD_PACE := 0.7          # but never less than this share of its own speed
const CLEAR_AHEAD := 2.5         # seconds of straight road needed before moving over
const MOVE_WITHIN := 32.0        # metres behind at which the other is let by

var car: FormulaCarController
var pace := 0.93
var no_contact := false          # full ghost: nothing to brake for, only room to spread into
var control: RaceControl         # flags and the Safety Car, obeyed
var index := 0                   # this car's place in the race's lists
var _offset := 0.0
var _lane := 0.0                 # where across the road a car being lapped holds itself
var _side := 0.0                 # which side it chose
var _ease := 0.0                 # what is left of that, on the way back to the line
var _yield_to: FormulaCarController   # the one being let by, while room is being made
var _backing_out := false        # side by side into a corner
var _stuck := 0.0
var hazards: Array = []          # debris lying about: {id, s, lateral}
var _reaction := 0.25
var _go_time := 0.0
var _think := 0.0
var _nearby: Array = []          # cars close enough to matter, refreshed at 10 Hz
var _desired := 0.0              # overtaking offset, chosen at 10 Hz
var _dry_choice: int = TireSet.Compound.MEDIUM

func _init(target: FormulaCarController, difficulty: int) -> void:
	car = target
	var skill := float(RosterData.driver(car.driver_index)["skill"])
	pace = PACE[clampi(difficulty, 0, 2)] * (1.0 - (1.0 - skill) * 0.8)
	car.direct_steer = true
	car.substeps = 2
	_reaction = 0.12 + fposmod(car.driver_index * 0.137, 0.3)
	_dry_choice = [TireSet.Compound.SOFT, TireSet.Compound.MEDIUM, TireSet.Compound.MEDIUM, TireSet.Compound.HARD][car.driver_index % 4]
	# Spread the strategy checks so all cars do not think on the same frame.
	_think = fposmod(car.driver_index * 0.017, 0.1)

func dry_choice() -> int:
	return _dry_choice

## Which cars are close, and whether to move over for one of them.
func _plan(cars: Array, line_d: float, limit: float, v: float) -> void:
	var track := car.track
	_nearby.clear()
	_desired = 0.0
	for other in cars:
		if other == car:
			continue
		var gap: float = fposmod(other.s - car.s + track.length * 0.5, track.length) - track.length * 0.5
		# An accident is seen from much further off than ordinary traffic.
		if gap < -10.0 or gap > (110.0 if _in_trouble(other) else 45.0):
			continue
		_nearby.append(other)
		if _in_trouble(other) and gap > 4.0:
			if absf(other.lateral - line_d) < 4.5:
				var pass_d: float = other.lateral - 4.0 if other.lateral > 0.0 else other.lateral + 4.0
				_desired = clampf(pass_d, -limit, limit) - line_d
			continue
		if gap < -6.0 or gap > 32.0:
			continue
		var side: float = other.lateral - car.lateral
		if gap > 5.8:
			# Closing on the car ahead: move to the freer side.
			if absf(other.lateral - (line_d + _offset)) < 2.4 and other.speed() < v + 6.0 and not _held():
				var pass_d: float = other.lateral - 2.9 if other.lateral > 0.0 else other.lateral + 2.9
				_desired = clampf(pass_d, -limit, limit) - line_d
		elif absf(side) < 3.2:
			_desired = clampf(car.lateral - signf(side + 0.001) * 1.6, -limit, limit) - line_d

## Under a yellow, behind the Safety Car or while being lapped nobody goes looking for a
## way past.
func _held() -> bool:
	return control != null and (control.no_passing(index) or control.blue[index] != 0)

## Being lapped.  Room is made only where there is a straight long enough for the other to
## get by: this car takes one side, holds that line across the road and lifts.  Otherwise
## it stays on the racing line, which is where the one behind expects to find it.  Caught
## side by side by a corner, it backs out.  Returns where across the road to be.
func _make_way(cars: Array, target_d: float, v: float, dt: float) -> float:
	_yield_to = null
	if control != null and control.blue[index] != 0:
		var other: FormulaCarController = cars[control.lapper[index]]
		var track := car.track
		var behind := fposmod(car.s - other.s + track.length * 0.5, track.length) - track.length * 0.5
		var clear := true
		var reach := v * CLEAR_AHEAD
		for k in range(1, int(reach / 10.0) + 1):
			if absf(track.curvature[track.index_at(car.s + 10.0 * k)]) > 0.004:
				clear = false
				break
		# Side by side means the two bodies overlap, or the other has only just got past.
		var alongside := behind < OVERLAP and behind > -ALONGSIDE
		if alongside or (_side != 0.0 and clear) or (clear and behind < MOVE_WITHIN):
			_yield_to = other
			_backing_out = alongside and not clear
			if _side == 0.0:
				# Away from the car behind if it is already to one side, else off the line.
				var apart: float = car.lateral - other.lateral
				_side = signf(apart) if absf(apart) > 1.5 else (-1.0 if target_d > 0.0 else 1.0)
				_lane = car.lateral
	if _yield_to != null:
		var goal := _side * (car.track.half(car.idx) - 1.5) if not _backing_out else _lane
		_lane = move_toward(_lane, goal, dt * YIELD_RATE)
		_ease = _lane - target_d
		return _lane
	# Back to the line, no faster than it left it.
	_side = 0.0
	_ease = move_toward(_ease, 0.0, dt * YIELD_RATE)
	return target_d + _ease

## Spinning, flying or crawling where it has no business to.
func _in_trouble(other: FormulaCarController) -> bool:
	return other.pit_state == PitSystem.State.NONE and not other.ghost and (other.spinning or other.air or (other.speed() < 12.0 and _go_time > 8.0))

## Never turn into a car that is alongside: leave it a car's width and a bit.
func _leave_room(target_d: float) -> float:
	var track := car.track
	for other in _nearby:
		var gap: float = fposmod(other.s - car.s + track.length * 0.5, track.length) - track.length * 0.5
		# With one car going past another, the room starts a little earlier.
		if absf(gap) > (ALONGSIDE if _yield_to != null else 5.8) or other.ghost or other.pit_state != PitSystem.State.NONE:
			continue
		if other.lateral > car.lateral:
			target_d = minf(target_d, other.lateral - 3.0)
		else:
			target_d = maxf(target_d, other.lateral + 3.0)
	return target_d

## Not every driver sees every piece in time.
func notices(id: int) -> bool:
	return (car.driver_index * 7 + id * 13) % 6 != 0

## Steer round debris lying on the line ahead.
func _avoid(line_d: float, limit: float, v: float) -> void:
	var track := car.track
	for hazard: Dictionary in hazards:
		var gap: float = fposmod(float(hazard["s"]) - car.s + track.length * 0.5, track.length) - track.length * 0.5
		if gap < -3.0 or gap > 25.0 + v * 0.9 or not notices(hazard["id"]):
			continue
		var at: float = hazard["lateral"]
		if absf(at - (line_d + _desired)) > 2.3:
			continue
		# Pass on the side with more road.
		var pass_d := at - 2.7 if at > 0.0 else at + 2.7
		_desired = clampf(pass_d, -limit, limit) - line_d

## Pit when the tyres are finished, the car is broken or the weather has turned.
func _strategy() -> void:
	var wet := car.wetness
	var wrong := (TireSet.is_slick(car.tyres.compound) and wet > 0.45) or (not TireSet.is_slick(car.tyres.compound) and wet < 0.16)
	var worn := car.tyres.wear > TireSet.CRITICAL_WEAR
	var want := car.damage_mode >= DamageModel.Mode.STANDARD and car.damage.needs_repair()
	want = want or ((worn or wrong) and car.laps_left > 1)
	car.pit_request = want
	car.next_compound = TireSet.suited(wet, car.tyres.covering(car.laps_left))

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
	if car.pit_state != PitSystem.State.NONE:
		# The pit system is driving.
		_stuck = 0.0
		return
	var v := car.speed()
	if car.spinning:
		# Off the throttle, on the brakes, wheel into the slide.
		car.throttle = 0.0
		car.brake = 0.7
		car.steer_input = clampf(atan2(car.vy, maxf(absf(car.vx), 1.0)) * 3.0, -1.0, 1.0)
		car.drs_request = false
		car.ers_request = false
		_stuck = 0.0
		return
	var look := 8.0 + v * 0.30
	var ahead_i := track.index_at(car.s + look)
	var line_d := track.line[ahead_i]
	# The road's width here or at the point being steered for, whichever is less.
	var limit := minf(track.half(car.idx), track.half(ahead_i)) - 1.15
	_think -= dt
	if _think <= 0.0:
		# Strategy and overtaking are decided at 10 Hz; braking and steering stay at 60.
		_think = 0.1
		_strategy()
		_plan(cars, line_d, limit, v)
		_avoid(line_d, limit, v)

	var follow_speed := INF
	for other in _nearby:
		var gap: float = fposmod(other.s - car.s + track.length * 0.5, track.length) - track.length * 0.5
		var side: float = other.lateral - car.lateral
		# Never arrive faster than the car directly ahead can be slowed to.
		# A stranded ghost can be driven straight through.
		var trouble := _in_trouble(other)
		if not no_contact and gap > 0.0 and gap < (100.0 if trouble else 36.0) and absf(side) < (3.5 if trouble else 2.1) and not (other.ghost and other.speed() < 12.0):
			# A ghost opens up the gap it needs to turn solid again.
			# Leave more in hand the faster the two are going.
			var keep := 8.2 if car.ghost else (10.0 if trouble else 6.8 + v * 0.03)
			# Off the line, with cars all round, more is left in hand.
			var early := _go_time < CAUTIOUS_FOR
			keep += 1.5 if early else 0.0
			var room := maxf(gap - keep, 0.0)
			# What counts is how fast it is getting down the road, not sliding across it.
			var ahead: float = maxf(other.velocity().dot(track.tangent[other.idx]), 0.0)
			follow_speed = minf(follow_speed, sqrt(ahead * ahead + 2.0 * (8.0 if early else 11.0) * room) - (2.0 if gap < keep else 0.0))

	_offset = move_toward(_offset, _desired, dt * 4.5)
	var target_d := clampf(_leave_room(_make_way(cars, line_d + _offset, v, dt)), -limit, limit)
	if no_contact:
		# Each keeps a line of its own, so the field does not drive as one car.
		target_d = clampf(target_d + (fposmod(car.driver_index * 0.618034, 1.0) - 0.5) * 2.6, -limit, limit)
	var pit_distance := -1.0
	if car.pit_request:
		var before := fposmod(track.pit_start - car.s, track.length)
		var u := track.pit_u(car.s)
		if u < TrackGenerator.PIT_TAPER:
			pit_distance = TrackGenerator.PIT_LIMIT - u
			# Aim past the lane's middle through the mouth, to be well inside at the barrier.
			var over := 1.5 if u < TrackGenerator.PIT_TAPER * 0.7 else 0.0
			target_d = track.pit_lateral(TrackGenerator.PIT_DRIVE_OFFSET + over)
			look = minf(look, 18.0)
		elif before < 260.0:
			pit_distance = before + TrackGenerator.PIT_LIMIT
			# Stay on the racing line through the last corner, then across to the pit half.
			if before < 150.0 and absf(track.curvature[car.idx]) < 0.004:
				target_d = track.pit_side * (track.half_width - 1.2)
	var target := track.point_at(car.s + look, target_d)
	var to := target - car.position
	var angle := atan2(to.dot(car.side()), to.dot(car.forward()))
	# A damaged car slides more, so its driver steers for where it is going, not where the
	# nose points, or it would weave wider and wider down a fast straight.
	if car.steer_pull != 0.0 or minf(car.downforce_front, car.downforce_rear) < 0.99:
		angle -= atan2(car.vy, maxf(absf(car.vx), 8.0))
	var distance := maxf(Vector2(to.x, to.z).length(), 3.0)
	var delta := atan(2.0 * 3.5 * sin(angle) / distance)
	car.steer_input = clampf(delta / FormulaCarController.max_steer_at(car.vx, car.wetness) * 1.05, -1.0, 1.0)

	# Corner speed scales with the square root of the grip the fitted tyres offer.
	var wet_factor := minf(sqrt(car.tyres.grip(car.wetness)) * lerpf(1.0, 0.96, car.wetness), 1.0)
	# A hurt car corners slower.
	var aero := minf(car.downforce_front, car.downforce_rear)
	wet_factor *= sqrt(car.grip_front * lerpf(1.0, aero, 0.6))
	# With a wing hanging off, a driver leaves a margin: there is no knowing where it will go.
	if aero < 0.8:
		wet_factor *= 0.94
	var want := track.line_speed[track.index_at(car.s + 3.0 + v * 0.16 / maxf(wet_factor * wet_factor, 0.5))] * pace * wet_factor * (0.5 + 0.5 * car.perf)
	if _go_time < CAUTIOUS_FOR and not no_contact:
		want *= 0.95
	want = minf(want, follow_speed)
	var unflagged := want
	var flagged := false
	if control != null:
		var cap := minf(control.speed_cap(index, car.s), control.queue_speed(index))
		flagged = cap < want
		want = minf(want, cap)
	if _yield_to != null:
		var theirs := _yield_to.speed() - (BACK_OUT_BY if _backing_out else YIELD_BY)
		var lifted := minf(want, maxf(theirs, want * YIELD_PACE))
		flagged = flagged or lifted < want
		want = lifted
	if pit_distance >= 0.0:
		want = minf(want, sqrt(TrackGenerator.PIT_SPEED * TrackGenerator.PIT_SPEED + 2.0 * 8.0 * pit_distance))
	if absf(car.lateral) > track.half(car.idx) and pit_distance < 0.0:
		want = minf(want, 32.0)
	if absf(angle) > 0.7:
		want = minf(want, 16.0)
	var error := want - v
	if error > 0.0:
		car.throttle = clampf(0.35 + error * 0.3, 0.0, 1.0)
		car.brake = 0.0
	else:
		car.throttle = 0.25 if error > -1.5 else 0.0
		# Stamp on the brakes when it is the car ahead that demands it.
		car.brake = 0.0 if error > -1.0 else clampf(-error * 0.35, 0.0, 1.0)
		# Slowing for a flag is done gently: whoever is behind has to be able to do it too.
		# But never less than the corner itself asks for.
		if flagged:
			var corner := 0.0 if unflagged - v > -1.0 else clampf((v - unflagged) * 0.35, 0.0, 1.0)
			car.brake = maxf(corner, minf(car.brake, 0.35))
	# Full lock and still running wide: more speed only pushes further, and the catch that
	# follows is a weave.  Lift until the front tyres bite again.
	if absf(car.steer_input) > 0.95 and v > 25.0:
		car.throttle = minf(car.throttle, 0.1)
	var straight := absf(track.curvature[ahead_i]) < 0.003 and not (control != null and control.neutral())
	car.drs_request = straight
	car.ers_request = straight and car.ers > 0.35

	_stuck = _stuck + dt if v < 2.0 else 0.0
	if _stuck > 2.5:
		_stuck = 0.0
		car.reset_wanted = true
