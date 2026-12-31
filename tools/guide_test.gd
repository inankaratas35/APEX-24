extends Node
## Everything that tells a driver where to go, on all ten circuits: corner warnings, the
## racing line, chevron walls, braking boards, pit signage, and the box crew through a
## complete wheel change.
##   godot --headless --path . res://tools/guide_test.tscn

const DT := 1.0 / 60.0

var failures := 0

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		print("  FAIL " + message)
		failures += 1

func _run() -> void:
	for index in TracksData.TRACKS.size():
		_track(index)
	_crew_cycle(0)
	_crew_cycle(5)
	_start_options()
	_box_button()
	print("GUIDE TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)

## The BOX BOX button: real key and pad presses toggle the call, the radio and the guide.
func _box_button() -> void:
	GameState.config = {"track": 0, "laps": 3, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": false}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, false, 1)
	var race: Node = load("res://scenes/race.tscn").instantiate()
	race.force_visuals = true
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	var car: FormulaCarController = race.local_car()
	var presses: Array = []
	var key := InputEventKey.new()
	key.physical_keycode = KEY_B
	key.keycode = KEY_B
	presses.append(key)
	for button in [JOY_BUTTON_Y, JOY_BUTTON_DPAD_RIGHT]:
		var pad := InputEventJoypadButton.new()
		pad.button_index = button
		presses.append(pad)
	for event: InputEvent in presses:
		for on in [true, false]:
			event.pressed = true
			race._unhandled_input(event)
			race._process(DT)
			_check(car.pit_request == on and race.guide.route_active == on, "%s: BOX BOX did not turn %s" % [event.as_text(), "on" if on else "off"])
			_check(race.hud.alert_text() == Loc.t("radio_box" if on else "radio_stay_out"), "%s: wrong radio call (%s)" % [event.as_text(), race.hud.alert_text()])
	race.free()

## The pre-race choices: starting tyre, and ghost mode on or off.  Nothing is saved.
func _start_options() -> void:
	var saved := Settings.start_tyre
	for choice in [TireSet.Compound.HARD, TireSet.Compound.SOFT]:
		Settings.start_tyre = choice
		for ghost in [SmartGhostDirector.Rule.SMART, SmartGhostDirector.Rule.PILEUP, SmartGhostDirector.Rule.OFF]:
			GameState.config = {"track": 0, "laps": 3, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": false, "ghost_rule": ghost}
			GameState.local_driver = 0
			GameState.grid = GameState.build_grid({1: 0}, false, 1)
			var race: Node = load("res://scenes/race.tscn").instantiate()
			add_child(race)
			race.set_physics_process(false)
			_check(race.local_car().tyres.compound == choice, "starting tyre %d not fitted" % choice)
			_check(race.ghosts.rule == ghost and not race.local_car().ghost, "ghost rule %d not honoured at the start" % ghost)
			race.free()
	Settings.start_tyre = saved

func _track(index: int) -> void:
	var name: String = TracksData.TRACKS[index]["id"]
	var t := TrackGenerator.new()
	add_child(t)
	t.build(index, true)
	var plan := SignBuilder.plan(t)
	var hw := t.half_width
	_check(t.corners.size() >= 5, "%s: only %d corners found" % [name, t.corners.size()])
	_check(t.get_children().any(func(n: Node) -> bool: return n is SignBuilder), "%s: no signs built" % name)

	# Chevrons: every corner has a wall of them on the outside, beyond the barrier.
	var walled := 0
	for c in t.corners.size():
		var boards: Array = plan["chevrons"].filter(func(b: Dictionary) -> bool: return b["corner"] == c)
		walled += 1 if boards.size() >= 3 else 0
		for b in boards:
			var i := t.index_at(b["s"])
			var wall: float = t.wall_left[i] if b["side"] < 0.0 else t.wall_right[i]
			_check(b["side"] == -float(t.corners[c]["dir"]) and absf(b["lateral"]) > wall, "%s: chevron at %.0f m not outside the barrier" % [name, b["s"]])
	var shadowed := t.corners.filter(func(c: Dictionary) -> bool: return SignBuilder._in_pit(t, c["start_s"], -float(c["dir"]))).size()
	_check(walled >= t.corners.size() - shadowed, "%s: chevron walls on %d of %d corners" % [name, walled, t.corners.size()])

	# Braking boards count down 150, 100, 50 into the corner they belong to.
	var marked := {}
	for b in plan["brakes"]:
		marked[b["corner"]] = true
		var ahead := fposmod(float(t.corners[b["corner"]]["start_s"]) - float(b["s"]), t.length)
		_check(absf(ahead - b["metres"]) < 1.0 and absf(b["lateral"]) > hw, "%s: %d m board is %.0f m out" % [name, b["metres"], ahead])
	_check(marked.size() >= 3, "%s: braking boards at only %d corners" % [name, marked.size()])

	# Each corner knows which way it turns.
	for c in t.corners:
		var i := t.index_at(c["apex_s"])
		_check(int(c["dir"]) == -int(signf(t.curvature[i])), "%s: corner at %.0f m points the wrong way" % [name, c["start_s"]])

	# Racing line: green on the straights, red into corners, and red sooner when too fast.
	var line := RacingLineRenderer.new()
	line.plan(t)
	line.refresh(0.0, 0.0, 1.0, RacingLineRenderer.Mode.FULL)
	var counts := [0, 0, 0]
	for i in line.amount:
		if line.severity(i) < 3:
			counts[line.severity(i)] += 1
	_check(counts[0] > line.amount / 40 and counts[1] > 20 and counts[2] > 20, "%s: line green/yellow/red = %s" % [name, counts])
	var drawn := RacingLineRenderer.new()
	drawn.build(t)
	var dash := drawn.multimesh.mesh.get_aabb().size
	drawn.free()
	_check(dash.x <= 0.6 and dash.z >= 2.8 and dash.z < RacingLineRenderer.SPACING, "%s: the line is slim dashes, not blocks (%.2f x %.2f m)" % [name, dash.x, dash.z])
	var braked := 0
	for c in t.corners:
		if not c["heavy"]:
			continue
		var at := line.index_of(c["start_s"])
		for back in range(-4, int(150.0 / line.spacing)):
			if line.severity(at - back) == RacingLineRenderer.BRAKE:
				braked += 1
				break
	var heavy := t.corners.filter(func(c: Dictionary) -> bool: return c["heavy"]).size()
	_check(braked >= heavy - 1, "%s: red before %d of %d heavy corners" % [name, braked, heavy])
	var far: Dictionary = t.corners[0]
	for c in t.corners:
		if float(c["speed"]) < float(far["speed"]):
			far = c
	var red := func(from: float, speed: float, metres: float) -> int:
		line.refresh(from, speed, 1.0, RacingLineRenderer.Mode.FULL)
		var found := 0
		for n in int(metres / line.spacing):
			found += 1 if line.severity(line.index_of(from) + n) == RacingLineRenderer.BRAKE else 0
		return found
	# Turning in: an already slow car is not told to brake, a car at full speed is.
	var s := fposmod(float(far["start_s"]) - 20.0, t.length)
	var calm: int = red.call(s, 20.0, 27.0)
	var hot: int = red.call(s, 95.0, 27.0)
	_check(calm == 0 and hot >= 4, "%s: at the corner, red slow/fast = %d/%d" % [name, calm, hot])
	# Before a slow corner, arriving flat out turns the line red sooner than the fixed zone.
	var slowest := 98.0
	for n in int(120.0 / line.spacing):
		slowest = minf(slowest, line.recommended(line.index_of(far["start_s"]) + n))
	s = fposmod(float(far["start_s"]) - 110.0, t.length)
	calm = red.call(s, 30.0, 200.0)
	hot = red.call(s, 95.0, 200.0)
	_check(hot >= calm and (slowest > 35.0 or hot > calm + 5), "%s: red ahead at 108/342 km/h = %d/%d" % [name, calm, hot])
	line.refresh(s, 30.0, 1.0, RacingLineRenderer.Mode.CORNERS)
	var greens := range(line.amount).filter(func(i: int) -> bool: return line.severity(i) == RacingLineRenderer.GO).size()
	line.refresh(s, 30.0, 1.0, RacingLineRenderer.Mode.OFF)
	var shown := range(line.amount).filter(func(i: int) -> bool: return line.severity(i) != 255).size()
	_check(greens == 0 and shown == 0, "%s: line modes (%d green in corners-only, %d shown when off)" % [name, greens, shown])
	line.free()

	# Pit guidance: three boards behind the barrier, paint, arch, and a clear way in.
	_check(plan["pit"].size() == 3 and plan["paint"].size() == 2 and plan["arrows"].size() >= 20, "%s: pit signs missing" % name)
	for sign_data in plan["pit"]:
		var i := t.index_at(sign_data["s"])
		var wall: float = t.wall_left[i] if t.pit_side < 0.0 else t.wall_right[i]
		_check(signf(sign_data["lateral"]) == t.pit_side and absf(sign_data["lateral"]) - 2.3 > wall, "%s: '%s' board stands in the run-off" % [name, sign_data["text"]])
	for arrow in plan["arrows"]:
		var limits := t.lateral_limits(t.index_at(arrow["s"]), arrow["lateral"])
		_check(arrow["lateral"] > limits.x + 0.4 and arrow["lateral"] < limits.y - 0.4, "%s: entry line at %.0f m runs into a barrier (%.1f in %s)" % [name, arrow["s"], arrow["lateral"], limits])
	var arch := t.pit_s(SignBuilder.ARCH_U)
	var opening := t.lateral_limits(t.index_at(arch), t.pit_side * (hw + 1.0))
	for leg in plan["legs"]:
		_check(leg < opening.x or leg > opening.y, "%s: arch leg %.1f stands on the track %s" % [name, leg, opening])
	_pit_route(name, t)
	t.free()

## BOX BOX swaps the racing line for a guide from 300 m out into the driver's stall.
func _pit_route(name: String, t: TrackGenerator) -> void:
	var line := RacingLineRenderer.new()
	line.plan(t)
	for team in [0, 5, 11]:
		var box := t.pit_box_u(team)
		line.set_route(true, box)
		var points := line.route_points
		var start: Dictionary = points[0]
		var last: Dictionary = points[-1]
		var hw := t.half_width
		_check(absf(float(start["d"]) + 300.0) < 0.1 and absf(float(start["lateral"]) - t.line[t.index_at(start["s"])]) < 0.6, "%s: guide does not start on the racing line 300 m out" % name)
		_check(box - float(last["d"]) < 6.0 and last["lateral"] * t.pit_side > hw + TrackGenerator.PIT_BOX_OFFSET - 1.2 and last["speed"] < 10.0,
			"%s: guide does not end stopped in box %d (%.0f m short, %.1f out)" % [name, team, box - float(last["d"]), last["lateral"] * t.pit_side - hw])
		var jumps := 0
		var outside := 0
		var reds := 0
		var fast := 0
		for k in points.size():
			var point: Dictionary = points[k]
			if k > 0 and absf(float(point["lateral"]) - float(points[k - 1]["lateral"])) > 1.6:
				jumps += 1
				print("    jump at d=%.0f: %.1f -> %.1f (s %.0f, line %.1f)" % [point["d"], points[k - 1]["lateral"], point["lateral"], point["s"], t.line[t.index_at(point["s"])]])
			var limits := t.lateral_limits(t.index_at(point["s"]), point["lateral"])
			if float(point["lateral"]) < limits.x or float(point["lateral"]) > limits.y:
				outside += 1
			if float(point["d"]) < TrackGenerator.PIT_LIMIT and point["severity"] == RacingLineRenderer.BRAKE:
				reds += 1
			if float(point["d"]) > TrackGenerator.PIT_LIMIT and float(point["speed"]) > TrackGenerator.PIT_SPEED + 0.1:
				fast += 1
		_check(jumps == 0 and outside == 0, "%s: guide jumps %d times, %d points through a barrier" % [name, jumps, outside])
		_check(reds >= 4 and fast == 0, "%s: braking to 80 (%d red) or lane speed (%d too fast) wrong" % [name, reds, fast])
	line.refresh(0.0, 0.0, 1.0, RacingLineRenderer.Mode.FULL)
	var under := range(line.amount).filter(func(i: int) -> bool: return line.on_route(i * line.spacing))
	_check(under.size() > 60 and under.all(func(i: int) -> bool: return line.severity(i) == 255), "%s: racing line not hidden under the pit guide" % name)
	line.set_route(false, t.pit_box_u(11))
	line.refresh(0.0, 0.0, 1.0, RacingLineRenderer.Mode.FULL)
	_check(under.all(func(i: int) -> bool: return line.severity(i) != 255), "%s: racing line not restored" % name)
	line.free()

func _crew_cycle(index: int) -> void:
	var name: String = TracksData.TRACKS[index]["id"]
	GameState.config = {"track": index, "laps": 5, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": false}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, false, 1)
	var race: Node = load("res://scenes/race.tscn").instantiate()
	race.end_enabled = false
	race.force_visuals = true
	add_child(race)
	race.set_physics_process(false)
	for i in 600:
		race.sim_step(DT)
	var t: TrackGenerator = race.track
	var car: FormulaCarController = race.local_car()
	# Already past the start of the barrier: from here the pit system drives.
	var s := t.pit_s(TrackGenerator.PIT_TAPER + 10.0)
	car.idx = t.index_at(s)
	car.place(t.point_at(s, t.pit_lateral(TrackGenerator.PIT_DRIVE_OFFSET)), t.yaw_at(s))
	car.s = s
	car.lateral = t.pit_lateral(TrackGenerator.PIT_DRIVE_OFFSET)
	car.vx = 22.0
	car.pit_request = true
	car.next_compound = TireSet.Compound.SOFT
	var crew: PitCrewDuo = null
	var guided := false
	var before_stop := false
	var cheered := false
	var gone := false
	var changed: Array = []
	var held := 0.0
	var finished_in_time := false
	var time := 0.0
	while time < 60.0:
		race.sim_step(DT)
		race._process(DT)
		time += DT
		guided = guided or race._beacon.visible
		if crew == null and not gone and is_instance_valid(race._crews.get(race.local_index)):
			crew = race._crews[race.local_index]
			before_stop = car.pit_state == PitSystem.State.ENTRY
		if crew != null and is_instance_valid(crew):
			crew.advance(DT)
			changed = crew.visited.duplicate()
			if car.pit_state == PitSystem.State.SERVICE:
				held += DT
				finished_in_time = changed.size() == 4
			cheered = cheered or crew.phase == PitCrewDuo.Phase.DONE
			if crew.is_queued_for_deletion():
				crew = null
				gone = true
		if gone and car.pit_state == PitSystem.State.NONE:
			break
	var order := changed.duplicate()
	order.sort()
	_check(guided, "%s: pit box beacon never lit" % name)
	_check(before_stop, "%s: crew was not waiting when the car arrived" % name)
	_check(order == [0, 1, 2, 3] and finished_in_time, "%s: wheels changed %s within %.1f s held" % [name, changed, held])
	_check(cheered, "%s: crew never waved the car away" % name)
	_check(car.tyres.compound == TireSet.Compound.SOFT and car.pit_state == PitSystem.State.NONE, "%s: car did not leave on the new tyres" % name)
	print("  %s: crew changed wheels %s while the car was held %.1f s" % [name, changed, held])
	race.free()
