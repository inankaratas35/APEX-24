class_name PitSystem
extends RefCounted
## Pit stops.  The host owns the state of every car; `drive` also runs on clients for the
## local car so prediction matches.  Driving into the lane calls for service: the limiter
## and lane assist bring the car to its team box, the crew works, and it drives itself out.

enum State { NONE, ENTRY, SERVICE, EXIT }

const TYRE_TIME := 2.2
const REPAIR_TIME := 3.5
const APPROACH_DECEL := 10.0
const LINE_MARGIN := 7.0         # aim to be at the limit this far before the line

var track: TrackGenerator

func _init(generator: TrackGenerator) -> void:
	track = generator

static func team_index(car: FormulaCarController) -> int:
	return RosterData.TEAMS.find(RosterData.team_of(car.driver_index))

func service_time(car: FormulaCarController) -> float:
	var repair := car.repair_selected and car.damage.total_loss() > 0.02
	return TYRE_TIME + (REPAIR_TIME if repair else 0.0)

## Where this car stops; the second car of a team waits behind a busy box.
func box_u(car: FormulaCarController, cars: Array) -> float:
	var team := team_index(car)
	var u := track.pit_box_u(team)
	for other in cars:
		if other != car and other.pit_state == State.SERVICE and team_index(other) == team:
			return u - 6.5
	return u

## Metres until the speed limit line, or -1 when the car is not approaching it.
func distance_to_limit(car: FormulaCarController) -> float:
	var u := track.pit_u(car.s)
	if u < TrackGenerator.PIT_TAPER:
		return TrackGenerator.PIT_TAPER - u
	var before := fposmod(track.pit_start - car.s, track.length)
	return before + TrackGenerator.PIT_TAPER if before < 170.0 else -1.0

## Advances the state machine.  Returns true while the car is held in its box.
func update(car: FormulaCarController, cars: Array, dt: float, authority: bool) -> bool:
	var u := track.pit_u(car.s)
	var in_lane := track.in_pit_lane(car.s, car.lateral)
	if authority:
		_transition(car, cars, u, in_lane, dt)
	if car.pit_state == State.SERVICE:
		var at := track.point_at(track.pit_s(box_u(car, cars) if authority else track.pit_u(car.s)), track.pit_lateral(TrackGenerator.PIT_BOX_OFFSET))
		if authority:
			car.position.x = lerpf(car.position.x, at.x, minf(dt * 9.0, 1.0))
			car.position.z = lerpf(car.position.z, at.z, minf(dt * 9.0, 1.0))
			car.yaw = lerp_angle(car.yaw, track.yaw_at(car.s), minf(dt * 9.0, 1.0))
		car.stop()
		car.throttle = 0.0
		car.brake = 1.0
		car.speed_limit = 0.0
		return true
	drive(car, cars)
	return false

func _transition(car: FormulaCarController, cars: Array, u: float, in_lane: bool, dt: float) -> void:
	var lane_end := TrackGenerator.PIT_LENGTH - TrackGenerator.PIT_TAPER
	match car.pit_state:
		State.NONE:
			if in_lane and car.vx >= -0.5:
				if u < box_u(car, cars) - 4.0:
					car.pit_state = State.ENTRY
				elif u < lane_end:
					car.pit_state = State.EXIT
		State.ENTRY:
			# Hysteresis: a car hovering at the lane edge stays committed.
			if car.lateral * track.pit_side < track.half_width - 1.0 and not track.pit_wall_range(u):
				car.pit_state = State.NONE
				car.pit_cancel = false
				return
			var to_go := box_u(car, cars) - u
			# Pressing the pit button again inside the lane drives through without stopping.
			if car.pit_cancel or to_go < -4.0:
				car.pit_state = State.EXIT
			elif to_go < 1.2 and car.speed() < 5.0:
				car.pit_state = State.SERVICE
				car.pit_timer = service_time(car)
				car.stop()
		State.SERVICE:
			car.pit_timer -= dt
			if car.pit_timer <= 0.0:
				car.tyres.fit(car.next_compound)
				if car.repair_selected:
					car.damage.repair()
				car.pit_state = State.EXIT
				car.pit_timer = 0.0
				car.pit_request = false
				car.pit_stops += 1
		State.EXIT:
			if u > TrackGenerator.PIT_LENGTH or (not in_lane and u > lane_end - 4.0) or (not in_lane and u < TrackGenerator.PIT_TAPER):
				car.pit_state = State.NONE
				car.pit_cancel = false
				car.merging = true
				car.merge_timer = 1.0

## Speed limiting and lane assist.
func drive(car: FormulaCarController, cars: Array) -> void:
	car.speed_limit = 0.0
	var u := track.pit_u(car.s)
	var limiter := car.pit_auto_limiter or car.manual_limiter
	var on_pit_side := car.lateral * track.pit_side > 0.0
	if car.pit_state == State.NONE:
		if car.manual_limiter and not car.pit_auto_limiter:
			car.speed_limit = TrackGenerator.PIT_SPEED
		var distance := distance_to_limit(car)
		# Committing to the pit side with a stop requested: brake down to the limit in time.
		if car.pit_request and (on_pit_side or car.pit_computer or distance < 90.0) and distance >= 0.0:
			if car.pit_auto_limiter:
				car.speed_limit = sqrt(TrackGenerator.PIT_SPEED * TrackGenerator.PIT_SPEED + 2.0 * APPROACH_DECEL * maxf(distance - LINE_MARGIN, 0.0))
			# The assist takes the wheel just before the lane peels off the road.
			if car.pit_assist and distance < TrackGenerator.PIT_TAPER + 45.0:
				var peeling := u < TrackGenerator.PIT_TAPER or distance < TrackGenerator.PIT_TAPER + 18.0
				var aim := _aim(car.s + 7.0, TrackGenerator.PIT_DRIVE_OFFSET) if peeling else track.pit_side * (track.half_width - 1.4)
				_steer_to(car, aim, 7.0 + car.speed() * 0.22)
		return
	var lane_end := TrackGenerator.PIT_LENGTH - TrackGenerator.PIT_TAPER
	var limit := 0.0
	if limiter and u < lane_end + 4.0:
		var ahead := maxf(TrackGenerator.PIT_TAPER - LINE_MARGIN - u, 0.0)
		limit = sqrt(TrackGenerator.PIT_SPEED * TrackGenerator.PIT_SPEED + 2.0 * APPROACH_DECEL * ahead)
	var offset := TrackGenerator.PIT_DRIVE_OFFSET
	var box := box_u(car, cars)
	if car.pit_state == State.ENTRY:
		var to_go := box - u
		if to_go < 17.0:
			offset = lerpf(TrackGenerator.PIT_BOX_OFFSET, TrackGenerator.PIT_DRIVE_OFFSET, clampf((to_go - 6.0) / 11.0, 0.0, 1.0))
		if not car.pit_cancel and to_go < 45.0:
			var stopping := sqrt(2.0 * 8.0 * maxf(to_go - 0.4, 0.0)) + 0.6
			limit = stopping if limit == 0.0 else minf(limit, stopping)
	else:
		var gone := u - box
		if gone < 16.0 and gone > -8.0:
			offset = lerpf(TrackGenerator.PIT_BOX_OFFSET, TrackGenerator.PIT_DRIVE_OFFSET, clampf(gone / 14.0, 0.0, 1.0))
		if u > lane_end - 6.0:
			offset = -2.6
	car.speed_limit = limit
	if car.pit_assist:
		var cruise := limit if limit > 0.0 else 55.0
		var look := 8.0 + car.speed() * 0.25
		_steer_to(car, _aim(car.s + look * 0.6, offset), look)
		car.throttle = clampf((cruise - car.speed()) * 0.35, 0.0, 0.7)
		car.brake = clampf((car.speed() - cruise - 0.3) * 0.2, 0.0, 1.0)

## Lateral aim on the pit side that never points into the barrier while it is opening.
func _aim(s: float, offset: float) -> float:
	var i := track.index_at(s)
	var room: float = (track.wall_left[i] if track.pit_side < 0.0 else track.wall_right[i]) - 2.3
	return track.pit_side * minf(track.half_width + offset, room)

func _steer_to(car: FormulaCarController, lateral: float, look: float) -> void:
	var target := track.point_at(car.s + look, lateral)
	var to := target - car.position
	var angle := atan2(to.dot(car.side()), to.dot(car.forward()))
	var distance := maxf(Vector2(to.x, to.z).length(), 3.0)
	var delta := atan(2.0 * FormulaCarController.WHEELBASE * sin(angle) / distance)
	car.direct_steer = true
	car.steer_input = clampf(delta / FormulaCarController.max_steer_at(car.vx, car.wetness), -1.0, 1.0)
