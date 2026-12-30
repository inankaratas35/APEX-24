class_name TireSet
extends RefCounted
## One fitted set: compound, wear and temperature, and the grip that results.

enum Compound { SOFT, MEDIUM, HARD, INTER, WET }

const LETTERS := ["S", "M", "H", "I", "W"]
const COLORS: Array[Color] = [Color(0.92, 0.06, 0.06), Color(1.0, 0.78, 0.02), Color(0.93, 0.93, 0.93), Color(0.08, 0.75, 0.22), Color(0.06, 0.32, 0.98)]
## Grip at wetness 0, 0.5 and 1.
const GRIP := [[1.04, 0.79, 0.64], [1.0, 0.77, 0.63], [0.965, 0.75, 0.62], [0.91, 0.86, 0.77], [0.86, 0.82, 0.81]]
## Wear per kilometre in the conditions the compound is made for.
const WEAR_PER_KM := [0.062, 0.040, 0.026, 0.045, 0.040]
const CRITICAL_WEAR := 0.72
## Laps a soft, medium and hard set lasts: as a multiple of a short race, and as a share
## of a full one.
const SHORT_LIFE := [1.0, 1.5, 2.2]
const FULL_LIFE := [0.28, 0.43, 0.58]

var compound: int = Compound.MEDIUM
var wear := 0.0
var temperature := 0.75      # 1.0 = ideal working temperature, above 1.15 = overheating
var per_km: Array = WEAR_PER_KM.duplicate()
var life_laps: Array = []    # by compound, once planned for a race

## Scales wear to the race, so that the choice of compound matters in three laps and a full
## distance needs a stop or two.
func plan_race(track: int, laps: int) -> void:
	var data := TracksData.get_track(track)
	var real: int = data["laps_real"]
	var lap_km: float = float(Circuits.DATA[data["id"]][0]) / 1000.0
	var long := clampf((laps - 5.0) / maxf(real - 5.0, 1.0), 0.0, 1.0)
	life_laps.clear()
	for kind in 5:
		var like: int = kind if kind <= Compound.HARD else Compound.MEDIUM
		var life: float = lerpf(float(SHORT_LIFE[like]) * laps, float(FULL_LIFE[like]) * real, long)
		life_laps.append(life)
		per_km[kind] = CRITICAL_WEAR / (life * lap_km)

## The softest dry compound that will last `laps` more.
func covering(laps: int) -> int:
	for kind in [Compound.SOFT, Compound.MEDIUM]:
		if not life_laps.is_empty() and float(life_laps[kind]) >= laps * 0.98:
			return kind
	return Compound.HARD
func fit(new_compound: int) -> void:
	compound = clampi(new_compound, 0, 4)
	wear = 0.0
	temperature = 0.75

static func is_slick(kind: int) -> bool:
	return kind <= Compound.HARD

## The sensible tyre for the track's current wetness.
static func suited(wetness: float, dry_choice: int = Compound.MEDIUM) -> int:
	if wetness > 0.72:
		return Compound.WET
	if wetness > 0.3:
		return Compound.INTER
	return dry_choice

static func fresh_grip(kind: int, wetness: float) -> float:
	var row: Array = GRIP[kind]
	if wetness < 0.5:
		return lerpf(row[0], row[1], wetness * 2.0)
	return lerpf(row[1], row[2], wetness * 2.0 - 1.0)

func grip(wetness: float) -> float:
	var worn := 1.0 - 0.06 * wear - 0.16 * clampf((wear - 0.7) / 0.3, 0.0, 1.0)
	var hot := 1.0 - 0.07 * clampf((temperature - 1.12) / 0.4, 0.0, 1.0)
	return fresh_grip(compound, wetness) * worn * hot

## `slip` is how hard the tyre is being abused, 0 = rolling cleanly.
func update(dt: float, speed: float, wetness: float, slip: float) -> void:
	var mismatch := 0.0
	if compound == Compound.WET:
		mismatch = clampf((0.6 - wetness) / 0.6, 0.0, 1.0)
	elif compound == Compound.INTER:
		mismatch = clampf((0.3 - wetness) / 0.3, 0.0, 1.0)
	var rate: float = per_km[compound] * (1.0 + mismatch * (2.6 if compound == Compound.WET else 1.6) + slip * 2.5)
	if is_slick(compound):
		rate *= 1.0 - 0.4 * wetness
	wear = minf(wear + rate * speed * dt / 1000.0, 1.0)
	var target := 0.55 + 0.45 * clampf(speed / 50.0, 0.0, 1.0) + slip * 0.45 + mismatch * 0.45
	temperature = move_toward(temperature, target, dt * 0.05)
