class_name DamageModel
extends RefCounted
## Integrity (1 = new, 0 = destroyed) of the seven zones of one car, how impacts wear them
## and what that does to the way the car drives.

enum Mode { OFF, VISUAL, STANDARD, REALISTIC }
enum Zone { FRONT_WING_L, FRONT_WING_R, REAR_WING, SUSPENSION_F, SUSPENSION_R, FLOOR, ENGINE }

const COUNT := 7
const WALL_THRESHOLD := 3.2     # m/s into the barrier below which only paint suffers
const CAR_THRESHOLD := 6.0

signal changed(lost: float)

var zones: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
var scratches := 0.0
var _cooldown := 0.0
var _pull_side := 1.0

func tick(dt: float) -> void:
	_cooldown = maxf(_cooldown - dt, 0.0)

## `local` points from the car towards what it hit (x right, y forward).
func impact(speed: float, local: Vector2, mode: int, from_car: bool) -> float:
	if mode == Mode.OFF or _cooldown > 0.0:
		return 0.0
	var dir := local.normalized() if local.length() > 0.01 else Vector2(0, 1)
	scratches = minf(scratches + speed * 0.025, 1.0)
	var threshold := CAR_THRESHOLD if from_car else WALL_THRESHOLD
	if mode == Mode.REALISTIC:
		threshold *= 0.8
	if speed <= threshold:
		changed.emit(0.0)
		return 0.0
	_cooldown = 0.35
	var severity := (speed - threshold) * (0.09 if mode == Mode.REALISTIC else 0.065)
	if from_car:
		# Wheel-to-wheel contact is part of racing: it wears far less than a barrier.
		severity *= 0.5
	var front := clampf((dir.y - 0.15) / 0.55, 0.0, 1.0)
	var rear := clampf((-dir.y - 0.15) / 0.55, 0.0, 1.0)
	var side := 1.0 - maxf(front, rear) * 0.8
	var weight: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	weight[Zone.FRONT_WING_L] = front * (1.0 if dir.x <= 0.25 else 0.3)
	weight[Zone.FRONT_WING_R] = front * (1.0 if dir.x >= -0.25 else 0.3)
	weight[Zone.REAR_WING] = rear
	weight[Zone.SUSPENSION_F] = front * 0.3 + (side * 0.6 if dir.y >= 0.0 else side * 0.2)
	weight[Zone.SUSPENSION_R] = rear * 0.35 + (side * 0.6 if dir.y < 0.0 else side * 0.2)
	weight[Zone.FLOOR] = side * 0.45
	weight[Zone.ENGINE] = rear * 0.35 + (0.3 if speed > 14.0 else 0.0)
	if absf(dir.x) > 0.3:
		_pull_side = signf(dir.x)
	var lost := 0.0
	for i in COUNT:
		var before := zones[i]
		zones[i] = maxf(before - severity * weight[i], 0.0)
		lost += before - zones[i]
	changed.emit(lost)
	return lost

func repair() -> void:
	zones.fill(1.0)
	scratches = 0.0
	changed.emit(0.0)

func total_loss() -> float:
	var sum := 0.0
	for z in zones:
		sum += 1.0 - z
	return sum

func worst() -> float:
	var low := 1.0
	for z in zones:
		low = minf(low, z)
	return low

func needs_repair() -> bool:
	return zones[Zone.FRONT_WING_L] < 0.55 or zones[Zone.FRONT_WING_R] < 0.55 or worst() < 0.4

## Only a destroyed car in Realistic mode cannot make it back to the pits.
func terminal(mode: int) -> bool:
	return mode == Mode.REALISTIC and (zones[Zone.ENGINE] <= 0.0 or (zones[Zone.SUSPENSION_F] <= 0.0 and zones[Zone.SUSPENSION_R] <= 0.0))

func apply_to(car: FormulaCarController, mode: int) -> void:
	var k := 0.0
	if mode == Mode.STANDARD:
		k = 1.0
	elif mode == Mode.REALISTIC:
		k = 1.6
	var left := 1.0 - zones[Zone.FRONT_WING_L]
	var right := 1.0 - zones[Zone.FRONT_WING_R]
	var nose := (left + right) * 0.5
	var tail := 1.0 - zones[Zone.REAR_WING]
	var susp_f := 1.0 - zones[Zone.SUSPENSION_F]
	var susp_r := 1.0 - zones[Zone.SUSPENSION_R]
	var floor_loss := 1.0 - zones[Zone.FLOOR]
	car.grip_front = 1.0 - k * (0.10 * nose + 0.04 * susp_f)
	car.grip_rear = 1.0 - k * 0.04 * susp_r
	car.downforce_front = maxf(1.0 - k * (0.30 * nose + 0.14 * floor_loss), 0.2)
	car.downforce_rear = maxf(1.0 - k * (0.16 * tail + 0.14 * floor_loss), 0.3)
	car.drag_mult = 1.0 + k * 0.08 * nose
	car.power_mult = 1.0 - k * 0.16 * (1.0 - zones[Zone.ENGINE])
	car.steer_pull = k * (0.05 * (right - left) + 0.07 * _pull_side * susp_f)
	car.bumpiness = k * (susp_f + susp_r)
	car.drs_broken = k > 0.0 and zones[Zone.REAR_WING] < 0.65
	if terminal(mode):
		car.power_mult = 0.0

## Zones packed as bytes for the network.
func to_bytes() -> PackedByteArray:
	var out := PackedByteArray()
	for z in zones:
		out.append(int(round(z * 255.0)))
	return out

## Applies a replicated state and returns how much was newly lost.
func from_bytes(data: PackedByteArray) -> float:
	var lost := 0.0
	var moved := false
	for i in COUNT:
		var value := data[i] / 255.0
		if absf(value - zones[i]) > 0.003:
			lost += maxf(zones[i] - value, 0.0)
			zones[i] = value
			moved = true
	if moved:
		scratches = minf(scratches + lost * 0.5, 1.0) if lost > 0.0 else (0.0 if total_loss() < 0.01 else scratches)
		changed.emit(lost)
	return lost
