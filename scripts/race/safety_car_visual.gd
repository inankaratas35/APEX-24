class_name SafetyCarVisual
extends Node3D
## The Safety Car as it is seen: placed where race control says it is, lamps flashing while
## it holds the field.  Its wheels are the racing car's.

const MODEL := "res://assets/models/safety/safety_car.glb"
const AXLES := [-1.38, 1.34]
const TRACK := 0.82

var _lamps: Array[StandardMaterial3D] = []      # left, right, green
var _wheels: Array[Node3D] = []
var _clock := 0.0

func _ready() -> void:
	var looks := {
		"shell": _look(Color(0.72, 0.74, 0.78), 0.55, 0.22),
		"trim": _look(Color(0.025, 0.027, 0.032), 0.2, 0.35),
		"dark": _look(Color(0.008, 0.008, 0.01), 0.0, 0.7),
		"glass": _look(Color(0.02, 0.03, 0.045), 0.9, 0.04),
		"headlight": _glow(Color(0.95, 0.97, 1.0), 1.6),
		"taillight": _glow(Color(1.0, 0.03, 0.02), 1.4),
	}
	looks["shell"].clearcoat_enabled = true
	var root: Node = (load(MODEL) as PackedScene).instantiate()
	add_child(root)
	_lamps = [_glow(Color(1.0, 0.55, 0.0), 0.0), _glow(Color(1.0, 0.55, 0.0), 0.0), _glow(Color(0.1, 1.0, 0.3), 0.0)]
	var lamp_of := {"sc_lamp_l": _lamps[0], "sc_lamp_r": _lamps[1], "sc_lamp_green": _lamps[2]}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var key := String(mi.name)
		mi.material_override = lamp_of[key] if lamp_of.has(key) else looks[key.substr(key.rfind("_") + 1)]
	var rubber := _look(Color(0.015, 0.015, 0.017), 0.0, 0.85)
	var rim := _look(Color(0.6, 0.62, 0.66), 1.0, 0.3)
	rim.vertex_color_use_as_albedo = true
	for z: float in AXLES:
		for side: float in [-1.0, 1.0]:
			var hub := Node3D.new()
			hub.position = Vector3(side * TRACK, CarMeshBuilder.WHEEL_R, z)
			hub.rotation.y = 0.0 if side > 0.0 else PI
			add_child(hub)
			var spin := Node3D.new()
			hub.add_child(spin)
			for part: Array in [["front_tyre", rubber], ["front_rim", rim]]:
				var mi := MeshInstance3D.new()
				mi.mesh = CarMeshBuilder.mesh(part[0], CarMeshBuilder.NEAR)
				mi.material_override = part[1]
				spin.add_child(mi)
			_wheels.append(spin)
	for text: Array in [[Vector3(0.905, 0.62, -0.32), PI * 0.5], [Vector3(-0.905, 0.62, -0.32), -PI * 0.5], [Vector3(0.0, 0.66, 2.33), 0.0]]:
		var label := Label3D.new()
		label.text = "SAFETY CAR"
		label.font_size = 64
		label.pixel_size = 0.0022
		label.modulate = Color(0.04, 0.05, 0.07)
		label.outline_size = 0
		label.position = text[0]
		label.rotation.y = text[1]
		add_child(label)
	visible = false

static func _look(colour: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.metallic = metallic
	m.roughness = roughness
	return m

static func _glow(colour: Color, energy: float) -> StandardMaterial3D:
	var m := _look(colour.darkened(0.6), 0.0, 0.25)
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = energy
	return m

func show_state(track: TrackGenerator, pace: RaceControl.Pace, delta: float) -> void:
	visible = pace.active
	if not visible:
		return
	_clock += delta
	var at := track.point_at(pace.s, pace.lateral)
	var i := track.index_at(pace.s)
	position = at
	rotation = Vector3(atan(track.tangent[i].y), track.yaw_at(pace.s), track.bank[i])
	var beat := fmod(_clock, 0.5) < 0.25
	_lamps[0].emission_energy_multiplier = 9.0 if pace.lights and beat else 0.0
	_lamps[1].emission_energy_multiplier = 9.0 if pace.lights and not beat else 0.0
	_lamps[2].emission_energy_multiplier = 4.0 if pace.coming_in else 0.0
	for spin in _wheels:
		spin.rotate_x(-(pace.speed / CarMeshBuilder.WHEEL_R) * delta * (1.0 if spin.get_parent().rotation.y == 0.0 else -1.0))
