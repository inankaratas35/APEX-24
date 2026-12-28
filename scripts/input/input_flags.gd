class_name InputFlags
extends RefCounted
## Packs a driver's switches and assist choices into the integer sent with every input,
## so the host simulates each car with that player's own settings.

const DRS := 1
const ERS := 2
const STABILITY := 16
const ABS := 32

static func encode(car: FormulaCarController) -> int:
	var flags := (DRS if car.drs_request else 0) | (ERS if car.ers_request else 0)
	flags |= (car.traction & 3) << 2
	flags |= (STABILITY if car.stability_assist else 0) | (ABS if car.abs_assist else 0)
	return flags

static func apply(car: FormulaCarController, flags: int) -> void:
	car.drs_request = flags & DRS != 0
	car.ers_request = flags & ERS != 0
	car.traction = clampi((flags >> 2) & 3, 0, 2)
	car.stability_assist = flags & STABILITY != 0
	car.abs_assist = flags & ABS != 0
