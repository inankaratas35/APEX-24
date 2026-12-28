extends Node
## Autoload "Settings": persistent options, graphics presets and the input map.

signal graphics_changed

const PATH := "user://settings.cfg"
const PRESET_NAMES: Array[String] = ["low", "medium", "high", "ultra"]
const PRESETS: Array[Dictionary] = [
	{"ssr": false, "sdfgi": false, "ssao": false, "ssil": false, "trees": 6000, "shadows": 0, "clouds": 8, "motion_blur": false, "spray": 80},
	{"ssr": true, "sdfgi": false, "ssao": true, "ssil": false, "trees": 12000, "shadows": 1, "clouds": 16, "motion_blur": true, "spray": 160},
	{"ssr": true, "sdfgi": true, "ssao": true, "ssil": false, "trees": 22000, "shadows": 2, "clouds": 28, "motion_blur": true, "spray": 260},
	{"ssr": true, "sdfgi": true, "ssao": true, "ssil": true, "trees": 32000, "shadows": 3, "clouds": 48, "motion_blur": true, "spray": 380},
]

var preset := 2
var gfx: Dictionary = PRESETS[2].duplicate()
var volume := 0.8
var fullscreen := false
var last_address := ""
var driver_index := 0

func _ready() -> void:
	_setup_input()
	load_settings()

func load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	preset = clampi(int(c.get_value("gfx", "preset", preset)), 0, 3)
	gfx = PRESETS[preset].duplicate()
	for k in gfx.keys():
		gfx[k] = c.get_value("gfx", k, gfx[k])
	volume = float(c.get_value("game", "volume", volume))
	fullscreen = bool(c.get_value("game", "fullscreen", fullscreen))
	last_address = String(c.get_value("game", "last_address", last_address))
	driver_index = clampi(int(c.get_value("game", "driver", driver_index)), 0, 23)
	var lang := String(c.get_value("game", "lang", "tr"))
	(func() -> void:
		Loc.set_language(lang)
		apply_window()).call_deferred()

func save_settings() -> void:
	var c := ConfigFile.new()
	c.set_value("gfx", "preset", preset)
	for k in gfx.keys():
		c.set_value("gfx", k, gfx[k])
	c.set_value("game", "volume", volume)
	c.set_value("game", "fullscreen", fullscreen)
	c.set_value("game", "last_address", last_address)
	c.set_value("game", "driver", driver_index)
	c.set_value("game", "lang", Loc.lang)
	c.save(PATH)

func set_preset(index: int) -> void:
	preset = clampi(index, 0, 3)
	gfx = PRESETS[preset].duplicate()
	graphics_changed.emit()
	save_settings()

func set_gfx(key: String, value: Variant) -> void:
	gfx[key] = value
	graphics_changed.emit()
	save_settings()

func apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)

func _setup_input() -> void:
	_action("throttle", [KEY_W, KEY_UP], [], JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_action("brake", [KEY_S, KEY_DOWN], [], JOY_AXIS_TRIGGER_LEFT, 1.0)
	_action("steer_left", [KEY_A, KEY_LEFT], [], JOY_AXIS_LEFT_X, -1.0)
	_action("steer_right", [KEY_D, KEY_RIGHT], [], JOY_AXIS_LEFT_X, 1.0)
	_action("drs", [KEY_SPACE], [JOY_BUTTON_X])
	_action("ers", [KEY_SHIFT], [JOY_BUTTON_A])
	_action("camera", [KEY_C], [JOY_BUTTON_Y])
	_action("tower", [KEY_T], [JOY_BUTTON_BACK])
	_action("reset_car", [KEY_R], [JOY_BUTTON_B])
	_action("pause", [KEY_ESCAPE], [JOY_BUTTON_START])

func _action(action: String, keys: Array, buttons: Array, axis: int = -1, axis_value: float = 0.0) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.12)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for b in buttons:
		var j := InputEventJoypadButton.new()
		j.button_index = b
		InputMap.action_add_event(action, j)
	if axis >= 0:
		var m := InputEventJoypadMotion.new()
		m.axis = axis as JoyAxis
		m.axis_value = axis_value
		InputMap.action_add_event(action, m)
