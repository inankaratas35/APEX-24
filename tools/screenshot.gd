extends Node
## Renders game screens to PNG files for visual QA.
##   godot --path . res://tools/screenshot.tscn -- <out_dir> <shot> [track] [weather] [preset]
## shot: menu | garage | race | setup | lobby | results | settings | damage | pit | ghost

var out_dir := "user://"
var shot := "race"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else out_dir
	shot = args[1] if args.size() > 1 else shot
	var track := int(args[2]) if args.size() > 2 else 0
	var weather: String = args[3] if args.size() > 3 else "sunny"
	GameState.config = {"track": track, "laps": 3, "weather": weather, "equal": false, "difficulty": 2, "ai_fill": true}
	if args.size() > 4:
		# Preview a preset without touching the saved settings file.
		Settings.preset = int(args[4])
		Settings.gfx = Settings.PRESETS[Settings.preset].duplicate()
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, true, 3)
	if shot == "results":
		for i in 24:
			GameState.results.append({"driver": i, "finished": true, "time": 180.0 + i, "best": 58.0 + i * 0.1, "laps": 3})
	_run.call_deferred(track, weather)

func _capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _run(track: int, weather: String) -> void:
	if shot == "settings":
		add_child(load(GameState.SCENES["menu"]).instantiate())
		await _frames(30)
		var layer := CanvasLayer.new()
		layer.layer = 10
		add_child(layer)
		layer.add_child(SettingsPanel.new())
		await _frames(10)
		await _capture("settings")
		get_tree().quit()
		return
	var path: String = GameState.SCENES[{"menu": "menu", "garage": "garage", "setup": "setup", "lobby": "lobby", "results": "results"}.get(shot, "race")]
	var scene: Node = load(path).instantiate()
	var staged := shot in ["damage", "pit", "ghost"]
	if shot == "race" or staged:
		scene.autopilot = true
		scene.end_enabled = false
	add_child(scene)
	var tag := "%s_%d_%s" % [shot, track, weather]
	if staged:
		await _staged(scene, "%s_%d_%s_p%d" % [shot, track, weather, Settings.preset])
		get_tree().quit()
		return
	if shot != "race":
		await _frames(60)
		await _capture(shot)
		get_tree().quit()
		return
	await _frames(90)
	await _capture(tag + "_grid")
	# Fast-forward the simulation, then let particles and reflections settle.
	for i in 60 * 16:
		scene.sim_step(1.0 / 60.0)
	await _frames(150)
	tag = "%s_%d_%s_p%d" % [shot, track, weather, Settings.preset]
	await _capture(tag + "_chase")
	print("fps ", Engine.get_frames_per_second(), " draw_calls ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " primitives ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	scene.rig.cycle()
	await _frames(20)
	await _capture(tag + "_tcam")
	scene.rig.cycle()
	await _frames(20)
	await _capture(tag + "_cockpit")
	get_tree().quit()

## Looks at `car` from an offset in its own frame.
func _look(race: Node, car: FormulaCarController, offset: Vector3, height: float = 0.5) -> void:
	race.rig.set_process(false)
	race.rig.set_physics_process(false)
	var basis := Basis(Vector3.UP, car.yaw)
	race.rig.camera.global_position = car.position + basis * offset
	race.rig.camera.look_at(car.position + Vector3.UP * height)
	race.rig.camera.fov = 55.0

func _staged(race: Node, tag: String) -> void:
	await _frames(20)
	for i in 60 * 14:
		race.sim_step(1.0 / 60.0)
	race.set_physics_process(false)
	var car: FormulaCarController = race.local_car()
	var t: TrackGenerator = race.track
	if shot == "damage":
		var model := car.damage
		model.zones[DamageModel.Zone.FRONT_WING_L] = 0.1
		model.zones[DamageModel.Zone.FRONT_WING_R] = 0.45
		model.zones[DamageModel.Zone.REAR_WING] = 0.55
		model.zones[DamageModel.Zone.SUSPENSION_F] = 0.4
		model.zones[DamageModel.Zone.ENGINE] = 0.35
		model.scratches = 0.8
		car.apply_condition()
		await _frames(2)
		model.changed.emit(0.6)
		await _frames(6)
		await _capture(tag + "_chase")
		await _frames(30)
		_look(race, car, Vector3(-4.2, 1.7, -4.6))
		await _frames(20)
		await _capture(tag + "_close")
	elif shot == "pit":
		var u: float = race.pit.box_u(car, race.cars)
		car.s = t.pit_s(u)
		car.idx = t.index_at(car.s)
		car.place(t.point_at(car.s, t.pit_lateral(TrackGenerator.PIT_BOX_OFFSET)), t.yaw_at(car.s))
		car.lateral = t.pit_lateral(TrackGenerator.PIT_BOX_OFFSET)
		car.stop()
		car.pit_state = PitSystem.State.SERVICE
		car.pit_timer = 5.7
		car.pit_request = false
		await _frames(45)
		_look(race, car, Vector3(t.pit_side * -5.5, 3.0, 6.0))
		await _frames(10)
		await _capture(tag + "_service")
		# The whole lane from above the pit wall.
		var entry := t.point_at(t.pit_s(20.0), t.pit_side * (t.half_width - 2.0))
		race.rig.camera.global_position = entry + Vector3.UP * 9.0
		race.rig.camera.look_at(t.point_at(t.pit_s(95.0), t.pit_lateral(4.0)))
		await _frames(10)
		await _capture(tag + "_lane")
	elif shot == "ghost":
		var s := car.s
		for k in 4:
			var other: FormulaCarController = race.cars[(race.local_index + 1 + k) % race.cars.size()]
			other.s = fposmod(s + 9.0 + k * 3.5, t.length)
			other.idx = t.index_at(other.s)
			var lat := -3.0 + k * 2.0
			other.place(t.point_at(other.s, lat), t.yaw_at(other.s) + (k - 1.5) * 0.5)
			other.ghost = true
		car.ghost = true
		race.rig.set_process(true)
		await _frames(30)
		await _capture(tag + "_chase")
		_look(race, race.cars[(race.local_index + 2) % race.cars.size()], Vector3(-6.0, 3.0, 7.0))
		await _frames(10)
		await _capture(tag + "_close")
