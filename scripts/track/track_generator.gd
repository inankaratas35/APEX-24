class_name TrackGenerator
extends Node3D
## Path3D spline -> sampled centreline, banked road, kerbs, runoff, barriers, grid,
## checkpoints, DRS zones, racing line and speed profile.  Gameplay code queries the
## sampled data, so the same class works headless (build(..., false)).

const STEP := 3.0
const KERB := 1.2
const CHECKPOINTS := 16
const HASH_CELL := 24.0
# Pit road, in metres of arc from its entry (u) and of offset beyond the road edge.
const PIT_BEFORE_LINE := 220.0   # longest run-up to the line, less when the last corner is near
const PIT_LENGTH := 360.0
const PIT_TAPER := 80.0          # the mouth, where it splits off; the barrier starts here
const PIT_EXIT_TAPER := 50.0
const PIT_LIMIT := 165.0         # the speed limit line
const PIT_GAP := 3.0             # grass between the road and the pit road
const PIT_WALL_OFFSET := 1.5     # the barrier stands in the grass
const PIT_DRIVE_OFFSET := 5.2
const PIT_BOX_OFFSET := 8.6
const PIT_OUTER_OFFSET := 11.4
const PIT_FIRST_BOX := 185.0
const PIT_BOX_SPACING := 10.0
const PIT_SPEED := 22.2          # 80 km/h
const PIT_MOUTH_BEND := 0.0012   # 1/m the road may bend away from the pit side at the mouth
const MEDIUM := 1
const SHARP := 2

var data: Dictionary = {}
var path: Path3D
var count := 0
var length := 0.0
var step := STEP
var half_width := 7.0
var pos := PackedVector3Array()
var tangent := PackedVector3Array()
var right := PackedVector3Array()
var bank := PackedFloat32Array()
var curvature := PackedFloat32Array()   # signed, positive = left turn
var wall_left := PackedFloat32Array()
var wall_right := PackedFloat32Array()
var line := PackedFloat32Array()        # racing line lateral offset, positive = right
var line_speed := PackedFloat32Array()
var drs_zones: Array = []               # [start_s, end_s]
var tunnel_range: Array = []
## Set before build() to light the circuit for a night session.
var floodlit := false
var bounds := AABB()
var start_lamps: Array[StandardMaterial3D] = []
var pit_side := -1.0             # -1 left of the racing direction, +1 right
var pit_start := 0.0             # arc length where the entry begins
var pit_box_materials: Array[StandardMaterial3D] = []
## Every turn worth warning about, in lap order: start_s, apex_s, end_s, dir (+1 right,
## -1 left), angle (rad), speed (m/s at the apex), level (MEDIUM or SHARP), heavy (hard braking).
var corners: Array[Dictionary] = []
var _hash: Dictionary = {}

func build(track_index: int, visuals: bool = true) -> void:
	data = TracksData.get_track(track_index)
	half_width = float(data["width"]) * 0.5
	_sample_spline()
	_compute_frames()
	_build_hash()
	_compute_walls()
	_compute_racing_line()
	compute_speed_profile(1.0)
	_find_corners()
	_build_pit_geometry()
	_find_drs_zones()
	if data.has("tunnel"):
		tunnel_range = [float(data["tunnel"][0]) * length, float(data["tunnel"][1]) * length]
	if visuals:
		var road := RoadBuilder.new()
		add_child(road)
		road.build(self)
		var scenery := SceneryBuilder.new()
		add_child(scenery)
		scenery.build(self)
		var signs := SignBuilder.new()
		add_child(signs)
		signs.build(self)

func _sample_spline() -> void:
	var points: Array = data["points"]
	var n := points.size()
	var curve := Curve3D.new()
	curve.bake_interval = 1.0
	for i in n + 1:
		var p: Vector3 = points[i % n]
		var prev: Vector3 = points[(i - 1 + n) % n]
		var next: Vector3 = points[(i + 1) % n]
		var dir := (next - prev).normalized()
		curve.add_point(p, -dir * p.distance_to(prev) / 3.0, dir * p.distance_to(next) / 3.0)
	path = Path3D.new()
	path.curve = curve
	add_child(path)
	length = curve.get_baked_length()
	count = int(length / STEP)
	step = length / count
	pos.resize(count)
	for i in count:
		pos[i] = curve.sample_baked(i * step, true)
	bounds = AABB(pos[0], Vector3.ZERO)
	for p in pos:
		bounds = bounds.expand(p)

func _compute_frames() -> void:
	tangent.resize(count)
	right.resize(count)
	bank.resize(count)
	curvature.resize(count)
	for i in count:
		tangent[i] = (pos[(i + 1) % count] - pos[(i - 1 + count) % count]).normalized()
		right[i] = tangent[i].cross(Vector3.UP).normalized()
	var raw := PackedFloat32Array()
	raw.resize(count)
	for i in count:
		var a := tangent[(i - 1 + count) % count]
		var b := tangent[(i + 1) % count]
		raw[i] = Vector2(a.x, -a.z).angle_to(Vector2(b.x, -b.z)) / (2.0 * step)
	for i in count:
		var sum := 0.0
		for k in range(-4, 5):
			sum += raw[(i + k + count) % count]
		curvature[i] = sum / 9.0
		bank[i] = atan(float(data["bank"]) * clampf(curvature[i] * 70.0, -1.0, 1.0))

func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / HASH_CELL), floori(p.z / HASH_CELL))

func _build_hash() -> void:
	_hash.clear()
	for i in count:
		var c := _cell(pos[i])
		if not _hash.has(c):
			_hash[c] = []
		_hash[c].append(i)

## Indices of samples in the cells within `radius` of p.
func samples_near(p: Vector3, radius: float) -> Array:
	var out: Array = []
	var c := _cell(p)
	var r := ceili(radius / HASH_CELL)
	for x in range(c.x - r, c.x + r + 1):
		for z in range(c.y - r, c.y + r + 1):
			var key := Vector2i(x, z)
			if _hash.has(key):
				out.append_array(_hash[key])
	return out

func arc_distance(i: int, j: int) -> float:
	var d := absi(i - j)
	return mini(d, count - d) * step

## Distance from p to the nearest centreline sample (XZ), INF if beyond radius.
func clearance(p: Vector3, radius: float) -> float:
	var best := INF
	for i in samples_near(p, radius):
		best = minf(best, Vector2(p.x - pos[i].x, p.z - pos[i].z).length())
	return best

func _runoff_width() -> float:
	return 2.0 if data["biome"] == "coast" or data["biome"] == "city" else 9.0

func _compute_walls() -> void:
	wall_left.resize(count)
	wall_right.resize(count)
	var run := _runoff_width()
	for i in count:
		for side in [-1.0, 1.0]:
			var w: float = half_width + run
			# Inside of a tight corner: never let the offset fold past the turn centre.
			var k := curvature[i]
			if k * side < 0.0 and absf(k) > 0.001:
				w = minf(w, maxf(half_width + 0.9, 0.85 / absf(k)))
			# Never let a wall reach into another part of the lap.
			while w > half_width + 0.9:
				var probe: Vector3 = pos[i] + right[i] * side * w
				var blocked := false
				for j in samples_near(probe, half_width + 2.0):
					if arc_distance(i, j) > 70.0 and absf(pos[j].y - pos[i].y) < 5.0 \
							and Vector2(probe.x - pos[j].x, probe.z - pos[j].z).length() < half_width + 1.0:
						blocked = true
						break
				if not blocked:
					break
				w -= 0.8
			if side < 0.0:
				wall_left[i] = w
			else:
				wall_right[i] = w

func _compute_racing_line() -> void:
	line.resize(count)
	line.fill(0.0)
	var limit := half_width - 1.5
	var span := 5
	for it in 160:
		for i in count:
			var a := (i - span + count) % count
			var b := (i + span) % count
			var mid := (pos[a] + right[a] * line[a] + pos[b] + right[b] * line[b]) * 0.5
			var target := (mid - pos[i]).dot(right[i])
			line[i] = clampf(lerpf(line[i], target, 0.7), -limit, limit)
		if it == 100:
			span = 2

## Maximum speed at every sample given a grip factor (1 dry, about 0.7 wet).
func compute_speed_profile(grip: float) -> void:
	line_speed.resize(count)
	var pts := PackedVector3Array()
	pts.resize(count)
	for i in count:
		pts[i] = pos[i] + right[i] * line[i]
	for i in count:
		var a := pts[(i - 4 + count) % count]
		var b := pts[i]
		var c := pts[(i + 4) % count]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var bc := Vector2(c.x - b.x, c.z - b.z)
		var k := absf(ab.angle_to(bc)) / maxf((ab.length() + bc.length()) * 0.5, 0.1)
		var mu := 1.55 * grip
		var denom := k - mu * 0.0022
		line_speed[i] = 98.0 if denom <= 0.0001 else minf(98.0, sqrt(mu * 9.8 / denom))
	var decel := 24.0 * grip
	for lap in 2:
		for n in count:
			var i := count - 1 - n
			var next := line_speed[(i + 1) % count]
			line_speed[i] = minf(line_speed[i], sqrt(next * next + 2.0 * decel * step))

func _find_corners() -> void:
	corners.clear()
	# Start on a straight so no corner is cut in two by the lap wrapping.
	var origin := 0
	for i in count:
		if absf(curvature[i]) < 0.002:
			origin = i
			break
	var runs: Array = []          # [first, last, sign] in samples counted from origin
	var first := -1
	var turning := 0.0
	for n in count + 1:
		var k := curvature[(origin + n) % count] if n < count else 0.0
		var side := signf(k) if absf(k) > 1.0 / 170.0 else 0.0
		if first >= 0 and side != turning:
			if not runs.is_empty() and runs[-1][2] == turning and (first - int(runs[-1][1])) * step < 15.0:
				runs[-1][1] = n - 1
			else:
				runs.append([first, n - 1, turning])
			first = -1
		if first < 0 and side != 0.0:
			first = n
			turning = side
	for run in runs:
		var angle := 0.0
		var apex: int = run[0]
		for n in range(run[0], int(run[1]) + 1):
			var i: int = (origin + n) % count
			angle += absf(curvature[i]) * step
			if line_speed[i] < line_speed[(origin + apex) % count]:
				apex = n
		if angle < 0.35:
			continue
		var speed := line_speed[(origin + apex) % count]
		# Sharp: a right-angle or hairpin, or anything that needs walking pace.
		var level := SHARP if speed < 21.0 or (angle > 1.45 and speed < 45.0) else (MEDIUM if speed < 74.0 else 0)
		if level == 0:
			continue
		# Walk back up the braking curve to the speed carried into it.
		var back: int = (origin + int(run[0])) % count
		var entry := line_speed[back]
		for n in int(320.0 / step):
			var earlier := (back - n - 1 + count) % count
			if line_speed[earlier] < entry - 0.01:
				break
			entry = line_speed[earlier]
		corners.append({"start_s": ((origin + int(run[0])) % count) * step, "apex_s": ((origin + apex) % count) * step,
			"end_s": ((origin + int(run[1])) % count) * step, "dir": -int(run[2]), "angle": angle, "speed": speed,
			"level": level, "heavy": entry - speed > 22.0})

## The next warned-about corner within `reach` metres of `s`, or the one being entered.
## Returns {} or the corner with "distance" (0 once turning).
func next_corner(s: float, reach: float) -> Dictionary:
	var best := {}
	var nearest := reach
	for corner in corners:
		var turning_for := fposmod(s - float(corner["start_s"]), length)
		if turning_for <= fposmod(float(corner["apex_s"]) - float(corner["start_s"]), length):
			var inside: Dictionary = corner.duplicate()
			inside["distance"] = 0.0
			return inside
		var ahead := fposmod(float(corner["start_s"]) - s, length)
		if ahead <= nearest:
			nearest = ahead
			best = corner.duplicate()
			best["distance"] = ahead
	return best

func _find_drs_zones() -> void:
	drs_zones.clear()
	var runs: Array = []
	var start := -1
	for i in count + 1:
		var straight := i < count and absf(curvature[i]) < 0.0025
		if straight and start < 0:
			start = i
		elif not straight and start >= 0:
			if (i - start) * step > 110.0:
				runs.append([start * step + 25.0, i * step - 10.0])
			start = -1
	runs.sort_custom(func(a: Array, b: Array) -> bool: return a[1] - a[0] > b[1] - b[0])
	drs_zones = runs.slice(0, 3)

func in_drs_zone(s: float) -> bool:
	for z in drs_zones:
		if s >= z[0] and s <= z[1]:
			return true
	return false

func in_tunnel(s: float) -> bool:
	return tunnel_range.size() == 2 and s >= tunnel_range[0] and s <= tunnel_range[1]

func index_at(s: float) -> int:
	return int(fposmod(s, length) / step) % count

## Index of the nearest sample, searching around `hint` (global search when hint < 0).
func nearest_index(p: Vector3, hint: int) -> int:
	var best := 0
	var best_d := INF
	if hint < 0:
		for i in count:
			var d := p.distance_squared_to(pos[i])
			if d < best_d:
				best_d = d
				best = i
		return best
	for k in range(-8, 9):
		var i := (hint + k + count) % count
		var d := p.distance_squared_to(pos[i])
		if d < best_d:
			best_d = d
			best = i
	return best

func lateral(p: Vector3, i: int) -> float:
	return (p - pos[i]).dot(right[i])

func progress_of(p: Vector3, i: int) -> float:
	return fposmod(i * step + (p - pos[i]).dot(tangent[i]), length)

## Analytic downward ray: surface height under p, using the frame of sample i.
func surface_height(p: Vector3, i: int) -> float:
	var rel := p - pos[i]
	var along := rel.dot(tangent[i])
	var across := clampf(rel.dot(right[i]), -half_width - 2.0, half_width + 2.0)
	return pos[i].y + along * tangent[i].y + across * tan(bank[i])

## The pit road leaves on the inside of the last corner, because cars run wide the other
## way, and starts only once that corner is over.
func _build_pit_geometry() -> void:
	var last: Dictionary = {}
	for corner in corners:
		if last.is_empty() or float(corner["end_s"]) > float(last["end_s"]):
			last = corner
	var latest := PIT_BEFORE_LINE
	var inside := 1.0
	if not last.is_empty():
		inside = float(last["dir"])
		latest = clampf(length - float(last["end_s"]) - 40.0, 40.0, PIT_BEFORE_LINE)
	pit_start = fposmod(length - latest, length)
	pit_side = inside if _pit_blocked(inside) <= _pit_blocked(-inside) else -inside
	# The mouth must not sit where the road bends away from the pit side: a car would run
	# wide straight into it.  As early as possible, otherwise wherever it bends least.
	var best := latest
	var least := INF
	var before := latest
	# Negative: the mouth opens past the start line.
	while before >= -60.0:
		var bend := _outward_bend(length - before)
		if bend < least - 0.0001:
			least = bend
			best = before
		if bend < PIT_MOUTH_BEND:
			break
		before -= 6.0
	pit_start = fposmod(length - best, length)
	var walls := wall_left if pit_side < 0.0 else wall_right
	var u := -30.0
	while u <= PIT_LENGTH:
		var i := index_at(pit_start + u)
		var full := half_width + PIT_OUTER_OFFSET
		if u < 0.0:
			walls[i] = maxf(walls[i], lerpf(walls[i], full, smoothstep(-30.0, 0.0, u)))
		elif u < PIT_LENGTH - PIT_EXIT_TAPER:
			walls[i] = full
		else:
			walls[i] = maxf(walls[i], half_width + pit_outer(u))
		u += step * 0.5
	if pit_side < 0.0:
		wall_left = walls
	else:
		wall_right = walls

## Offset of the pit road's near edge beyond the road edge: it peels off and comes back.
func pit_inner(u: float) -> float:
	return PIT_GAP * minf(smoothstep(0.0, PIT_TAPER, u), smoothstep(0.0, PIT_EXIT_TAPER, PIT_LENGTH - u))

## Offset of the pit road's far edge.
func pit_outer(u: float) -> float:
	var closing := smoothstep(0.0, PIT_EXIT_TAPER, PIT_LENGTH - u)
	return lerpf(2.0, PIT_OUTER_OFFSET - PIT_GAP + pit_inner(u), closing)

## Sharpest bend that would carry a car towards the pit side around an entry at arc `s`.
func _outward_bend(s: float) -> float:
	var worst := 0.0
	var u := -20.0
	while u <= PIT_TAPER + 20.0:
		worst = maxf(worst, curvature[index_at(s + u)] * pit_side)
		u += step
	return worst

## Number of places where the lane would run into another part of the circuit.
func _pit_blocked(side: float) -> int:
	var blocked := 0
	var u := 0.0
	while u <= PIT_LENGTH:
		var i := index_at(pit_start + u)
		var probe := pos[i] + right[i] * side * (half_width + PIT_OUTER_OFFSET + 1.0)
		for j in samples_near(probe, half_width + 4.0):
			if arc_distance(i, j) > 90.0 and absf(pos[j].y - pos[i].y) < 5.0 \
					and Vector2(probe.x - pos[j].x, probe.z - pos[j].z).length() < half_width + 2.0:
				blocked += 1
				break
		if curvature[i] * side < 0.0 and absf(curvature[i]) > 1.0 / (half_width + PIT_OUTER_OFFSET + 8.0):
			blocked += 1
		u += 6.0
	return blocked

## Metres past the pit entry, 0..length.
func pit_u(s: float) -> float:
	return fposmod(s - pit_start, length)

func pit_s(u: float) -> float:
	return fposmod(pit_start + u, length)

## Lateral offset of a point `offset` metres beyond the road edge on the pit side.
func pit_lateral(offset: float) -> float:
	return pit_side * (half_width + offset)

func pit_box_u(team_index: int) -> float:
	return PIT_FIRST_BOX + team_index * PIT_BOX_SPACING

func pit_wall_range(u: float) -> bool:
	return u > PIT_TAPER and u < PIT_LENGTH - PIT_EXIT_TAPER

## True on the pit road itself: beyond the barrier, or past the near edge at either end.
func in_pit_lane(s: float, lat: float) -> bool:
	var u := pit_u(s)
	if u > PIT_LENGTH:
		return false
	var edge := PIT_WALL_OFFSET if pit_wall_range(u) else maxf(pit_inner(u) - 0.3, 0.6)
	return lat * pit_side > half_width + edge

## True close enough to the lane that scenery and posts must stay away.
func near_pit(p: Vector3, margin: float) -> bool:
	for i in samples_near(p, half_width + PIT_OUTER_OFFSET + margin):
		if pit_u(i * step) > PIT_LENGTH:
			continue
		var rel := p - pos[i]
		var across := rel.dot(right[i]) * pit_side
		if absf(rel.dot(tangent[i])) < step + margin and across > half_width and across < half_width + PIT_OUTER_OFFSET + margin:
			return true
	return false

## x = left-most and y = right-most lateral offset a car centre may reach at sample i.
## `current` is where the car was, which decides the side of the pit wall it is on.
func lateral_limits(i: int, current: float) -> Vector2:
	var limits := Vector2(-(wall_left[i] - 0.95), wall_right[i] - 0.95)
	if pit_wall_range(pit_u(i * step)):
		var wall := half_width + PIT_WALL_OFFSET
		# At the barrier's nose only a car already on the pit road goes inside: one that
		# has run wide on to the grass is turned back to the track.
		var nose := pit_u(i * step) < PIT_TAPER + 4.0
		var in_lane := current * pit_side > half_width + (PIT_GAP if nose else PIT_WALL_OFFSET)
		var edge := wall + 0.95 if in_lane else wall - 0.95
		# The wall replaces the near limit (lane side) or the far limit (track side).
		if in_lane == (pit_side < 0.0):
			limits.y = edge * pit_side
		else:
			limits.x = edge * pit_side
	return limits

## Point on the road at arc length s with lateral offset d.
func point_at(s: float, d: float = 0.0) -> Vector3:
	var f := fposmod(s, length) / step
	var i := int(f) % count
	var p := pos[i].lerp(pos[(i + 1) % count], f - floorf(f))
	return p + right[i] * d + Vector3.UP * (clampf(d, -half_width - 2.0, half_width + 2.0) * tan(bank[i]))

func yaw_at(s: float) -> float:
	var t := tangent[index_at(s)]
	return atan2(-t.x, -t.z)

## Grid slot 0 is pole position.  Returns {pos, yaw, s}.
func grid_slot(slot: int) -> Dictionary:
	var s := length - 9.0 - slot * 5.6
	var d := -half_width * 0.45 if slot % 2 == 0 else half_width * 0.45
	return {"pos": point_at(s, d), "yaw": yaw_at(s), "s": s}
