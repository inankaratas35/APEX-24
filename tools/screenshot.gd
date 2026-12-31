extends Node
## Renders game screens to PNG files for visual QA.
##   godot --path . res://tools/screenshot.tscn -- <out_dir> <shot> [track] [weather] [preset]
## shot: menu | garage | race | setup | lobby | results | settings | damage | pit | ghost |
##       corner | pitentry | crew | debris | custom | troll | hud | light | follow |
##       assist (full ghost car ahead, back-to-track ring, race menu) | room (host lobby)
## aerial: the whole circuit from straight above, then three slanted views of it.
## model: one car in a studio from the angles it is judged by; "track" is the driver.
## driver: the cockpit close up, wheel straight and at full lock, halo off so the body shows.
## safety: the Safety Car just ahead, its lamps lit, and a flag board beside the road.
## tour: the driver's view at ten places round the lap, the road cleared.
## follow: at 250 km/h behind another car, for spray, rear lights and drops.
## gauge: the dial in each of its states on its own, over dark and light ground.
## mirror: two cars close behind, one to the left and one to the right, seen with the HUD.
## HUD_SIZE as for the hud shot.
## lap: the computer drives one flat-out lap alone; twelve T-cam views go on one sheet and
## every knock against a barrier is listed.  LAP=0.1,0.5 picks the places instead.
## HUD_SIZE=1920x1080 sets the window for the hud shot.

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
		if OS.get_environment("SDFGI") != "":
			Settings.gfx["sdfgi"] = OS.get_environment("SDFGI") == "1"
	Settings.camera_mode = 1
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, shot != "lap", 3)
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

## The garage with the customiser open, then every pattern on the turntable side by side.
func _custom() -> void:
	var garage: Node = load(GameState.SCENES["garage"]).instantiate()
	Settings.custom_car = CarCustom.sanitize({"custom": true, "pattern": 0, "number": 7, "tag": "APX",
		"primary": Color("0067ff"), "secondary": Color("ffffff"), "accent": Color("ffd200"), "rim": Color("c9a227"),
		"helmet": Color("ff7a00"), "helmet_trim": Color("101012")})
	add_child(garage)
	await _frames(20)
	garage.toggle_customizer()
	await _frames(40)
	await _capture("custom_panel")
	for child in garage.get_children():
		if child is CanvasLayer:
			child.visible = false
	var showroom: Showroom = garage._showroom
	showroom.spin_speed = 0.0
	showroom.turntable.rotation.y = 0.0
	showroom.frame(Vector3(-4.6, 2.7, -4.6), Vector3(0.0, 0.2, 0.1))
	var sheet: Image = null
	# pattern, finish: the last two show the finishes the six patterns leave out.
	var looks := [[0, 0], [1, 0], [2, 1], [3, 0], [4, 0], [5, 0], [2, 3], [0, 2], [-1, 0]]
	for i in looks.size():
		var design: Dictionary = Settings.custom_car.duplicate()
		design["custom"] = looks[i][0] >= 0
		design["pattern"] = maxi(looks[i][0], 0)
		design["finish"] = looks[i][1]
		Settings.custom_car = design
		showroom.show_car(Settings.driver_index)
		await _frames(12)
		await RenderingServer.frame_post_draw
		var shot_image := get_viewport().get_texture().get_image()
		shot_image.resize(533, 300)
		if sheet == null:
			sheet = Image.create_empty(1599, 900, false, shot_image.get_format())
		sheet.blit_rect(shot_image, Rect2i(0, 0, 533, 300), Vector2i((i % 3) * 533, (i / 3) * 300))
	sheet.save_png(out_dir.path_join("custom_patterns.png"))
	print("saved custom_patterns")

## The race screen in the states that matter, from the T-cam and the chase camera.
func _gauge() -> void:
	DisplayServer.window_set_size(Vector2i(1600, 900))
	var back := ColorRect.new()
	back.color = Color(0.09, 0.1, 0.13)
	back.size = Vector2(800, 900)
	add_child(back)
	var day := ColorRect.new()
	day.color = Color(0.72, 0.76, 0.8)
	day.position = Vector2(800, 0)
	day.size = Vector2(800, 900)
	add_child(day)
	var car := FormulaCarController.new()
	# gear, rpm, vx, throttle, brake, ers, spending, DRS zone, DRS open, limit
	var states := [
		[1, 6000.0, 0.0, 0.0, 0.0, 1.0, false, false, false, 0.0],
		[4, 12400.0, 52.0, 1.0, 0.0, 0.62, true, false, false, 0.0],
		[7, 14600.0, 86.0, 1.0, 0.0, 0.33, false, true, false, 0.0],
		[8, 13500.0, 93.0, 1.0, 0.0, 0.18, false, true, true, 0.0],
		[3, 9000.0, 40.0, 0.0, 0.85, 0.44, false, false, false, 0.0],
		[2, 11000.0, 22.2, 0.35, 0.0, 0.9, false, false, false, 22.2]]
	for i in states.size():
		var s: Array = states[i]
		car.gear = s[0]
		car.rpm = s[1]
		car.vx = s[2]
		car.throttle = s[3]
		car.brake = s[4]
		car.ers = s[5]
		car.ers_active = s[6]
		car.drs_open = s[8]
		car.speed_limit = s[9]
		var dial := SpeedCluster.new()
		dial.setup(car)
		dial.accent = Color(0.9, 0.2, 0.16)
		add_child(dial)
		dial.wanted = true
		dial.home = Vector2(70 + 700 * (i % 2), 60 + 280 * (i / 2))
		dial.scale = Vector2.ONE * 1.5
		for k in 20:
			dial.refresh(0.05, s[7])
	await _frames(4)
	await _capture("gauge_states")
	car.free()

func _hud(weather: String) -> void:
	Settings.use_default_assists()
	var wanted := OS.get_environment("HUD_SIZE")
	var size := Vector2i(1600, 900) if wanted == "" else Vector2i(int(wanted.get_slice("x", 0)), int(wanted.get_slice("x", 1)))
	DisplayServer.window_set_size(size)
	GameState.config["damage"] = DamageModel.Mode.STANDARD
	var race: Node = load("res://scenes/race.tscn").instantiate()
	race.autopilot = true
	race.end_enabled = false
	add_child(race)
	await _frames(20)
	for i in 60 * 16:
		race.sim_step(1.0 / 60.0)
	race.set_physics_process(false)
	var car: FormulaCarController = race.local_car()
	car.damage.repair()
	car.damage.changed.emit(0.0)
	car.ghost = false
	car.vx = 68.0
	race.hud.show_banner("", 0.0)
	# The autopilot picks tyres for the player's car, which would open the strategy card.
	race.hud._pit._last = ""
	race.hud._pit._show_time = 0.0
	var tag := "hud_%s_%d" % [weather, size.y]
	var states := ["healthy", "light", "heavy", "pit", "full", "tower"] if weather != "rain" else ["healthy", "light"]
	for state: String in states:
		if state == "light":
			car.damage.zones[DamageModel.Zone.FRONT_WING_L] = 0.7
			car.damage.changed.emit(0.3)
		elif state == "heavy":
			car.damage.zones[DamageModel.Zone.FRONT_WING_L] = 0.0
			car.damage.zones[DamageModel.Zone.SIDEPOD_R] = 0.45
			car.damage.changed.emit(0.7)
			car.tyres.wear = 0.78
		elif state == "pit":
			race.toggle_box()
		elif state == "full":
			race.toggle_box()
			car.damage.repair()
			car.damage.changed.emit(0.0)
			car.tyres.wear = 0.2
			Settings.hud_mode = Settings.Hud.FULL
		elif state == "tower":
			Settings.hud_mode = Settings.Hud.SIMPLE
			race.hud.toggle_tower()
		car.apply_condition()
		for view in [["tcam", 1], ["chase", 0]]:
			race.rig.mode = view[1]
			await _frames(50)
			await _capture("%s_%s_%s" % [tag, state, view[0]])

## One car on tarmac under a sky: [name, eye, target, field of view].
const MODEL_VIEWS := [
	["front", Vector3(0, 0.95, -6.6), Vector3(0, 0.42, 0), 32.0],
	["rear", Vector3(0, 1.25, 6.8), Vector3(0, 0.45, 0), 32.0],
	["side", Vector3(8.6, 0.85, -0.1), Vector3(0, 0.45, -0.1), 34.0],
	["front34", Vector3(4.2, 2.1, -5.2), Vector3(0, 0.35, -0.2), 36.0],
	["rear34", Vector3(-4.2, 2.2, 5.0), Vector3(0, 0.40, 0.2), 36.0],
	["top", Vector3(0.001, 9.0, 0.0), Vector3(0, 0, -0.1), 34.0],
	["wing", Vector3(1.75, 0.80, -4.0), Vector3(0.35, 0.22, -2.55), 34.0],
	["wheel", Vector3(2.45, 0.75, -3.05), Vector3(0.78, 0.36, -1.80), 32.0],
	["cockpit", Vector3(1.05, 1.75, -1.15), Vector3(0, 0.68, -0.10), 40.0],
	["tail", Vector3(1.55, 0.95, 4.15), Vector3(0, 0.50, 2.0), 36.0],
]

const DRIVER_VIEWS := [
	["front", Vector3(0.55, 1.30, -1.35), Vector3(0, 0.68, 0.0), 36.0],
	["shoulder", Vector3(-0.60, 1.35, 0.95), Vector3(0, 0.66, -0.05), 36.0],
	["top", Vector3(0.001, 2.35, -0.02), Vector3(0, 0.6, -0.05), 36.0],
	["side", Vector3(1.55, 1.15, -0.15), Vector3(0, 0.66, -0.02), 34.0],
]

func _model(driver: int) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = Sky.new()
	env.environment.sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.environment.ssao_enabled = true
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 38, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	var tarmac := StandardMaterial3D.new()
	tarmac.albedo_color = Color(0.16, 0.16, 0.17)
	tarmac.roughness = 0.9
	ground.material_override = tarmac
	add_child(ground)
	var car := CarVisual.new()
	add_child(car)
	car.setup(driver)
	car.set_compound(TireSet.Compound.MEDIUM)
	var camera := Camera3D.new()
	add_child(camera)
	camera.current = true
	if shot == "driver":
		for entry: Array in car._keyed:
			if String(entry[1]).begins_with("halo"):
				(entry[0] as Node3D).visible = false
		for entry: Array in car._merged:
			(entry[0] as Node3D).visible = false
		car.expose_parts()
		var sheet := Image.create_empty(3200, 900, false, Image.FORMAT_RGB8)
		for turn: float in [0.0, 1.9]:
			car._helm.rotation.z = turn
			car._pose_arms()
			# BARE=1: helmet and bodywork off, to judge the suit and harness themselves.
			if OS.get_environment("BARE") == "1":
				car._helmet.visible = false
				for entry: Array in car._keyed:
					if String(entry[1]).begins_with("body_") or String(entry[1]).begins_with("pod_"):
						(entry[0] as Node3D).visible = false
			for i in DRIVER_VIEWS.size():
				var view: Array = DRIVER_VIEWS[i]
				camera.fov = view[3]
				camera.position = view[1]
				camera.look_at(view[2], Vector3.FORWARD if view[0] == "top" else Vector3.UP)
				await _frames(8)
				await RenderingServer.frame_post_draw
				var picture := get_viewport().get_texture().get_image()
				picture.convert(Image.FORMAT_RGB8)
				picture.resize(800, 450)
				sheet.blit_rect(picture, Rect2i(0, 0, 800, 450), Vector2i(i * 800, 0 if turn == 0.0 else 450))
		sheet.save_png(out_dir.path_join("driver_%d.png" % driver))
		print("saved driver_%d" % driver)
		return
	var views := MODEL_VIEWS.duplicate()
	views.append(["tcam", CameraRig.TCAM_EYE, CameraRig.TCAM_EYE + Vector3(0, -tan(deg_to_rad(CameraRig.TCAM_PITCH)), -1.0), CameraRig.TCAM_FOV])
	for view: Array in views:
		camera.fov = view[3]
		camera.position = view[1]
		camera.look_at(view[2], Vector3.FORWARD if view[0] == "top" else Vector3.UP)
		await _frames(8)
		await _capture("model_%d_%s" % [driver, view[0]])
	print("primitives ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))

func _run(track: int, weather: String) -> void:
	if shot == "driver":
		await _model(track)
		get_tree().quit()
		return
	if shot == "model":
		await _model(track)
		get_tree().quit()
		return
	if shot == "hud":
		await _hud(weather)
		get_tree().quit()
		return
	if shot == "gauge":
		await _gauge()
		get_tree().quit()
		return
	if shot == "custom":
		await _custom()
		get_tree().quit()
		return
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
	if shot == "room":
		Net.host(24299)
	var path: String = GameState.SCENES[{"menu": "menu", "garage": "garage", "setup": "setup", "lobby": "lobby", "room": "lobby", "results": "results"}.get(shot, "race")]
	var scene: Node = load(path).instantiate()
	var staged := shot in ["mirror", "lap", "assist", "damage", "pit", "ghost", "corner", "pitentry", "crew", "debris", "troll", "light", "follow", "aerial", "safety", "tour"]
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
	scene.rig.mode = 0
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
	Input.action_press("look_back")
	await _frames(10)
	await _capture(tag + "_tcam_back")
	Input.action_release("look_back")
	scene.rig.cycle()
	await _frames(20)
	await _capture(tag + "_cockpit")
	get_tree().quit()

## Looks at `car` from an offset in its own frame.
func _look(race: Node, car: FormulaCarController, offset: Vector3, height: float = 0.5) -> void:
	race.set_process(false)
	race.rig.set_process(false)
	race.rig.set_physics_process(false)
	var basis := Basis(Vector3.UP, car.yaw)
	race.rig.camera.global_position = car.position + basis * offset
	race.rig.camera.look_at(car.position + Vector3.UP * height)
	race.rig.camera.fov = 55.0

## Sends every other car to the far side of the lap.
func _clear_road(race: Node) -> void:
	var t: TrackGenerator = race.track
	race.hud.show_banner("", 0.0)
	for i in race.cars.size():
		if i != race.local_index:
			var other: FormulaCarController = race.cars[i]
			other.s = fposmod(t.length * 0.5 + i * 7.0, t.length)
			other.idx = t.index_at(other.s)
			other.place(t.point_at(other.s), t.yaw_at(other.s))

## One flat-out lap by the computer, seen from the T-cam.
func _lap(race: Node, tag: String) -> void:
	var t: TrackGenerator = race.track
	var car: FormulaCarController = race.local_car()
	race.hud.visible = false
	race.rig.mode = 1
	var places: Array = range(12).map(func(k: int) -> float: return (k + 0.5) / 12.0)
	if OS.get_environment("LAP") != "":
		places = Array(OS.get_environment("LAP").split(",")).map(func(v: String) -> float: return float(v))
	var knocks: Array = []
	car.impacted.connect(func(into: float, _toward: Vector2) -> void: knocks.append("s %d %.1f m/s" % [int(car.s), into]))
	var sheet: Image = null
	var travelled := 0.0
	var last := car.s
	var next := 0
	var steps := 0
	var top := 0.0
	while next < places.size() and steps < 60 * 400:
		race.sim_step(1.0 / 60.0)
		steps += 1
		travelled += fposmod(car.s - last + t.length * 0.5, t.length) - t.length * 0.5
		last = car.s
		top = maxf(top, car.speed())
		# Counted from the line: the grid stands a few metres short of it.
		if travelled < places[next] * t.length + 10.0:
			continue
		race.rig.set_target(car)
		race.rig.update_camera(1.0)
		await _frames(6)
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		image.resize(640, 360)
		if sheet == null:
			sheet = Image.create_empty(1920, 360 * ceili(places.size() / 3.0), false, image.get_format())
		sheet.blit_rect(image, Rect2i(0, 0, 640, 360), Vector2i((next % 3) * 640, (next / 3) * 360))
		next += 1
	sheet.save_png(out_dir.path_join(tag + "_lap.png"))
	print("saved %s_lap  %.0f s, top %.0f km/h, %d knocks %s" % [tag, steps / 60.0, top * 3.6, knocks.size(), str(knocks.slice(0, 8))])

## The player's car on the racing line at `s`, showing `speed` on the instruments.
func _drive_to(race: Node, s: float, speed: float) -> void:
	var t: TrackGenerator = race.track
	var car: FormulaCarController = race.local_car()
	var lateral := t.line[t.index_at(s)]
	car.s = s
	car.idx = t.index_at(s)
	car.place(t.point_at(s, lateral), t.yaw_at(s))
	car.lateral = lateral
	car.vx = speed

func _staged(race: Node, tag: String) -> void:
	await _frames(20)
	for i in 60 * 14:
		race.sim_step(1.0 / 60.0)
	race.set_physics_process(false)
	var car: FormulaCarController = race.local_car()
	var t: TrackGenerator = race.track
	if shot == "damage":
		var model := car.damage
		model.zones[DamageModel.Zone.FRONT_WING_L] = 0.0
		model.zones[DamageModel.Zone.FRONT_WING_R] = 0.45
		model.zones[DamageModel.Zone.REAR_WING] = 0.55
		model.zones[DamageModel.Zone.WHEEL_FL] = 0.4
		model.zones[DamageModel.Zone.SIDEPOD_R] = 0.35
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
	elif shot == "corner":
		_clear_road(race)
		var corner: Dictionary = t.corners[0]
		for c in t.corners:
			if c["level"] == TrackGenerator.SHARP and c["heavy"]:
				corner = c
				break
		for entry in [["approach", 135.0, 82.0], ["braking", 75.0, 74.0], ["turnin", 12.0, 40.0]]:
			_drive_to(race, fposmod(float(corner["start_s"]) - entry[1], t.length), entry[2])
			await _frames(40)
			await _capture(tag + "_" + entry[0])
	elif shot == "light":
		# Fixed places, so before and after line up: a plain stretch, into the sun, sun behind.
		_clear_road(race)
		race.hud.visible = false
		# LIGHT_TONEMAP=2 or 3 compares Filmic and ACES on the same frames.
		if OS.get_environment("LIGHT_TONEMAP") != "":
			race.env.environment.tonemap_mode = int(OS.get_environment("LIGHT_TONEMAP"))
		var sun: Vector3 = race.env.sun.global_basis.z
		var toward := Vector2(sun.x, sun.z).normalized()
		var best := [-2.0, 0.0]
		var worst := [2.0, 0.0]
		for i in range(0, t.count, 4):
			var ahead := Vector2(t.tangent[i].x, t.tangent[i].z).normalized().dot(toward)
			var s: float = i * t.step
			if ahead > best[0]:
				best = [ahead, s]
			if ahead < worst[0]:
				worst = [ahead, s]
		for entry in [["stretch", 120.0], ["into_sun", best[1]], ["sun_behind", worst[1]], ["woods", t.length * 0.62]]:
			_drive_to(race, entry[1], 60.0)
			for view in [["tcam", 1], ["chase", 0]]:
				race.rig.mode = view[1]
				race.rig.set_process(true)
				await _frames(60)
				await _capture("%s_%s_%s" % [tag, entry[0], view[0]])
		_drive_to(race, 150.0, 0.0)
		_look(race, car, Vector3(-4.2, 1.5, -4.6), 0.4)
		await _frames(30)
		await _capture(tag + "_car")
		_look(race, car, Vector3(-9.0, 7.0, 16.0), 1.0)
		await _frames(30)
		await _capture(tag + "_wide")
		# Still close-ups of the surfaces: a braking zone from above, and the verge.
		Settings.gfx["motion_blur"] = false
		Settings.graphics_changed.emit()
		var line := RacingLineRenderer.new()
		line.plan(race.track)
		var zone := 100.0
		while zone < race.track.length - 100.0 and line.braking_at(zone) < 0.99:
			zone += 4.0
		line.free()
		race.guide.visible = false
		race.rig._blur_rect.visible = false
		car.place(race.track.point_at(zone + 300.0), race.track.yaw_at(zone + 300.0))
		var camera: Camera3D = race.rig.camera
		camera.fov = 62.0
		for entry in [["_ground", -12.0, 0.0, 6.0, 14.0, 0.0], ["_verge", -2.0, 5.0, 0.7, 6.0, 9.0]]:
			camera.global_position = race.track.point_at(zone + entry[1], entry[2]) + Vector3.UP * entry[3]
			camera.look_at(race.track.point_at(zone + entry[4], entry[5]))
			await _frames(30)
			await _capture(tag + entry[0])
		var bridge: Node = race.track.find_child("Bridge", true, false)
		if bridge != null:
			var deck: AABB = bridge.get_meta("deck")
			var i: int = race.track.nearest_index(deck.get_center(), -1)
			camera.global_position = race.track.point_at(i * race.track.step - 45.0) + Vector3.UP * 2.0
			camera.look_at(race.track.point_at(i * race.track.step) + Vector3.UP * 3.0)
			await _frames(30)
			await _capture(tag + "_bridge")
	elif shot == "follow":
		_clear_road(race)
		race.hud.visible = false
		# GLOW=0 additive, 1 screen, 2 softlight, on the same frames.
		if OS.get_environment("GLOW") != "":
			race.env.environment.glow_blend_mode = int(OS.get_environment("GLOW"))
		if OS.get_environment("GUIDE") == "0":
			race.guide.visible = false
		var leader: FormulaCarController = race.cars[(race.local_index + 1) % race.cars.size()]
		var mine := 80.0
		for entry in [["near", 9.0, 1], ["far", 28.0, 1], ["chase", 14.0, 0], ["slow", 9.0, 1], ["side", 9.0, 0]]:
			var pace := 17.0 if entry[0] == "slow" else 70.0
			race.rig.mode = entry[2]
			race.rig.set_process(true)
			# Both move for long enough that the cloud is fully formed.
			var until := Time.get_ticks_msec() + 2200
			while Time.get_ticks_msec() < until:
				mine = fposmod(mine + pace * get_process_delta_time(), t.length)
				_drive_to(race, mine, pace)
				leader.s = fposmod(mine + entry[1], t.length)
				leader.idx = t.index_at(leader.s)
				var lane := t.line[leader.idx]
				leader.place(t.point_at(leader.s, lane), t.yaw_at(leader.s))
				leader.lateral = lane
				leader.vx = pace
				leader.wetness = car.wetness
				leader.ghost = false
				car.ghost = false
				if entry[0] == "side":
					# The race keeps running, or the spray would stop being updated.
					race.rig.set_process(false)
					race.rig.camera.global_position = leader.position + Basis(Vector3.UP, leader.yaw) * Vector3(-13.0, 3.0, 7.0)
					race.rig.camera.look_at(leader.position + Basis(Vector3.UP, leader.yaw) * Vector3(0.0, 0.6, 4.0))
				await get_tree().process_frame
			await _capture("%s_%s" % [tag, entry[0]])
	elif shot == "pitentry":
		_clear_road(race)
		car.pit_request = true
		for entry in [[150.0, 35.0], [70.0, 70.0], [12.0, 30.0]]:
			var metres: float = entry[0]
			_drive_to(race, fposmod(t.pit_start - metres, t.length), entry[1])
			await _frames(40)
			await _capture(tag + "_%dm" % int(metres))
		# The road paint seen from above the approach.
		race.set_process(false)
		var from := t.point_at(t.pit_s(t.length - 80.0))
		race.rig.camera.global_position = from + Vector3.UP * 26.0
		race.rig.camera.look_at(t.point_at(t.pit_s(t.length - 48.0), t.pit_side * 3.0))
		await _frames(5)
		await _capture(tag + "_paint")
		# The mouth and the exit road from high up.
		for view in [["mouth", TrackGenerator.PIT_TAPER * 0.6], ["exit", TrackGenerator.PIT_LENGTH - TrackGenerator.PIT_EXIT_TAPER]]:
			var u: float = view[1]
			race.rig.camera.global_position = t.point_at(t.pit_s(u - 55.0), t.pit_lateral(-4.0)) + Vector3.UP * 34.0
			race.rig.camera.look_at(t.point_at(t.pit_s(u + 10.0), t.pit_lateral(2.0)))
			await _frames(5)
			await _capture(tag + "_" + view[0])
	elif shot == "aerial":
		race.set_process(false)
		race.rig.set_process(false)
		race.hud.visible = false
		var camera: Camera3D = race.rig.camera
		camera.far = 20000.0
		var mid := t.bounds.get_center()
		var span := maxf(t.bounds.size.x * 0.62, t.bounds.size.z * 1.08)
		camera.fov = 50.0
		# A little off vertical, so "up" on the picture is north (-z).
		camera.global_position = mid + Vector3(0, span * 1.05, span * 0.12)
		camera.look_at(mid, Vector3.FORWARD)
		await _frames(30)
		await _capture(tag + "_plan")
		for k in 3:
			var s := t.length * (0.05 + 0.33 * k)
			camera.fov = 60.0
			camera.global_position = t.point_at(s, 0.0) + Vector3.UP * 55.0 - t.tangent[t.index_at(s)] * 110.0
			camera.look_at(t.point_at(s + 90.0))
			await _frames(20)
			await _capture(tag + "_air%d" % k)
	elif shot == "assist":
		_clear_road(race)
		race.ghosts.rule = SmartGhostDirector.Rule.FULL
		_drive_to(race, 300.0, 0.0)
		car.place(t.point_at(300.0, t.half_width + 3.0), t.yaw_at(300.0))
		car.stop()
		var near: FormulaCarController = race.cars[(race.local_index + 1) % race.cars.size()]
		near.place(t.point_at(306.0, t.half_width + 2.0), t.yaw_at(306.0))
		near.stop()
		race.set_physics_process(false)
		race.driver_input.using_pad = true
		race.hud.race_menu(0, 0)
		Input.action_press("reset_car")
		for i in 55:
			race._update_reset_button(1.0 / 60.0)
		for i in 30:
			race._process(1.0 / 60.0)
		await _frames(6)
		await _capture(tag)
		Input.action_release("reset_car")
	elif shot == "crew":
		_clear_road(race)
		var at: Transform3D = race.box_transform(car)
		var s: float = t.pit_s(race.pit.box_u(car, race.cars))
		car.s = s
		car.idx = t.index_at(s)
		car.place(at.origin, t.yaw_at(s))
		car.lateral = t.pit_lateral(TrackGenerator.PIT_BOX_OFFSET)
		car.stop()
		car.next_compound = TireSet.Compound.SOFT
		car.pit_state = PitSystem.State.SERVICE
		car.pit_timer = 8.0
		await _frames(2)
		await get_tree().create_timer(1.1).timeout
		_look(race, car, Vector3(t.pit_side * -4.6, 2.6, -5.6), 0.6)
		await _frames(3)
		await _capture(tag + "_front")
		await get_tree().create_timer(1.6).timeout
		_look(race, car, Vector3(t.pit_side * -3.0, 4.6, 6.6), 0.4)
		await _frames(3)
		await _capture(tag + "_rear")
		var crew: PitCrewDuo = race._crews[race.local_index]
		# Both characters up close.
		race.rig.camera.global_position = crew.boss.global_position + crew.global_basis * Vector3(t.pit_side * -2.6, 1.5, -2.6)
		race.rig.camera.look_at(crew.boss.global_position + Vector3.UP * 0.7)
		race.rig.camera.fov = 45.0
		await _frames(3)
		await _capture(tag + "_boss")
		race.rig.camera.global_position = crew.helper.global_position + crew.helper.global_basis * Vector3(1.6, 1.4, -2.4)
		race.rig.camera.look_at(crew.helper.global_position + Vector3.UP * 0.6)
		await _frames(3)
		await _capture(tag + "_helper")
	elif shot == "troll":
		# A 200 km/h rammer with no brakes: the game, not this script, must ghost it.
		_clear_road(race)
		race.director.race_time = 60.0
		var s := 140.0
		var slow: FormulaCarController = race.cars[(race.local_index + 1) % race.cars.size()]
		var lane := t.line[t.index_at(s)]
		slow.idx = t.index_at(s)
		slow.s = s
		slow.place(t.point_at(s, lane), t.yaw_at(s))
		slow.ghost = false
		slow.vx = 8.0
		_drive_to(race, s - 40.0, 62.0)
		car.ghost = false
		car.brake = 0.0
		for i in 60:
			race.ghosts.update(race.cars, 1.0 / 60.0, true, 60.0)
			if car.ghost:
				break
			car.step(1.0 / 60.0)
		print("rammer ghosted by the director: ", car.ghost, ", car ahead still solid: ", not slow.ghost, ", gap ", snappedf(car.position.distance_to(slow.position), 0.1))
		car.visual.set_ghost(car.ghost)
		_look(race, car, Vector3(-4.5, 2.4, 6.0), 0.3)
		race.rig.camera.look_at(car.position.lerp(slow.position, 0.4) + Vector3.UP * 0.3)
		race.set_process(true)
		await _frames(2)
		race.set_process(false)
		_look(race, car, Vector3(-4.5, 2.4, 6.0), 0.3)
		race.rig.camera.look_at(car.position.lerp(slow.position, 0.4) + Vector3.UP * 0.3)
		await _frames(3)
		await _capture(tag + "_rammer")
	elif shot == "tour":
		_clear_road(race)
		race.hud.visible = false
		race.rig.mode = 1
		var stops := [0.02, 0.09, 0.19, 0.255, 0.385, 0.47, 0.585, 0.64, 0.78, 0.89]
		if OS.get_environment("TOUR") != "":
			stops = Array(OS.get_environment("TOUR").split(",")).map(func(v: String) -> float: return float(v))
		for k in stops.size():
			var s: float = t.length * stops[k]
			_drive_to(race, s, 40.0)
			race.rig.set_target(car)
			race.rig.update_camera(1.0)
			await _frames(50)
			await _capture(tag + "_%02d" % k)
		print("fps ", Engine.get_frames_per_second(), " primitives ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	elif shot == "mirror":
		if OS.get_environment("HUD_SIZE") != "":
			var wanted := OS.get_environment("HUD_SIZE").split("x")
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(Vector2i(int(wanted[0]), int(wanted[1])))
		_clear_road(race)
		var at := t.length * (float(OS.get_environment("MIRROR_AT")) if OS.get_environment("MIRROR_AT") != "" else 0.02)
		_drive_to(race, at, 70.0)
		var others: Array = range(race.cars.size()).filter(func(i: int) -> bool: return i != race.local_index)
		# One 9 m back on the left, one 22 m back on the right.
		for entry: Array in [[others[0], 9.0, -3.0], [others[1], 22.0, 3.2]]:
			var other: FormulaCarController = race.cars[entry[0]]
			var s: float = fposmod(at - entry[1], t.length)
			other.s = s
			other.idx = t.index_at(s)
			other.place(t.point_at(s, entry[2]), t.yaw_at(s))
			other.lateral = entry[2]
		race.rig.set_target(car)
		race.rig.mode = int(OS.get_environment("CAM")) if OS.get_environment("CAM") != "" else 1
		race.rig.update_camera(1.0)
		race.hud.show_banner("", 0.0)
		# The computer driver's own tyre choice has just opened the pit card.
		race.hud._pit._show_time = 0.0
		race.hud._pit._last = ""
		await _frames(90)
		await _capture(tag + "_mirror" + OS.get_environment("CAM"))
	elif shot == "lap":
		await _lap(race, tag)
	elif shot == "safety":
		_clear_road(race)
		_drive_to(race, 160.0, 45.0)
		var pace: RaceControl.Pace = race.control.safety_car
		race.control.phase = RaceControl.Phase.SC
		race.control.flags = [1, 1, 1]
		pace.active = true
		pace.leading = true
		pace.lights = true
		pace.s = 178.0
		pace.lateral = t.line[t.index_at(178.0)]
		for i in 40:
			race._pace_car.show_state(t, pace, 1.0 / 60.0)
			race._panels.show_state(race.control.flags, race.control.phase, 1.0 / 60.0)
		race.hud.race_control("sc_out", -1, 0.0)
		await _frames(40)
		await _capture(tag + "_chase")
		race.set_process(false)
		race.rig.set_process(false)
		race.rig.set_physics_process(false)
		var at: Vector3 = race._pace_car.global_position
		var basis := Basis(Vector3.UP, t.yaw_at(pace.s))
		for view: Array in [["_front", Vector3(-3.2, 1.5, -5.6)], ["_rear", Vector3(3.0, 1.9, 5.4)], ["_side", Vector3(-6.2, 1.1, 0.0)]]:
			race.rig.camera.global_position = at + basis * view[1]
			race.rig.camera.look_at(at + Vector3.UP * 0.6)
			race.rig.camera.fov = 48.0
			await _frames(4)
			await _capture(tag + view[0])
		var board: Node3D = race._panels.get_child(0)
		# The lamps blink: catch them lit.
		race._panels._clock = 0.0
		race._panels.show_state(race.control.flags, race.control.phase, 0.0)
		race.rig.camera.global_position = board.global_position + board.global_basis * Vector3(0.0, 2.0, 9.0)
		race.rig.camera.look_at(board.global_position + Vector3.UP * 1.8)
		await _frames(4)
		await _capture(tag + "_panel")
	elif shot == "debris":
		_clear_road(race)
		var s := 120.0
		var other: FormulaCarController = race.cars[(race.local_index + 1) % race.cars.size()]
		var lane := t.line[t.index_at(s)]
		other.idx = t.index_at(s)
		other.place(t.point_at(s, lane), t.yaw_at(s))
		other.vx = 20.0
		race.track_debris.clear()
		other.damage.repair()
		other.damage.tick(1.0)
		other.damage.impact(22.0, Vector2(-0.1, 1.0), DamageModel.Mode.STANDARD, false)
		other.place(t.point_at(s + 60.0, 4.0), t.yaw_at(s))
		await get_tree().create_timer(2.5).timeout
		var piece := 0
		for i in TrackDebrisManager.MAX:
			var slot: Dictionary = race.track_debris.slots[i]
			if slot["active"] and slot["zone"] == DamageModel.Zone.FRONT_WING_L:
				piece = i
		var wing: Vector3 = race.track_debris.position_of(piece)
		var at := t.progress_of(wing, t.nearest_index(wing, -1))
		_drive_to(race, fposmod(at - 9.0, t.length), 0.0)
		car.brake = 1.0
		car.vx = 75.0
		await _frames(100)
		# From just past the fallen part, looking back at the car bearing down on it.
		race.set_process(false)
		wing = race.track_debris.position_of(piece)
		var ahead := car.forward()
		race.rig.camera.global_position = wing + ahead * 4.0 + car.side() * 2.2 + Vector3.UP * 1.5
		race.rig.camera.look_at(wing.lerp(car.position, 0.3) + Vector3.UP * 0.2)
		race.rig.camera.fov = 55.0
		await _frames(5)
		await _capture(tag + "_wing")
		race.set_process(true)
		car.brake = 1.0
		car.vx = 75.0
		await _frames(30)
		_look(race, car, Vector3(-2.6, 0.55, -2.9), 0.35)
		race.rig.camera.fov = 40.0
		await _frames(3)
		await _capture(tag + "_brakes")
		# Upside down on the halo.
		car.vx = 0.0
		car.launch(2.0, 0.0, 0.0, 0.0)
		car.air_roll = PI * 0.93
		for i in 30:
			car.step(1.0 / 60.0)
		_look(race, car, Vector3(-5.0, 1.8, -4.0), 0.4)
		await _frames(5)
		await _capture(tag + "_roll")
		race.rig.mode = 2
		car.reset_to_track()
		car.rpm = 13500.0
		race.rig.set_process(true)
		race.set_process(true)
		car.visual.update_visual(0.016, 20.0, 0.12, false, false, car)
		await _frames(20)
		await _capture(tag + "_cockpit")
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
