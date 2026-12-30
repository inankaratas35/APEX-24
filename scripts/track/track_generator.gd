class_name TrackGenerator
extends Node3D
## Path3D spline -> sampled centreline, banked road, kerbs, runoff, barriers, grid,
## checkpoints, DRS zones, racing line and speed profile.  Gameplay code queries the
## sampled data, so the same class works headless (build(..., false)).

const STEP := 3.0
const TOP_SPEED := 105.0        # m/s
const LINE_INSET := 1.2          # the racing line's distance from the road edge
const STREET_INSET := 1.7        # more between walls
const KERB := 1.2
const WALL_MIN := KERB + 0.15   # the barrier never stands on a kerb
const WALL_SLOPE := 0.2         # metres in or out per metre of road: no sudden jogs
const NARROW_EASE := 110.0      # metres over which the road narrows and widens again
const NARROWEST := 10.0         # still two cars abreast with room to race
const PIT_WALL_HALF := 0.16     # half the pit wall's thickness
const GRAVEL_FROM := 4.5       # metres of tarmac between the road and a gravel trap
const CHECKPOINT_SPACING := 150.0
const HASH_CELL := 24.0
# Pit road, in metres of arc from its entry (u) and of offset beyond the road edge.
const PIT_BEFORE_LINE := 220.0   # longest run-up to the line, less when the last corner is near
const PIT_LENGTH := 360.0
const PIT_TAPER := 80.0          # the mouth, where it splits off; the barrier starts here
const PIT_EXIT_TAPER := 50.0
const PIT_LIMIT := 165.0         # the speed limit line
const PIT_GAP := 3.0             # grass between the road and the pit road
# Past this offset at the mouth a car is on the pit road, not merely running wide: one
# that is really in the lane has its centre a metre or more beyond the lane's near edge.
const PIT_COMMIT := PIT_GAP + 0.6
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
enum Runoff { GRASS, TARMAC, GRAVEL }

var data: Dictionary = {}
var path: Path3D
var count := 0
var length := 0.0
var step := STEP
var half_width := 7.0          # the road's widest half; see half() where it narrows
var checkpoints := 18
var width_half := PackedFloat32Array()   # half the road width at each sample
var runoff_left := PackedByteArray()     # Runoff beyond the kerb
var runoff_right := PackedByteArray()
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
	_compute_widths()
	_compute_frames()
	_build_hash()
	_compute_racing_line()
	compute_speed_profile(1.0)
	_find_corners()
	_compute_walls()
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

## Control points of the centreline, from the circuit data.
func _control_points() -> Array:
	var raw: Array = Circuits.DATA[data["id"]][1]
	var out: Array = []
	for i in range(0, raw.size(), 3):
		out.append(Vector3(raw[i], raw[i + 1], raw[i + 2]))
	return out

## Official lap length in metres.
func official_length() -> float:
	return float(Circuits.DATA[data["id"]][0])

func _compute_widths() -> void:
	width_half.resize(count)
	width_half.fill(half_width)
	for zone: Array in data.get("narrow", []):
		for i in count:
			var at := i * step
			# Eased in and out far enough that the walls never seem to step into the road.
			var inside := minf(smoothstep(float(zone[0]) - NARROW_EASE, zone[0], at), 1.0 - smoothstep(zone[1], float(zone[1]) + NARROW_EASE, at))
			width_half[i] = minf(width_half[i], lerpf(half_width, maxf(float(zone[2]), NARROWEST) * 0.5, inside))

## Half the road width at sample i.
func half(i: int) -> float:
	return width_half[i]

func half_at(s: float) -> float:
	return width_half[index_at(s)]

func _sample_spline() -> void:
	var points := _control_points()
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
	checkpoints = clampi(roundi(length / CHECKPOINT_SPACING / 3.0), 6, 16) * 3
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

## Widest the run-off gets, for keeping scenery clear.
func _runoff_width() -> float:
	return 2.0 if data["runoff"] == "street" else 22.0

## What is underfoot beyond the kerb at sample i and lateral offset `lat`.  Gravel traps
## begin a car's width or two out; before them lies tarmac.
func runoff_at(i: int, lat: float) -> int:
	var kind: int = (runoff_left if lat < 0.0 else runoff_right)[i]
	if kind == Runoff.GRAVEL and absf(lat) < width_half[i] + GRAVEL_FROM:
		return Runoff.TARMAC
	return kind

## Barrier distance from the centreline and what lies beyond the kerb.  Street circuits have
## the walls at the roadside; the others widen on the outside of each corner, where gravel or
## tarmac catches whoever runs out of road.
func _compute_walls() -> void:
	wall_left.resize(count)
	wall_right.resize(count)
	runoff_left.resize(count)
	runoff_right.resize(count)
	var street: bool = data["runoff"] == "street"
	var trap: int = Runoff.TARMAC if data["runoff"] == "tarmac" or street else Runoff.GRAVEL
	for side in [-1.0, 1.0]:
		var run := PackedFloat32Array()
		run.resize(count)
		run.fill(2.0 if street else 9.0)
		var kind := PackedByteArray()
		kind.resize(count)
		kind.fill(Runoff.TARMAC if street else Runoff.GRASS)
		if not street:
			for corner in corners:
				# corner["dir"] is +1 for a right turn: the outside is then on the left.
				if float(corner["dir"]) * side > 0.0:
					continue
				var room := 22.0 if float(corner["speed"]) < 62.0 else 16.0
				var from := int((float(corner["start_s"]) - 40.0) / step)
				var span := int((fposmod(float(corner["end_s"]) - float(corner["start_s"]), length) + 100.0) / step)
				for n in span:
					var i := posmod(from + n, count)
					run[i] = maxf(run[i], room)
					kind[i] = trap
		var walls := PackedFloat32Array()
		walls.resize(count)
		for i in count:
			# No sudden steps in the barrier: it widens and narrows over some 80 m.
			var sum := 0.0
			for n in range(-13, 14):
				sum += run[posmod(i + n, count)]
			walls[i] = minf(_wall_at(i, side, width_half[i] + sum / 27.0), _deck_limit(i))
		walls = _ease_walls(walls, WALL_SLOPE)
		if side < 0.0:
			wall_left = walls
			runoff_left = kind
		else:
			wall_right = walls
			runoff_right = kind

## A bridge is only as wide as its deck: no run-off where the lap passes underneath.
func _deck_limit(i: int) -> float:
	var limit := INF
	for j in samples_near(pos[i], 45.0):
		if pos[i].y - pos[j].y < 4.5 or arc_distance(i, j) <= 70.0:
			continue
		var away := Vector2(pos[i].x - pos[j].x, pos[i].z - pos[j].z).length()
		limit = minf(limit, width_half[i] + WALL_MIN + maxf(away - width_half[j] - 14.0, 0.0))
	return limit

## Pulls the barrier in ahead of and behind every tight spot, so that it closes on the road
## gradually.  It only ever moves towards the road, so nothing it was clear of is crossed.
func _ease_walls(walls: PackedFloat32Array, slope: float) -> PackedFloat32Array:
	var most := slope * step
	for lap in 2:
		for i in count:
			walls[i] = minf(walls[i], walls[(i - 1 + count) % count] + most)
		for n in count:
			var i := count - 1 - n
			walls[i] = minf(walls[i], walls[(i + 1) % count] + most)
	return walls

## Barrier distance from the centreline at any arc length, between the samples too.
func wall_at(s: float, side: float) -> float:
	var walls := wall_left if side < 0.0 else wall_right
	var f := fposmod(s, length) / step
	var i := int(f) % count
	return lerpf(walls[i], walls[(i + 1) % count], f - floorf(f))

## The racing line's offset anywhere along the lap, between the samples either side.
func line_at(s: float) -> float:
	var f := fposmod(s, length) / step
	var i := int(f) % count
	return lerpf(line[i], line[(i + 1) % count], f - floorf(f))

## True where this stretch is carried over another part of the lap.
func over_the_road(i: int) -> bool:
	for j in samples_near(pos[i], half_width + 4.0):
		if pos[i].y - pos[j].y >= 4.5 and arc_distance(i, j) > 70.0 \
				and Vector2(pos[i].x - pos[j].x, pos[i].z - pos[j].z).length() < half_width * 2.0 + 1.0:
			return true
	return false

## True when something at p, built beside sample `own`, hangs over the road or kerb of some
## other stretch of the lap.  `tall` is how high above p it reaches, `margin` its own size.
func over_another_stretch(p: Vector3, own: int, margin: float, tall: float) -> bool:
	for j in samples_near(p, half_width + KERB + margin + step):
		var road := pos[j].y
		if arc_distance(own, j) > 40.0 and road > p.y - 4.0 and road < p.y + tall + 1.0 \
				and Vector2(p.x - pos[j].x, p.z - pos[j].z).length() < half(j) + KERB + margin:
			return true
	return false

## `w` pulled in where the barrier would fold past a corner's centre or cross the half-way
## line to another part of the lap.
func _wall_at(i: int, side: float, w: float) -> float:
	var near := width_half[i] + WALL_MIN
	# Inside of a tight corner: never let the offset fold past the turn centre.
	var k := curvature[i]
	if k * side < 0.0 and absf(k) > 0.001:
		w = minf(w, maxf(near, 0.85 / absf(k)))
	while w > near:
		var probe: Vector3 = pos[i] + right[i] * side * w
		var blocked := false
		for j in samples_near(probe, w + 2.0):
			if arc_distance(i, j) > 70.0 and absf(pos[j].y - pos[i].y) < 5.0 \
					and Vector2(probe.x - pos[j].x, probe.z - pos[j].z).length() < maxf(width_half[j] + 1.0, w - 0.8):
				blocked = true
				break
		if not blocked:
			break
		w -= 0.8
	return maxf(w, near)

## The line of least bending that stays on the road: wide in, clip the apex, wide out.  Each
## sample moves towards where a smooth curve through its neighbours would put it, first over
## long spans and then short ones.
func _compute_racing_line() -> void:
	line.resize(count)
	line.fill(0.0)
	var at := PackedVector3Array()
	at.resize(count)
	for i in count:
		at[i] = pos[i]
	for span: int in [24, 16, 10, 6, 3]:
		for it in 120:
			for i in count:
				var p := (4.0 * (at[(i - span + count) % count] + at[(i + span) % count]) \
						- at[(i - 2 * span + 2 * count) % count] - at[(i + 2 * span) % count]) / 6.0
				var limit := width_half[i] - (STREET_INSET if data["runoff"] == "street" else LINE_INSET)
				line[i] = clampf(lerpf(line[i], (p - pos[i]).dot(right[i]), 0.5), -limit, limit)
				at[i] = pos[i] + right[i] * line[i]

## Share of the car's cornering and braking a computer driver plans on.
static var plan_corner := 0.94
static var plan_brake := 0.88

## Maximum speed at every sample given a grip factor (1 dry, about 0.7 wet), from what the
## car itself can do: the corner under each sample, then braking back from it.
func compute_speed_profile(grip: float) -> void:
	line_speed.resize(count)
	var pts := PackedVector3Array()
	pts.resize(count)
	for i in count:
		pts[i] = pos[i] + right[i] * line[i]
	var bend := PackedFloat32Array()
	bend.resize(count)
	var mu := FormulaCarController.MU * grip * plan_corner * track_grip()
	var wing := 0.6 * FormulaCarController.CLA * wing_level() / FormulaCarController.MASS
	for i in count:
		var a := pts[(i - 4 + count) % count]
		var b := pts[i]
		var c := pts[(i + 4) % count]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var bc := Vector2(c.x - b.x, c.z - b.z)
		bend[i] = absf(ab.angle_to(bc)) / maxf((ab.length() + bc.length()) * 0.5, 0.1)
		var denom := bend[i] - mu * wing
		line_speed[i] = TOP_SPEED if denom <= 0.0001 else minf(TOP_SPEED, sqrt(mu * FormulaCarController.G / denom))
	var drag := 0.6 * FormulaCarController.CDA / FormulaCarController.MASS
	var share := grip * track_grip()
	for lap in 2:
		for n in count:
			var i := count - 1 - n
			var next := line_speed[(i + 1) % count]
			var held := FormulaCarController.corner_grip(next) * share
			# What the corner itself is using is not there for the brakes.
			var used := clampf(next * next * bend[i] / held, 0.0, 0.97)
			var decel := plan_brake * minf(held, FormulaCarController.MAX_BRAKE / FormulaCarController.MASS) * sqrt(1.0 - used * used) \
					+ drag * next * next
			line_speed[i] = minf(line_speed[i], sqrt(next * next + 2.0 * decel * step))

## The surface's own grip, and the downforce the circuit is run with.
func track_grip() -> float:
	return float(data.get("grip", 1.0))

func wing_level() -> float:
	return float(data.get("wing", 1.0))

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
	drs_zones = runs.slice(0, int(data["drs"]))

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
	# The run-off closes on the pit road's own width over a distance, not at its mouth.
	walls = _ease_walls(walls, 0.35)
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
func lateral_limits(i: int, current: float, s: float = -1.0) -> Vector2:
	# Read between the samples when the arc length is known: that is where the wall is drawn.
	var left := wall_left[i] if s < 0.0 else wall_at(s, -1.0)
	var rightward := wall_right[i] if s < 0.0 else wall_at(s, 1.0)
	var limits := Vector2(-(left - 0.95), rightward - 0.95)
	if pit_wall_range(pit_u(i * step)):
		var wall := half_width + PIT_WALL_OFFSET
		# At the barrier's nose only a car already on the pit road goes inside: one that
		# has run wide on to the grass is turned back to the track.
		var nose := pit_u(i * step) < PIT_TAPER + 4.0
		var in_lane := current * pit_side > half_width + (PIT_COMMIT if nose else PIT_WALL_OFFSET)
		var edge := wall + PIT_WALL_HALF + 0.95 if in_lane else wall - PIT_WALL_HALF - 0.95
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
