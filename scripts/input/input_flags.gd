class_name InputFlags
extends RefCounted
## Packs a driver's switches and assist choices into the integer sent with every input,
## so the host simulates each car with that player's own settings.

const DRS := 1
const ERS := 2
const STABILITY := 16
const ABS := 32
const LIMITER_ON := 64
const PIT_REQUEST := 128
const REPAIR := 2048
const AUTO_LIMITER := 4096
const PIT_ASSIST := 8192
const PIT_CANCEL := 16384

static func encode(car: FormulaCarController) -> int:
	var flags := (DRS if car.drs_request else 0) | (ERS if car.ers_request else 0)
	flags |= (car.traction & 3) << 2
	flags |= (STABILITY if car.stability_assist else 0) | (ABS if car.abs_assist else 0)
	flags |= (LIMITER_ON if car.manual_limiter else 0) | (PIT_REQUEST if car.pit_request else 0)
	flags |= (car.next_compound & 7) << 8
	flags |= (REPAIR if car.repair_selected else 0) | (AUTO_LIMITER if car.pit_auto_limiter else 0) | (PIT_ASSIST if car.pit_assist else 0) | (PIT_CANCEL if car.pit_cancel else 0)
	return flags

static func apply(car: FormulaCarController, flags: int) -> void:
	car.drs_request = flags & DRS != 0
	car.ers_request = flags & ERS != 0
	car.traction = clampi((flags >> 2) & 3, 0, 2)
	car.stability_assist = flags & STABILITY != 0
	car.abs_assist = flags & ABS != 0
	car.manual_limiter = flags & LIMITER_ON != 0
	car.pit_request = flags & PIT_REQUEST != 0
	car.next_compound = clampi((flags >> 8) & 7, 0, 4)
	car.repair_selected = flags & REPAIR != 0
	car.pit_auto_limiter = flags & AUTO_LIMITER != 0
	car.pit_assist = flags & PIT_ASSIST != 0
	car.pit_cancel = flags & PIT_CANCEL != 0
