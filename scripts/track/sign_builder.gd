class_name SignBuilder
extends Node3D
## Trackside guidance: corner chevron walls, braking distance boards, and everything that
## points at the pit lane.  `plan` decides what goes where and needs no renderer.

const BOARD_WIDTH := 3.4
const BOARD_HEIGHT := 2.3
const CHEVRON_GAP := 6.5
const BRAKE_MARKS := [150, 100, 50]
const ARCH_U := 6.0

var t: TrackGenerator
var _arrow_materials: Array[StandardMaterial3D] = []
var _clock := 0.0

## {"chevrons": [{s, lateral, side, dir, level, corner}], "brakes": [{s, lateral, metres, corner}],
##  "pit": [{s, lateral, text}], "paint": [{s, lateral, text}], "arrows": [{s, lateral}],
##  "legs": [lateral of each arch leg]}
static func plan(track: TrackGenerator) -> Dictionary:
	var out := {"chevrons": [], "brakes": [], "pit": [], "paint": [], "arrows": [], "legs": []}
	var hw := track.half_width
	for c in track.corners.size():
		var corner: Dictionary = track.corners[c]
		var outside: float = -float(corner["dir"])
		var start: float = corner["start_s"]
		var span := fposmod(float(corner["apex_s"]) - start, track.length) + fposmod(float(corner["end_s"]) - float(corner["apex_s"]), track.length) * 0.7
		var boards := clampi(int((span + 12.0) / CHEVRON_GAP) + 1, 3, 12)
		var gap := maxf((span + 12.0) / boards, CHEVRON_GAP * 0.8)
		for k in boards:
			var s := fposmod(start - 9.0 + k * gap, track.length)
			if _in_pit(track, s, outside):
				continue
			out["chevrons"].append({"s": s, "lateral": outside * (_wall(track, s, outside) + 0.3 + BOARD_WIDTH * 0.38), "side": outside, "dir": corner["dir"], "level": corner["level"], "corner": c})
		if not corner["heavy"]:
			continue
		for metres in BRAKE_MARKS:
			var s := fposmod(start - metres, track.length)
			var clash := false
			for other in track.corners.size():
				var before: Dictionary = track.corners[other]
				var length_of := fposmod(float(before["end_s"]) - float(before["start_s"]), track.length)
				clash = clash or (other != c and fposmod(s - float(before["start_s"]), track.length) < length_of)
			# Prefer the outside of the coming corner, the other side if the pit lane is there.
			var side := outside if not _in_pit(track, s, outside) else -outside
			if not clash:
				out["brakes"].append({"s": s, "lateral": side * (track.half_at(s) + TrackGenerator.KERB + 0.95), "metres": metres, "corner": c})
	var pit := track.pit_side
	for entry in [[-200.0, "PIT 200"], [-100.0, "PIT 100"], [-25.0, ("‹‹ PIT" if pit < 0.0 else "PIT ››")]]:
		var s := track.pit_s(entry[0] + track.length)
		out["pit"].append({"s": s, "lateral": pit * (_wall(track, s, pit) + 2.8), "text": entry[1]})
	out["paint"].append({"s": track.pit_s(track.length - 50.0), "lateral": pit * (hw - 2.6), "text": "PIT"})
	# Again, large, down in the mouth of the pit road.
	out["paint"].append({"s": track.pit_s(TrackGenerator.PIT_TAPER * 0.8), "lateral": pit * (hw + TrackGenerator.PIT_DRIVE_OFFSET), "text": "PIT", "size": 2.8})
	# Two solid lines funnel from the pit half of the road into the lane.
	var u := -70.0
	while u <= TrackGenerator.PIT_TAPER * 0.75:
		var blend := smoothstep(-45.0, TrackGenerator.PIT_TAPER * 0.75, u)
		var centre := pit * lerpf(hw - 2.6, hw + TrackGenerator.PIT_DRIVE_OFFSET, blend)
		out["arrows"].append({"s": track.pit_s(u + track.length), "lateral": centre})
		u += 4.0
	var at_arch := track.pit_s(ARCH_U)
	out["legs"] = [-pit * (_wall(track, at_arch, -pit) + 0.6), pit * (maxf(hw + TrackGenerator.PIT_OUTER_OFFSET, _wall(track, at_arch, pit)) + 1.0)]
	return out

static func _wall(track: TrackGenerator, s: float, side: float) -> float:
	var i := track.index_at(s)
	return track.wall_left[i] if side < 0.0 else track.wall_right[i]

static func _in_pit(track: TrackGenerator, s: float, side: float) -> bool:
	var u := track.pit_u(s)
	return side == track.pit_side and (u < TrackGenerator.PIT_LENGTH + 10.0 or u > track.length - 110.0)

## Unshaded, fog-free and slightly over-bright, so signs read at night and in heavy rain.
static func glow(color: Color, boost: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color.r * boost, color.g * boost, color.b * boost)
	m.disable_fog = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func build(track: TrackGenerator) -> void:
	t = track
	var layout := plan(track)
	_build_chevrons(layout["chevrons"])
	_build_brake_boards(layout["brakes"])
	_build_pit_signs(layout["pit"])
	_build_pit_paint(layout["paint"], layout["arrows"])
	_build_pit_arch(layout["legs"])

func _process(delta: float) -> void:
	# The arch arrows chase downwards into the pit mouth.
	_clock += delta
	for i in _arrow_materials.size():
		var on := fposmod(_clock * 3.0 - i, 3.0) < 1.2
		_arrow_materials[i].albedo_color = Color(1.8, 1.25, 0.1) if on else Color(0.75, 0.5, 0.06)

func _mesh(st: SurfaceTool, material: Material, visible_to: float) -> void:
	var mesh := MeshUtil.commit(st, material, false)
	if mesh.get_surface_count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = visible_to
	add_child(mi)

func _label(text: String, at: Vector3, basis: Basis, height: float, color: Color, visible_to: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 160
	l.pixel_size = height / 115.0      # cap height of the default font at this size
	l.modulate = color
	l.outline_size = 0
	l.double_sided = false
	l.shaded = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.transform = Transform3D(basis, at)
	l.visibility_range_end = visible_to
	add_child(l)
	return l

## Flat quad in a board's own plane: x to the viewer's right, y up, z towards the viewer.
func _plate(st: SurfaceTool, frame: Transform3D, points: Array, z: float) -> void:
	var p: Array = []
	for point: Vector2 in points:
		p.append(frame * Vector3(point.x, point.y, z))
	MeshUtil.flat_quad(st, p, frame.basis.z)

## Board frame at (s, lateral) facing the driver who is coming towards it.
func _facing(s: float, lateral: float, height: float, turn_in: float) -> Transform3D:
	var i := t.index_at(s)
	var inward: Vector3 = -t.right[i] * signf(lateral)
	var flat := Vector3(t.tangent[i].x, 0.0, t.tangent[i].z).normalized()
	var normal := (-flat + inward * turn_in).normalized()
	var basis := Basis(Vector3.UP.cross(normal).normalized(), Vector3.UP, normal)
	return Transform3D(basis, t.point_at(s, lateral) + Vector3.UP * height)

func _build_chevrons(boards: Array) -> void:
	# Medium corners: yellow arrows on black.  Sharp ones: red arrows on white.
	var looks := {
		TrackGenerator.MEDIUM: [glow(Color(0.02, 0.02, 0.02)), glow(Color(1.0, 0.84, 0.0), 1.35)],
		TrackGenerator.SHARP: [glow(Color(0.96, 0.96, 0.96)), glow(Color(1.0, 0.03, 0.02), 1.25)],
	}
	var groups: Dictionary = {}       # corner -> [back SurfaceTool, arrow SurfaceTool, level]
	for board in boards:
		var key: int = board["corner"]
		if not groups.has(key):
			groups[key] = [MeshUtil.begin(), MeshUtil.begin(), board["level"]]
		var frame := _facing(board["s"], board["lateral"], 1.3 + BOARD_HEIGHT * 0.5, 0.85)
		var w := BOARD_WIDTH * 0.5
		var h := BOARD_HEIGHT * 0.5
		_plate(groups[key][0], frame, [Vector2(-w, -h), Vector2(w, -h), Vector2(w, h), Vector2(-w, h)], 0.0)
		var d: float = board["dir"]
		for offset in [-0.72, 0.55]:
			var x: float = offset * d
			var tip := x + 0.65 * d
			var tail := x - 0.33 * d
			var thick := 0.6 * d
			_plate(groups[key][1], frame, [Vector2(tail, h * 0.82), Vector2(tail + thick, h * 0.82), Vector2(tip + thick * 0.5, 0.0), Vector2(tip - thick * 0.5, 0.0)], 0.02)
			_plate(groups[key][1], frame, [Vector2(tip - thick * 0.5, 0.0), Vector2(tip + thick * 0.5, 0.0), Vector2(tail + thick, -h * 0.82), Vector2(tail, -h * 0.82)], 0.02)
	for key in groups:
		var look: Array = looks[groups[key][2]]
		_mesh(groups[key][0], look[0], 900.0)
		_mesh(groups[key][1], look[1], 900.0)

func _build_brake_boards(boards: Array) -> void:
	var white := glow(Color(0.95, 0.95, 0.95))
	var dark := glow(Color(0.05, 0.05, 0.06))
	var plates := MeshUtil.begin()
	var posts := MeshUtil.begin()
	for board in boards:
		var frame := _facing(board["s"], board["lateral"], 1.55, 0.15)
		_plate(plates, frame, [Vector2(-0.85, -0.55), Vector2(0.85, -0.55), Vector2(0.85, 0.55), Vector2(-0.85, 0.55)], 0.0)
		_plate(posts, frame, [Vector2(-0.06, -1.55), Vector2(0.06, -1.55), Vector2(0.06, -0.55), Vector2(-0.06, -0.55)], 0.0)
		_label(str(board["metres"]), frame.origin + frame.basis.z * 0.03, frame.basis, 0.72, Color(0.04, 0.04, 0.05), 420.0)
	_mesh(plates, white, 500.0)
	_mesh(posts, dark, 300.0)

func _build_pit_signs(signs: Array) -> void:
	var back := MeshUtil.begin()
	var rim := MeshUtil.begin()
	var posts := MeshUtil.begin()
	for sign_data in signs:
		var frame := _facing(sign_data["s"], sign_data["lateral"], 2.7, 0.3)
		_plate(rim, frame, [Vector2(-2.3, -0.9), Vector2(2.3, -0.9), Vector2(2.3, 0.9), Vector2(-2.3, 0.9)], 0.0)
		_plate(back, frame, [Vector2(-2.18, -0.78), Vector2(2.18, -0.78), Vector2(2.18, 0.78), Vector2(-2.18, 0.78)], 0.02)
		for x in [-1.7, 1.7]:
			_plate(posts, frame, [Vector2(x - 0.08, -2.7), Vector2(x + 0.08, -2.7), Vector2(x + 0.08, -0.9), Vector2(x - 0.08, -0.9)], 0.0)
		_label(sign_data["text"], frame.origin + frame.basis.z * 0.05, frame.basis, 0.95, Color(1.3, 1.3, 1.35), 450.0)
	_mesh(back, glow(Color(0.02, 0.07, 0.18)), 550.0)
	_mesh(rim, glow(Color(0.95, 0.95, 0.95)), 550.0)
	_mesh(posts, glow(Color(0.2, 0.21, 0.24)), 300.0)

func _road_point(s: float, lateral: float, lift: float) -> Vector3:
	return t.point_at(s, lateral) + Vector3.UP * lift

func _build_pit_paint(words: Array, arrows: Array) -> void:
	for word in words:
		var s: float = word["s"]
		var i := t.index_at(s)
		var along := t.tangent[i]
		# Tipped with the road's banking, or a wide word would float at one end.
		var across := (t.right[i] + Vector3.UP * tan(t.bank[i])).normalized()
		# Lying on the road, reading upright to the approaching driver and stretched along it.
		var basis := Basis(across, along * 2.6, across.cross(along).normalized())
		var label := _label(word["text"], _road_point(s, word["lateral"], 0.045), basis, float(word.get("size", 0.9)), Color(1.15, 1.15, 1.2), 250.0)
		label.double_sided = true
	var paint := MeshUtil.begin()
	for k in arrows.size() - 1:
		for edge in [-1.5, 1.5]:
			var a: Dictionary = arrows[k]
			var b: Dictionary = arrows[k + 1]
			MeshUtil.quad(paint, [_road_point(a["s"], a["lateral"] + edge - 0.09, 0.04), _road_point(b["s"], b["lateral"] + edge - 0.09, 0.04),
				_road_point(b["s"], b["lateral"] + edge + 0.09, 0.04), _road_point(a["s"], a["lateral"] + edge + 0.09, 0.04)],
				[Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
	_mesh(paint, glow(Color(0.95, 0.95, 0.95)), 300.0)

## A slim gantry over the pit entry with a broadcast-style board above the lane mouth.
func _build_pit_arch(leg_offsets: Array) -> void:
	var s := t.pit_s(ARCH_U)
	var basis := Basis(Vector3.UP, t.yaw_at(s))
	var pit := t.pit_side
	var frame := Transform3D(basis, t.point_at(s))
	var inner: float = leg_offsets[0]
	var outer: float = leg_offsets[1]
	var legs := MeshUtil.begin()
	for x in [inner, outer]:
		_plate(legs, frame, [Vector2(x - 0.16, -1.0), Vector2(x + 0.16, -1.0), Vector2(x + 0.16, 6.2), Vector2(x - 0.16, 6.2)], 0.0)
	_plate(legs, frame, [Vector2(minf(inner, outer), 5.85), Vector2(maxf(inner, outer), 5.85), Vector2(maxf(inner, outer), 6.2), Vector2(minf(inner, outer), 6.2)], 0.0)
	_mesh(legs, glow(Color(0.16, 0.17, 0.2)), 700.0)
	var centre := pit * (t.half_width + 1.0)
	var rim := MeshUtil.begin()
	_plate(rim, frame, [Vector2(centre - 4.1, 6.2), Vector2(centre + 4.1, 6.2), Vector2(centre + 4.1, 8.4), Vector2(centre - 4.1, 8.4)], 0.05)
	_mesh(rim, glow(Color(1.0, 0.68, 0.0), 1.3), 700.0)
	var face := MeshUtil.begin()
	_plate(face, frame, [Vector2(centre - 3.92, 6.36), Vector2(centre + 3.92, 6.36), Vector2(centre + 3.92, 8.24), Vector2(centre - 3.92, 8.24)], 0.1)
	_mesh(face, glow(Color(0.02, 0.07, 0.18)), 700.0)
	_label("PIT ENTRY", frame * Vector3(centre, 7.3, 0.16), basis, 1.15, Color(1.5, 1.5, 1.55), 700.0)
	# Three small chevrons under the beam, chasing towards the pit mouth.
	_arrow_materials.clear()
	for k in 3:
		var material := glow(Color(1.0, 0.7, 0.05), 1.6)
		_arrow_materials.append(material)
		var tip := centre + pit * (-1.0 + k * 1.0)
		var tail := tip - pit * 0.45
		var thick := pit * 0.3
		var y := 5.45
		var st := MeshUtil.begin()
		_plate(st, frame, [Vector2(tail, y + 0.35), Vector2(tail + thick, y + 0.35), Vector2(tip + thick * 0.5, y), Vector2(tip - thick * 0.5, y)], 0.12)
		_plate(st, frame, [Vector2(tip - thick * 0.5, y), Vector2(tip + thick * 0.5, y), Vector2(tail + thick, y - 0.35), Vector2(tail, y - 0.35)], 0.12)
		_mesh(st, material, 500.0)
