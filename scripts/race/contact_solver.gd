class_name ContactSolver
extends RefCounted
## Car against car, part by part: which pieces touch, where, and how fast.  An impulse at
## that point moves and turns both cars (equal and opposite, so momentum is kept and energy
## is only ever lost), and what was hit decides the rest: a tyre climbing a tyre lifts the
## car, a shove on a rear wheel breaks the tail loose, a wing tip cuts rubber.  Nothing
## here is random: the same accident gives the same result.

enum Kind { FRONT_WHEEL, REAR_WHEEL, FRONT_WING, WING_TIP, NOSE, FLANK, BODY, REAR_WING }

const Z := DamageModel.Zone
const MASS := FormulaCarController.MASS
const INERTIA := FormulaCarController.INERTIA
## Car space: x right, y forward, from the centre of mass.  A soft part damages and is
## damaged but never blocks: the thin outer end of the front wing.
const PARTS := [
	{"at": Vector2(-0.82, 1.80), "half": Vector2(0.18, 0.34), "zone": Z.WHEEL_FL, "kind": Kind.FRONT_WHEEL},
	{"at": Vector2(0.82, 1.80), "half": Vector2(0.18, 0.34), "zone": Z.WHEEL_FR, "kind": Kind.FRONT_WHEEL},
	{"at": Vector2(-0.82, -1.66), "half": Vector2(0.22, 0.34), "zone": Z.WHEEL_RL, "kind": Kind.REAR_WHEEL},
	{"at": Vector2(0.82, -1.66), "half": Vector2(0.22, 0.34), "zone": Z.WHEEL_RR, "kind": Kind.REAR_WHEEL},
	{"at": Vector2(-0.28, 2.55), "half": Vector2(0.28, 0.22), "zone": Z.FRONT_WING_L, "kind": Kind.FRONT_WING},
	{"at": Vector2(0.28, 2.55), "half": Vector2(0.28, 0.22), "zone": Z.FRONT_WING_R, "kind": Kind.FRONT_WING},
	{"at": Vector2(0.0, 1.95), "half": Vector2(0.22, 0.50), "zone": Z.NOSE, "kind": Kind.NOSE},
	{"at": Vector2(-0.50, -0.10), "half": Vector2(0.28, 0.85), "zone": Z.SIDEPOD_L, "kind": Kind.FLANK},
	{"at": Vector2(0.50, -0.10), "half": Vector2(0.28, 0.85), "zone": Z.SIDEPOD_R, "kind": Kind.FLANK},
	{"at": Vector2(0.0, -0.35), "half": Vector2(0.30, 1.30), "zone": Z.FLOOR, "kind": Kind.BODY},
	{"at": Vector2(0.0, -2.35), "half": Vector2(0.55, 0.22), "zone": Z.REAR_WING, "kind": Kind.REAR_WING},
]
const TIPS := [
	{"at": Vector2(-0.90, 2.55), "half": Vector2(0.14, 0.22), "zone": Z.FRONT_WING_L, "kind": Kind.WING_TIP},
	{"at": Vector2(0.90, 2.55), "half": Vector2(0.14, 0.22), "zone": Z.FRONT_WING_R, "kind": Kind.WING_TIP},
]
const REACH := 6.0              # centres further apart than this cannot touch
const STACKED := 0.9            # metres of height difference that clears the other car
const REWIND := 0.05            # seconds searched backwards for the moment of first touch
const FRESH := 15               # steps without contact before the next one counts as new
const PASS_OVER := 30           # steps two cars ignore each other while one flies over
## A tyre climbing another: closing speed it takes before anything lifts, and how much of
## the rest goes upwards.
const CLIMB_FREE := 3.0
const CLIMB_GAIN := 0.42
const CLIMB_AIR := 2.0          # upward speed below this only compresses the suspension
## A front wing crumples: over one contact it cannot pass on more than this, N·s, so it
## breaks instead of turning the other car round.
const WING_GIVES := 600.0
const WING_AFTER := 25.0       # and hardly anything once crushed

var _pairs: Dictionary = {}     # pair -> {seen, peak, skip}
var _step := 0

func reset() -> void:
	_pairs.clear()
	_step = 0

static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

static func _frame(car: FormulaCarController) -> Dictionary:
	return {"c": _flat(car.position), "x": _flat(car.side()), "y": _flat(car.forward())}

static func _present(car: FormulaCarController, part: Dictionary) -> bool:
	var zone: int = part["zone"]
	return zone == Z.FLOOR or zone == Z.NOSE or zone == Z.SIDEPOD_L or zone == Z.SIDEPOD_R or not car.damage.gone(zone)

static func _boxes(car: FormulaCarController, list: Array) -> Array:
	var f := _frame(car)
	var out: Array = []
	for part: Dictionary in list:
		if not _present(car, part):
			continue
		var at: Vector2 = part["at"]
		out.append({"c": f["c"] + f["x"] * at.x + f["y"] * at.y, "x": f["x"], "y": f["y"], "h": part["half"],
			"zone": part["zone"], "kind": part["kind"], "local": at})
	return out

## Overlap of two oriented boxes: the smallest push along one of their four axes that
## separates them.  `n` points from `p` to `q`; empty when they do not touch.
static func _overlap(p: Dictionary, q: Dictionary, shift: Vector2) -> Dictionary:
	var between: Vector2 = q["c"] + shift - p["c"]
	var reach: float = (p["h"] as Vector2).length() + (q["h"] as Vector2).length()
	if between.length_squared() > reach * reach:
		return {}
	var best := INF
	var normal := Vector2.ZERO
	for axis: Vector2 in [p["x"], p["y"], q["x"], q["y"]]:
		var ra: float = p["h"].x * absf(axis.dot(p["x"])) + p["h"].y * absf(axis.dot(p["y"]))
		var rb: float = q["h"].x * absf(axis.dot(q["x"])) + q["h"].y * absf(axis.dot(q["y"]))
		var along := between.dot(axis)
		var depth := ra + rb - absf(along)
		if depth <= 0.0:
			return {}
		if depth < best:
			best = depth
			normal = axis if along >= 0.0 else -axis
	return {"depth": best, "n": normal}

## The deepest touching pair of parts, with `q` moved by `shift`.
static func _deepest(a: Array, b: Array, shift: Vector2) -> Dictionary:
	var found: Dictionary = {}
	for p: Dictionary in a:
		for q: Dictionary in b:
			var hit := _overlap(p, q, shift)
			if not hit.is_empty() and (found.is_empty() or hit["depth"] > found["depth"]):
				found = hit
				found["p"] = p
				found["q"] = q
	return found

static func _corners(box: Dictionary, shift: Vector2) -> PackedVector2Array:
	var c: Vector2 = box["c"] + shift
	var x: Vector2 = box["x"] * box["h"].x
	var y: Vector2 = box["y"] * box["h"].y
	return PackedVector2Array([c - x - y, c + x - y, c + x + y, c - x + y])

## The pair that was touching first: [overlap, how far `b` was wound back].  `relative` is
## the velocity of `b` as seen from `a`.
static func _first_touch(a: Array, b: Array, relative: Vector2, now: Dictionary) -> Array:
	if not _deepest(a, b, -relative * REWIND).is_empty():
		return [now, Vector2.ZERO]
	var overlapping := 0.0
	var apart := REWIND
	var first := now
	for i in 7:
		var middle := (overlapping + apart) * 0.5
		var probe := _deepest(a, b, -relative * middle)
		if probe.is_empty():
			apart = middle
		else:
			overlapping = middle
			first = probe
	return [first, -relative * overlapping]

## Middle of the area two boxes share.
static func _meeting_point(p: Dictionary, q: Dictionary, shift: Vector2) -> Vector2:
	var shared := Geometry2D.intersect_polygons(_corners(p, Vector2.ZERO), _corners(q, shift))
	if shared.is_empty():
		return (p["c"] + q["c"] + shift) * 0.5
	var sum := Vector2.ZERO
	for point: Vector2 in shared[0]:
		sum += point
	return sum / shared[0].size()

static func _cross(r: Vector2, v: Vector2) -> float:
	return r.x * v.y - r.y * v.x

## Velocity of a point `r` from a car's centre, turning included.
static func _point_velocity(car: FormulaCarController, r: Vector2) -> Vector2:
	return _flat(car.velocity()) + Vector2(-r.y, r.x) * car.yaw_rate

## Resolves every touching pair with a car in `active`.  With `both` false only the
## active car is moved (a client predicting its own car).  Returns the new blows.
func collide(cars: Array, active: Array, both: bool, solid: Callable) -> Array:
	_step += 1
	var hits: Array = []
	for a_index: int in active:
		for b_index in cars.size():
			if b_index == a_index or (both and b_index < a_index):
				continue
			var a: FormulaCarController = cars[a_index]
			var b: FormulaCarController = cars[b_index]
			if a.position.distance_squared_to(b.position) > REACH * REACH:
				continue
			if absf(a.position.y - b.position.y) > STACKED or not solid.call(a, b):
				continue
			_pair(a, b, a_index * 64 + b_index, both, hits)
	return hits

func _pair(a: FormulaCarController, b: FormulaCarController, key: int, both: bool, hits: Array) -> void:
	var memory: Dictionary = _pairs.get(key, {"seen": -1000, "peak": 0.0, "skip": 0, "tip": -1000})
	_pairs[key] = memory
	if _step < int(memory["skip"]):
		return
	var parts_a := _boxes(a, PARTS)
	var parts_b := _boxes(b, PARTS)
	var now := _deepest(parts_a, parts_b, Vector2.ZERO)
	_tips(a, b, parts_a, parts_b, memory, hits)
	if now.is_empty():
		return

	# Wind the two cars back to the moment they first touched: that says which parts met.
	var relative := _flat(b.velocity() - a.velocity())
	var touch := _first_touch(parts_a, parts_b, relative, now)
	var first: Dictionary = touch[0]
	var shift: Vector2 = touch[1]
	var n: Vector2 = first["n"]
	# Everything that met at that instant shares the blow (both halves of a wing, say).
	var point := Vector2.ZERO
	var weight := 0.0
	for p: Dictionary in parts_a:
		for q: Dictionary in parts_b:
			var met := _overlap(p, q, shift)
			if not met.is_empty() and (met["n"] as Vector2).dot(n) > 0.7:
				var share: float = met["depth"] + 0.001
				point += _meeting_point(p, q, shift) * share
				weight += share
	point = point / weight if weight > 0.0 else _meeting_point(first["p"], first["q"], shift)

	# Push them apart along the contact direction.
	var depth := 0.0
	for p: Dictionary in parts_a:
		for q: Dictionary in parts_b:
			if not _overlap(p, q, Vector2.ZERO).is_empty():
				var ra: float = p["h"].x * absf(n.dot(p["x"])) + p["h"].y * absf(n.dot(p["y"]))
				var rb: float = q["h"].x * absf(n.dot(q["x"])) + q["h"].y * absf(n.dot(q["y"]))
				depth = maxf(depth, ra + rb - (q["c"] - p["c"]).dot(n))
	var push := Vector3(n.x, 0.0, n.y) * minf(depth, 0.6)
	if both:
		a.position -= push * 0.5
		b.position += push * 0.5
	else:
		a.position -= push

	var ra_vec: Vector2 = point - _flat(a.position)
	var rb_vec: Vector2 = point - (_flat(b.position) + shift)
	var rel := _point_velocity(b, rb_vec) - _point_velocity(a, ra_vec)
	var approach := -rel.dot(n)
	if approach <= 0.0:
		memory["seen"] = _step
		return
	var along := rel - n * rel.dot(n)
	var slide := along.length()
	var direction := along / slide if slide > 0.001 else Vector2.ZERO
	var fresh: bool = _step - int(memory["seen"]) > FRESH or approach > float(memory["peak"]) * 1.3 + 0.5
	memory["seen"] = _step
	memory["peak"] = approach if fresh else maxf(memory["peak"], approach)
	if fresh:
		memory["wing"] = 0.0

	var lift := _climb(a, b, first["p"], first["q"], n, point, shift) if fresh and both else {}

	var kinds := [int(first["p"]["kind"]), int(first["q"]["kind"])]
	var rubber := int(kinds[0] <= Kind.REAR_WHEEL) + int(kinds[1] <= Kind.REAR_WHEEL)
	var friction: float = [0.25, 0.45, 0.7][rubber]
	var bounce := lerpf(0.2, 0.05, clampf(approach / 10.0, 0.0, 1.0))
	var normal_mass := 2.0 / MASS + pow(_cross(ra_vec, n), 2.0) / INERTIA + pow(_cross(rb_vec, n), 2.0) / INERTIA
	var jn := (1.0 + bounce) * approach / normal_mass
	# A car riding up over a tyre keeps most of its speed and goes over the top.
	if not lift.is_empty() and lift["up"] > CLIMB_AIR:
		jn *= 0.45
	if kinds.has(Kind.FRONT_WING):
		jn = minf(jn, maxf(WING_GIVES - float(memory.get("wing", 0.0)), WING_AFTER))
		memory["wing"] = float(memory.get("wing", 0.0)) + jn
	var slide_mass := 2.0 / MASS + pow(_cross(ra_vec, direction), 2.0) / INERTIA + pow(_cross(rb_vec, direction), 2.0) / INERTIA
	var jt := minf(friction * jn, slide / slide_mass)
	var impulse := n * jn - direction * jt      # on b; a gets the opposite

	_apply(b, impulse, rb_vec, first["q"], approach, both)
	_apply(a, -impulse, ra_vec, first["p"], approach, true)

	if not lift.is_empty():
		var chaser: FormulaCarController = lift["car"]
		if lift["up"] > CLIMB_AIR:
			chaser.launch(lift["up"], 0.12 * lift["up"], lift["roll"], 0.0)
			memory["skip"] = _step + PASS_OVER
		elif lift["up"] > 0.05:
			chaser.hop(lift["up"])

	if fresh:
		hits.append({"a": a, "b": b, "n": Vector3(n.x, 0.0, n.y), "point": Vector3(point.x, a.position.y + 0.4, point.y),
			"approach": approach, "slide": slide, "soft": false,
			"zone_a": first["p"]["zone"], "zone_b": first["q"]["zone"], "kind_a": kinds[0], "kind_b": kinds[1]})
	a.rubbing = 0.25
	b.rubbing = 0.25

## What the blow does to one car.  The impulse sets its motion; tyres and the part that was
## struck decide how much of it the driver can catch.
func _apply(car: FormulaCarController, impulse: Vector2, r: Vector2, part: Dictionary, approach: float, move: bool) -> void:
	if not move:
		return
	var dv := impulse / MASS
	var turn := _cross(r, impulse) / INERTIA
	var local: Vector2 = part["local"]
	var sideways := dv.dot(_flat(car.side()))
	# Struck across a rear tyre, the tail steps out; a front tyre is steered and resists.
	var rear := local.y < -1.0 and absf(sideways) > absf(dv.dot(_flat(car.forward())))
	if rear:
		turn *= lerpf(1.0, 1.6, clampf((approach - 1.0) / 4.0, 0.0, 1.0))
	elif local.y > 1.0:
		turn *= 0.6
	turn = clampf(turn, -2.5, 2.5)
	# Small knocks do not take the car away from its driver at all.
	var severity := clampf((absf(turn) * 0.55 + dv.length() * 0.07) * (1.35 - 0.6 * car.grip_reserve()) * 1.15 - 0.14, 0.0, 1.0)
	car.set_velocity(car.velocity() + Vector3(dv.x, 0.0, dv.y))
	car.upset(turn, -sideways * 0.18, 0.15 + severity * 0.9, severity)
	if int(part["kind"]) == Kind.FRONT_WHEEL:
		car.kickback(turn * 0.06)
	if rear:
		car.break_loose(clampf((severity - 0.35) * 1.6, 0.0, 1.0))

## A front tyre meeting a rear tyre from behind is driven up it by the spinning rubber.
func _climb(a: FormulaCarController, b: FormulaCarController, p: Dictionary, q: Dictionary, n: Vector2, point: Vector2, shift: Vector2) -> Dictionary:
	var chaser := a
	var leader := b
	var front := p
	var rear := q
	if int(p["kind"]) == Kind.REAR_WHEEL and int(q["kind"]) == Kind.FRONT_WHEEL:
		chaser = b
		leader = a
		front = q
		rear = p
	elif int(p["kind"]) != Kind.FRONT_WHEEL or int(q["kind"]) != Kind.REAR_WHEEL:
		return {}
	if absf(n.dot(_flat(chaser.forward()))) < 0.5:
		return {}
	var closing := (chaser.velocity() - leader.velocity()).dot(chaser.forward())
	if closing <= 0.0:
		return {}
	var front_at: Vector2 = front["c"] + (shift if chaser == b else Vector2.ZERO)
	var rear_at: Vector2 = rear["c"] + (shift if leader == b else Vector2.ZERO)
	var across := absf((front_at - rear_at).dot(_flat(chaser.side())))
	var overlap := clampf(1.0 - across / 0.40, 0.0, 1.0)
	var up := maxf(closing - CLIMB_FREE, 0.0) * CLIMB_GAIN * (0.45 + 0.55 * overlap) * clampf(chaser.speed() / 22.0, 0.0, 1.0)
	# The side whose tyre is climbing goes up.  Only a huge closing speed with the tyres
	# barely catching rolls the car right over.
	var side_sign := signf((front["local"] as Vector2).x)
	return {"car": chaser, "up": up, "roll": side_sign * (1.0 - overlap) * (up * 0.17 + maxf(closing - 22.0, 0.0) * 0.2)}

## The wing tips touch without stopping anything: they break, and can cut a tyre.
func _tips(a: FormulaCarController, b: FormulaCarController, parts_a: Array, parts_b: Array, memory: Dictionary, hits: Array) -> void:
	for pair: Array in [[a, b, parts_b], [b, a, parts_a]]:
		var owner: FormulaCarController = pair[0]
		var other: FormulaCarController = pair[1]
		var hit := _deepest(_boxes(owner, TIPS), pair[2], Vector2.ZERO)
		if hit.is_empty():
			continue
		var fresh: bool = _step - int(memory["tip"]) > FRESH
		memory["tip"] = _step
		if not fresh:
			continue
		var at: Vector2 = hit["p"]["c"]
		var rel := _point_velocity(owner, at - _flat(owner.position)) - _point_velocity(other, at - _flat(other.position))
		var first: Dictionary = _first_touch(_boxes(owner, TIPS), pair[2], -rel, hit)[0]
		# How fast the end plate is going into what it touches, not merely past it.
		var into := rel.dot(first["n"])
		if into <= 0.5:
			continue
		hits.append({"a": owner, "b": other, "n": Vector3(first["n"].x, 0.0, first["n"].y), "point": Vector3(at.x, owner.position.y + 0.15, at.y),
			"approach": into, "slide": 0.0, "soft": true,
			"zone_a": first["p"]["zone"], "zone_b": first["q"]["zone"], "kind_a": Kind.WING_TIP, "kind_b": int(first["q"]["kind"])})
