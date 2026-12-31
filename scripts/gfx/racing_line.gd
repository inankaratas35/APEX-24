class_name RacingLineRenderer
extends MultiMeshInstance3D
## Slim dashes laid on the racing line: green for full throttle, yellow to ease off, red to brake.
## Red also arrives early when this car is going too fast to make what is ahead.
## `plan`, `refresh` and `severity` work without a renderer.

enum Mode { FULL, CORNERS, OFF }
enum { GO, EASE, BRAKE }

const SPACING := 4.5
const BLOCK := Vector2(0.55, 3.3) # width and length of each dash on the line
const OPACITY := 0.62             # at the heart of a dash; its edges fade out
const ROUTE_LEAD := 300.0         # metres before the pit entry where the guide peels off
const ROUTE_SPACING := 4.0
const ROUTE_COLOR := Color("19e6ff")
const HORIZON := 280.0           # metres ahead that react to the live speed
const HARD_SHARE := 0.75         # of the usable braking: past this it cannot wait
const SOFT_SHARE := 0.5
## A dash with rounded ends and soft edges: brighter along its middle, the tarmac showing
## through at its sides.
const DASH := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
uniform float opacity = 0.62;
uniform vec2 half_size = vec2(0.275, 1.65);
varying vec2 local;
void vertex() {
	local = VERTEX.xz;
}
void fragment() {
	float r = half_size.x;
	vec2 q = vec2(local.x, max(abs(local.y) - (half_size.y - r), 0.0));
	float edge = 1.0 - smoothstep(r * 0.35, r, length(q));
	float fade = 1.0 - smoothstep(230.0, 420.0, length(VERTEX));
	ALBEDO = COLOR.rgb * 0.78;
	ALPHA = COLOR.a * opacity * fade * edge;
}
"""
const COLORS := [Color("00ff66"), Color("ffd500"), Color("ff2424")]
const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
uniform float opacity = 0.95;
void fragment() {
	float fade = 1.0 - smoothstep(230.0, 420.0, length(VERTEX));
	ALBEDO = COLOR.rgb * 0.72;      // keeps the hues saturated through tonemapping
	ALPHA = COLOR.a * opacity * fade;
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
## The way into the pits, shown instead of the racing line while a stop is requested.
var route_active := false
var route_points: Array[Dictionary] = []    # {s, d, lateral, speed, severity}
var _route_box := -1.0
var _route_mesh: MultiMesh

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

## Share of braking among the blocks around arc length `s`, 0..1.
func braking_at(s: float) -> float:
	var at := index_of(s)
	var hits := 0
	for n in range(-3, 4):
		hits += 1 if _static[posmod(at + n, amount)] == BRAKE else 0
	return hits / 7.0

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

## Lateral position of the pit guide, `d` metres past the pit entry (negative before it).
func route_lateral(d: float, box_u: float) -> float:
	var s := track.pit_s(d)
	var i := track.index_at(s)
	var side := track.pit_side
	var half := track.half_width
	var wall: float = (track.wall_left[i] if side < 0.0 else track.wall_right[i]) - 2.3
	# Over to the pit half of the road, then out into the lane, then across into the stall.
	var out := lerpf(track.line_at(s), side * (half - 2.0), smoothstep(-260.0, -100.0, d))
	var offset := TrackGenerator.PIT_DRIVE_OFFSET
	offset = lerpf(offset, TrackGenerator.PIT_BOX_OFFSET, smoothstep(box_u - 14.0, box_u - 2.0, d))
	var lane := side * minf(half + offset, maxf(wall, half - 2.0))
	return lerpf(out, lane, smoothstep(-55.0, TrackGenerator.PIT_TAPER * 0.75, d))

func plan_route(box_u: float) -> void:
	_route_box = box_u
	route_points.clear()
	var line_at := TrackGenerator.PIT_LIMIT - PitSystem.LINE_MARGIN
	var limit := TrackGenerator.PIT_SPEED
	var allowed := func(d: float) -> float:
		if d < line_at:
			return minf(_base_speed[index_of(track.pit_s(d))], sqrt(limit * limit + 2.0 * 18.0 * (line_at - d)))
		return minf(limit, sqrt(2.0 * 8.0 * maxf(box_u - d, 0.0)) + 0.6)
	var d := -ROUTE_LEAD
	while d <= box_u - 1.0:
		var here: float = allowed.call(d)
		var severity := GO
		if allowed.call(d + 12.0) < here - 0.8:
			severity = BRAKE
		elif d < line_at and allowed.call(d + 70.0) < here - 4.0:
			severity = EASE
		route_points.append({"s": track.pit_s(d), "d": d, "lateral": route_lateral(d, box_u), "speed": here, "severity": severity})
		d += ROUTE_SPACING

## Switches the pit guide on or off.  `box_u` is this driver's stall.
func set_route(active: bool, box_u: float) -> void:
	if active and box_u != _route_box:
		plan_route(box_u)
		_place_route()
		_fresh = true
	if active != route_active:
		route_active = active
		_fresh = true

## True when `s` lies under the pit guide, where the racing line steps aside.
func on_route(s: float) -> bool:
	return route_active and fposmod(s - track.pit_s(-ROUTE_LEAD), track.length) <= ROUTE_LEAD + _route_box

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
	if _mode == Mode.OFF or (_mode == Mode.CORNERS and value == GO) or on_route(i * spacing):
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
	var flat := MeshUtil.begin()
	var half := BLOCK * 0.5
	MeshUtil.flat_quad(flat, [Vector3(-half.x, 0, -half.y), Vector3(half.x, 0, -half.y), Vector3(half.x, 0, half.y), Vector3(-half.x, 0, half.y)], Vector3.UP)
	var dash := Shader.new()
	dash.code = DASH
	var see_through := ShaderMaterial.new()
	see_through.shader = dash
	see_through.render_priority = 1
	see_through.set_shader_parameter("opacity", OPACITY)
	see_through.set_shader_parameter("half_size", half)
	var block := MeshUtil.commit(flat, see_through, false)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = block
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
	var guide := MultiMeshInstance3D.new()
	_route_mesh = MultiMesh.new()
	_route_mesh.transform_format = MultiMesh.TRANSFORM_3D
	_route_mesh.use_colors = true
	_route_mesh.mesh = chevron
	guide.multimesh = _route_mesh
	guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	guide.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	guide.custom_aabb = track.bounds.grow(30.0)
	add_child(guide)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	custom_aabb = track.bounds.grow(30.0)

func _route_point(k: int) -> Vector3:
	var point: Dictionary = route_points[k]
	return track.point_at(point["s"], point["lateral"])

func _place_route() -> void:
	if _route_mesh == null:
		return
	_route_mesh.instance_count = route_points.size()
	for k in route_points.size():
		var at := _route_point(k)
		var ahead := (_route_point(mini(k + 1, route_points.size() - 1)) - at if k < route_points.size() - 1 else at - _route_point(k - 1)).normalized()
		var i := track.index_at(route_points[k]["s"])
		var across := Vector3(track.right[i].x, tan(track.bank[i]), track.right[i].z).normalized()
		var up := across.cross(ahead).normalized()
		across = ahead.cross(up).normalized()
		_route_mesh.set_instance_transform(k, Transform3D(Basis(across * 0.85, up, -ahead * 0.85), at + up * 0.06))

## Colour of one guide chevron for a car at arc length `s` doing `speed`.
func route_severity(k: int, s: float, speed: float) -> int:
	var point: Dictionary = route_points[k]
	var value: int = point["severity"]
	var ahead := fposmod(float(point["s"]) - s, track.length)
	if ahead < 160.0 and speed > float(point["speed"]) + 2.0:
		var needed := (speed * speed - pow(point["speed"], 2.0)) / (2.0 * maxf(ahead - speed * 0.25, 1.0))
		if needed > 12.0:
			value = BRAKE
	return value

func _colour_route(car: FormulaCarController) -> void:
	for k in _route_mesh.instance_count:
		var severity := route_severity(k, car.s, car.speed())
		var color: Color = ROUTE_COLOR if severity == GO else COLORS[severity]
		_route_mesh.set_instance_color(k, color.srgb_to_linear())

func _on_line(s: float) -> Vector3:
	var f := fposmod(s, track.length) / track.step
	var i := int(f) % track.count
	var d := lerpf(track.line[i], track.line[(i + 1) % track.count], f - floorf(f))
	return track.point_at(s, d)

func _route_visible(on: bool, car: FormulaCarController) -> void:
	(get_child(0) as MultiMeshInstance3D).visible = on
	if on:
		_colour_route(car)

## Called every frame for the player's car.
func update_for(car: FormulaCarController, mode: int) -> void:
	visible = mode != Mode.OFF
	var grip := car.tyres.grip(car.wetness)
	var factor := minf(sqrt(grip), 1.0) * lerpf(1.0, 0.95, car.wetness)
	for i in refresh(car.s, car.speed(), factor, mode):
		var look := _shown[i]
		multimesh.set_instance_color(i, Color(0, 0, 0, 0) if look == 255 else (COLORS[look] as Color).srgb_to_linear())
	_route_visible(mode != Mode.OFF and route_active, car)
