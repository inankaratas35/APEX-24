class_name RacingLineRenderer
extends MultiMeshInstance3D
## Chevrons on the racing line: green for full throttle, yellow to ease off, red to brake.
## Red also arrives early when this car is going too fast to make what is ahead.
## `plan`, `refresh` and `severity` work without a renderer.

enum Mode { FULL, CORNERS, OFF }
enum { GO, EASE, BRAKE }

const SPACING := 4.5
const HORIZON := 280.0           # metres ahead that react to the live speed
const HARD_SHARE := 0.75         # of the usable braking: past this it cannot wait
const SOFT_SHARE := 0.5
const COLORS := [Color("00ff66"), Color("ffd500"), Color("ff2424")]
const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
void fragment() {
	float fade = 1.0 - smoothstep(230.0, 420.0, length(VERTEX));
	ALBEDO = COLOR.rgb * 0.72;      // keeps the hues saturated through tonemapping
	ALPHA = COLOR.a * 0.95 * fade;
}
"""

var track: TrackGenerator
var amount := 0
var spacing := SPACING
var _base_speed := PackedFloat32Array()     # dry recommendation at each chevron
var _bend := PackedFloat32Array()
var _static := PackedByteArray()
var _shown := PackedByteArray()             # severity on screen, 255 = hidden
var _window: Array[int] = []                # chevrons currently reacting to the car
var _factor := 1.0
var _mode := Mode.FULL
var _fresh := true                           # the whole lap still needs colouring

func plan(generator: TrackGenerator) -> void:
	track = generator
	amount = maxi(int(track.length / SPACING), 1)
	spacing = track.length / amount
	_base_speed.resize(amount)
	_bend.resize(amount)
	_static.resize(amount)
	_shown.resize(amount)
	_shown.fill(255)
	_speed_profile()
	for i in amount:
		_bend[i] = absf(track.curvature[track.index_at(i * spacing)])
	for i in amount:
		var here := _base_speed[i]
		var soon := _base_speed[(i + 2) % amount]
		var decel := (here * here - soon * soon) / (4.0 * spacing)
		var coming := false
		for n in range(3, 8):
			var a := _base_speed[(i + n) % amount]
			var b := _base_speed[(i + n + 2) % amount]
			coming = coming or (a * a - b * b) / (4.0 * spacing) > 12.0
		if decel > 12.0:
			_static[i] = BRAKE
		elif decel > 2.0 or coming or (_bend[i] > 0.0065 and here < 80.0):
			_static[i] = EASE
		else:
			_static[i] = GO

## What this car can really do along the racing line, with a little in hand: corner speed
## from the same tyre and wing figures as the physics, and braking zones that fit them.
func _speed_profile() -> void:
	var mu := FormulaCarController.MU * 0.86
	var wing := mu * 0.6 * FormulaCarController.CLA / FormulaCarController.MASS
	for i in amount:
		var s := i * spacing
		var a := _on_line(s - 12.0)
		var b := _on_line(s)
		var c := _on_line(s + 12.0)
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var bc := Vector2(c.x - b.x, c.z - b.z)
		var k := absf(ab.angle_to(bc)) / maxf((ab.length() + bc.length()) * 0.5, 0.1)
		var room := k - wing
		_base_speed[i] = 98.0 if room <= 0.0001 else minf(98.0, sqrt(mu * FormulaCarController.G / room))
	for lap in 2:
		for n in amount:
			var i := amount - 1 - n
			var next := _base_speed[(i + 1) % amount]
			var decel := 0.8 * FormulaCarController.corner_grip(next)
			_base_speed[i] = minf(_base_speed[i], sqrt(next * next + 2.0 * decel * spacing))

## Severity shown at chevron `i` (255 when hidden).
func severity(i: int) -> int:
	return _shown[posmod(i, amount)]

func index_of(s: float) -> int:
	return int(fposmod(s, track.length) / spacing) % amount

func recommended(i: int) -> float:
	return _base_speed[posmod(i, amount)] * _factor

## Recolours for a car at arc length `s` doing `speed`; `factor` is what grip leaves of the
## dry corner speed.  Returns the chevrons whose look changed.
func refresh(s: float, speed: float, factor: float, mode: int) -> Array[int]:
	var changed: Array[int] = []
	var everything := _fresh or mode != _mode or absf(factor - _factor) > 0.02
	_fresh = false
	_mode = mode as Mode
	_factor = factor
	var first := index_of(s)
	var reach := int(HORIZON / spacing)
	# The farthest point that already demands braking, or only lifting.
	var brake_to := -1
	var ease_to := -1
	for n in range(1, reach):
		var want := recommended(first + n)
		if speed <= want + 1.5:
			continue
		var room := maxf(n * spacing - speed * 0.25, 1.0)
		var needed := (speed * speed - want * want) / (2.0 * room)
		var usable := 0.8 * FormulaCarController.corner_grip((speed + want) * 0.5) * factor * factor
		if needed > usable * HARD_SHARE:
			brake_to = n
		elif needed > usable * SOFT_SHARE:
			ease_to = n
	var window: Array[int] = []
	for n in range(-2, reach):
		var i := posmod(first + n, amount)
		window.append(i)
		var value := int(_static[i])
		if n >= 0 and n <= brake_to:
			value = BRAKE
		elif n >= 0 and n <= ease_to:
			value = maxi(value, EASE)
		elif value == BRAKE and n < 6 and speed < recommended(i) * 0.9:
			value = EASE           # already slow enough here
		_put(i, value, changed)
	# Chevrons that dropped out of the window go back to the plain picture.
	for i in (range(amount) if everything else _window):
		if posmod(i - first + 2, amount) >= window.size():
			_put(i, _static[i], changed)
	_window = window
	return changed

func _put(i: int, value: int, changed: Array[int]) -> void:
	var look := value
	if _mode == Mode.OFF or (_mode == Mode.CORNERS and value == GO):
		look = 255
	if _shown[i] != look:
		_shown[i] = look
		changed.append(i)

func build(generator: TrackGenerator) -> void:
	plan(generator)
	var st := MeshUtil.begin()
	# A flat arrow head pointing along -Z, the direction of travel.
	var tip := Vector3(0, 0, -0.95)
	var notch := Vector3(0, 0, -0.1)
	for side in [-1.0, 1.0]:
		var outer := Vector3(side * 1.15, 0, 0.35)
		var tail := Vector3(side * 1.15, 0, 1.1)
		MeshUtil.flat_quad(st, [tip, outer, tail, notch], Vector3.UP)
	var shader := Shader.new()
	shader.code = SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = 1
	var chevron := MeshUtil.commit(st, material, false)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = chevron
	multi.instance_count = amount
	for i in amount:
		var s := i * spacing
		var at := _on_line(s)
		var ahead := (_on_line(s + 2.0) - at).normalized()
		var across := track.right[track.index_at(s)]
		across = Vector3(across.x, tan(track.bank[track.index_at(s)]), across.z).normalized()
		var up := across.cross(ahead).normalized()
		across = ahead.cross(up).normalized()
		multi.set_instance_transform(i, Transform3D(Basis(across, up, -ahead), at + up * 0.05))
		multi.set_instance_color(i, Color(0, 0, 0, 0))
	multimesh = multi
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	custom_aabb = track.bounds.grow(30.0)

func _on_line(s: float) -> Vector3:
	var f := fposmod(s, track.length) / track.step
	var i := int(f) % track.count
	var d := lerpf(track.line[i], track.line[(i + 1) % track.count], f - floorf(f))
	return track.point_at(s, d)

## Called every frame for the player's car.
func update_for(car: FormulaCarController, mode: int) -> void:
	visible = mode != Mode.OFF
	var grip := car.tyres.grip(car.wetness)
	var factor := minf(sqrt(grip), 1.0) * lerpf(1.0, 0.95, car.wetness)
	for i in refresh(car.s, car.speed(), factor, mode):
		var look := _shown[i]
		multimesh.set_instance_color(i, Color(0, 0, 0, 0) if look == 255 else (COLORS[look] as Color).srgb_to_linear())
