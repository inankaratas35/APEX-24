extends Node
## Autoload "Settings": persistent options, graphics presets and the input map.

signal graphics_changed

enum Hud { FULL, SIMPLE, OFF }

const PATH := "user://settings.cfg"
const PRESET_NAMES: Array[String] = ["potato", "low", "medium", "high", "ultra"]
const POTATO := 0
const DEFAULT_PRESET := 2
# draw: visibility distance multiplier.  lod: metres beyond which a car is drawn merged.
# shadows: 0 off, 1..4 resolution and range.  clouds: 0 = painted sky.  msaa: 0, 1 (2x), 2 (4x).
const PRESETS: Array[Dictionary] = [
	{"render_scale": 0.75, "fsr": true, "msaa": 0, "fxaa": false, "glow": false, "ssr": false, "sdfgi": false, "ssao": false, "ssil": false,
		"shadows": 0, "trees": 1600, "draw": 0.45, "clouds": 0, "motion_blur": false, "spray": 36, "rain": 0.28, "lod": 14.0, "lamps": false},
	{"render_scale": 0.85, "fsr": true, "msaa": 0, "fxaa": true, "glow": true, "ssr": false, "sdfgi": false, "ssao": false, "ssil": false,
		"shadows": 1, "trees": 4000, "draw": 0.65, "clouds": 0, "motion_blur": false, "spray": 70, "rain": 0.45, "lod": 28.0, "lamps": false},
	{"render_scale": 1.0, "fsr": true, "msaa": 0, "fxaa": true, "glow": true, "ssr": false, "sdfgi": false, "ssao": true, "ssil": false,
		"shadows": 2, "trees": 9000, "draw": 0.85, "clouds": 10, "motion_blur": true, "spray": 130, "rain": 0.7, "lod": 45.0, "lamps": true},
	{"render_scale": 1.0, "fsr": true, "msaa": 1, "fxaa": false, "glow": true, "ssr": true, "sdfgi": false, "ssao": true, "ssil": false,
		"shadows": 3, "trees": 16000, "draw": 1.0, "clouds": 18, "motion_blur": true, "spray": 220, "rain": 0.9, "lod": 65.0, "lamps": true},
	{"render_scale": 1.0, "fsr": true, "msaa": 2, "fxaa": false, "glow": true, "ssr": true, "sdfgi": false, "ssao": true, "ssil": false,
		"shadows": 4, "trees": 24000, "draw": 1.15, "clouds": 28, "motion_blur": true, "spray": 320, "rain": 1.0, "lod": 100.0, "lamps": true},
]
const FPS_CAPS: Array[int] = [0, 30, 60, 90, 120, 144, 165, 240]

var preset := DEFAULT_PRESET
var gfx: Dictionary = PRESETS[DEFAULT_PRESET].duplicate()
var vsync := true
var fps_cap := 0
# Mixer levels, 0..1.
var volume := 0.8
var volume_engine := 0.85
var volume_effects := 0.9
var volume_weather := 0.7
var fullscreen := false
var last_address := ""
var driver_index := 0
var camera_mode := 1             # index into CameraRig.MODES, the player's last choice
var hud_mode: int = Hud.SIMPLE
var hud_scale := 1.0              # 0.8 .. 1.3
var hud_shake := true             # the HUD jolts with a hard knock
var lens_drops := true            # water drops on the lens in the rain
var save_path := PATH            # tests point this somewhere harmless
var custom_car: Dictionary = CarCustom.defaults()     # user://custom_car.cfg
# Driving assists.
var traction := 2            # 0 off, 1 medium, 2 full
var stability := true
var abs_on := true
var vibration := true
var pad_deadzone := 0.08          # left stick, 0 .. 0.3
var pad_face_drive := false       # A/X drive the car, for pads without analogue triggers
var steer_sensitivity := 1.0     # 0.5 .. 1.5
var racing_line := 0             # RacingLineRenderer.Mode: full, corners only, off
var mirror := true
var records: Dictionary = {}     # "<circuit>:dry" or ":wet" -> the player's best lap, seconds
var start_tyre := -1             # TireSet.Compound, -1 chooses for the weather
var pit_limiter_auto := true
var pit_assist := true

func _ready() -> void:
	_setup_input()
	load_settings()
	custom_car = CarCustom.load_file()
	apply_audio()

## Driving aids as shipped, in memory only: tests must not depend on the saved file.
func use_default_assists() -> void:
	pad_deadzone = 0.08
	pad_face_drive = false
	apply_pad_layout()
	traction = 2
	stability = true
	abs_on = true
	pit_limiter_auto = true
	pit_assist = true
	steer_sensitivity = 1.0
	racing_line = 0
	mirror = true
	start_tyre = -1
	camera_mode = 1
	hud_mode = Hud.SIMPLE
	hud_scale = 1.0
	hud_shake = true
	lens_drops = true
	custom_car = CarCustom.defaults()

func apply_audio() -> void:
	AudioBank.apply_mix(volume, volume_engine, volume_effects, volume_weather)

## The best lap kept for a circuit, dry or wet; 0 when there is none yet.
func best_lap(circuit: String, wet: bool) -> float:
	return float(records.get(circuit + (":wet" if wet else ":dry"), 0.0))

## Keeps `time` if it is the fastest there; true when it beat an earlier one.
func submit_lap(circuit: String, wet: bool, time: float) -> bool:
	var before := best_lap(circuit, wet)
	if before > 0.0 and time >= before:
		return false
	records[circuit + (":wet" if wet else ":dry")] = time
	save_settings()
	return before > 0.0

func load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(save_path) != OK:
		return
	# Version 1 files had four presets without the potato one; start those fresh.
	if int(c.get_value("gfx", "version", 1)) >= 2:
		preset = clampi(int(c.get_value("gfx", "preset", preset)), 0, PRESETS.size() - 1)
		gfx = PRESETS[preset].duplicate()
		for k in gfx.keys():
			gfx[k] = c.get_value("gfx", k, gfx[k])
	else:
		preset = clampi(int(c.get_value("gfx", "preset", 1)) + 1, 0, PRESETS.size() - 1)
		gfx = PRESETS[preset].duplicate()
	vsync = bool(c.get_value("gfx", "vsync", vsync))
	fps_cap = int(c.get_value("gfx", "fps_cap", fps_cap))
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
	pad_deadzone = clampf(float(c.get_value("pad", "deadzone", pad_deadzone)), 0.0, 0.3)
	pad_face_drive = bool(c.get_value("pad", "face_drive", pad_face_drive))
	apply_pad_layout()
	pit_limiter_auto = bool(c.get_value("assists", "pit_limiter", pit_limiter_auto))
	pit_assist = bool(c.get_value("assists", "pit_assist", pit_assist))
	steer_sensitivity = clampf(float(c.get_value("assists", "steer_sensitivity", steer_sensitivity)), 0.5, 1.5)
	racing_line = clampi(int(c.get_value("assists", "racing_line", racing_line)), 0, 2)
	mirror = bool(c.get_value("video", "mirror", mirror))
	start_tyre = clampi(int(c.get_value("game", "start_tyre", start_tyre)), -1, 4)
	driver_index = clampi(int(c.get_value("game", "driver", driver_index)), 0, 23)
	camera_mode = clampi(int(c.get_value("game", "camera", camera_mode)), 0, CameraRig.MODES.size() - 1)
	records = c.get_value("records", "laps", {})
	hud_mode = clampi(int(c.get_value("hud", "mode", hud_mode)), 0, Hud.size() - 1)
	hud_scale = clampf(float(c.get_value("hud", "scale", hud_scale)), 0.8, 1.3)
	hud_shake = bool(c.get_value("hud", "shake", hud_shake))
	lens_drops = bool(c.get_value("hud", "lens_drops", lens_drops))
	var lang := String(c.get_value("game", "lang", "tr"))
	(func() -> void:
		Loc.set_language(lang)
		apply_window()).call_deferred()

func save_settings() -> void:
	var c := ConfigFile.new()
	c.set_value("gfx", "version", 2)
	c.set_value("gfx", "preset", preset)
	c.set_value("gfx", "vsync", vsync)
	c.set_value("gfx", "fps_cap", fps_cap)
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
	c.set_value("pad", "deadzone", pad_deadzone)
	c.set_value("pad", "face_drive", pad_face_drive)
	c.set_value("assists", "pit_limiter", pit_limiter_auto)
	c.set_value("assists", "pit_assist", pit_assist)
	c.set_value("assists", "steer_sensitivity", steer_sensitivity)
	c.set_value("assists", "racing_line", racing_line)
	c.set_value("video", "mirror", mirror)
	c.set_value("records", "laps", records)
	c.set_value("game", "start_tyre", start_tyre)
	c.set_value("game", "camera", camera_mode)
	c.set_value("hud", "mode", hud_mode)
	c.set_value("hud", "scale", hud_scale)
	c.set_value("hud", "shake", hud_shake)
	c.set_value("hud", "lens_drops", lens_drops)
	c.save(save_path)

func set_preset(index: int) -> void:
	preset = clampi(index, 0, PRESETS.size() - 1)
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
	apply_frame_limits()

func apply_frame_limits() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = fps_cap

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
	_action("drs", [KEY_SPACE], [])
	_action("ers", [KEY_SHIFT], [])
	_action("camera", [KEY_C], [])
	_action("look_back", [KEY_X], [])
	_action("tower", [KEY_T], [JOY_BUTTON_BACK])
	_action("reset_car", [KEY_R], [JOY_BUTTON_DPAD_UP])      # held, never a tap
	# The D-pad is the race menu: up and down pick a row, left and right change it.
	_action("menu_up", [], [JOY_BUTTON_DPAD_UP])
	_action("menu_down", [], [JOY_BUTTON_DPAD_DOWN])
	_action("menu_left", [], [JOY_BUTTON_DPAD_LEFT])
	_action("menu_right", [], [JOY_BUTTON_DPAD_RIGHT])
	_action("pause", [KEY_ESCAPE], [JOY_BUTTON_START])
	_action("pit_request", [KEY_B], [])
	_action("pit_menu", [KEY_P], [])
	_action("pit_repair", [KEY_V], [])
	_action("pit_prev", [KEY_Q], [])
	_action("pit_next", [KEY_E], [])
	_action("pit_limiter", [KEY_L], [JOY_BUTTON_LEFT_STICK])

	# Menus: A confirms, B goes back.
	_add_buttons("ui_accept", [JOY_BUTTON_A])
	_add_buttons("ui_cancel", [JOY_BUTTON_B])
	apply_pad_layout()

## Which gamepad button does what for the actions the layout option moves around.
func pad_layout() -> Dictionary:
	if pad_face_drive:
		return {"drs": [JOY_BUTTON_Y], "ers": [JOY_BUTTON_B], "camera": [JOY_BUTTON_RIGHT_SHOULDER],
			"look_back": [JOY_BUTTON_LEFT_SHOULDER], "pit_menu": [JOY_BUTTON_BACK], "tower": [],
			"pit_request": [], "throttle": [JOY_BUTTON_A], "brake": [JOY_BUTTON_X]}
	return {"drs": [JOY_BUTTON_A], "ers": [JOY_BUTTON_B], "camera": [JOY_BUTTON_X],
		"look_back": [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_STICK], "pit_menu": [JOY_BUTTON_RIGHT_SHOULDER],
		"tower": [JOY_BUTTON_BACK], "pit_request": [JOY_BUTTON_Y], "throttle": [], "brake": []}

func apply_pad_layout() -> void:
	var layout := pad_layout()
	for action in layout:
		if not InputMap.has_action(action):
			continue
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton:
				InputMap.action_erase_event(action, event)
		_add_buttons(action, layout[action])

func _add_buttons(action: String, buttons: Array) -> void:
	for b in buttons:
		var j := InputEventJoypadButton.new()
		j.button_index = b
		j.device = -1
		if not InputMap.action_has_event(action, j):
			InputMap.action_add_event(action, j)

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
