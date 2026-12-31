extends Node3D
## 3D podium for the top three plus the full 24-driver classification.

func _ready() -> void:
	var showroom := Showroom.new()
	add_child(showroom)
	showroom.spin_speed = 0.0
	var results: Array = GameState.results
	# Winner in the middle and highest, second to the left of the picture, third to the right.
	var spots := [Vector3(0, 1.4, 0), Vector3(4.2, 0.95, 0.4), Vector3(-4.2, 0.6, 0.4)]
	var metals := [Color(0.90, 0.70, 0.22), Color(0.74, 0.77, 0.82), Color(0.72, 0.45, 0.24)]
	(showroom.get_node("Disc") as Node3D).visible = false
	for i in mini(3, results.size()):
		var at: Vector3 = spots[i]
		var step := RoadBuilderBox.add(self, Vector3(at.x, at.y * 0.5 - 0.05, at.z), Vector3(3.7, at.y + 0.1, 6.0), RoadBuilder.flat_material(Color(0.07, 0.08, 0.11), 0.35, 0.5))
		step.name = "Step%d" % (i + 1)
		RoadBuilderBox.add(self, Vector3(at.x, at.y + 0.02, at.z), Vector3(3.8, 0.08, 6.1), RoadBuilder.flat_material(metals[i], 0.25, 0.85))
		var number := Label3D.new()
		number.name = "Number%d" % (i + 1)
		number.text = str(i + 1)
		number.font = UiKit.font()
		number.font_size = 256
		number.pixel_size = 0.0021 + 0.0007 * (3 - i)
		number.modulate = metals[i]
		number.outline_size = 0
		number.position = Vector3(at.x, at.y * 0.5, at.z - 3.02)
		number.rotation.y = PI
		add_child(number)
		var car := CarVisual.new()
		add_child(car)
		car.setup(results[i]["driver"], GameState.design_of(results[i]["driver"]))
		car.position = at + Vector3(0, 0.06, 0)
		car.rotation.y = 0.25
		var name_tag := Label3D.new()
		name_tag.text = "%s\n%s" % [RosterData.driver(results[i]["driver"])["name"], RosterData.team_of(results[i]["driver"])["name"]]
		name_tag.font = UiKit.font()
		name_tag.font_size = 72
		name_tag.pixel_size = 0.0045
		name_tag.outline_size = 16
		name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		name_tag.position = at + Vector3(0, 2.25, 0)
		add_child(name_tag)
	var title := Label3D.new()
	title.text = String(TracksData.TRACKS[clampi(int(GameState.config.get("track", 0)), 0, TracksData.TRACKS.size() - 1)]["name"])
	title.font = UiKit.font()
	title.font_size = 200
	title.pixel_size = 0.006
	title.modulate = Color(0.85, 0.88, 0.95, 0.9)
	title.position = Vector3(0.0, 6.4, 7.0)
	title.rotation.y = PI
	add_child(title)
	add_child(_confetti())
	showroom.frame(Vector3(-3.2, 4.6, -18.5), Vector3(-3.4, 1.7, 0))

	var root := UiKit.screen(self)
	var panel := UiKit.panel(14)
	var v := UiKit.vbox(2)
	panel.add_child(v)
	v.add_child(UiKit.label(Loc.t("results"), 28))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 0)
	for key in ["pos", "driver", "total_time", "best_lap"]:
		grid.add_child(UiKit.label(Loc.t(key), 15, UiKit.DIM))
	var winner_time: float = results[0]["time"] if not results.is_empty() else 0.0
	for i in results.size():
		var r: Dictionary = results[i]
		var mine: bool = int(r["driver"]) == GameState.local_driver
		var color := Color(1.0, 0.85, 0.2) if mine else Color.WHITE
		var total := "--"
		if r.get("dnf", false):
			total = Loc.t("dnf")
		if r["finished"]:
			total = RaceDirector.format_time(r["time"]) if i == 0 else "+%.3f" % (float(r["time"]) - winner_time)
		for text in [str(i + 1), RosterData.driver(r["driver"])["name"], total, RaceDirector.format_time(r["best"])]:
			grid.add_child(UiKit.label(text, 15, color))
	v.add_child(grid)
	var buttons := UiKit.hbox(8)
	if Net.mode == Net.Mode.HOST:
		buttons.add_child(UiKit.button(Loc.t("to_lobby"), Net.return_to_lobby, 220, true))
	elif Net.mode == Net.Mode.OFFLINE:
		buttons.add_child(UiKit.button(Loc.t("next_race"), func() -> void:
			GameState.config["track"] = (int(GameState.config["track"]) + 1) % TracksData.TRACKS.size()
			GameState.start_solo(GameState.local_driver), 220, true))
	buttons.add_child(UiKit.button(Loc.t("main_menu"), func() -> void:
		Net.leave()
		GameState.goto("menu"), 200))
	v.add_child(buttons)
	PadFocus.focus_first.call_deferred(buttons)
	root.add_child(panel)
	UiKit.place(panel, Control.PRESET_CENTER_RIGHT, 16)

## Paper in the colours of the three steps, already in the air when the screen opens.
func _confetti() -> CPUParticles3D:
	var paper := CPUParticles3D.new()
	paper.name = "Confetti"
	var sheet := QuadMesh.new()
	sheet.size = Vector2(0.09, 0.15)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.vertex_color_use_as_albedo = true
	sheet.material = look
	paper.mesh = sheet
	paper.amount = 320
	paper.lifetime = 8.0
	paper.preprocess = 6.0
	paper.position = Vector3(0, 9.0, 0)
	paper.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	paper.emission_box_extents = Vector3(8.0, 0.5, 4.0)
	paper.direction = Vector3.DOWN
	paper.spread = 35.0
	paper.initial_velocity_min = 0.2
	paper.initial_velocity_max = 1.0
	paper.gravity = Vector3(0, -0.7, 0)
	paper.damping_min = 0.1
	paper.damping_max = 0.4
	paper.particle_flag_rotate_y = true
	paper.angle_min = -180.0
	paper.angle_max = 180.0
	paper.angular_velocity_min = -220.0
	paper.angular_velocity_max = 220.0
	var colours := Gradient.new()
	colours.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	colours.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75])
	colours.colors = PackedColorArray([Color(1.0, 0.82, 0.2), Color(0.95, 0.15, 0.18), Color(0.95, 0.96, 1.0), Color(0.2, 0.6, 1.0)])
	paper.color_initial_ramp = colours
	return paper
