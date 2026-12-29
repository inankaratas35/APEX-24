extends Node
## Plays a gamepad: real joypad events into the running game and every menu.
##   godot --headless --path . res://tools/pad_test.tscn

const DT := 1.0 / 60.0

var failures := 0

func _ready() -> void:
	Settings.save_path = "user://pad_test.cfg"      # the camera button saves the choice
	Settings.use_default_assists()
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

func _axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _button(button: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = button
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _tap(button: JoyButton) -> void:
	_button(button, true)
	_button(button, false)

func _run() -> void:
	_curves()
	await _race()
	await _menus()
	print("PAD TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)

func _curves() -> void:
	_check(DriverInput.stick_curve(0.079) == 0.0 and DriverInput.stick_curve(-0.079) == 0.0, "stick inside the 0.08 deadzone does nothing")
	_check(is_equal_approx(DriverInput.stick_curve(1.0), 1.0) and is_equal_approx(DriverInput.stick_curve(-1.0), -1.0), "full stick gives full lock both ways")
	var half := pow((0.5 - 0.08) / 0.92, 1.45)
	_check(absf(DriverInput.stick_curve(-0.5) + half) < 0.001, "half stick follows x^1.45 (%.3f)" % DriverInput.stick_curve(0.5))
	_check(DriverInput.stick_curve(0.15, 1.0, 0.2) == 0.0, "the deadzone slider moves the dead band")
	_check(DriverInput.normalize_trigger(-1.0, true) == 0.0 and DriverInput.normalize_trigger(0.0, true) == 0.5 and DriverInput.normalize_trigger(1.0, true) == 1.0, "-1..1 triggers normalise to 0..1")
	_check(DriverInput.normalize_trigger(0.0, false) == 0.0 and DriverInput.normalize_trigger(0.6, false) == 0.6, "0..1 triggers pass through")

func _race() -> void:
	GameState.config = {"track": 0, "laps": 3, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": false}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, false, 1)
	var race: Node = load("res://scenes/race.tscn").instantiate()
	race.force_visuals = true
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	var car: FormulaCarController = race.local_car()
	for i in 600:
		race.sim_step(DT)
	car.place(race.track.point_at(20.0), race.track.yaw_at(20.0))

	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	for i in 150:
		race.sim_step(DT)
	_check(car.throttle > 0.99 and car.speed_kmh() > 80.0, "right trigger accelerates (%.0f km/h)" % car.speed_kmh())
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.5)
	race.sim_step(DT)
	_check(car.throttle > 0.35 and car.throttle < 0.65, "half trigger is half throttle (%.2f)" % car.throttle)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_axis(JOY_AXIS_LEFT_X, 1.0)
	var before := car.yaw
	for i in 30:
		race.sim_step(DT)
	_check(is_equal_approx(car.steer_input, 1.0) and angle_difference(before, car.yaw) < -0.1, "stick right: full lock, car turns right")
	_axis(JOY_AXIS_LEFT_X, -0.5)
	race.sim_step(DT)
	_check(car.steer_input < -0.2 and car.steer_input > -0.5, "half stick left steers gently (%.2f)" % car.steer_input)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	var speed := car.speed_kmh()
	for i in 60:
		race.sim_step(DT)
	_check(car.brake > 0.99 and car.speed_kmh() < speed - 60.0, "left trigger brakes (%.0f -> %.0f km/h)" % [speed, car.speed_kmh()])
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)

	_button(JOY_BUTTON_A, true)
	_button(JOY_BUTTON_B, true)
	race.sim_step(DT)
	_check(car.drs_request and car.ers_request, "A asks for DRS, B deploys ERS")
	_button(JOY_BUTTON_A, false)
	_button(JOY_BUTTON_B, false)
	var view: int = race.rig.mode
	_tap(JOY_BUTTON_X)
	_check(race.rig.mode != view, "X changes the camera")
	_button(JOY_BUTTON_LEFT_SHOULDER, true)
	race._process(DT)
	_check(race.rig.look_back, "LB looks back")
	_button(JOY_BUTTON_LEFT_SHOULDER, false)
	for button in [JOY_BUTTON_Y, JOY_BUTTON_DPAD_RIGHT]:
		_tap(button)
		var on: bool = car.pit_request
		_tap(button)
		_check(on and not car.pit_request, "button %d calls and cancels BOX BOX" % button)
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	race.hud._pit.refresh(DT)
	_check(race.hud._pit.pinned and race.hud._pit._menu.visible, "RB opens the pit strategy panel")
	var compound: int = car.next_compound
	var repair: bool = car.repair_selected
	_tap(JOY_BUTTON_DPAD_LEFT)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_check(car.next_compound != compound and car.repair_selected != repair, "D-pad picks tyre and repair")
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	_check(not race.hud._pit.pinned, "RB closes it again")

	Settings.pad_face_drive = true
	Settings.apply_pad_layout()
	_button(JOY_BUTTON_A, true)
	for i in 30:
		race.sim_step(DT)
	_check(car.throttle > 0.9 and not car.drs_request, "no-trigger layout: A is the throttle")
	_button(JOY_BUTTON_A, false)
	Settings.use_default_assists()

	_tap(JOY_BUTTON_START)
	await get_tree().process_frame
	await get_tree().process_frame
	var pause: Node = race.pause_menu
	_check(pause.visible and get_tree().paused, "START pauses")
	_check(_reaches_all(pause._root), "pause menu: every button reachable with the pad")
	_tap(JOY_BUTTON_B)
	_check(not pause.visible and not get_tree().paused, "B resumes")
	race.free()

## Walks focus neighbours from wherever focus is; true when nothing is left out.
func _reaches_all(root: Node) -> bool:
	var wanted := PadFocus.focusables(root)
	var start := get_viewport().gui_get_focus_owner()
	if start == null or not wanted.has(start):
		print("    nothing focused (%s)" % start)
		return false
	var seen := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var control: Control = queue.pop_back()
		for side in [SIDE_TOP, SIDE_BOTTOM, SIDE_LEFT, SIDE_RIGHT]:
			var next := control.find_valid_focus_neighbor(side)
			if next != null and not seen.has(next):
				seen[next] = true
				queue.append(next)
	var missed := wanted.filter(func(c: Control) -> bool: return not seen.has(c))
	if not missed.is_empty():
		print("    unreachable: %s" % [missed.map(func(c: Control) -> String: return str(c.get("text")))])
	return missed.is_empty()

func _screen(path: String) -> Node:
	var screen: Node = load(path).instantiate()
	add_child(screen)
	for i in 4:
		await get_tree().process_frame
	return screen

func _menus() -> void:
	for name in ["main_menu", "race_setup", "lobby", "garage"]:
		var screen := await _screen("res://scenes/%s.tscn" % name)
		if get_viewport().gui_get_focus_owner() == null:
			_tap(JOY_BUTTON_DPAD_DOWN)
		var focused := get_viewport().gui_get_focus_owner()
		_check(focused != null, "%s: something is focused" % name)
		_check(_reaches_all(screen._root if "_root" in screen else screen), "%s: every control reachable" % name)
		if focused != null:
			_tap(JOY_BUTTON_DPAD_DOWN)
			_check(get_viewport().gui_get_focus_owner() != focused, "%s: D-pad moves focus" % name)
		screen.free()
		await get_tree().process_frame

	var menu := await _screen("res://scenes/main_menu.tscn")
	var opener := get_viewport().gui_get_focus_owner()
	for i in 3:
		_tap(JOY_BUTTON_DPAD_DOWN)
	opener = get_viewport().gui_get_focus_owner()
	_tap(JOY_BUTTON_A)
	for i in 4:
		await get_tree().process_frame
	var panels := menu.find_children("*", "SettingsPanel", true, false)
	_check(panels.size() == 1, "A on Settings opens the panel")
	if panels.size() == 1:
		var panel: SettingsPanel = panels[0]
		for tab in panel._tabs.get_tab_count():
			_check(panel._tabs.current_tab == tab and _reaches_all(panel), "settings page %d: every control reachable" % tab)
			_tap(JOY_BUTTON_RIGHT_SHOULDER)
			await get_tree().process_frame
			await get_tree().process_frame
		var status := panel.find_children("*", "PadStatus", true, false)
		_check(status.size() == 1 and PadStatus.describe(["DualSense"]) == Loc.t("pad_connected") % "DualSense", "controller status line")
		_tap(JOY_BUTTON_B)
		await get_tree().process_frame
		await get_tree().process_frame
		_check(not is_instance_valid(panel) and get_viewport().gui_get_focus_owner() == opener, "B closes settings and returns focus")
	menu.free()
