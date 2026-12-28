class_name TireModel
extends RefCounted
## Combined-slip tyre: longitudinal slip ratio and slip angle share one grip budget, so
## wheelspin or lock-up really does take lateral grip away.  Past the peak the curve only
## drops gently, which keeps slides catchable.

const PEAK_RATIO := 0.09
const PEAK_ANGLE := 0.125          # radians
const FALLOFF := 0.12

## Fraction of peak grip available at normalised combined slip `rho` (1 = peak).
static func shape(rho: float) -> float:
	if rho < 1.0:
		return sin(rho * PI * 0.5)
	return 1.0 - FALLOFF * (1.0 - exp((1.0 - rho) * 0.8))

static func lateral_use(angle: float) -> float:
	return absf(tan(clampf(angle, -1.4, 1.4))) / tan(PEAK_ANGLE)

## x = longitudinal force (positive drives), y = lateral force (positive to the right).
static func forces(ratio: float, angle: float, grip: float) -> Vector2:
	var sx := ratio / PEAK_RATIO
	var sy := tan(clampf(angle, -1.4, 1.4)) / tan(PEAK_ANGLE)
	var rho := sqrt(sx * sx + sy * sy)
	if rho < 0.0001:
		return Vector2.ZERO
	var f := grip * shape(rho) / rho
	return Vector2(f * sx, -f * sy)

## Largest longitudinal force that keeps combined slip at or under `rho_limit`, while always
## leaving at least `floor_use` of the longitudinal slip so the car can still move.
static func longitudinal_budget(angle: float, grip: float, rho_limit: float, floor_use: float) -> float:
	var sy := lateral_use(angle)
	var sx := sqrt(maxf(rho_limit * rho_limit - sy * sy, floor_use * floor_use))
	var rho := sqrt(sx * sx + sy * sy)
	return grip * shape(rho) * sx / rho

## One implicit step of an axle's slip speed u = wheel surface speed - ground speed.
## `drive` pushes the wheels, `brake` opposes their rotation.  Implicit in the tyre force,
## so it stays stable at walking pace where the slip ratio is very stiff.
static func wheel_step(u: float, drive: float, brake: float, vx: float, angle: float, grip: float, inertia: float, dt: float) -> float:
	var reference := maxf(absf(vx), 5.0)
	var ratio := u / reference
	var now := forces(ratio, angle, grip).x
	var slope := maxf((forces(ratio + 0.004, angle, grip).x - now) / (0.004 * reference), 0.0)
	var wheel := vx + u
	var direction := signf(wheel) if absf(wheel) > 0.05 else signf(vx)
	var next := u + dt * (drive - brake * direction - now) / (inertia + dt * slope)
	# Brakes stop a wheel, they never spin it backwards.
	if brake > 0.0 and brake > absf(drive) and (vx + next) * direction < 0.0:
		next = -vx
	return clampf(next, -absf(vx) - 2.0, 22.0)
