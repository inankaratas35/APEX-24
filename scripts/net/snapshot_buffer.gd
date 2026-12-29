class_name SnapshotBuffer
extends RefCounted
## Time-ordered car states with interpolation and short extrapolation.

const MAX_SIZE := 32
const MAX_EXTRAPOLATION := 0.25

var states: Array = []

func push(state: Dictionary) -> void:
	if not states.is_empty() and state["t"] <= states[states.size() - 1]["t"]:
		return
	states.append(state)
	if states.size() > MAX_SIZE:
		states.pop_front()

func sample(time: float) -> Dictionary:
	if states.is_empty():
		return {}
	var last: Dictionary = states[states.size() - 1]
	if time >= last["t"]:
		var ahead := minf(time - float(last["t"]), MAX_EXTRAPOLATION)
		var out := last.duplicate()
		var yaw: float = last["yaw"]
		var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
		var rgt := Vector3(cos(yaw), 0, -sin(yaw))
		out["pos"] = (last["pos"] as Vector3) + (fwd * float(last["vx"]) + rgt * float(last["vy"])) * ahead
		return out
	for i in range(states.size() - 2, -1, -1):
		var a: Dictionary = states[i]
		if time >= a["t"]:
			var b: Dictionary = states[i + 1]
			var k: float = (time - float(a["t"])) / maxf(float(b["t"]) - float(a["t"]), 0.001)
			var out := b.duplicate()
			out["pos"] = (a["pos"] as Vector3).lerp(b["pos"], k)
			out["yaw"] = lerp_angle(a["yaw"], b["yaw"], k)
			for key in ["roll", "pitch"]:
				out[key] = lerp_angle(a[key], b[key], k)
			for key in ["vx", "vy", "yaw_rate", "steer"]:
				out[key] = lerpf(a[key], b[key], k)
			return out
	return states[0]

static func write_car(buffer: StreamPeerBuffer, car: FormulaCarController, completed: int, finished: bool) -> void:
	buffer.put_float(car.position.x)
	buffer.put_float(car.position.y)
	buffer.put_float(car.position.z)
	buffer.put_float(car.yaw)
	buffer.put_float(car.vx)
	buffer.put_float(car.vy)
	buffer.put_16(int(clampf(car.yaw_rate, -30.0, 30.0) * 1000.0))
	buffer.put_16(int(car.steer * 10000.0))
	var flags := (1 if car.drs_open else 0) | (2 if car.brake > 0.2 else 0) | (4 if car.lockup else 0) | (8 if finished else 0) | (16 if car.ers_active else 0) | (32 if car.air else 0) | (64 if car.wrecked else 0) | (128 if car.roof_scrape else 0)
	buffer.put_u8(flags)
	buffer.put_8(clampi(completed, -1, 120))
	buffer.put_data(car.damage.to_bytes())
	buffer.put_u8(car.tyres.compound)
	buffer.put_u8(int(clampf(car.tyres.wear, 0.0, 1.0) * 255.0))
	var shaken := car.spinning or car.shock > 0.25
	buffer.put_u8(car.pit_state | (4 if car.troll_timer > 0.0 else 0) | (8 if shaken else 0) | (16 if car.ghost else 0) | (car.next_compound << 5))
	buffer.put_u8(int(clampf(car.pit_timer, 0.0, 25.0) * 10.0))
	for angle in [car.air_roll, car.air_pitch]:
		buffer.put_8(int(clampf(wrapf(angle, -PI, PI) / PI, -1.0, 1.0) * 127.0))

static func read_car(buffer: StreamPeerBuffer) -> Dictionary:
	var x := buffer.get_float()
	var y := buffer.get_float()
	var z := buffer.get_float()
	var state := {"pos": Vector3(x, y, z), "yaw": buffer.get_float(), "vx": buffer.get_float(), "vy": buffer.get_float()}
	state["yaw_rate"] = buffer.get_16() / 1000.0
	state["steer"] = buffer.get_16() / 10000.0
	state["flags"] = buffer.get_u8()
	state["completed"] = buffer.get_8()
	state["damage"] = (buffer.get_data(DamageModel.BYTES)[1] as PackedByteArray)
	state["compound"] = buffer.get_u8()
	state["wear"] = buffer.get_u8() / 255.0
	var pit_byte := buffer.get_u8()
	state["pit"] = pit_byte & 3
	state["troll"] = pit_byte & 4 != 0
	state["shaken"] = pit_byte & 8 != 0
	state["ghost"] = pit_byte & 16 != 0
	state["next_compound"] = pit_byte >> 5
	state["pit_timer"] = buffer.get_u8() / 10.0
	state["roll"] = buffer.get_8() / 127.0 * PI
	state["pitch"] = buffer.get_8() / 127.0 * PI
	return state
