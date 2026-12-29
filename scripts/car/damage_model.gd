class_name DamageModel
extends RefCounted
## Integrity (1 = new, 0 = torn off) of the twelve zones of one car, how impacts wear them
## and what that does to the way the car drives.  A part below `DETACH_BELOW`, or hit very
## hard at once, comes off.  Wheels only come off in Realistic mode; elsewhere they bend.

enum Mode { OFF, VISUAL, STANDARD, REALISTIC }
enum Zone { FRONT_WING_L, FRONT_WING_R, NOSE, REAR_WING, SIDEPOD_L, SIDEPOD_R, ENGINE_COVER, FLOOR,
	WHEEL_FL, WHEEL_FR, WHEEL_RL, WHEEL_RR }

const COUNT := 12
const BYTES := COUNT + 1        # zones plus engine heat on the wire
const WALL_THRESHOLD := 3.2     # m/s into the barrier below which only paint suffers
const CAR_THRESHOLD := 6.0
## Per zone, for a blow from another car: [closing speed it shrugs off, loss per m/s above].
const STRIKES := {
	Zone.FRONT_WING_L: [5.0, 0.1], Zone.FRONT_WING_R: [5.0, 0.1], Zone.NOSE: [7.0, 0.06],
	Zone.REAR_WING: [6.0, 0.06], Zone.SIDEPOD_L: [6.5, 0.04], Zone.SIDEPOD_R: [6.5, 0.04],
	Zone.ENGINE_COVER: [8.0, 0.03], Zone.FLOOR: [8.0, 0.03], Zone.WHEEL_FL: [6.0, 0.07],
	Zone.WHEEL_FR: [6.0, 0.07], Zone.WHEEL_RL: [6.0, 0.07], Zone.WHEEL_RR: [6.0, 0.07],
}
const PUNCTURE_BELOW := 0.35    # a wheel this damaged runs on a flat tyre
const CUT_SPEED := 6.0          # m/s at which a wing's end plate slices a tyre open
const DETACH_BELOW := 0.25
const DIRECT_BLOW := 0.6        # this much lost in one hit tears the part off outright
const BENT_WHEEL := 0.05
const RADIATOR_LIMIT := 0.4     # sidepod loss beyond which the engine starts to overheat
## Directions (x right, y forward) from the car's middle towards each wheel.
const CORNERS := [Vector2(-0.75, 0.66), Vector2(0.75, 0.66), Vector2(-0.75, -0.66), Vector2(0.75, -0.66)]

signal changed(lost: float)
signal detached(zone: int)

var zones: Array[float] = []
var scratches := 0.0
var heat := 0.0                 # cooling lost through smashed radiators, 0 .. 1
var _cooldown := 0.0

func _init() -> void:
	zones.resize(COUNT)
	zones.fill(1.0)

func tick(dt: float) -> void:
	_cooldown = maxf(_cooldown - dt, 0.0)
	var radiator := maxf(loss(Zone.SIDEPOD_L), loss(Zone.SIDEPOD_R))
	if radiator > RADIATOR_LIMIT and heat < 1.0:
		var before := int(heat * 20.0)
		heat = minf(heat + dt * 0.015 * radiator, 1.0)
		if int(heat * 20.0) != before:
			changed.emit(0.0)

func loss(zone: int) -> float:
	return 1.0 - zones[zone]

func gone(zone: int) -> bool:
	return zones[zone] <= 0.001

func wheels_gone() -> int:
	var n := 0
	for i in 4:
		n += 1 if gone(Zone.WHEEL_FL + i) else 0
	return n

## How much of an impact each zone takes, from the direction it came from.
static func spread(dir: Vector2, speed: float) -> Array[float]:
	var weight: Array[float] = []
	weight.resize(COUNT)
	weight.fill(0.0)
	var front := clampf((dir.y - 0.15) / 0.55, 0.0, 1.0)
	var rear := clampf((-dir.y - 0.15) / 0.55, 0.0, 1.0)
	var side := 1.0 - maxf(front, rear) * 0.8
	weight[Zone.FRONT_WING_L] = front * (1.0 if dir.x <= 0.25 else 0.25)
	weight[Zone.FRONT_WING_R] = front * (1.0 if dir.x >= -0.25 else 0.25)
	weight[Zone.NOSE] = front * (0.7 if absf(dir.x) < 0.45 else 0.25)
	weight[Zone.REAR_WING] = rear
	var flank := side * clampf((absf(dir.x) - 0.3) / 0.5, 0.0, 1.0) * 0.85
	weight[Zone.SIDEPOD_L if dir.x < 0.0 else Zone.SIDEPOD_R] = flank
	weight[Zone.ENGINE_COVER] = rear * 0.5 + (0.2 if speed > 14.0 else 0.0)
	weight[Zone.FLOOR] = side * 0.35 + 0.1 * maxf(front, rear)
	for i in 4:
		weight[Zone.WHEEL_FL + i] = pow(maxf(dir.dot((CORNERS[i] as Vector2).normalized()), 0.0), 3.0) * 0.75
	return weight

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
	var weight := spread(dir, speed)
	var before := zones.duplicate()
	var torn: Array[int] = []
	for i in COUNT:
		if weight[i] <= 0.0 or gone(i):
			continue
		var blow := severity * weight[i]
		zones[i] = maxf(zones[i] - blow, 0.0)
		if zones[i] < DETACH_BELOW or blow >= DIRECT_BLOW:
			_break(i, mode, torn)
	# The front wing hangs from the nose.
	if torn.has(Zone.NOSE):
		for wing in [Zone.FRONT_WING_L, Zone.FRONT_WING_R]:
			if not gone(wing):
				_break(wing, mode, torn)
	var lost := 0.0
	for i in COUNT:
		lost += before[i] - zones[i]
	changed.emit(lost)
	for zone in torn:
		detached.emit(zone)
	return lost

## A wing's end plate across a tyre: slow, it only scuffs; fast enough, the tyre is flat.
func cut(wheel: int, speed: float, mode: int) -> void:
	if mode == Mode.OFF or gone(wheel) or speed <= CUT_SPEED * 0.6:
		return
	var before := zones[wheel]
	var after := PUNCTURE_BELOW - 0.05 if speed > CUT_SPEED else 1.0 - (speed - CUT_SPEED * 0.6) * 0.08
	zones[wheel] = minf(before, after)
	scratches = minf(scratches + speed * 0.015, 1.0)
	changed.emit(before - zones[wheel])

## A part hit by a part of another car at `speed` m/s.
func strike(zone: int, speed: float, mode: int) -> float:
	if mode == Mode.OFF or gone(zone):
		return 0.0
	scratches = minf(scratches + speed * 0.015, 1.0)
	var rule: Array = STRIKES[zone]
	var threshold: float = float(rule[0]) * (0.8 if mode == Mode.REALISTIC else 1.0)
	if speed <= threshold:
		changed.emit(0.0)
		return 0.0
	var before := zones.duplicate()
	var torn: Array[int] = []
	var blow: float = (speed - threshold) * float(rule[1]) * (1.35 if mode == Mode.REALISTIC else 1.0)
	zones[zone] = maxf(zones[zone] - blow, 0.0)
	if zones[zone] < DETACH_BELOW or blow >= DIRECT_BLOW:
		_break(zone, mode, torn)
	if torn.has(Zone.NOSE):
		for wing in [Zone.FRONT_WING_L, Zone.FRONT_WING_R]:
			if not gone(wing):
				_break(wing, mode, torn)
	var lost := 0.0
	for i in COUNT:
		lost += before[i] - zones[i]
	changed.emit(lost)
	for part in torn:
		detached.emit(part)
	return lost

func punctured(wheel: int) -> bool:
	return zones[wheel] <= PUNCTURE_BELOW and not gone(wheel)

func _break(zone: int, mode: int, torn: Array[int]) -> void:
	if zone >= Zone.WHEEL_FL and mode != Mode.REALISTIC:
		zones[zone] = maxf(zones[zone], BENT_WHEEL)
		return
	zones[zone] = 0.0
	torn.append(zone)

## Wear from something other than a collision, such as running over debris.
func wear(zone: int, amount: float, mode: int) -> void:
	if mode == Mode.OFF or gone(zone):
		return
	var torn: Array[int] = []
	zones[zone] = maxf(zones[zone] - amount, 0.0)
	if zones[zone] < DETACH_BELOW:
		_break(zone, mode, torn)
	changed.emit(amount)
	for part in torn:
		detached.emit(part)

func repair() -> void:
	zones.fill(1.0)
	scratches = 0.0
	heat = 0.0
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
	return zones[Zone.FRONT_WING_L] < 0.55 or zones[Zone.FRONT_WING_R] < 0.55 \
		or zones[Zone.SIDEPOD_L] < 0.55 or zones[Zone.SIDEPOD_R] < 0.55 or worst() < 0.4

## Only a destroyed car in Realistic mode cannot make it back to the pits.
func terminal(mode: int) -> bool:
	return mode == Mode.REALISTIC and (wheels_gone() >= 2 or heat >= 1.0)

func apply_to(car: FormulaCarController, mode: int) -> void:
	var k := 0.0
	if mode == Mode.STANDARD:
		k = 1.0
	elif mode == Mode.REALISTIC:
		k = 1.6
	var left := loss(Zone.FRONT_WING_L)
	var right := loss(Zone.FRONT_WING_R)
	var front := minf((left + right) * 0.4 + loss(Zone.NOSE) * 0.3, 1.0)
	var no_front := 1.0 if gone(Zone.FRONT_WING_L) and gone(Zone.FRONT_WING_R) else 0.0
	var tail := loss(Zone.REAR_WING)
	var no_rear := 1.0 if gone(Zone.REAR_WING) else 0.0
	var floor_loss := loss(Zone.FLOOR)
	var wheel: Array[float] = []
	var missing: Array[float] = []
	for i in 4:
		wheel.append(loss(Zone.WHEEL_FL + i))
		missing.append(1.0 if k > 0.0 and gone(Zone.WHEEL_FL + i) else 0.0)
	var susp_f := (wheel[0] + wheel[1]) * 0.5
	var susp_r := (wheel[2] + wheel[3]) * 0.5
	var front_missing := missing[0] + missing[1]
	var rear_missing := missing[2] + missing[3]
	var flat_f := 0.0
	var flat_r := 0.0
	if k > 0.0:
		flat_f = float(punctured(Zone.WHEEL_FL)) + float(punctured(Zone.WHEEL_FR))
		flat_r = float(punctured(Zone.WHEEL_RL)) + float(punctured(Zone.WHEEL_RR))
	car.grip_front = maxf(1.0 - k * (0.10 * front + 0.06 * susp_f + 0.14 * no_front) - 0.25 * front_missing - 0.12 * flat_f, 0.25)
	car.grip_rear = maxf(1.0 - k * (0.06 * susp_r + 0.10 * no_rear) - 0.25 * rear_missing - 0.12 * flat_r, 0.3)
	car.downforce_front = maxf(1.0 - k * (0.32 * front + 0.14 * floor_loss + 0.30 * no_front), 0.15)
	car.downforce_rear = maxf(1.0 - k * (0.18 * tail + 0.14 * floor_loss + 0.28 * no_rear), 0.2)
	car.drag_mult = 1.0 + k * (0.09 * front + 0.03 * (loss(Zone.SIDEPOD_L) + loss(Zone.SIDEPOD_R)))
	car.power_mult = maxf(1.0 - k * (0.08 * loss(Zone.ENGINE_COVER) + 0.22 * heat), 0.35)
	if front_missing + rear_missing > 0.0:
		car.power_mult = minf(car.power_mult, 0.45)
	# The car drags towards whichever side is hurt.
	car.steer_pull = k * (0.05 * (right - left) + 0.08 * (wheel[1] - wheel[0]) + 0.04 * (wheel[3] - wheel[2]))
	car.bumpiness = minf(k * 1.6 * (susp_f + susp_r) + front_missing + rear_missing + flat_f + flat_r, 2.5)
	car.drs_broken = k > 0.0 and zones[Zone.REAR_WING] < 0.65
	if terminal(mode):
		car.power_mult = 0.0

## Zones (and engine heat) packed as bytes for the network.
func to_bytes() -> PackedByteArray:
	var out := PackedByteArray()
	for z in zones:
		out.append(int(ceil(z * 255.0 - 0.001)))
	out.append(int(round(heat * 255.0)))
	return out

## Applies a replicated state and returns how much was newly lost.
func from_bytes(data: PackedByteArray) -> float:
	var lost := 0.0
	var moved := false
	var torn: Array[int] = []
	for i in COUNT:
		var value := data[i] / 255.0
		if absf(value - zones[i]) > 0.003 or (value == 0.0) != (zones[i] == 0.0):
			lost += maxf(zones[i] - value, 0.0)
			if value == 0.0 and zones[i] > 0.0:
				torn.append(i)
			zones[i] = value
			moved = true
	var warmth := data[COUNT] / 255.0
	if absf(warmth - heat) > 0.01:
		heat = warmth
		moved = true
	if moved:
		scratches = minf(scratches + lost * 0.5, 1.0) if lost > 0.0 else (0.0 if total_loss() < 0.01 else scratches)
		changed.emit(lost)
		for zone in torn:
			detached.emit(zone)
	return lost
