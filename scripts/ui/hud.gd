extends CanvasLayer
## Broadcast-style heads-up display.

var race: Node
var _pos: Label
var _lap: Label
var _times: Label
var _speed: Label
var _gear: Label
var _leds: Array[ColorRect] = []
var _ers: ProgressBar
var _drs: Label
var _box_hint: Label
var _tower: PanelContainer
var _tower_rows: Array[Label] = []
var _codes: Array[String] = []       # per car, fixed for the race
var _colours: Array[Color] = []
var _map: Minimap
var _damage: DamageWidget
var _tyre: TyreWidget
var _pit: PitPanel
var _turn: TurnIndicator
var _lights: HBoxContainer
var _lamps: Array[Panel] = []
var _banner: Label
var _banner_time := 0.0
var _tower_clock := 0.0

func setup(race_node: Node) -> void:
	race = race_node
	layer = 2
	_codes.clear()
	_colours.clear()
	for car: FormulaCarController in race.cars:
		_codes.append(GameState.code_of(car.driver_index))
		_colours.append(GameState.colour_of(car.driver_index).lerp(Color.WHITE, 0.55))
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var left := UiKit.panel(16)
	var lv := UiKit.vbox(0)
	left.add_child(lv)
	_pos = UiKit.label("P1", 72)
	_lap = UiKit.label("", 28)
	_times = UiKit.label("", 16, UiKit.DIM)
	for l in [_pos, _lap, _times]:
		lv.add_child(l)
	left.custom_minimum_size.x = 210
	root.add_child(left)
	UiKit.place(left, Control.PRESET_BOTTOM_LEFT, 22)

	var right := UiKit.panel(16)
	var rv := UiKit.vbox(5)
	right.add_child(rv)
	var leds := UiKit.hbox(3)
	for i in 15:
		var led := ColorRect.new()
		led.custom_minimum_size = Vector2(17, 10)
		leds.add_child(led)
		_leds.append(led)
	rv.add_child(leds)
	var row := UiKit.hbox(16)
	_speed = UiKit.label("0", 68)
	_speed.custom_minimum_size.x = 150
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_speed)
	row.add_child(UiKit.label("km/h", 16, UiKit.DIM))
	_gear = UiKit.label("1", 68, Color(1.0, 0.82, 0.1))
	row.add_child(_gear)
	rv.add_child(row)
	_ers = ProgressBar.new()
	_ers.max_value = 1.0
	_ers.show_percentage = false
	_ers.custom_minimum_size = Vector2(296, 12)
	_ers.add_theme_stylebox_override("fill", UiKit.box(Color(0.1, 0.85, 1.0), 2, 0))
	rv.add_child(UiKit.label("ERS", 13, UiKit.DIM))
	rv.add_child(_ers)
	_drs = UiKit.label("DRS", 22, UiKit.DIM)
	rv.add_child(_drs)
	_tyre = TyreWidget.new()
	_tyre.setup(race.local_car())
	rv.add_child(_tyre)
	_box_hint = UiKit.label("", 14, Color(1.0, 0.82, 0.1))
	rv.add_child(_box_hint)
	root.add_child(right)
	UiKit.place(right, Control.PRESET_BOTTOM_RIGHT, 22)

	_tower = UiKit.panel(8)
	var tv := UiKit.vbox(0)
	_tower.add_child(tv)
	for i in race.cars.size():
		var l := UiKit.label("", 13)
		l.custom_minimum_size.x = 150
		tv.add_child(l)
		_tower_rows.append(l)
	root.add_child(_tower)
	UiKit.place(_tower, Control.PRESET_TOP_LEFT, 14)

	_damage = DamageWidget.new()
	_damage.setup(race.local_car())
	root.add_child(_damage)
	UiKit.place(_damage, Control.PRESET_CENTER_RIGHT, 18)
	_damage.visible = race.damage_mode != DamageModel.Mode.OFF

	_pit = PitPanel.new()
	_pit.setup(race)
	root.add_child(_pit)
	UiKit.place(_pit, Control.PRESET_CENTER_BOTTOM, 22)

	_turn = TurnIndicator.new()
	_turn.setup(race)
	root.add_child(_turn)
	UiKit.place(_turn, Control.PRESET_CENTER_TOP, 24)

	_map = Minimap.new()
	_map.setup(race.track, race.cars, race.local_index)
	root.add_child(_map)
	UiKit.place(_map, Control.PRESET_TOP_RIGHT, 14)

	_lights = UiKit.hbox(14)
	for i in 5:
		var lamp := Panel.new()
		lamp.custom_minimum_size = Vector2(58, 58)
		_lights.add_child(lamp)
		_lamps.append(lamp)
	root.add_child(_lights)
	UiKit.place(_lights, Control.PRESET_CENTER_TOP, 90)
	set_lights(0)
	_lights.visible = false

	_banner = UiKit.label("", 54)
	_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_banner.add_theme_constant_override("outline_size", 12)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_banner)
	UiKit.place(_banner, Control.PRESET_CENTER_TOP, 190)
	show_banner(String(race.track.data["name"]), 4.0)
	race.director.lap_completed.connect(_on_lap)

## Short name of the gamepad button bound to an action.
static func pad_key(action: String) -> String:
	const NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "BACK",
		JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_RIGHT: "D-Pad →"}
	for button: int in Settings.pad_layout().get(action, []):
		return NAMES.get(button, "?")
	return "-"

func crew_says(text: String, seconds: float) -> void:
	_pit.say(text, seconds)

## The race engineer on the radio.
func radio_call(text: String, box: bool) -> void:
	_pit.radio_call(text, box)

func toggle_pit_menu() -> void:
	_pit.pinned = not _pit.pinned

func set_lights(n: int) -> void:
	_lights.visible = true
	for i in 5:
		_lamps[i].add_theme_stylebox_override("panel", UiKit.box(Color(1.0, 0.05, 0.03) if i < n else Color(0.08, 0.02, 0.02, 0.9), 29, 0))

func lights_out() -> void:
	_lights.visible = false

func toggle_tower() -> void:
	_tower.visible = not _tower.visible

func show_banner(text: String, seconds: float) -> void:
	_banner.text = text
	_banner_time = seconds

func _on_lap(i: int, lap_time: float) -> void:
	if i != race.local_index:
		return
	var left: int = race.director.total_laps - int(race.director.info[i]["completed"])
	if left == 1:
		show_banner(Loc.t("final_lap"), 3.0)
	elif left > 1:
		show_banner(RaceDirector.format_time(lap_time), 2.5)

func refresh(delta: float) -> void:
	var director: RaceDirector = race.director
	var me: FormulaCarController = race.local_car()
	var order: Array = director.order()
	var place := order.find(race.local_index) + 1
	var d: Dictionary = director.info[race.local_index]
	_pos.text = "P%d" % place
	_lap.text = "%s %d/%d" % [Loc.t("lap"), director.current_lap(race.local_index), director.total_laps]
	var current := maxf(director.race_time - float(d["lap_start"]), 0.0)
	_times.text = "%s\n%s: %s\nS1 %.1f  S2 %.1f  S3 %.1f" % [RaceDirector.format_time(current), Loc.t("best_lap"), RaceDirector.format_time(d["best"]), d["sectors"][0], d["sectors"][1], d["sectors"][2]]
	_speed.text = str(int(round(me.speed_kmh())))
	_gear.text = "R" if me.vx < -0.5 else str(me.gear)
	var lit := int(clampf((me.rpm - 10200.0) / 4600.0, 0.0, 1.0) * 15.0)
	for i in 15:
		var on := Color(0.1, 1.0, 0.3) if i < 5 else (Color(1.0, 0.1, 0.1) if i < 10 else Color(0.35, 0.35, 1.0))
		_leds[i].color = on if i < lit else Color(0.12, 0.13, 0.16)
	var pad: bool = race.driver_input.using_pad
	_box_hint.text = "[%s] BOX BOX   [%s] %s" % [pad_key("pit_request") if pad else "B", pad_key("pit_menu") if pad else "P", Loc.t("pit_title")]
	_damage.refresh(delta)
	_pit.refresh(delta)
	_turn.refresh()
	_tyre.queue_redraw()
	_ers.value = me.ers
	var available: bool = race.track.in_drs_zone(me.s)
	_drs.text = "DRS ●" if me.drs_open else (Loc.t("drs_ready") if available else "DRS")
	_drs.add_theme_color_override("font_color", Color(0.1, 1.0, 0.4) if me.drs_open else (Color(1.0, 0.85, 0.2) if available else UiKit.DIM))

	_tower_clock -= delta
	if _tower_clock <= 0.0:
		_tower_clock = 0.25
		var leader: int = order[0]
		for rank in order.size():
			var i: int = order[rank]
			var car: FormulaCarController = race.cars[i]
			var gap := ""
			if rank > 0:
				gap = "+%.1f" % (maxf(director.progress(leader) - director.progress(i), 0.0) / maxf(race.cars[leader].speed(), 40.0))
			_tower_rows[rank].text = "%2d  %s  %s" % [rank + 1, _codes[i], gap]
			_tower_rows[rank].add_theme_color_override("font_color", Color(1.0, 0.85, 0.2) if i == race.local_index else _colours[i])
	_map.queue_redraw()

	if _banner_time > 0.0:
		_banner_time -= delta
		if _banner_time <= 0.0:
			_banner.text = ""
	elif director.state == "racing" and me.vx > 5.0 and me.forward().dot(race.track.tangent[me.idx]) < -0.3:
		show_banner(Loc.t("wrong_way"), 0.5)
