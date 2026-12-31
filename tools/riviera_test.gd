extends Node
## Monte Azur's surroundings: sea and harbour, a filled hillside, the sights in order,
## no forest, and none of it in the road.
##   godot --headless --path . res://tools/riviera_test.tscn

var failures := 0

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

## The narrowest road of the season must not turn the AI into a pile-up.
func _racing() -> void:
	for run in 2:
		seed(40 + run)
		GameState.config = {"track": 1, "laps": 3, "weather": "sunny", "equal": false, "difficulty": 2, "ai_fill": true, "damage": 2}
		GameState.local_driver = 0
		GameState.grid = GameState.build_grid({1: 0}, true, 3 + run)
		var race: Node = load("res://scenes/race.tscn").instantiate()
		race.autopilot = true
		race.end_enabled = false
		add_child(race)
		race.set_physics_process(false)
		var cautions := {}
		race.control.said.connect(func(key: String, _car: int, _value: float) -> void: cautions[key] = int(cautions.get(key, 0)) + 1)
		var steps := 0
		while steps < 60 * 420 and race.director.info.any(func(e: Dictionary) -> bool: return not e["finished"]):
			race.sim_step(1.0 / 60.0)
			steps += 1
		var finished: int = race.director.info.filter(func(e: Dictionary) -> bool: return e["finished"]).size()
		var damaged: int = race.cars.filter(func(c: FormulaCarController) -> bool: return c.damage.needs_repair()).size()
		print("    run %d: %d finished, %d need repair, control said %s" % [run, finished, damaged, cautions])
		_check(finished >= 22 and damaged <= 5, "24 AI cars get round the narrow streets (%d home, %d damaged)" % [finished, damaged])
		race.free()

func _echoing(bus: int) -> bool:
	for k in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, k) is AudioEffectReverb:
			return AudioServer.is_bus_effect_enabled(bus, k)
	return false

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

func _run() -> void:
	var t := TrackGenerator.new()
	add_child(t)
	var started := Time.get_ticks_msec()
	t.build(1, true)
	var took := (Time.get_ticks_msec() - started) / 1000.0
	var scenery: SceneryBuilder = t.find_children("*", "SceneryBuilder", true, false)[0]
	var r: Riviera = scenery.riviera
	_check(r != null, "Monte Azur has its own surroundings")
	_check(scenery.plan_trees().is_empty(), "no woods")
	_check(r.palms > 80 and r.palms < 900, "palms, not a forest of them (%d)" % r.palms)

	var flooded := 0
	var nearest := INF
	var s := 0.0
	while s < t.length:
		var i := t.index_at(s)
		for side: float in [-1.0, 1.0]:
			var at := t.point_at(s, side * (t.half(i) + 6.0))
			flooded += 1 if r.in_water(at.x, at.z) and not t.in_tunnel(s) else 0
		nearest = minf(nearest, r.shore_distance(t.pos[i].x, t.pos[i].z))
		s += 5.0
	_check(flooded == 0, "the sea is nowhere near the road (%d places)" % flooded)
	_check(nearest < 60.0, "but the road runs beside it (%.0f m)" % nearest)
	var harbour := t.point_at(t.length * 0.80, 0.0) + t.right[t.index_at(t.length * 0.80)] * -90.0
	_check(r.in_water(0.0, 250.0) and scenery.ground_height(0.0, 250.0) < Riviera.SEA_LEVEL, "a harbour in the middle of the circuit's sea front")
	_check(r.yachts >= 80, "rows of yachts (%d)" % r.yachts)
	_check(r.piers >= 4, "with jetties (%d)" % r.piers)

	_check(r.buildings.size() >= 900, "a town up the hillside (%d buildings)" % r.buildings.size())
	var in_road := 0
	var in_sea := 0
	for b: Dictionary in r.buildings:
		var at: Vector3 = b["pos"]
		var reach: float = b["radius"]
		if t.clearance(at, t.half_width + reach + 2.0) < t.half_width + reach + 1.0:
			in_road += 1
		if r.in_water(at.x, at.z):
			in_sea += 1
	_check(in_road == 0 and in_sea == 0, "none of it in the road or the sea (%d, %d)" % [in_road, in_sea])
	# Land beside the circuit is built on, not bare.
	var spots := 0
	var covered := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	while spots < 300:
		var i := rng.randi() % t.count
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var at: Vector3 = t.pos[i] + t.right[i] * side * rng.randf_range(35.0, 220.0)
		if r.in_water(at.x, at.z) or r.shore_distance(at.x, at.z) < 25.0 or t.clearance(at, 35.0) < 30.0 or t.near_pit(at, 30.0):
			continue
		spots += 1
		covered += 1 if r.something_within(at, 34.0) else 0
	_check(covered > spots * 0.85, "no empty land beside the road (%d of %d spots built)" % [covered, spots])
	_check(scenery.ground_height(t.bounds.position.x - 300.0, t.bounds.position.z - 200.0) > 90.0, "steep hills behind the town")

	var order := ["casino", "hairpin_hotel", "tunnel_hotel", "pool", "rascasse"]
	var missing := order.filter(func(name: String) -> bool: return not r.landmarks.has(name))
	_check(missing.is_empty(), "casino square, hairpin hotel, tunnel, pool and last corner (missing %s)" % [missing])
	# The streets have real house fronts, turned to the road; their glass mirrors and lights up.
	_check(r.street_places.size() >= 60, "roadside blocks with real fronts (%d)" % r.street_places.size())
	var turned := 0
	for tr: Transform3D in r.street_places:
		var road: Vector3 = t.pos[t.nearest_index(tr.origin, -1)]
		var to := Vector3(road.x - tr.origin.x, 0, road.z - tr.origin.z).normalized()
		turned += 1 if (-tr.basis.z).normalized().dot(to) > 0.7 else 0
	_check(turned >= r.street_places.size() * 0.95, "facing the street (%d of %d)" % [turned, r.street_places.size()])
	var glassed: int = r.street_meshes.filter(func(m: ArrayMesh) -> bool: return m.get_surface_count() == 2 and m.surface_get_material(1) == r.glass).size()
	_check(r.street_meshes.size() >= 8 and glassed == r.street_meshes.size(), "several fronts, each with glazing (%d of %d)" % [glassed, r.street_meshes.size()])
	_check(r.glass.get_shader_parameter("night") == 0.0, "no lamps lit by day")
	_check(r.watchers >= 600, "people on balconies and yachts (%d)" % r.watchers)
	_check(took < 20.0, "builds in under 20 s (%.1f s)" % took)

	# Light: the eye opens up in the tunnel and is dazzled coming out.
	var eye := 1.0
	for i in 120:
		eye = Riviera.adapt(eye, true, 1.0 / 60.0)
	var inside := eye
	eye = Riviera.adapt(eye, false, 1.0 / 60.0)
	_check(inside > 1.3 and eye > 1.3, "the tunnel exit dazzles (%.2f, then %.2f)" % [inside, eye])
	for i in 180:
		eye = Riviera.adapt(eye, false, 1.0 / 60.0)
	_check(absf(eye - 1.0) < 0.01, "and the eye settles (%.2f)" % eye)
	var inside_fence := 0
	for at: Vector3 in scenery.fence_points:
		var i := t.nearest_index(at, -1)
		var s_at := i * t.step
		inside_fence += 1 if s_at > t.tunnel_range[0] + 6.0 and s_at < t.tunnel_range[1] - 6.0 else 0
	_check(scenery.fence_points.size() > 500 and inside_fence == 0, "no catch fence inside the tunnel (%d)" % inside_fence)
	_check(r.sea_side != 0.0, "the tunnel knows which side the sea is on")

	AudioBank.ensure_buses()
	var bus := AudioServer.get_bus_index("Engine")
	_check(not _echoing(bus), "no echo in the open")
	AudioBank.set_tunnel(true)
	for i in 120:
		AudioBank.glide_filters(1.0 / 60.0)
	_check(_echoing(bus), "the engine rings round the tunnel")
	AudioBank.set_tunnel(false)
	for i in 120:
		AudioBank.glide_filters(1.0 / 60.0)
	_check(not _echoing(bus), "and stops ringing outside")
	t.free()
	_racing()
	print("RIVIERA TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)
