class_name DriverInput
extends Node
## Turns keyboard and gamepad state into smooth car inputs.  Both devices are always live,
## so the player can switch at any moment; the last one touched drives HUD hints and
## vibration.

signal device_changed(using_pad: bool)

const PAD_CURVE := 1.45
const KEY_RISE := 10.0           # full lock in a tenth of a second
const KEY_FALL := 14.0
const TRIGGER_DEADZONE := 0.04

var using_pad := false
var pad_id := 0

var _key_steer := 0.0
var _key_throttle := 0.0
var _key_brake := 0.0
var _held := 0.0
var _held_side := 0.0
var _buzz_time := 0.0
var _full_range := {}            # triggers that rest at -1 instead of 0

func _input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed:
		_use_pad(false, 0)
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		_use_pad(true, event.device)
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.3:
		_use_pad(true, event.device)

func _use_pad(value: bool, device: int) -> void:
	if value:
		pad_id = device
	if value != using_pad:
		using_pad = value
		device_changed.emit(value)

## Share of full steering a sensitivity setting allows at most.
static func sensitivity_reach(sensitivity: float) -> float:
	return minf(1.0, 0.4 + 0.6 * sensitivity)

static func stick_curve(raw: float, sensitivity: float = 1.0, deadzone: float = 0.08) -> float:
	var x := maxf(absf(raw) - deadzone, 0.0) / (1.0 - deadzone)
	var curve := clampf(PAD_CURVE / maxf(sensitivity, 0.1), 0.8, 2.6)
	return signf(raw) * pow(clampf(x, 0.0, 1.0), curve) * sensitivity_reach(sensitivity)

static func trigger_curve(raw: float) -> float:
	return clampf((raw - TRIGGER_DEADZONE) / (0.96 - TRIGGER_DEADZONE), 0.0, 1.0)

## Some pads report a trigger from -1 (released) to 1 instead of 0 to 1.
static func normalize_trigger(raw: float, full_range: bool) -> float:
	return clampf((raw + 1.0) * 0.5 if full_range else raw, 0.0, 1.0)

func _trigger(action: String, axis: JoyAxis) -> float:
	for device in Input.get_connected_joypads():
		var raw := Input.get_joy_axis(device, axis)
		var key := Vector2i(device, axis)
		if raw < -0.5:
			_full_range[key] = true
		if _full_range.has(key):
			return trigger_curve(normalize_trigger(raw, true))
	return trigger_curve(Input.get_action_raw_strength(action))

## Digital steering: near-instant turn-in, even faster return to centre.
func _ramp_steer(target: float, sensitivity: float, dt: float) -> void:
	if target == 0.0:
		_key_steer = move_toward(_key_steer, 0.0, dt * KEY_FALL)
	elif signf(target) != signf(_key_steer) and _key_steer != 0.0:
		_key_steer = move_toward(_key_steer, target, dt * (KEY_FALL + KEY_RISE * sensitivity))
	else:
		_key_steer = move_toward(_key_steer, target, dt * KEY_RISE * sensitivity)

## Share of the lock a digital key may ask for.  Only at very high speed is a short tap
## eased a little; holding the key, or a sliding tail, gives everything.
static func key_authority(speed: float, rear_slide: float, held: float) -> float:
	if absf(rear_slide) > 0.09:
		return 1.0
	var tapped := lerpf(1.0, 0.8, clampf((speed - 45.0) / 35.0, 0.0, 1.0))
	return lerpf(tapped, 1.0, smoothstep(0.10, 0.30, held))

func apply(car: FormulaCarController, dt: float) -> void:
	var speed := car.speed()
	var key := Input.get_axis("steer_left", "steer_right")
	_held = _held + dt if key != 0.0 and signf(key) == signf(_held_side) else 0.0
	_held_side = key
	var sensitivity := Settings.steer_sensitivity
	_ramp_steer(key, sensitivity, dt)
	var key_steer := _key_steer * key_authority(speed, car.slip_angle_rear, _held) * sensitivity_reach(sensitivity)
	var key_gas := 1.0 if Input.is_action_pressed("throttle") else 0.0
	var key_stop := 1.0 if Input.is_action_pressed("brake") else 0.0
	_key_throttle = move_toward(_key_throttle, key_gas, dt * (6.0 if key_gas > 0.0 else 12.0))
	_key_brake = move_toward(_key_brake, key_stop, dt * (7.0 if key_stop > 0.0 else 12.0))

	var raw := Input.get_action_raw_strength("pad_right") - Input.get_action_raw_strength("pad_left")
	var pad_steer := stick_curve(raw, sensitivity, Settings.pad_deadzone)
	var pad_gas := _trigger("pad_throttle", JOY_AXIS_TRIGGER_RIGHT)
	var pad_stop := _trigger("pad_brake", JOY_AXIS_TRIGGER_LEFT)

	car.steer_input = pad_steer if absf(pad_steer) > absf(key_steer) else key_steer
	car.direct_steer = false
	car.throttle = maxf(pad_gas, _key_throttle)
	car.brake = maxf(pad_stop, _key_brake)
	car.drs_request = Input.is_action_pressed("drs")
	car.ers_request = Input.is_action_pressed("ers")
	car.traction = Settings.traction
	car.stability_assist = Settings.stability
	car.abs_assist = Settings.abs_on
	car.pit_auto_limiter = Settings.pit_limiter_auto
	car.pit_assist = Settings.pit_assist
	car.substeps = FormulaCarController.SUBSTEPS

func reset() -> void:
	_key_steer = 0.0
	_key_throttle = 0.0
	_key_brake = 0.0
	_held = 0.0
	_held_side = 0.0

## One knock through the pad for contact with another car.
func bump(closing: float) -> void:
	if using_pad and Settings.vibration and closing > 1.0:
		Input.start_joy_vibration(pad_id, clampf(closing / 16.0, 0.3, 0.8), clampf(closing / 12.0, 0.3, 1.0), 0.22)
		_buzz_time = 0.22

## Rumble for kerbs, loaded corners, a sliding tail and impacts.
func feedback(car: FormulaCarController, dt: float) -> void:
	if not using_pad or not Settings.vibration:
		return
	_buzz_time -= dt
	if car.wall_hit > 2.0:
		Input.start_joy_vibration(pad_id, 0.5, clampf(car.wall_hit / 14.0, 0.35, 1.0), 0.28)
		_buzz_time = 0.28
		return
	if _buzz_time > 0.0:
		return
	var weak := 0.0
	var strong := 0.0
	if car.on_kerb and car.speed() > 10.0:
		weak = 0.45
		strong = 0.12
	elif car.off_track and car.speed() > 10.0:
		weak = 0.3
		strong = 0.25
	elif absf(car.lat_accel) > 28.0:
		weak = clampf((absf(car.lat_accel) - 28.0) / 70.0, 0.0, 0.3)
	if car.lockup or car.wheelspin:
		weak = maxf(weak, 0.35)
	if absf(car.slip_angle_rear) > 0.11 and car.speed() > 12.0:
		weak = maxf(weak, 0.3)
		strong = maxf(strong, clampf((absf(car.slip_angle_rear) - 0.11) * 3.0, 0.15, 0.5))
	if weak > 0.0 or strong > 0.0:
		Input.start_joy_vibration(pad_id, weak, strong, 0.12)
		_buzz_time = 0.1

func _exit_tree() -> void:
	Input.stop_joy_vibration(pad_id)
