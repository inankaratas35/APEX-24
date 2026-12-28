class_name FormulaCarController
extends Node3D
## Simcade open-wheel physics: four suspension rays against the track surface, a
## two-axle Pacejka-style tyre model, aero, slipstream, DRS, ERS and barrier response.
## Deterministic and independent of the physics server, so it also runs headless.

const MASS := 800.0
const INERTIA := 1150.0
const G := 9.8
const AXLE_F := 1.80
const AXLE_R := 1.70
const HALF_TRACK := 0.82
const SPRING := 180000.0
const DAMPER := 9000.0
const POWER := 735000.0
const ERS_POWER := 120000.0
const CDA := 1.35
const CLA := 3.6
const MU := 1.72
const GEAR_TOP := [25.0, 36.0, 47.0, 57.0, 67.0, 77.0, 87.0, 103.0]   # m/s
const WHEELS := [Vector2(-0.82, -1.80), Vector2(0.82, -1.80), Vector2(-0.82, 1.70), Vector2(0.82, 1.70)]

signal shifted(up: bool)

var track: TrackGenerator
var visual: CarVisual
var fx: CarFx
var driver_index := 0
var perf := 1.0

# Inputs.
var throttle := 0.0
var brake := 0.0
var steer_input := 0.0
var drs_request := false
var ers_request := false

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
var rpm := 4000.0
var ers := 1.0
var drs_open := false
var draft := 0.0
var wetness := 0.0
var on_kerb := false
var off_track := false
var lockup := false
var ers_active := false
var wall_hit := 0.0

var _heave := 0.0
var _heave_v := 0.0
var _pitch := 0.0
var _pitch_v := 0.0
var _roll := 0.0
var _roll_v := 0.0
var _ground := [0.0, 0.0, 0.0, 0.0]
var _base_y := 0.0

func setup(driver: int, generator: TrackGenerator, equal_performance: bool, with_visual: bool) -> void:
	driver_index = driver
	track = generator
	perf = 1.0 if equal_performance else float(RosterData.team_of(driver)["perf"])
	if with_visual:
		visual = CarVisual.new()
		add_child(visual)
		visual.setup(driver)
		fx = CarFx.new()
		add_child(fx)

func place(world_pos: Vector3, heading: float) -> void:
	position = world_pos
	yaw = heading
	vx = 0.0
	vy = 0.0
	yaw_rate = 0.0
	steer = 0.0
	steer_input = 0.0
	throttle = 0.0
	brake = 0.0
	idx = track.nearest_index(world_pos, -1) if idx <= 0 else track.nearest_index(world_pos, idx)
	if position.distance_to(track.pos[idx]) > 40.0:
		idx = track.nearest_index(world_pos, -1)
	s = track.progress_of(world_pos, idx)
	lateral = track.lateral(world_pos, idx)
	_base_y = track.surface_height(world_pos, idx)
	position.y = _base_y
	_heave = _base_y
	_heave_v = 0.0
	_pitch = 0.0
	_pitch_v = 0.0
	_roll = 0.0
	_roll_v = 0.0
	for i in 4:
		_ground[i] = _base_y
	_apply_transform()

## Put the car back on the centreline where it is now.
func reset_to_track() -> void:
	var target := track.point_at(s, clampf(lateral, -2.0, 2.0))
	place(target, track.yaw_at(s))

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

static func max_steer_at(v: float) -> float:
	return 0.36 / (1.0 + absf(v) / 36.0)

func step(dt: float) -> void:
	wall_hit = 0.0
	if drs_request and track.in_drs_zone(s) and brake < 0.1 and vx > 20.0:
		drs_open = true
	if brake > 0.1 or not track.in_drs_zone(s):
		drs_open = false
	var max_delta := max_steer_at(vx)
	steer = move_toward(steer, clampf(steer_input, -1.0, 1.0) * max_delta, dt * 1.6)
	steer = clampf(steer, -max_delta, max_delta)
	ers_active = ers_request and ers > 0.01 and throttle > 0.5
	ers = clampf(ers + dt * (0.22 * brake * clampf(vx / 30.0, 0.0, 1.0) + 0.012 - (0.13 if ers_active else 0.0)), 0.0, 1.0)

	idx = track.nearest_index(position, idx)
	lateral = track.lateral(position, idx)
	var hw := track.half_width
	var corner := absf(track.curvature[idx]) > 0.0045
	on_kerb = corner and absf(lateral) > hw - 0.7 and absf(lateral) < hw + 1.4 and speed() > 4.0
	off_track = absf(lateral) > hw + (TrackGenerator.KERB if corner else 0.2)

	for i in 4:
		_substep(dt / 4.0)
	_handle_walls()
	s = track.progress_of(position, idx)
	_update_gearbox()
	_apply_transform()

func _substep(dt: float) -> void:
	var fwd := forward()
	var rgt := side()
	var v := speed()

	# Suspension: one ray per wheel.
	var load := [0.0, 0.0, 0.0, 0.0]
	var ground := [0.0, 0.0, 0.0, 0.0]
	var static_c := MASS * G / (4.0 * SPRING)
	var total := 0.0
	var pitch_torque := 0.0
	var roll_torque := 0.0
	var rumble := sin(s * 9.0) * 0.012 if on_kerb else 0.0
	for i in 4:
		var w: Vector2 = WHEELS[i]
		var wp := position + rgt * w.x - fwd * w.y
		var h: float = track.surface_height(wp, idx) + rumble * (1.0 if i % 2 == 0 else -1.0)
		ground[i] = h
		var mount := _heave - _pitch * w.y + _roll * w.x
		var mount_v := _heave_v - _pitch_v * w.y + _roll_v * w.x
		var ground_v: float = clampf((h - _ground[i]) / dt, -6.0, 6.0)
		var compression := h - mount + static_c
		var f := 0.0
		if compression > 0.0:
			f = maxf(0.0, SPRING * compression - DAMPER * (mount_v - ground_v))
		_ground[i] = h
		load[i] = f
		total += f
		pitch_torque += -w.y * f
		roll_torque += w.x * f
	var downforce := 0.6 * CLA * v * v * (1.0 - 0.18 * draft)

	# Tyre grip.
	var mu := MU * perf * lerpf(1.0, 0.70, wetness)
	if off_track:
		mu *= 0.62
	elif on_kerb:
		mu *= 0.93
	var load_f: float = load[0] + load[1]
	var load_r: float = load[2] + load[3]

	# Longitudinal.
	var power := POWER * perf + (ERS_POWER if ers_active else 0.0)
	var drive := throttle * minf(power / maxf(absf(vx), 14.0), mu * load_r)
	if vx > GEAR_TOP[7]:
		drive = 0.0
	var brake_force := brake * minf(mu * (load_f + load_r), 44000.0)
	var reversing := brake > 0.3 and throttle < 0.1 and vx < 0.6
	if reversing:
		brake_force = 0.0
		drive = -3500.0 if vx > -8.0 else 0.0
	lockup = brake > 0.92 and vx > 22.0 and (wetness > 0.45 or absf(steer_input) > 0.55)
	var fx_rear := drive - brake_force * 0.42 * signf(vx)
	var fx_front := -brake_force * 0.58 * signf(vx)
	var drag_scale := (0.87 if drs_open else 1.0) * (1.0 - 0.32 * draft)
	var drag := 0.6 * CDA * drag_scale * vx * absf(vx)
	var rolling := 160.0 * clampf(vx, -1.0, 1.0) + (vx * 90.0 if off_track else 0.0)

	# Lateral: slip angles into a Pacejka magic formula, limited by the friction circle.
	var vx_safe := maxf(absf(vx), 4.0)
	var slip_f := atan2(vy + AXLE_F * yaw_rate, vx_safe) - steer * signf(vx + 0.01)
	var slip_r := atan2(vy - AXLE_R * yaw_rate, vx_safe)
	var use_f := clampf(absf(fx_front) / maxf(mu * load_f, 1.0), 0.0, 1.0)
	var use_r := clampf(absf(fx_rear) / maxf(mu * load_r, 1.0), 0.0, 1.0)
	var fy_front := -mu * load_f * sqrt(maxf(1.0 - use_f * use_f * 0.6, 0.0)) * _pacejka(slip_f, 10.0)
	var fy_rear := -mu * 1.07 * load_r * sqrt(maxf(1.0 - use_r * use_r * 0.45, 0.0)) * _pacejka(slip_r, 12.0)
	if lockup:
		fy_front *= 0.6

	var slope_f: float = ((ground[0] + ground[1]) - (ground[2] + ground[3])) * 0.5 / (AXLE_F + AXLE_R)
	var slope_r: float = ((ground[1] + ground[3]) - (ground[0] + ground[2])) * 0.5 / (2.0 * HALF_TRACK)
	var ax := (fx_rear + fx_front * cos(steer) - fy_front * sin(steer) - drag - rolling) / MASS - G * slope_f
	var ay := (fy_front * cos(steer) + fy_rear) / MASS - G * slope_r

	var was_forward := vx > 0.0
	vx += (ax + vy * yaw_rate) * dt
	vy += (ay - vx * yaw_rate) * dt
	yaw_rate += (AXLE_F * fy_front * cos(steer) - AXLE_R * fy_rear) / INERTIA * dt
	# Braking stops the car; it does not push it backwards unless reverse is engaged.
	if was_forward and vx < 0.0 and not reversing:
		vx = 0.0

	# Low speed: blend towards a kinematic bicycle so parking speeds stay stable.
	var blend := clampf((absf(vx) - 3.0) / 9.0, 0.0, 1.0)
	var kinematic := vx * tan(steer) / (AXLE_F + AXLE_R)
	if blend < 1.0:
		yaw_rate = lerpf(kinematic, yaw_rate, blend)
		vy = lerpf(0.0, vy, clampf(blend + 1.0 - dt * 20.0, 0.0, 1.0))
	# Forgiving spin recovery.
	var beta := atan2(vy, maxf(absf(vx), 1.0))
	if absf(beta) > 0.16 and v > 5.0:
		var help := clampf((absf(beta) - 0.16) * 6.0, 0.0, 1.0)
		yaw_rate *= 1.0 - dt * 4.0 * help
		vy *= 1.0 - dt * 2.5 * help
	yaw_rate = clampf(yaw_rate, -2.8, 2.8)

	yaw = wrapf(yaw - yaw_rate * dt, -PI, PI)
	var move := velocity() * dt
	position.x += move.x
	position.z += move.z

	# Body motion.
	_heave_v += ((total - downforce) / MASS - G) * dt
	_heave += _heave_v * dt
	_pitch_v += (pitch_torque + MASS * clampf(ax, -45.0, 20.0) * 0.14) / 1200.0 * dt
	_pitch += _pitch_v * dt
	_roll_v += (roll_torque + MASS * clampf(vx * yaw_rate, -45.0, 45.0) * 0.07) / 420.0 * dt
	_roll += _roll_v * dt
	var floor_y: float = (ground[0] + ground[1] + ground[2] + ground[3]) * 0.25
	if _heave < floor_y - 0.07:
		_heave = floor_y - 0.07
		_heave_v = maxf(_heave_v, 0.0)
	_base_y = floor_y
	position.y = _heave

static func _pacejka(slip: float, stiffness: float) -> float:
	var x := stiffness * slip
	return sin(1.55 * atan(x - 0.6 * (x - atan(x))))

func _handle_walls() -> void:
	idx = track.nearest_index(position, idx)
	lateral = track.lateral(position, idx)
	var limit_r := track.wall_right[idx] - 0.95
	var limit_l := track.wall_left[idx] - 0.95
	var push := 0.0
	if lateral > limit_r:
		push = lateral - limit_r
	elif lateral < -limit_l:
		push = lateral + limit_l
	if push == 0.0:
		return
	var n := track.right[idx] * signf(push)
	position -= track.right[idx] * push
	lateral -= push
	var v := velocity()
	var into := v.dot(n)
	if into > 0.0:
		wall_hit = into
		v -= n * into * 1.3
		v *= 1.0 - minf(into * 0.018, 0.45)
		set_velocity(v)
		yaw_rate *= 0.6
		# Nudge the nose back along the track so the car never sticks to a barrier.
		var want := track.yaw_at(s)
		if absf(angle_difference(yaw, want)) < 1.8:
			yaw = lerp_angle(yaw, want, clampf(0.04 + into * 0.01, 0.0, 0.2))

func _update_gearbox() -> void:
	var v := absf(vx)
	var old := gear
	while gear < 8 and v > GEAR_TOP[gear - 1] * 0.955:
		gear += 1
	while gear > 1 and v < GEAR_TOP[gear - 2] * 0.82:
		gear -= 1
	var target := 4000.0 + 8300.0 * clampf(v / GEAR_TOP[gear - 1], 0.0, 1.0)
	if v < 6.0:
		target = 4000.0 + 5500.0 * throttle
	rpm = lerpf(rpm, target, 0.45)
	if gear != old:
		shifted.emit(gear > old)

## Pitch and roll come from the suspension, so slope and banking are already included.
func _apply_transform() -> void:
	rotation = Vector3(clampf(_pitch, -0.3, 0.3), yaw, clampf(_roll, -0.3, 0.3))

func update_visuals(delta: float, led_on: bool, near: bool) -> void:
	if visual == null:
		return
	visual.update_visual(delta, vx, steer, drs_open, led_on)
	fx.update_fx(speed(), wetness, on_kerb, lockup, near)
