extends Node3D
## 3D podium for the top three plus the full 24-driver classification.

func _ready() -> void:
	var showroom := Showroom.new()
	add_child(showroom)
	showroom.spin_speed = 0.0
	var results: Array = GameState.results
	var spots := [[Vector3(0, 1.0, 0), 1.0], [Vector3(-4.2, 0.6, 1.0), 0.6], [Vector3(4.2, 0.35, 1.0), 0.35]]
	for i in mini(3, results.size()):
		var at: Vector3 = spots[i][0]
		RoadBuilderBox.add(self, Vector3(at.x, at.y * 0.5, at.z), Vector3(3.0, at.y, 6.4), RoadBuilder.flat_material([Color(0.9, 0.7, 0.2), Color(0.75, 0.77, 0.8), Color(0.7, 0.45, 0.25)][i], 0.25, 0.8))
		var car := CarVisual.new()
		add_child(car)
		car.setup(results[i]["driver"], GameState.design_of(results[i]["driver"]))
		car.position = at
		car.rotation.y = 0.35
		var name_tag := Label3D.new()
		name_tag.text = "%d. %s" % [i + 1, RosterData.driver(results[i]["driver"])["name"]]
		name_tag.font_size = 96
		name_tag.pixel_size = 0.0045
		name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		name_tag.position = at + Vector3(0, 2.0, 0)
		add_child(name_tag)
	showroom.frame(Vector3(-4.0, 4.4, -15.5), Vector3(-4.2, 0.8, 0))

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
