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
# Mixer levels, 0..1.
var volume := 0.8
var volume_engine := 0.85
var volume_effects := 0.9
var volume_weather := 0.7
var fullscreen := false
var last_address := ""
var driver_index := 0
# Driving assists.
var traction := 2            # 0 off, 1 medium, 2 full
var stability := true
var abs_on := true
var vibration := true
var pit_limiter_auto := true
var pit_assist := true

func _ready() -> void:
	_setup_input()
	load_settings()
	apply_audio()

func apply_audio() -> void:
	AudioBank.apply_mix(volume, volume_engine, volume_effects, volume_weather)

func load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	preset = clampi(int(c.get_value("gfx", "preset", preset)), 0, 3)
	gfx = PRESETS[preset].duplicate()
	for k in gfx.keys():
		gfx[k] = c.get_value("gfx", k, gfx[k])
	volume = float(c.get_value("game", "volume", volume))
	volume_engine = float(c.get_value("audio", "engine", volume_engine))
	volume_effects = float(c.get_value("audio", "effects", volume_effects))
	volume_weather = float(c.get_value("audio", "weather", volume_weather))
	fullscreen = bool(c.get_value("game", "fullscreen", fullscreen))
	last_address = String(c.get_value("game", "last_address", last_address))
	traction = clampi(int(c.get_value("assists", "traction", traction)), 0, 2)
	stability = bool(c.get_value("assists", "stability", stability))
	abs_on = bool(c.get_value("assists", "abs", abs_on))
	vibration = bool(c.get_value("assists", "vibration", vibration))
	pit_limiter_auto = bool(c.get_value("assists", "pit_limiter", pit_limiter_auto))
	pit_assist = bool(c.get_value("assists", "pit_assist", pit_assist))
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
	c.set_value("audio", "engine", volume_engine)
	c.set_value("audio", "effects", volume_effects)
	c.set_value("audio", "weather", volume_weather)
	c.set_value("game", "fullscreen", fullscreen)
	c.set_value("game", "last_address", last_address)
	c.set_value("game", "driver", driver_index)
	c.set_value("game", "lang", Loc.lang)
	c.set_value("assists", "traction", traction)
	c.set_value("assists", "stability", stability)
	c.set_value("assists", "abs", abs_on)
	c.set_value("assists", "vibration", vibration)
	c.set_value("assists", "pit_limiter", pit_limiter_auto)
	c.set_value("assists", "pit_assist", pit_assist)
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

## Keyboard driving actions and gamepad axes are kept apart so each gets its own shaping.
## Every binding listens on all devices: the first pad is not always device 0.
func _setup_input() -> void:
	_action("throttle", [KEY_W, KEY_UP], [])
	_action("brake", [KEY_S, KEY_DOWN], [])
	_action("steer_left", [KEY_A, KEY_LEFT], [])
	_action("steer_right", [KEY_D, KEY_RIGHT], [])
	_action("pad_throttle", [], [], JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_action("pad_brake", [], [], JOY_AXIS_TRIGGER_LEFT, 1.0)
	_action("pad_left", [], [], JOY_AXIS_LEFT_X, -1.0)
	_action("pad_right", [], [], JOY_AXIS_LEFT_X, 1.0)
	_action("drs", [KEY_SPACE], [JOY_BUTTON_X, JOY_BUTTON_RIGHT_SHOULDER])
	_action("ers", [KEY_SHIFT], [JOY_BUTTON_A])
	_action("camera", [KEY_C], [JOY_BUTTON_Y])
	_action("look_back", [KEY_X], [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_STICK])
	_action("tower", [KEY_T], [JOY_BUTTON_BACK])
	_action("reset_car", [KEY_R], [JOY_BUTTON_B])
	_action("pause", [KEY_ESCAPE], [JOY_BUTTON_START])
	_action("pit_request", [KEY_B], [JOY_BUTTON_DPAD_UP])
	_action("pit_repair", [KEY_V], [JOY_BUTTON_DPAD_DOWN])
	_action("pit_prev", [KEY_Q], [JOY_BUTTON_DPAD_LEFT])
	_action("pit_next", [KEY_E], [JOY_BUTTON_DPAD_RIGHT])
	_action("pit_limiter", [KEY_L], [JOY_BUTTON_LEFT_STICK])

func _action(action: String, keys: Array, buttons: Array, axis: int = -1, axis_value: float = 0.0) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.04)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.device = -1
		InputMap.action_add_event(action, e)
	for b in buttons:
		var j := InputEventJoypadButton.new()
		j.button_index = b
		j.device = -1
		InputMap.action_add_event(action, j)
	if axis >= 0:
		var m := InputEventJoypadMotion.new()
		m.axis = axis as JoyAxis
		m.axis_value = axis_value
		m.device = -1
		InputMap.action_add_event(action, m)
