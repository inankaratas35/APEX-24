extends Node3D
## Solo race configuration.

var _showroom: Showroom

func _ready() -> void:
	_showroom = Showroom.new()
	add_child(_showroom)
	_showroom.show_car(Settings.driver_index)
	_showroom.frame(Vector3(7.6, 2.6, -7.0), Vector3(-2.4, 0.3, 0.4))
	var root := UiKit.screen(self)
	var panel := UiKit.panel(26)
	var v := UiKit.vbox(10)
	panel.add_child(v)
	root.add_child(panel)
	v.add_child(UiKit.label(Loc.t("solo"), 34))
	RaceOptions.build(v, func(key: String, value: Variant) -> void: GameState.config[key] = value, true)
	var names: Array = []
	for i in RosterData.DRIVERS.size():
		names.append("#%d %s — %s" % [RosterData.driver(i)["number"], RosterData.driver(i)["name"], RosterData.team_of(i)["name"]])
	v.add_child(UiKit.row(Loc.t("driver"), UiKit.option(names, Settings.driver_index, func(i: int) -> void:
		Settings.driver_index = i
		Settings.save_settings()
		_showroom.show_car(i))))
	v.add_child(UiKit.button(Loc.t("start"), func() -> void: GameState.start_solo(Settings.driver_index), 360, true))
	v.add_child(UiKit.button(Loc.t("back"), func() -> void: GameState.goto("menu"), 360))
	v.add_child(UiKit.note(Loc.t("controls"), 480, 12))
	(root.get_node("Pad") as PadFocus).back = func() -> void: GameState.goto("menu")
	PadFocus.wire_column.call_deferred(panel)
	PadFocus.focus_first.call_deferred(panel)
	UiKit.place(panel, Control.PRESET_CENTER_LEFT, 40)
