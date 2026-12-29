extends Node3D
## Paddock garage: every car and driver on a rotating turntable.

var _showroom: Showroom
var _root: Control
var _info: VBoxContainer
var _current := 0
var _drivers: PanelContainer
var _customizer: Customizer
var _customize_button: Button

func _ready() -> void:
	_current = Settings.driver_index
	_showroom = Showroom.new()
	add_child(_showroom)
	_showroom.frame(Vector3(7.4, 2.6, -7.4), Vector3(0.9, 0.2, 0.9))
	_root = UiKit.screen(self)

	var grid := GridContainer.new()
	grid.columns = 2
	for i in RosterData.DRIVERS.size():
		var d := RosterData.driver(i)
		var b := UiKit.button("#%d %s" % [d["number"], d["name"]], _select.bind(i), 215)
		b.custom_minimum_size.y = 36
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_stylebox_override("normal", UiKit.box(Color(0.09, 0.1, 0.13, 0.94), 3, 8, RosterData.team_of(i)["primary"]))
		grid.add_child(b)
	var left := UiKit.panel(12)
	left.add_child(grid)
	_root.add_child(left)
	UiKit.place(left, Control.PRESET_CENTER_LEFT, 20)
	_drivers = left

	var right := UiKit.panel(20)
	_info = UiKit.vbox(8)
	right.add_child(_info)
	_root.add_child(right)
	UiKit.place(right, Control.PRESET_TOP_RIGHT, 20)

	var back := UiKit.button(Loc.t("back"), func() -> void: GameState.goto("menu"), 200, true)
	_root.add_child(back)
	UiKit.place(back, Control.PRESET_BOTTOM_RIGHT, 24)
	_customize_button = UiKit.button(Loc.t("customize"), toggle_customizer, 300, true)
	_root.add_child(_customize_button)
	UiKit.place(_customize_button, Control.PRESET_CENTER_BOTTOM, 24)
	_select(_current)
	(_root.get_node("Pad") as PadFocus).back = _back
	(grid.get_child(_current) as Button).grab_focus.call_deferred()

func _back() -> void:
	if _customizer != null:
		toggle_customizer()
	else:
		GameState.goto("menu")

## Swaps the driver list for the design panel and back.
func toggle_customizer() -> void:
	if _customizer == null:
		_customizer = Customizer.new()
		_customizer.setup(_current)
		_customizer.changed.connect(func() -> void: _showroom.show_car(_current))
		_root.add_child(_customizer)
		UiKit.place(_customizer, Control.PRESET_CENTER_LEFT, 20)
		_drivers.visible = false
		_customize_button.text = Loc.t("choose_driver")
		PadFocus.focus_first(_customizer)
	else:
		_customizer.queue_free()
		_customizer = null
		_drivers.visible = true
		_customize_button.text = Loc.t("customize")
		_customize_button.grab_focus()

func _select(index: int) -> void:
	_current = index
	Settings.driver_index = index
	GameState.local_driver = index
	Settings.save_settings()
	_showroom.show_car(index)
	for c in _info.get_children():
		c.queue_free()
	var d := RosterData.driver(index)
	var team := RosterData.team_of(index)
	_info.add_child(UiKit.label("#%d" % (Settings.custom_car["number"] if Settings.custom_car["custom"] and Settings.custom_car["number"] > 0 else d["number"]), 56, (team["primary"] as Color).lightened(0.25)))
	_info.add_child(UiKit.label(d["name"], 30))
	_info.add_child(UiKit.label("%s: %s" % [Loc.t("team"), team["name"]], 20, UiKit.DIM))
	_info.add_child(UiKit.label(Loc.t("performance"), 16, UiKit.DIM))
	_info.add_child(_bar(inverse_lerp(0.96, 1.004, team["perf"])))
	_info.add_child(UiKit.label(Loc.t("driver"), 16, UiKit.DIM))
	_info.add_child(_bar(inverse_lerp(0.92, 1.0, d["skill"])))
	_info.add_child(UiKit.label("✓ " + Loc.t("selected"), 18, Color(0.3, 1.0, 0.5)))

func _bar(value: float) -> ProgressBar:
	var p := ProgressBar.new()
	p.custom_minimum_size = Vector2(280, 14)
	p.show_percentage = false
	p.max_value = 1.0
	p.value = clampf(value, 0.05, 1.0)
	p.add_theme_stylebox_override("fill", UiKit.box(UiKit.RED, 3, 0))
	return p
