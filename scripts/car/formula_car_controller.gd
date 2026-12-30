class_name FormulaCarController
extends Node3D
## Simcade open-wheel physics: a two-axle combined-slip tyre model with wheel slip
## dynamics, traction control, ABS, stability and counter-steer assists, aero, slipstream,
## DRS, ERS and barrier response.  Suspension rays drive the body motion only, so grip
## never jumps on kerbs.  Independent of the physics server, so it also runs headless.

const MASS := 800.0
const INERTIA := 1550.0
const G := 9.8
const AXLE_F := 1.80           # centre of mass to front axle
const AXLE_R := 1.66           # centre of mass to rear axle
const WHEELBASE := AXLE_F + AXLE_R
const CG_HEIGHT := 0.30
const HALF_TRACK := 0.82
const SPRING := 180000.0
const DAMPER := 9000.0
const POWER := 735000.0
const ERS_POWER := 120000.0
const MAX_DRIVE := 14500.0     # N, torque limit through the middle gears
const LAUNCH_DRIVE := 8800.0  # N, from a standstill
const MAX_BRAKE := 46000.0
const CDA := 1.35
const CLA := 3.6
const AERO_FRONT := 0.45
const MU := 1.90
const REAR_GRIP := 1.09
const WET_GRIP := 0.76          # typical wet-road factor, used to narrow steering lock
const GEAR_TOP := [25.0, 36.0, 47.0, 57.0, 67.0, 77.0, 87.0, 103.0]   # m/s
const WHEELS := [Vector2(-0.82, -1.80), Vector2(0.82, -1.80), Vector2(-0.82, 1.66), Vector2(0.82, 1.66)]
const IDLE_RPM := 4000.0
const REDLINE_RPM := 15500.0
const SUBSTEPS := 4
## Limits of a launch: about two metres of air, however violent the hit.
const MAX_LAUNCH := 6.0
const MAX_TUMBLE := Vector2(2.5, 6.5)     # pitch and roll, rad/s
## Grip and rolling resistance beyond the kerb, by TrackGenerator.Runoff: grass, tarmac, gravel.
const OFF_GRIP := [0.62, 0.90, 0.55]
const OFF_DRAG := [90.0, 0.0, 240.0]
const AIR_G := 13.0              # in the air the car drops heavily rather than floats
const MAX_SPIN := 6.0            # rad/s after a blow; driving alone stays under 2.8
const MAX_LOCK := 0.46           # rad of road wheel, hairpins

enum Traction { OFF, MEDIUM, FULL }

signal shifted(up: bool)
## Emitted on barrier and car contact.  `local` is the contact direction in car space
## (x right, y forward).
signal impacted(speed: float, local: Vector2)

var track: TrackGenerator
var visual: CarVisual
var fx: CarFx
var driver_index := 0
var perf := 1.0
var damage := DamageModel.new()
var damage_mode: int = DamageModel.Mode.STANDARD
var tyres := TireSet.new()

# Pit stop choices and state.
var pit_request := false
var pit_cancel := false      # asked to drive through while already in the lane
var next_compound: int = TireSet.Compound.MEDIUM
var repair_selected := true
var manual_limiter := false
var pit_auto_limiter := true
var pit_assist := true
var substeps := SUBSTEPS      # tyre integration steps per tick; AI cars use fewer
var pit_state := 0           # PitSystem.State
var pit_timer := 0.0
var pit_stops := 0
var laps_left := 99
var ghost := false           # passing through other cars (see SmartGhostDirector)
var troll_timer := 0.0       # ghosted for charging at another car
var merging := false         # just out of the pits: no contact until clear of everyone
var merge_timer := 0.0
var reset_wanted := false     # waiting for a gap to be put back on the track
var hit_timer := 0.0         # recently in a collision

# Inputs.
var throttle := 0.0
var brake := 0.0
var steer_input := 0.0
## Computer drivers give a fraction of `max_steer_at`; a person's input goes through
## `driver_angle`, which reaches the tyres' limit at every speed.
var direct_steer := false
var drs_request := false
var ers_request := false

# Driver assists.
var traction: int = Traction.FULL
var stability_assist := true
var abs_assist := true

# Condition modifiers set by damage, tyres and the pit system.
var grip_front := 1.0
var grip_rear := 1.0
var downforce_front := 1.0
var downforce_rear := 1.0
var drag_mult := 1.0
var aero_downforce := 1.0        # the chosen wing level
var aero_drag := 1.0
var power_mult := 1.0
var steer_pull := 0.0         # fraction of the current lock
var bumpiness := 0.0
var drs_broken := false
var speed_limit := 0.0       # m/s, 0 = none

# State.
var vx := 0.0
var vy := 0.0
var yaw := 0.0
var yaw_rate := 0.0       # positive = turning right
var steer := 0.0          # road wheel angle, radians
var idx := 0
var s := 0.0
var lateral := 0.0
var gear := 1
var rpm := IDLE_RPM
var ers := 1.0
var drs_open := false
var draft := 0.0
var wetness := 0.0
var on_kerb := false
var off_track := false
var ground_kind := -1        # TrackGenerator.Runoff while off the road
var lockup := false
var wheelspin := false
var tc_active := false
var abs_active := false
var ers_active := false
var wall_hit := 0.0
var slip_ratio_front := 0.0
var slip_ratio_rear := 0.0
var slip_angle_front := 0.0
var slip_angle_rear := 0.0
var lat_accel := 0.0

## Airborne or rolling after a big hit; ordinary driving is suspended until it lands.
var air := false
var air_pitch := 0.0
var air_roll := 0.0
var upside_time := 0.0          # seconds lying on its side or roof, at rest
var roof_scrape := false        # sliding on the halo: sparks
var launches := 0               # for tests and statistics
var wrecked := false            # out of the race after a rollover (Realistic)
var recover_timer := 0.0        # ghosted just after being put back on its wheels
var wheel_travel := [0.0, 0.0, 0.0, 0.0]
var _air_vy := 0.0
var _pitch_rate := 0.0
var _roll_rate := 0.0
var _upset := 0.0               # seconds of lost composure after a knock
var shock := 0.0                # 0 .. 1: how badly; takes the assists away with it
var spinning := false           # sideways or backwards after a blow, until it is caught
var rubbing := 0.0              # just touched something: rubber smoke
var scraping := 0.0             # sliding along a barrier: sparks
var _loose_rear := 0.0          # rear tyres knocked off their grip
var _kick_steer := 0.0

var _u_front := 0.0
var _u_rear := 0.0
var _ax := 0.0
var _shift_cut := 0.0
var _heave := 0.0
var _heave_v := 0.0
var _pitch := 0.0
var _pitch_v := 0.0
var _roll := 0.0
var _roll_v := 0.0
var _ground := [0.0, 0.0, 0.0, 0.0]
var _ground_prev := [0.0, 0.0, 0.0, 0.0]

func setup(driver: int, generator: TrackGenerator, equal_performance: bool, with_visual: bool, custom: Dictionary = {}) -> void:
	driver_index = driver
	var design := CarCustom.sanitize(custom)
	aero_downforce = CarCustom.AERO_DOWNFORCE[design["aero"]]
	aero_drag = CarCustom.AERO_DRAG[design["aero"]]
	track = generator
	perf = 1.0 if equal_performance else float(RosterData.team_of(driver)["perf"])
	damage.changed.connect(func(_lost: float) -> void: apply_condition())
	if with_visual:
		visual = CarVisual.new()
		add_child(visual)
		visual.setup(driver, design)
		fx = CarFx.new()
		add_child(fx)

func place(world_pos: Vector3, heading: float) -> void:
	_end_air()
	upside_time = 0.0
	_upset = 0.0
	shock = 0.0
	spinning = false
	rubbing = 0.0
	scraping = 0.0
	_loose_rear = 0.0
	_kick_steer = 0.0
	_shift_cut = 0.0
	drs_open = false
	lat_accel = 0.0
	position = world_pos
	yaw = heading
	stop()
	steer = 0.0
	steer_input = 0.0
	throttle = 0.0
	brake = 0.0
	idx = track.nearest_index(world_pos, -1) if idx <= 0 else track.nearest_index(world_pos, idx)
	if position.distance_to(track.pos[idx]) > 40.0:
		idx = track.nearest_index(world_pos, -1)
	s = track.progress_of(world_pos, idx)
	lateral = track.lateral(world_pos, idx)
	var base := track.surface_height(world_pos, idx)
	position.y = base
	_heave = base
	_heave_v = 0.0
	_pitch = 0.0
	_pitch_v = 0.0
	_roll = 0.0
	_roll_v = 0.0
	for i in 4:
		_ground[i] = base
		_ground_prev[i] = base
	_apply_transform()

## Re-derives the driving modifiers and the look of the car from its damage.
func apply_condition() -> void:
	damage.apply_to(self, damage_mode)
	if visual != null:
		visual.set_damage(damage)

## Zeroes all motion, including wheel spin.
func stop() -> void:
	vx = 0.0
	vy = 0.0
	yaw_rate = 0.0
	_u_front = 0.0
	_u_rear = 0.0
	_ax = 0.0

## Put the car back on the centreline where it is now.
func reset_to_track() -> void:
	var target := track.point_at(s, clampf(lateral, -2.0, 2.0))
	place(target, track.yaw_at(s))

## Throws the car: `up` m/s, nose and roll rates in rad/s, and a spin.
func launch(up: float, pitch_rate: float, roll_rate: float, yaw_kick: float) -> void:
	if not air:
		air = true
		launches += 1
		air_pitch = _pitch
		air_roll = _roll
		position.y += 0.05
	_air_vy = clampf(up, _air_vy, maxf(MAX_LAUNCH, _air_vy))
	_pitch_rate = clampf(_pitch_rate + pitch_rate, -MAX_TUMBLE.x, MAX_TUMBLE.x)
	_roll_rate = clampf(_roll_rate + roll_rate, -MAX_TUMBLE.y, MAX_TUMBLE.y)
	yaw_rate = clampf(yaw_rate + yaw_kick, -5.0, 5.0)
	upside_time = 0.0

## A knock that unsettles the car: yaw and roll, less grip, less help from the assists and
## a steering kick-back the driver has to catch.  `yaw` + turns right.  `severity` 0 .. 1.
func upset(yaw: float, roll: float, seconds: float, severity: float = -1.0) -> void:
	var hard := severity if severity >= 0.0 else clampf(absf(yaw) * 0.6 + absf(roll) * 0.2, 0.0, 1.0)
	yaw_rate = clampf(yaw_rate + yaw, -MAX_SPIN, MAX_SPIN)
	_roll_v += roll
	_upset = maxf(_upset, seconds)
	shock = maxf(shock, hard)

## The steering wheel jerks in the driver's hands.  Contacts that go on do not add up.
func kickback(angle: float) -> void:
	if absf(angle) > absf(_kick_steer):
		_kick_steer = clampf(angle, -0.06, 0.06)

func break_loose(amount: float) -> void:
	_loose_rear = maxf(_loose_rear, amount)

## A jolt straight up: the springs take it without the car leaving the ground.
func hop(up: float) -> void:
	_heave_v += up
	_pitch_v += up * 0.6

func unsettled() -> float:
	return _upset

## Share of the tyres' grip not already in use: a car braking or cornering at the limit,
## or on a wet road, is the easier one to turn round.
func grip_reserve() -> float:
	return clampf(1.0 - absf(lat_accel) / corner_grip(speed(), wetness) - brake * 0.35 - wetness * 0.25, 0.0, 1.0)

## A spin begins when a knocked car points far from where it is going, and lasts until it
## has slowed down or come straight again.
func _update_spin() -> void:
	var v := speed()
	var beta := absf(atan2(vy, vx))
	if not spinning:
		spinning = shock > 0.25 and v > 6.0 and (beta > 0.45 or absf(yaw_rate) > 2.2)
	elif v < 3.0 or (beta < 0.18 and absf(yaw_rate) < 0.7):
		spinning = false
	if spinning:
		shock = maxf(shock, 0.6)
		_upset = maxf(_upset, 0.2)

func _end_air() -> void:
	air = false
	roof_scrape = false
	air_pitch = 0.0
	air_roll = 0.0
	_air_vy = 0.0
	_pitch_rate = 0.0
	_roll_rate = 0.0
	if visual != null:
		visual.position = Vector3.ZERO

## Flight, tumbling and sliding on the roof.
func _step_air(dt: float) -> void:
	idx = track.nearest_index(position, idx)
	var ground := track.surface_height(position, idx)
	_air_vy -= AIR_G * dt
	position.y += _air_vy * dt
	var upright := cos(air_roll) * cos(air_pitch)
	var down := position.y <= ground
	roof_scrape = false
	if down:
		position.y = ground
		var impact := -_air_vy
		if upright > 0.75:
			# Back on its wheels: settle and carry on, shaken.
			_heave = ground
			_heave_v = -minf(impact, 5.0) * 0.35
			var lean := wrapf(air_roll, -PI, PI)
			var nose := wrapf(air_pitch, -PI, PI)
			_end_air()
			_roll = clampf(lean, -0.25, 0.25)
			_pitch = clampf(nose, -0.2, 0.2)
			_upset = 0.6
			if impact > 2.0:
				impacted.emit(impact, Vector2(0.0, 0.1))
			return
		# On its side or roof: scraping along until it stops.
		roof_scrape = speed() > 4.0
		_air_vy = impact * 0.2 if impact > 3.0 else 0.0
		var slow := move_toward(speed(), 0.0, 11.0 * dt)
		if speed() > 0.01:
			set_velocity(velocity().normalized() * slow)
		yaw_rate = move_toward(yaw_rate, 0.0, 2.5 * dt)
		# It rolls on to whichever resting attitude is nearest: roof, side or wheels.
		var rest := roundf(air_roll / (PI * 0.5)) * PI * 0.5
		_roll_rate = lerpf(_roll_rate, (rest - air_roll) * 6.0, minf(dt * 5.0, 1.0))
		_pitch_rate = lerpf(_pitch_rate, -wrapf(air_pitch, -PI, PI) * 6.0, minf(dt * 6.0, 1.0))
		upside_time = upside_time + dt if speed() < 1.5 and absf(_roll_rate) < 0.4 else 0.0
	air_pitch += _pitch_rate * dt
	air_roll += _roll_rate * dt
	yaw = wrapf(yaw - yaw_rate * dt, -PI, PI)
	var move := velocity()
	position.x += move.x * dt
	position.z += move.z * dt
	set_velocity(move * (1.0 - 0.06 * dt))
	_handle_walls()
	s = track.progress_of(position, idx)
	lateral = track.lateral(position, idx)

func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))

func side() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))

func velocity() -> Vector3:
	return forward() * vx + side() * vy

func set_velocity(v: Vector3) -> void:
	vx = v.dot(forward())
	vy = v.dot(side())

func speed() -> float:
	return sqrt(vx * vx + vy * vy)

func speed_kmh() -> float:
	return speed() * 3.6

## Lateral acceleration the tyres and wings can hold at `v`, m/s².
static func corner_grip(v: float, wet: float = 0.0) -> float:
	return MU * (G + 0.6 * CLA * v * v / MASS) * lerpf(1.0, WET_GRIP, wet)

## Lock used by computer drivers and the pit assist: close to what the tyres need.
static func max_steer_at(v: float, wet: float = 0.0) -> float:
	var speed_sq := maxf(v * v, 1.0)
	var allowance := lerpf(0.09, 0.025, clampf((absf(v) - 10.0) / 50.0, 0.0, 1.0))
	return clampf(atan(WHEELBASE * corner_grip(v, wet) / speed_sq) + allowance, 0.028, 0.36)

## Road-wheel angle for a person's steering input (-1..1).  The first part is the angle
## that geometry needs to corner at the limit; the cubic part adds the tyre slip angle, so
## small inputs stay calm and full input makes the front tyres bite hard.
static func driver_angle(input: float, v: float, wet: float = 0.0) -> float:
	var x := clampf(input, -1.0, 1.0)
	var geometric := minf(atan(WHEELBASE * corner_grip(v, wet) / maxf(v * v, 1.0)), 0.40)
	var bite := lerpf(0.090, 0.058, clampf((absf(v) - 12.0) / 40.0, 0.0, 1.0))
	return clampf(x * geometric + x * x * x * bite, -MAX_LOCK, MAX_LOCK)

func step(dt: float) -> void:
	wall_hit = 0.0
	damage.tick(dt)
	if wrecked:
		throttle = 0.0
		brake = 1.0
	_upset = maxf(_upset - dt, 0.0)
	if _upset <= 0.0:
		shock = move_toward(shock, 0.0, dt * 1.5)
	_loose_rear = move_toward(_loose_rear, 0.0, dt * 0.7)
	rubbing = maxf(rubbing - dt, 0.0)
	scraping = maxf(scraping - dt, 0.0)
	_kick_steer = move_toward(_kick_steer, 0.0, dt * 0.25)
	if air:
		drs_open = false
		_step_air(dt)
		_apply_transform()
		return
	if drs_request and not drs_broken and track.in_drs_zone(s) and brake < 0.1 and vx > 20.0:
		drs_open = true
	if brake > 0.1 or drs_broken or not track.in_drs_zone(s):
		drs_open = false
	ers_active = ers_request and ers > 0.01 and throttle > 0.5
	ers = clampf(ers + dt * (0.22 * brake * clampf(vx / 30.0, 0.0, 1.0) + 0.012 - (0.13 if ers_active else 0.0)), 0.0, 1.0)

	idx = track.nearest_index(position, idx)
	lateral = track.lateral(position, idx)
	var hw := track.half(idx)
	var corner := absf(track.curvature[idx]) > 0.0045
	var in_lane := track.in_pit_lane(s, lateral)
	on_kerb = not in_lane and corner and absf(lateral) > hw - 0.7 and absf(lateral) < hw + 1.4 and speed() > 4.0
	off_track = not in_lane and absf(lateral) > hw + (TrackGenerator.KERB if corner else 0.2)
	ground_kind = track.runoff_at(idx, lateral) if off_track else -1

	_update_spin()
	tc_active = false
	abs_active = false
	for i in substeps:
		_substep(dt / substeps)
	_shift_cut = maxf(_shift_cut - dt, 0.0)
	_body_motion(dt)
	for i in 4:
		var w: Vector2 = WHEELS[i]
		wheel_travel[i] = clampf(_ground[i] - (_heave - _pitch * w.y + _roll * w.x), -0.07, 0.07)
	_handle_walls()
	var abuse := clampf((absf(slip_angle_rear) - 0.07) * 7.0 + maxf(absf(slip_ratio_rear) - 0.06, 0.0) * 3.0 + (0.5 if lockup else 0.0), 0.0, 1.0)
	tyres.update(dt, speed(), wetness, abuse)
	s = track.progress_of(position, idx)
	_update_gearbox(dt)
	_apply_transform()

func _substep(dt: float) -> void:
	var v := speed()
	var vx_abs := maxf(absf(vx), 4.0)
	var direction := 1.0 if vx >= 0.0 else -1.0

	# Vertical loads: static split, aero and filtered longitudinal weight transfer.
	var downforce := 0.6 * CLA * v * v * (1.0 - 0.18 * draft) * aero_downforce * track.wing_level()
	var transfer := MASS * clampf(_ax, -45.0, 20.0) * CG_HEIGHT / WHEELBASE
	var static_f := MASS * G * AXLE_R / WHEELBASE
	var static_r := MASS * G * AXLE_F / WHEELBASE
	var load_f := maxf(static_f + downforce * AERO_FRONT * downforce_front - transfer, static_f * 0.35)
	var load_r := maxf(static_r + downforce * (1.0 - AERO_FRONT) * downforce_rear + transfer, static_r * 0.55)

	var mu := MU * perf * tyres.grip(wetness) * track.track_grip()
	mu *= 1.0 - 0.2 * shock
	# How much the assists can still do: nothing in a spin, little just after a big knock.
	var control := 0.0 if spinning else 1.0 - 0.9 * shock
	if off_track:
		mu *= OFF_GRIP[ground_kind]
	elif on_kerb:
		mu *= 0.94
	var grip_f := mu * load_f * grip_front
	var grip_r := mu * REAR_GRIP * load_r * grip_rear * (1.0 - 0.6 * _loose_rear)

	# Steering, plus automatic counter-steer while the tail is out.
	var input := clampf(steer_input, -1.0, 1.0)
	var lock := max_steer_at(vx, wetness) if direct_steer else absf(driver_angle(1.0, vx, wetness))
	var rear_slide := atan2(vy - AXLE_R * yaw_rate, vx_abs)
	var wanted := input * lock if direct_steer else driver_angle(input, vx, wetness)
	var command := wanted
	if signf(rear_slide) == signf(wanted) and absf(wanted) > 0.01:
		command = wanted * (1.0 + minf(absf(rear_slide) * 3.0, 1.0))
	if stability_assist and v > 10.0 and vx > 0.0 and absf(rear_slide) > 0.07:
		command += signf(rear_slide) * minf((absf(rear_slide) - 0.07) * 0.8, 0.16) * control
	command += steer_pull * lock * clampf(v / 30.0, 0.0, 1.0) + _kick_steer
	var reach := 0.4 if direct_steer else MAX_LOCK + 0.04
	steer = move_toward(steer, clampf(command, -reach, reach), dt * (2.2 if direct_steer else 7.0))

	slip_angle_front = atan2(vy + AXLE_F * yaw_rate, vx_abs) - steer * direction
	slip_angle_rear = atan2(vy - AXLE_R * yaw_rate, vx_abs)

	# Engine.
	var power := (POWER * perf + (ERS_POWER if ers_active else 0.0)) * power_mult
	# Off the line the gearbox and tyres, not the engine, decide how hard the car pulls.
	var pull := lerpf(LAUNCH_DRIVE, MAX_DRIVE, clampf((absf(vx) - 20.0) / 30.0, 0.0, 1.0))
	var drive := throttle * minf(power / maxf(absf(vx), 12.0), pull)
	if vx > GEAR_TOP[7]:
		drive = 0.0
	if _shift_cut > 0.0:
		drive *= 0.45
	var pedal := brake
	var reversing := brake > 0.3 and throttle < 0.1 and vx < 0.6
	if reversing:
		pedal = 0.0
		drive = -3500.0 if vx > -8.0 else 0.0
	if speed_limit > 0.0 and vx > speed_limit - 0.6:
		drive *= clampf((speed_limit - vx) / 0.6, 0.0, 1.0)
		pedal = maxf(pedal, clampf((vx - speed_limit - 0.2) * 0.25, 0.0, 0.75))

	# Traction control limits torque to what the rear tyres can take on top of cornering.
	if traction != Traction.OFF and drive > 0.0:
		var full := traction == Traction.FULL
		var budget := TireModel.longitudinal_budget(slip_angle_rear, grip_r, 0.9 if full else 1.3, 0.34 if full else 0.7)
		if full and absf(rear_slide) > 0.09 and v > 8.0:
			budget *= clampf(1.0 - (absf(rear_slide) - 0.09) * 6.0, 0.2, 1.0)
		if full and slip_ratio_rear > TireModel.PEAK_RATIO * 1.2:
			budget *= 0.5
		if drive > budget:
			drive = budget
			tc_active = true

	# Brakes: front biased, and load-proportional when an assist is allowed to manage it.
	var total_brake := pedal * MAX_BRAKE
	var share_f := 0.58
	if abs_assist or stability_assist:
		share_f = clampf(load_f / (load_f + load_r) * 1.06, 0.5, 0.68)
	var brake_f := total_brake * share_f
	var brake_r := total_brake * (1.0 - share_f)
	if absf(vx) > 3.0:
		if abs_assist:
			var limit_f := TireModel.longitudinal_budget(slip_angle_front, grip_f, 0.97, 0.45)
			var limit_r := TireModel.longitudinal_budget(slip_angle_rear, grip_r, 0.85, 0.3)
			if brake_f > limit_f:
				brake_f = limit_f
				abs_active = true
			if brake_r > limit_r:
				brake_r = limit_r
				abs_active = true
	elif pedal > 0.0:
		brake_f = minf(brake_f, grip_f * 0.6)
		brake_r = minf(brake_r, grip_r * 0.6)
	var engine_brake := 0.0
	if throttle < 0.05 and vx > 8.0 and not reversing:
		engine_brake = 900.0 if stability_assist else 1500.0

	_u_front = TireModel.wheel_step(_u_front, 0.0, brake_f, vx, slip_angle_front, grip_f, 28.0, dt)
	_u_rear = TireModel.wheel_step(_u_rear, drive, brake_r + engine_brake, vx, slip_angle_rear, grip_r, 55.0, dt)
	var reference := maxf(absf(vx), 5.0)
	slip_ratio_front = _u_front / reference
	slip_ratio_rear = _u_rear / reference
	var front := TireModel.forces(slip_ratio_front, slip_angle_front, grip_f)
	var rear := TireModel.forces(slip_ratio_rear, slip_angle_rear, grip_r)
	lockup = slip_ratio_front < -0.35 and v > 10.0
	wheelspin = slip_ratio_rear > 0.2 and v > 1.0

	# A low-downforce circuit is also a low-drag one.
	var drag_scale := (0.87 if drs_open else 1.0) * (1.0 - 0.32 * draft) * drag_mult * aero_drag * (0.4 + 0.6 * track.wing_level())
	var drag := 0.6 * CDA * drag_scale * vx * absf(vx)
	var rolling: float = 160.0 * clampf(vx, -1.0, 1.0) + (vx * OFF_DRAG[ground_kind] if off_track else 0.0)

	var slope_f: float = ((_ground[0] + _ground[1]) - (_ground[2] + _ground[3])) * 0.5 / WHEELBASE
	var slope_r: float = ((_ground[1] + _ground[3]) - (_ground[0] + _ground[2])) * 0.5 / (2.0 * HALF_TRACK)
	var side_f := front.y * cos(steer) + front.x * sin(steer) * direction
	var ax := (rear.x + front.x * cos(steer) - front.y * sin(steer) * direction - drag - rolling) / MASS - G * slope_f
	var ay := (side_f + rear.y) / MASS - G * slope_r * 0.5
	_ax += (ax - _ax) * minf(dt * 14.0, 1.0)
	lat_accel = vx * yaw_rate

	var moment := AXLE_F * side_f - AXLE_R * rear.y
	# Stability control: brake individual wheels (modelled as a yaw moment) towards the
	# yaw rate the steering is asking for.
	if stability_assist and vx > 6.0:
		var limit := mu * (G + downforce / MASS) / vx
		var target := clampf(vx * tan(wanted) / WHEELBASE, -limit, limit)
		var gain := 2500.0
		if not direct_steer:
			# A person's input asks for that share of the fastest turn possible right now,
			# and the assist pulls the nose there at once.
			target = input * minf(vx * tan(lock) / WHEELBASE, limit * 0.97)
			gain = 11000.0
		var over := absf(yaw_rate) > absf(target) + 0.02 or signf(yaw_rate) != signf(target)
		# A person's sharper steering needs firmer catching once the nose overshoots.
		var catch := 19000.0 if direct_steer else 42000.0
		# Just after a knock the assist is slow to react: the driver has to catch it.
		moment += clampf((target - yaw_rate) * (catch if over else gain), -18000.0, 18000.0) * control

	var was_forward := vx > 0.0
	vx += (ax + vy * yaw_rate) * dt
	vy += (ay - vx * yaw_rate) * dt
	yaw_rate += moment / INERTIA * dt
	# Braking stops the car; it does not push it backwards unless reverse is engaged.
	if was_forward and vx < 0.0 and not reversing and not spinning:
		vx = 0.0
		_u_front = 0.0
		_u_rear = maxf(_u_rear, 0.0)

	# Low speed: blend towards a kinematic bicycle so parking speeds stay stable.
	var blend := clampf(((speed() if shock > 0.2 else absf(vx)) - 3.0) / 8.0, 0.0, 1.0)
	if blend < 1.0:
		var kinematic := vx * tan(steer) / WHEELBASE
		yaw_rate = lerpf(kinematic, yaw_rate, blend)
		vy = lerpf(0.0, vy, clampf(blend + 1.0 - dt * 20.0, 0.0, 1.0))
	if stability_assist:
		var beta := atan2(vy, maxf(absf(vx), 1.0))
		if absf(beta) > 0.11 and v > 5.0:
			var help := clampf((absf(beta) - 0.11) * 8.0, 0.0, 1.0)
			vy *= 1.0 - dt * 3.0 * help * control
	var cap := MAX_SPIN if shock > 0.2 else 2.8
	yaw_rate = clampf(yaw_rate, -cap, cap)

	yaw = wrapf(yaw - yaw_rate * dt, -PI, PI)
	var move := velocity() * dt
	position.x += move.x
	position.z += move.z

## Heave, pitch and roll from four rays against the track surface.
func _body_motion(dt: float) -> void:
	var fwd := forward()
	var rgt := side()
	var rumble := sin(s * 9.0) * 0.012 if on_kerb else 0.0
	if bumpiness > 0.0:
		rumble += sin(s * 4.3) * 0.006 * bumpiness * clampf(speed() / 30.0, 0.0, 1.0)
	for i in 4:
		var w: Vector2 = WHEELS[i]
		var wp := position + rgt * w.x - fwd * w.y
		_ground_prev[i] = _ground[i]
		_ground[i] = track.surface_height(wp, idx) + rumble * (1.0 if i % 2 == 0 else -1.0)
	var static_c := MASS * G / (4.0 * SPRING)
	var downforce := 0.6 * CLA * vx * vx
	var h := dt * 0.25
	var floor_y: float = (_ground[0] + _ground[1] + _ground[2] + _ground[3]) * 0.25
	for step_index in 4:
		var total := 0.0
		var pitch_torque := 0.0
		var roll_torque := 0.0
		for i in 4:
			var w: Vector2 = WHEELS[i]
			var mount := _heave - _pitch * w.y + _roll * w.x
			var mount_v := _heave_v - _pitch_v * w.y + _roll_v * w.x
			var ground_v: float = clampf((_ground[i] - _ground_prev[i]) / dt, -6.0, 6.0)
			var compression: float = _ground[i] - mount + static_c
			if compression > 0.0:
				var f := maxf(0.0, SPRING * compression - DAMPER * (mount_v - ground_v))
				total += f
				pitch_torque += -w.y * f
				roll_torque += w.x * f
		_heave_v += ((total - downforce) / MASS - G) * h
		_heave += _heave_v * h
		_pitch_v += (pitch_torque + MASS * clampf(_ax, -45.0, 20.0) * 0.14) / 1200.0 * h
		_pitch += _pitch_v * h
		_roll_v += (roll_torque + MASS * clampf(vx * yaw_rate, -45.0, 45.0) * 0.07) / 420.0 * h
		_roll += _roll_v * h
	if _heave < floor_y - 0.07:
		_heave = floor_y - 0.07
		_heave_v = maxf(_heave_v, 0.0)
	position.y = _heave

## The barriers: an impulse at whichever corner of the car reaches them, so a glancing hit
## turns the car and slides it along, and a square one stops it.
func _handle_walls() -> void:
	var before := lateral
	idx = track.nearest_index(position, idx)
	lateral = track.lateral(position, idx)
	var limits := track.lateral_limits(idx, before, track.progress_of(position, idx))
	var out := 1.0 if lateral > (limits.x + limits.y) * 0.5 else -1.0
	var n: Vector3 = track.right[idx] * out
	var toward := Vector2(n.dot(side()), n.dot(forward()))
	# The limits are for the car's flank; its nose and tail reach much further.
	var reach := maxf(absf(toward.y) * 2.6 + absf(toward.x) * 0.95 - 0.95, 0.0)
	var push := lateral - ((limits.y - reach) if out > 0.0 else (limits.x + reach))
	if push * out <= 0.0:
		return
	position -= track.right[idx] * push
	lateral -= push
	var at := Vector2(clampf(toward.x * 3.0, -1.0, 1.0) * 0.95, clampf(toward.y * 2.0, -1.0, 1.0) * 2.5)
	var r := side() * at.x + forward() * at.y
	var v := velocity()
	var point := v + Vector3(-r.z, 0.0, r.x) * yaw_rate
	var into := point.dot(n)
	if into <= 0.0 and v.dot(n) <= 0.0:
		return
	var along := point - n * into
	along.y = 0.0
	scraping = 0.15 if along.length() > 8.0 else scraping
	if into > 0.0:
		wall_hit = into
		var bounce := lerpf(0.2, 0.06, clampf(into / 12.0, 0.0, 1.0))
		var lever := r.x * n.z - r.z * n.x
		var jn := (1.0 + bounce) * into / (1.0 / MASS + lever * lever / INERTIA)
		var slide := along.length()
		var jt := minf(0.3 * jn, slide * MASS * 0.3)
		var impulse := -n * jn - (along / slide if slide > 0.001 else Vector3.ZERO) * jt
		v += impulse / MASS
		impulse.y = 0.0
		var turn := clampf((r.x * impulse.z - r.z * impulse.x) / INERTIA * 0.45, -4.0, 4.0)
		var hard := clampf(into * 0.05 + absf(turn) * 0.25 - 0.1, 0.0, 1.0)
		upset(turn, 0.0, 0.1 + hard * 0.8, hard)
		if into > 14.0:
			hop(minf((into - 14.0) * 0.06, 1.0))
	v -= n * maxf(v.dot(n), 0.0)
	# Crumpling and friction take speed with them.
	v *= 1.0 - clampf((into - 3.0) * 0.006, 0.0, 0.3)
	set_velocity(v)
	_u_front = 0.0
	_u_rear = 0.0
	if into > 0.6:
		impacted.emit(into, toward)
	if into < 4.0:
		# Nudge the nose back along the track so a scrape never sticks.
		var want := track.yaw_at(s)
		if absf(angle_difference(yaw, want)) < 1.0:
			yaw = lerp_angle(yaw, want, 0.04)

func _update_gearbox(dt: float) -> void:
	var v := absf(vx)
	var old := gear
	while gear < 8 and v > GEAR_TOP[gear - 1] * 0.955:
		gear += 1
	while gear > 1 and v < GEAR_TOP[gear - 2] * 0.82:
		gear -= 1
	var wheel := maxf(v + _u_rear, 0.0)
	var target := IDLE_RPM + 11000.0 * clampf(wheel / GEAR_TOP[gear - 1], 0.0, 1.05)
	if v < 6.0:
		target = maxf(target, IDLE_RPM + 7000.0 * throttle)
	rpm = minf(lerpf(rpm, target, minf(dt * 28.0, 1.0)), REDLINE_RPM)
	if gear != old:
		if gear > old:
			_shift_cut = 0.055
		shifted.emit(gear > old)

## Pitch and roll come from the suspension, so slope and banking are already included.
## Sets the node's attitude; also used for cars driven from the network.
func pose() -> void:
	_apply_transform()

## True when lying on its side or roof.
func overturned() -> bool:
	return air and cos(air_roll) * cos(air_pitch) < 0.5

func _apply_transform() -> void:
	if visual != null and not air:
		visual.position = Vector3.ZERO
	if air:
		rotation = Vector3(air_pitch, yaw, air_roll)
		if visual != null:
			# Tumble about the middle of the car, not the point between its wheels.
			var turn := Basis.from_euler(Vector3(air_pitch, 0.0, air_roll))
			visual.position = turn.inverse() * Vector3(0.0, 0.45, 0.0) - Vector3(0.0, 0.45, 0.0)
		return
	rotation = Vector3(clampf(_pitch, -0.3, 0.3), yaw, clampf(_roll, -0.3, 0.3))

func update_visuals(delta: float, led_on: bool, near: bool) -> void:
	if visual == null:
		return
	visual.set_compound(tyres.compound)
	visual.set_ghost(ghost)
	visual.update_visual(delta, vx + _u_rear * 0.5, steer, drs_open, led_on, self if near else null)
	var smoking := near and damage_mode >= DamageModel.Mode.STANDARD and (damage.heat > 0.25 or damage.zones[DamageModel.Zone.ENGINE_COVER] < 0.3)
	fx.update_fx(speed(), wetness, on_kerb, lockup or wheelspin or rubbing > 0.0 or (spinning and speed() > 8.0), near, smoking, scraping > 0.0)
