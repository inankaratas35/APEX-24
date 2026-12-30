class_name RoadBuilder
extends Node3D
## Visual meshes for the racing surface and everything attached to it.

const ASPHALT := preload("res://shaders/asphalt.gdshader")
const KERB_SHADER := preload("res://shaders/kerb.gdshader")
const GROUND := preload("res://shaders/ground.gdshader")
const CHUNK := 40

var t: TrackGenerator

static func flat_material(color: Color, rough: float = 0.9, metal: float = 0.0, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m

## Grass, sand or gravel.  `color` is given as on screen, like flat_material's.
static func ground_material(color: Color, variation: float = 1.0, pebbles: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GROUND
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("variation", variation)
	m.set_shader_parameter("pebbles", pebbles)
	m.set_shader_parameter("detail_normal", TextureFactory.normal_map("ground"))
	return m

## The road itself.  Each vertex carries the braking done there (red) and where the racing
## line runs (green), for the shader to lay rubber by.
func _road_strip(st: SurfaceTool, from: int, to: int, f0: float, f1: float, braking: PackedFloat32Array) -> void:
	for i in range(from, to):
		var j := (i + 1) % t.count
		var near := Color(braking[i], clampf(t.line[i] / t.half_width * 0.5 + 0.5, 0.0, 1.0), 0.0)
		var far := Color(braking[j], clampf(t.line[j] / t.half_width * 0.5 + 0.5, 0.0, 1.0), 0.0)
		var v0 := i * t.step
		var v1 := (i + 1) * t.step
		var x0 := f0 * t.half_width
		var x1 := f1 * t.half_width
		MeshUtil.shaded_quad(st, [_edge(i, f0 * t.half(i), 0.0), _edge(i, f1 * t.half(i), 0.0), _edge(j, f1 * t.half(j), 0.0), _edge(j, f0 * t.half(j), 0.0)],
			[Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP], [Vector2(x0, v0), Vector2(x1, v0), Vector2(x1, v1), Vector2(x0, v1)], [near, near, far, far])

func _braking_zones() -> PackedFloat32Array:
	var planner := RacingLineRenderer.new()
	planner.plan(t)
	var out := PackedFloat32Array()
	out.resize(t.count)
	for i in t.count:
		out[i] = planner.braking_at(i * t.step)
	planner.free()
	return out

## `reach` > 0 hides the piece beyond that many metres.
func _add(st: SurfaceTool, material: Material, tangents: bool = true, shadows: bool = false, reach: float = 0.0) -> void:
	var mesh := MeshUtil.commit(st, material, tangents)
	if mesh.get_surface_count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	mi.visibility_range_end = reach
	add_child(mi)

func _edge(i: int, d: float, lift: float) -> Vector3:
	var across := clampf(d, -t.half_width - 2.0, t.half_width + 2.0)
	return t.pos[i] + t.right[i] * d + Vector3.UP * (across * tan(t.bank[i]) + lift)

## Ribbon between two lateral offsets for samples [from, to).
func _ribbon(st: SurfaceTool, from: int, to: int, d0: Callable, d1: Callable, lift: float) -> void:
	for i in range(from, to):
		var j := (i + 1) % t.count
		var a: float = d0.call(i)
		var b: float = d1.call(i)
		var c: float = d1.call(j)
		var d: float = d0.call(j)
		if absf(b - a) < 0.05 and absf(c - d) < 0.05:
			continue
		var v0 := i * t.step
		var v1 := (i + 1) * t.step
		MeshUtil.quad(st, [_edge(i, a, lift), _edge(i, b, lift), _edge(j, c, lift), _edge(j, d, lift)],
			[Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP], [Vector2(a, v0), Vector2(b, v0), Vector2(c, v1), Vector2(d, v1)])

## A ribbon from `near` out to `far` on one side of the road, wound to face up.
func _band(st: SurfaceTool, from: int, to: int, near: Callable, far: Callable, side: float, lift: float) -> void:
	if side < 0.0:
		_ribbon(st, from, to, far, near, lift)
	else:
		_ribbon(st, from, to, near, far, lift)

func build(track: TrackGenerator) -> void:
	t = track
	var asphalt := ShaderMaterial.new()
	asphalt.shader = ASPHALT
	asphalt.set_shader_parameter("grain_normal", TextureFactory.normal_map("asphalt"))
	asphalt.set_shader_parameter("ripple_normal", TextureFactory.normal_map("ripple"))
	asphalt.set_shader_parameter("half_width", t.half_width)
	var braking := _braking_zones()
	var kerb := ShaderMaterial.new()
	kerb.shader = KERB_SHADER
	kerb.set_shader_parameter("paint_normal", TextureFactory.normal_map("kerb"))
	var street: bool = t.data["biome"] == "coast" or t.data["biome"] == "city"
	var sandy: bool = t.data["biome"] == "desert" or t.data["biome"] == "canyon"
	if sandy:
		asphalt.set_shader_parameter("dust_color", Color(0.62, 0.48, 0.30))
	elif street:
		asphalt.set_shader_parameter("dust_color", Color(0.40, 0.40, 0.40))
	var grass := ground_material(Color(0.62, 0.46, 0.26) if sandy else Color(0.19, 0.26, 0.12), 0.6 if sandy else 1.0)
	var gravel := ground_material(Color(0.46, 0.39, 0.28), 0.3, 1.0)
	var tarmac := flat_material(Color(0.09, 0.09, 0.10), 0.7)
	var apron := flat_material(Color(0.14, 0.14, 0.15), 0.75)
	var wall := flat_material(Color(0.72, 0.73, 0.76), 0.55, 0.3)
	var wall_trim := flat_material(Color(0.75, 0.05, 0.05), 0.5)

	var from := 0
	while from < t.count:
		var to := mini(from + CHUNK, t.count)
		var road := MeshUtil.begin()
		for seg in 4:
			_road_strip(road, from, to, -1.0 + 0.5 * seg, -0.5 + 0.5 * seg, braking)
		_add(road, asphalt)

		var kerbs := MeshUtil.begin()
		var run_gravel := MeshUtil.begin()
		var run_tarmac := MeshUtil.begin()
		var run_grass := MeshUtil.begin()
		var walls := MeshUtil.begin()
		var trim := MeshUtil.begin()
		for side in [-1.0, 1.0]:
			var walls_arr := t.wall_left if side < 0.0 else t.wall_right
			var kinds := t.runoff_left if side < 0.0 else t.runoff_right
			var is_corner := func(i: int) -> bool: return absf(t.curvature[i]) > 0.0045 and not _in_pit_zone(i * t.step, side)
			var kerb_out := func(i: int) -> float: return side * minf(t.half(i) + (TrackGenerator.KERB if is_corner.call(i) else 0.0), walls_arr[i])
			var edge := func(i: int) -> float: return side * t.half(i)
			var outer := func(i: int) -> float: return side * walls_arr[i]
			# A tarmac strip parts the kerb from a gravel trap.
			var trap_from := func(i: int) -> float: return side * minf(t.half(i) + 4.5, walls_arr[i])
			_band(kerbs, from, to, edge, kerb_out, side, 0.02)
			for i in range(from, to):
				match int(kinds[i]):
					TrackGenerator.Runoff.GRAVEL:
						_band(run_tarmac, i, i + 1, kerb_out, trap_from, side, -0.02)
						_band(run_gravel, i, i + 1, trap_from, outer, side, -0.02)
					TrackGenerator.Runoff.TARMAC:
						_band(run_tarmac, i, i + 1, kerb_out, outer, side, -0.02)
					_:
						_band(run_grass, i, i + 1, kerb_out, outer, side, -0.02)
				var j := (i + 1) % t.count
				var a := _edge(i, side * walls_arr[i], -0.1)
				var b := _edge(j, side * walls_arr[j], -0.1)
				var inward: Vector3 = -t.right[i] * side
				MeshUtil.flat_quad(walls, [a, b, b + Vector3.UP * 1.0, a + Vector3.UP * 1.0], inward)
				MeshUtil.flat_quad(trim, [a + Vector3.UP * 1.0, b + Vector3.UP * 1.0, b + Vector3.UP * 1.22, a + Vector3.UP * 1.22], inward)
		var wall_two := wall.duplicate() as StandardMaterial3D
		wall_two.cull_mode = BaseMaterial3D.CULL_DISABLED
		var trim_two := wall_trim.duplicate() as StandardMaterial3D
		trim_two.cull_mode = BaseMaterial3D.CULL_DISABLED
		_add(kerbs, kerb, true, false, 900.0)
		_add(run_gravel, gravel)
		_add(run_tarmac, tarmac if street else apron)
		_add(run_grass, grass)
		_add(walls, wall_two, true, false, 1400.0)
		_add(trim, trim_two, true, false, 900.0)
		from = to
	_build_markings()
	_build_start_gantry()
	_build_pit_lane()

func _box(center: Vector3, size: Vector3, yaw: float, material: Material, shadows: bool = true) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = center
	mi.rotation.y = yaw
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _text(text: String, position_value: Vector3, yaw: float, pixel: float, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 128
	l.pixel_size = pixel
	l.modulate = color
	l.outline_size = 0
	l.position = position_value
	l.rotation.y = yaw
	l.double_sided = false
	add_child(l)

func _build_markings() -> void:
	var white := flat_material(Color(0.92, 0.92, 0.92), 0.5)
	var black := flat_material(Color(0.03, 0.03, 0.03), 0.5)
	var cols := int(t.half_at(0.0) * 2.0)
	for row in 2:
		for c in cols:
			var d := -cols * 0.5 + c + 0.5
			_box(t.point_at(row * 1.0, d) + Vector3.UP * 0.015, Vector3(1.0, 0.01, 1.0), t.yaw_at(0.0), white if (row + c) % 2 == 0 else black, false)
	for slot in 24:
		var g := t.grid_slot(slot)
		var fwd := Basis(Vector3.UP, g["yaw"]) * Vector3.FORWARD
		_box(g["pos"] + fwd * 3.2 + Vector3.UP * 0.012, Vector3(2.4, 0.01, 0.18), g["yaw"], white, false)
	var green := flat_material(Color(0.05, 0.8, 0.3), 0.4, 0.0, 1.4)
	for zone in t.drs_zones:
		var s: float = zone[0]
		var yaw := t.yaw_at(s)
		var side := -t.pit_side if _in_pit_zone(s, t.pit_side) else 1.0
		var at := t.point_at(s, side * (t.half_at(s) + TrackGenerator.KERB + 0.9))
		_box(at + Vector3.UP * 1.6, Vector3(1.6, 0.7, 0.1), yaw, green)
		_text("DRS", at + Vector3.UP * 1.6 + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.07), yaw, 0.004, Color.BLACK)
	# Checkpoint posts.
	var post := flat_material(Color(1.0, 0.75, 0.05), 0.5, 0.0, 0.6)
	for k in range(1, t.checkpoints):
		var s := t.length * k / t.checkpoints
		for side in [-1.0, 1.0]:
			if not _in_pit_zone(s, side):
				var wall: float = (t.wall_left if side < 0.0 else t.wall_right)[t.index_at(s)]
				_box(t.point_at(s, side * (wall + 0.2)) + Vector3.UP * 0.5, Vector3(0.12, 1.0, 0.12), t.yaw_at(s), post, false)

func _gantry(s: float, title: String, color: Color) -> Vector3:
	var yaw := t.yaw_at(s)
	var basis := Basis(Vector3.UP, yaw)
	var steel := flat_material(Color(0.12, 0.12, 0.14), 0.4, 0.8)
	var centre := t.point_at(s)
	# Legs stand behind the barriers, and stay out of the pit lane: the gantry stretches across it.
	var at_i := t.index_at(s)
	var spans := {-1.0: t.wall_left[at_i] + 0.6, 1.0: t.wall_right[at_i] + 0.6}
	if t.pit_u(s) < TrackGenerator.PIT_LENGTH:
		spans[t.pit_side] = t.half_width + TrackGenerator.PIT_OUTER_OFFSET + 0.8
	for side in [-1.0, 1.0]:
		_box(centre + basis * Vector3(side * spans[side], 3.5, 0), Vector3(0.4, 7.0, 0.4), yaw, steel)
	var middle: float = (spans[1.0] - spans[-1.0]) * 0.5
	_box(centre + basis * Vector3(middle, 7.2, 0), Vector3(spans[-1.0] + spans[1.0] + 0.4, 1.3, 0.5), yaw, flat_material(color, 0.6))
	_text(title, centre + Vector3.UP * 7.2 + basis * Vector3(0, 0, 0.27), yaw, 0.0075, Color.WHITE)
	return centre

## True when neither the legs nor the beam of a gantry at s reach over some other stretch.
func _gantry_fits(s: float) -> bool:
	var at_i := t.index_at(s)
	var basis := Basis(Vector3.UP, t.yaw_at(s))
	var centre := t.point_at(s)
	var left: float = t.wall_left[at_i] + 1.0
	var right: float = t.wall_right[at_i] + 1.0
	if t.pit_u(s) < TrackGenerator.PIT_LENGTH:
		var span := t.half_width + TrackGenerator.PIT_OUTER_OFFSET + 1.2
		if t.pit_side < 0.0:
			left = span
		else:
			right = span
	var x := -left
	while x <= right:
		# Legs and beam reach a little over 7 m up.
		if t.over_another_stretch(centre + basis * Vector3(x, 0, 0), at_i, 0.6, 8.0):
			return false
		x += 1.0
	return true

func _build_start_gantry() -> void:
	var yaw := t.yaw_at(0.0)
	var basis := Basis(Vector3.UP, yaw)
	var centre := _gantry(0.0, "APEX 24 · " + String(t.data["name"]).to_upper(), Color(0.55, 0.02, 0.04))
	var housing := flat_material(Color(0.02, 0.02, 0.02), 0.8)
	for i in 5:
		var x := (i - 2) * 1.1
		_box(centre + basis * Vector3(x, 5.9, 0.1), Vector3(0.8, 1.1, 0.4), yaw, housing)
		var lamp := StandardMaterial3D.new()
		lamp.albedo_color = Color(0.15, 0.0, 0.0)
		lamp.emission_enabled = true
		lamp.emission = Color(1.0, 0.03, 0.02)
		lamp.emission_energy_multiplier = 0.0
		var sphere := SphereMesh.new()
		sphere.radius = 0.3
		sphere.height = 0.6
		sphere.material = lamp
		var mi := MeshInstance3D.new()
		mi.mesh = sphere
		mi.position = centre + basis * Vector3(x, 5.9, 0.32)
		add_child(mi)
		t.start_lamps.append(lamp)
	var sponsors := ["VELOCE OIL", "LUMEN FUELS", "ZAP ENERGY", "CHROMA"]
	for k in 4:
		# Nudged along when it would stand on another stretch of the lap that passes close by.
		for nudge: float in [0.0, 25.0, -25.0, 50.0, -50.0, 75.0, -75.0, 100.0, -100.0]:
			var s := fposmod(t.length * (0.2 + 0.2 * k) + nudge, t.length)
			if not t.in_tunnel(s) and _gantry_fits(s):
				_gantry(s, sponsors[k], Color.from_hsv(0.13 + 0.22 * k, 0.8, 0.35))
				break

## True when a trackside object at `lat` beside arc length s would stand in the pit lane
## or in front of its mouth.
func _in_pit_zone(s: float, lat: float) -> bool:
	var u := t.pit_u(s)
	return (u < TrackGenerator.PIT_LENGTH or u > t.length - 40.0) and lat * t.pit_side > 0.0

## Flat band on the pit side between two pit distances.  `inner` and `outer` give the
## offset beyond the road edge at each u.
func _pit_band(st: SurfaceTool, u_from: float, u_to: float, inner: Callable, outer: Callable, lift: float) -> void:
	var u := u_from
	while u < u_to - 0.01:
		var next := minf(u + 3.0, u_to)
		var a := t.pit_s(u)
		var b := t.pit_s(next)
		var i0: float = inner.call(u)
		var o0: float = outer.call(u)
		var i1: float = inner.call(next)
		var o1: float = outer.call(next)
		if o0 - i0 > 0.02 or o1 - i1 > 0.02:
			var points := [_pit_point(a, i0, lift), _pit_point(a, o0, lift), _pit_point(b, o1, lift), _pit_point(b, i1, lift)]
			MeshUtil.quad(st, points, [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP], [Vector2(i0, u), Vector2(o0, u), Vector2(o1, next), Vector2(i1, next)])
		u = next

func _pit_point(s: float, offset: float, lift: float) -> Vector3:
	return t.point_at(s, t.pit_lateral(offset)) + Vector3.UP * lift

## A painted stripe across the pit road, or a slash across the grass of the split.
func _pit_stripe(st: SurfaceTool, u0: float, o0: float, u1: float, o1: float, width: float, lift: float) -> void:
	var a := t.pit_s(u0)
	var b := t.pit_s(u1)
	var a2 := t.pit_s(u0 + width)
	var b2 := t.pit_s(u1 + width)
	MeshUtil.quad(st, [_pit_point(a, o0, lift), _pit_point(b, o1, lift), _pit_point(b2, o1, lift), _pit_point(a2, o0, lift)],
		[Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])

## A board on a post, facing the cars that come down the pit road.
func _pit_board(u: float, offset: float, text: String, face: Color, ink: Color, post: Material, big: float = 1.0) -> void:
	var s := t.pit_s(u)
	var yaw := t.yaw_at(s)
	var at := _pit_point(s, offset, 0.0)
	_box(at + Vector3.UP * 0.7, Vector3(0.12, 1.4, 0.12), yaw, post, false)
	var centre := at + Vector3.UP * (1.35 + 0.4 * big)
	_box(centre, Vector3(1.5 * big, 0.8 * big, 0.08), yaw, flat_material(face, 0.5, 0.0, 0.5), false)
	_text(text, centre + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.05), yaw, 0.0042 * big, ink)

func _build_pit_lane() -> void:
	var lane := flat_material(Color(0.075, 0.078, 0.09), 0.7)
	var yellow := flat_material(Color(0.95, 0.8, 0.05), 0.5)
	var white := flat_material(Color(0.9, 0.9, 0.92), 0.5)
	var concrete := flat_material(Color(0.66, 0.67, 0.70), 0.6, 0.1)
	concrete.cull_mode = BaseMaterial3D.CULL_DISABLED
	var red := flat_material(Color(0.75, 0.05, 0.05), 0.5)
	red.cull_mode = BaseMaterial3D.CULL_DISABLED
	var roof := flat_material(Color(0.14, 0.15, 0.18), 0.5, 0.4)
	var taper := TrackGenerator.PIT_TAPER
	var length := TrackGenerator.PIT_LENGTH
	var lane_end := length - TrackGenerator.PIT_EXIT_TAPER
	var wall := TrackGenerator.PIT_WALL_OFFSET
	var inner := func(u: float) -> float: return t.pit_inner(u)
	var outer := func(u: float) -> float: return t.pit_outer(u)
	var road_edge := func(_u: float) -> float: return 0.0

	# The pit road itself, and the grass that parts it from the track.
	var surface := MeshUtil.begin()
	_pit_band(surface, 0.0, length, inner, outer, 0.016)
	_add(surface, lane)
	var split := MeshUtil.begin()
	_pit_band(split, 0.0, length, road_edge, inner, 0.006)
	_add(split, ground_material(Color(0.19, 0.30, 0.12), 0.7))

	# Solid white lines: the track's edge, both sides of the pit road, the speed limit lines.
	var lines := MeshUtil.begin()
	_pit_band(lines, 0.0, length, func(_u: float) -> float: return 0.0, func(_u: float) -> float: return 0.25, 0.034)
	_pit_band(lines, 4.0, length - 4.0, inner, func(u: float) -> float: return t.pit_inner(u) + 0.22, 0.034)
	_pit_band(lines, 0.0, length, func(u: float) -> float: return t.pit_outer(u) - 0.22, outer, 0.034)
	for u in [TrackGenerator.PIT_LIMIT, lane_end]:
		_pit_stripe(lines, u, TrackGenerator.PIT_GAP + 0.2, u, TrackGenerator.PIT_OUTER_OFFSET - 0.2, 0.5, 0.036)
	# Slashes across the split, so it reads from the driving seat.
	var u := 14.0
	while u < taper - 4.0:
		_pit_stripe(lines, u, 0.3, u + 3.0, t.pit_inner(u + 3.0), 0.7, 0.035)
		u += 5.0
	u = lane_end + 6.0
	while u < length - 14.0:
		_pit_stripe(lines, u, t.pit_inner(u), u + 3.0, 0.3, 0.7, 0.035)
		u += 5.0
	_add(lines, white)

	# Yellow: the edge of the working lane in front of the garages.
	var guide := MeshUtil.begin()
	_pit_band(guide, TrackGenerator.PIT_LIMIT, lane_end, func(_u: float) -> float: return TrackGenerator.PIT_DRIVE_OFFSET + 1.55,
		func(_u: float) -> float: return TrackGenerator.PIT_DRIVE_OFFSET + 1.7, 0.03)
	_add(guide, yellow)

	# The pit wall, striped red on its cap.
	var body := MeshUtil.begin()
	var cap := MeshUtil.begin()
	u = taper
	var k := 0
	while u < lane_end - 0.5:
		var next := minf(u + 3.0, lane_end)
		var a := t.pit_s(u)
		var b := t.pit_s(next)
		for side in [wall - TrackGenerator.PIT_WALL_HALF, wall + TrackGenerator.PIT_WALL_HALF]:
			var p0 := _pit_point(a, side, 0.0)
			var p1 := _pit_point(b, side, 0.0)
			var outward := (p0 - _pit_point(a, wall, 0.0)).normalized()
			MeshUtil.flat_quad(body, [p0, p1, p1 + Vector3.UP * 0.8, p0 + Vector3.UP * 0.8], outward)
		var top := [_pit_point(a, wall - 0.16, 0.8), _pit_point(a, wall + 0.16, 0.8), _pit_point(b, wall + 0.16, 0.8), _pit_point(b, wall - 0.16, 0.8)]
		MeshUtil.flat_quad(cap if k % 2 == 0 else body, top, Vector3.UP)
		u = next
		k += 1
	_add(body, concrete, true, true)
	_add(cap, red)

	# The nose of the barrier: a striped crash cushion with PIT and an arrow above it.
	var nose := t.pit_s(taper)
	var nose_yaw := t.yaw_at(nose)
	for k2 in 4:
		_box(_pit_point(t.pit_s(taper - 1.4 + k2 * 0.5), wall, 0.45), Vector3(0.55, 0.9, 0.48), nose_yaw, red if k2 % 2 == 0 else white)
	_pit_board(taper + 0.4, TrackGenerator.KERB + 0.95, "PIT ▸" if t.pit_side > 0.0 else "◂ PIT", Color(1.0, 0.75, 0.05), Color.BLACK, roof, 1.15)
	_pit_board(TrackGenerator.PIT_LIMIT, TrackGenerator.PIT_OUTER_OFFSET - 0.9, "80", Color(0.92, 0.92, 0.95), Color(0.8, 0.0, 0.0), roof)
	_pit_board(lane_end, TrackGenerator.PIT_OUTER_OFFSET - 0.9, "PIT END", Color(0.92, 0.92, 0.95), Color(0.8, 0.0, 0.0), roof)

	# One box and garage per team.
	t.pit_box_materials.clear()
	for team_index in RosterData.TEAMS.size():
		var team: Dictionary = RosterData.TEAMS[team_index]
		var s := t.pit_s(t.pit_box_u(team_index))
		var yaw := t.yaw_at(s)
		var basis := Basis(Vector3.UP, yaw)
		var centre := _pit_point(s, TrackGenerator.PIT_BOX_OFFSET, 0.026)
		var glow := flat_material(team["primary"], 0.4, 0.0, 0.5)
		t.pit_box_materials.append(glow)
		for edge in [-1.0, 1.0]:
			_box(centre + basis * Vector3(edge * 1.45, 0, 0), Vector3(0.14, 0.012, 6.6), yaw, glow, false)
			_box(centre + basis * Vector3(0, 0, edge * 3.3), Vector3(3.04, 0.012, 0.14), yaw, glow, false)
		var garage := _pit_point(s, TrackGenerator.PIT_OUTER_OFFSET + 4.2, 0.0)
		if t.clearance(garage, t.half_width + 9.0) > t.half_width + 6.0:
			var face := basis * Vector3(-t.pit_side * 3.05, 0, 0)
			_box(garage + Vector3.UP * 2.0, Vector3(6.0, 4.0, 10.4), yaw, roof)
			_box(garage + face + Vector3.UP * 3.3, Vector3(0.1, 0.9, 10.4), yaw, flat_material(team["primary"], 0.5, 0.0, 0.25))
			_text(String(team["name"]).to_upper(), garage + face * 1.03 + Vector3.UP * 3.3, yaw - PI * 0.5 * t.pit_side, 0.005, Color.WHITE)
		# Elevated sections need a deck under the lane and garage.
		if t.pos[t.index_at(s)].y > 3.0:
			# Flat, so it goes under the lower edge of a banked road, and starts clear of the kerb.
			var deck := _pit_point(s, 7.75, 0.0)
			deck.y = minf(_pit_point(s, 1.5, 0.0).y, _pit_point(s, 14.0, 0.0).y) - 0.4
			_box(deck, Vector3(12.5, 0.6, TrackGenerator.PIT_BOX_SPACING + 0.4), yaw, roof, false)
