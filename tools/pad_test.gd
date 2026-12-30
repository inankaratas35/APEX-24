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
	_tap(JOY_BUTTON_Y)
	var called: bool = car.pit_request
	_tap(JOY_BUTTON_Y)
	_check(called and not car.pit_request, "Y calls and cancels BOX BOX")
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	race.hud._pit.refresh(DT)
	_check(race.hud._pit.pinned and race.hud._pit._menu.visible, "RB opens the pit strategy panel")
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	_check(not race.hud._pit.pinned, "RB closes it again")
	_race_menu(race, car)
	_dpad_up_is_safe(race, car)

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
	await get_tree().process_frame
	await get_tree().process_frame
	# Nothing behind the race may be listening: A is DRS (or the throttle) here.
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_check(get_viewport().gui_get_focus_owner() == null, "D-pad moves no hidden menu after a resume (%s)" % get_viewport().gui_get_focus_owner())
	_tap(JOY_BUTTON_A)
	await get_tree().process_frame
	_check(is_instance_valid(race) and not pause.visible and not get_tree().paused, "A presses nothing hidden")
	race.free()

## Up and down choose a row, left and right change it, and the first press only opens.
func _race_menu(race: Node, car: FormulaCarController) -> void:
	var panel: PitPanel = race.hud._pit
	car.pit_request = false
	panel.refresh(6.0)
	panel.refresh(6.0)
	_check(not panel._menu.visible, "race menu starts closed")
	var compound: int = car.next_compound
	_tap(JOY_BUTTON_DPAD_RIGHT)
	panel.refresh(DT)
	_check(panel._menu.visible and not car.pit_request and car.next_compound == compound, "first D-pad press only opens the menu")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	panel.refresh(DT)
	_check(car.pit_request, "row 1: right asks for a stop")
	_check(race.hud._pit.alerts().any(func(m: Array) -> bool: return str(m[1]).contains(Loc.t("box_banner"))), "the request is shown on screen")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(not car.pit_request, "and the same button cancels it")
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(car.next_compound == posmod(compound + 1, 5), "row 2: right picks the next tyre")
	_tap(JOY_BUTTON_DPAD_LEFT)
	_check(car.next_compound == compound, "and left goes back")
	var repair: bool = car.repair_selected
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_DPAD_LEFT)
	_check(car.repair_selected != repair, "row 3: repair on and off")
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(car.pit_request, "up walks back to row 1")
	_tap(JOY_BUTTON_DPAD_RIGHT)

## The press that used to drop a car in the middle of the road at 300 km/h.
func _dpad_up_is_safe(race: Node, car: FormulaCarController) -> void:
	car.place(race.track.point_at(200.0, 3.0), race.track.yaw_at(200.0))
	car.s = 200.0
	car.vx = 40.0
	_tap(JOY_BUTTON_DPAD_UP)
	race.sim_step(DT)
	_check(car.speed() > 30.0 and absf(car.lateral) > 2.0, "a tap on D-pad up leaves the car alone")
	_button(JOY_BUTTON_DPAD_UP, true)
	for i in 120:
		car.vx = 40.0
		race.sim_step(DT)
	_button(JOY_BUTTON_DPAD_UP, false)
	_check(car.recover_timer == 0.0 and car.speed() > 30.0, "holding it while driving does nothing either")
	# A stick click on the straight must not put the limiter on.
	car.pit_auto_limiter = false
	_tap(JOY_BUTTON_LEFT_STICK)
	race.sim_step(DT)
	_check(car.speed_limit == 0.0, "a stick click out on the track engages no limiter")
	car.pit_auto_limiter = true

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
