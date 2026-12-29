class_name SettingsPanel
extends Control
## Overlay used by the main menu and the pause menu.

signal closed

var _holder: CenterContainer
var _tab := 0
var _tabs: TabContainer
var _previous_focus: Control

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.65)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	_holder = CenterContainer.new()
	_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_holder)
	var pad := PadFocus.new()
	pad.back = _close
	add_child(pad)
	_previous_focus = get_viewport().gui_get_focus_owner()
	_build()

func _close() -> void:
	closed.emit()
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()
	queue_free()

## LB / RB turn the pages.
func _input(event: InputEvent) -> void:
	var button := event as InputEventJoypadButton
	if button == null or not button.pressed or _tabs == null:
		return
	var step := -1 if button.button_index == JOY_BUTTON_LEFT_SHOULDER else (1 if button.button_index == JOY_BUTTON_RIGHT_SHOULDER else 0)
	if step != 0:
		_tabs.current_tab = posmod(_tabs.current_tab + step, _tabs.get_tab_count())
		get_viewport().set_input_as_handled()

func _focus_page() -> void:
	PadFocus.wire_column(self)
	PadFocus.focus_first(self)

func _build() -> void:
	for c in _holder.get_children():
		c.queue_free()
	var panel := UiKit.panel(24)
	_holder.add_child(panel)
	var v := UiKit.vbox(10)
	panel.add_child(v)
	v.add_child(UiKit.label(Loc.t("settings"), 32))
	var tabs := TabContainer.new()
	_tabs = tabs
	tabs.custom_minimum_size = Vector2(640, 640)
	v.add_child(tabs)
	_graphics_tab(_page(tabs, "tab_graphics"))
	_driving_tab(_page(tabs, "tab_driving"))
	_audio_tab(_page(tabs, "tab_audio"))
	_general_tab(_page(tabs, "tab_general"))
	_pad_tab(_page(tabs, "tab_pad"))
	tabs.current_tab = _tab
	tabs.tab_changed.connect(func(i: int) -> void:
		_tab = i
		_focus_page.call_deferred())
	v.add_child(UiKit.button(Loc.t("close"), _close, 240.0, true))
	_focus_page.call_deferred()

func _page(tabs: TabContainer, key: String) -> VBoxContainer:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	tabs.add_child(margin)
	tabs.set_tab_title(tabs.get_tab_count() - 1, Loc.t(key))
	var v := UiKit.vbox(6)
	margin.add_child(v)
	return v

func _graphics_tab(v: VBoxContainer) -> void:
	var presets := [Loc.t("potato"), Loc.t("low"), Loc.t("medium"), Loc.t("high"), Loc.t("ultra")]
	v.add_child(UiKit.row(Loc.t("graphics"), UiKit.option(presets, Settings.preset, func(i: int) -> void:
		Settings.set_preset(i)
		_build())))
	var scales := [0.5, 0.6, 0.67, 0.75, 0.85, 1.0]
	_choice(v, "render_scale", scales, scales.map(func(s: float) -> String: return "%d%%" % int(round(s * 100.0))))
	for key in ["fsr", "ssr", "sdfgi", "motion_blur"]:
		v.add_child(UiKit.row(Loc.t(key), UiKit.toggle(Settings.gfx[key], func(on: bool) -> void: Settings.set_gfx(key, on))))
	_choice(v, "msaa", [0, 1, 2], [Loc.t("off"), "2x", "4x"])
	_choice(v, "trees", [1600, 4000, 9000, 16000, 24000])
	_choice(v, "shadows", [0, 1, 2, 3, 4], [Loc.t("off"), Loc.t("low"), Loc.t("medium"), Loc.t("high"), Loc.t("ultra")])
	_choice(v, "clouds", [0, 10, 18, 28, 48], [Loc.t("painted_sky"), "10", "18", "28", "48"])
	v.add_child(UiKit.row(Loc.t("vsync"), UiKit.toggle(Settings.vsync, func(on: bool) -> void:
		Settings.vsync = on
		Settings.apply_frame_limits()
		Settings.save_settings())))
	var caps: Array = Settings.FPS_CAPS.map(func(c: int) -> String: return Loc.t("unlimited") if c == 0 else str(c))
	v.add_child(UiKit.row(Loc.t("fps_cap"), UiKit.option(caps, maxi(Settings.FPS_CAPS.find(Settings.fps_cap), 0), func(i: int) -> void:
		Settings.fps_cap = Settings.FPS_CAPS[i]
		Settings.apply_frame_limits()
		Settings.save_settings())))
	v.add_child(UiKit.row(Loc.t("fullscreen"), UiKit.toggle(Settings.fullscreen, func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.apply_window()
		Settings.save_settings())))

func _driving_tab(v: VBoxContainer) -> void:
	_sensitivity(v)
	v.add_child(UiKit.row(Loc.t("racing_line"), UiKit.option([Loc.t("line_full"), Loc.t("line_corners"), Loc.t("off")], Settings.racing_line, func(i: int) -> void:
		Settings.racing_line = i
		Settings.save_settings())))
	_switch(v, "turn_icon", Settings.turn_icon, func(on: bool) -> void: Settings.turn_icon = on)
	v.add_child(UiKit.row(Loc.t("traction"), UiKit.option([Loc.t("tc_off"), Loc.t("medium"), Loc.t("tc_full")], Settings.traction, func(i: int) -> void:
		Settings.traction = i
		Settings.save_settings())))
	_switch(v, "stability", Settings.stability, func(on: bool) -> void: Settings.stability = on)
	_switch(v, "abs", Settings.abs_on, func(on: bool) -> void: Settings.abs_on = on)
	_switch(v, "pit_limiter_auto", Settings.pit_limiter_auto, func(on: bool) -> void: Settings.pit_limiter_auto = on)
	_switch(v, "pit_assist", Settings.pit_assist, func(on: bool) -> void: Settings.pit_assist = on)
	v.add_child(UiKit.note(Loc.t("assist_hint"), 600, 15))
	v.add_child(UiKit.note(Loc.t("controls"), 600, 13))

func _pad_tab(v: VBoxContainer) -> void:
	v.add_child(PadStatus.new(18))
	_slider(v, "deadzone", 0.0, 0.3, 0.01, Settings.pad_deadzone, func(value: float) -> void: Settings.pad_deadzone = value)
	_sensitivity(v)
	_switch(v, "vibration", Settings.vibration, func(on: bool) -> void: Settings.vibration = on)
	_switch(v, "pad_face_drive", Settings.pad_face_drive, func(on: bool) -> void:
		Settings.pad_face_drive = on
		Settings.apply_pad_layout()
		_build.call_deferred())
	v.add_child(UiKit.note(Loc.t("pad_bindings_face" if Settings.pad_face_drive else "pad_bindings"), 600, 16))

func _sensitivity(v: VBoxContainer) -> void:
	_slider(v, "steer_sensitivity", 0.5, 1.5, 0.05, Settings.steer_sensitivity, func(value: float) -> void: Settings.steer_sensitivity = value)

func _slider(v: VBoxContainer, key: String, low: float, high: float, step: float, value: float, setter: Callable) -> void:
	var box := UiKit.hbox(10)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(200, 24)
	var percent := UiKit.label("%d%%" % int(round(value * 100.0)), 16)
	percent.custom_minimum_size.x = 56
	slider.value_changed.connect(func(now: float) -> void:
		setter.call(now)
		percent.text = "%d%%" % int(round(now * 100.0))
		Settings.save_settings())
	box.add_child(slider)
	box.add_child(percent)
	v.add_child(UiKit.row(Loc.t(key), box))

func _audio_tab(v: VBoxContainer) -> void:
	for entry in [["volume", "volume"], ["vol_engine", "volume_engine"], ["vol_effects", "volume_effects"], ["vol_weather", "volume_weather"]]:
		var property: String = entry[1]
		var slider := HSlider.new()
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = Settings.get(property)
		slider.value_changed.connect(func(value: float) -> void:
			Settings.set(property, value)
			Settings.apply_audio()
			Settings.save_settings())
		v.add_child(UiKit.row(Loc.t(entry[0]), slider))

func _general_tab(v: VBoxContainer) -> void:
	v.add_child(UiKit.row(Loc.t("language"), UiKit.option(["Türkçe", "English"], 0 if Loc.lang == "tr" else 1, func(i: int) -> void:
		Loc.set_language("tr" if i == 0 else "en")
		Settings.save_settings()
		_build())))
	v.add_child(UiKit.row(Loc.t("hud"), UiKit.option([Loc.t("hud_full"), Loc.t("hud_simple"), Loc.t("off")], Settings.hud_mode, func(i: int) -> void:
		Settings.hud_mode = i
		Settings.save_settings())))
	var sizes := [0.8, 0.9, 1.0, 1.15, 1.3]
	var nearest := 0
	for i in sizes.size():
		if absf(sizes[i] - Settings.hud_scale) < absf(sizes[nearest] - Settings.hud_scale):
			nearest = i
	v.add_child(UiKit.row(Loc.t("hud_scale"), UiKit.option(sizes.map(func(s: float) -> String: return "%d%%" % int(round(s * 100.0))), nearest, func(i: int) -> void:
		Settings.hud_scale = sizes[i]
		Settings.save_settings())))
	_switch(v, "hud_shake", Settings.hud_shake, func(on: bool) -> void: Settings.hud_shake = on)
	_switch(v, "lens_drops", Settings.lens_drops, func(on: bool) -> void: Settings.lens_drops = on)

func _switch(v: VBoxContainer, key: String, value: bool, setter: Callable) -> void:
	v.add_child(UiKit.row(Loc.t(key), UiKit.toggle(value, func(on: bool) -> void:
		setter.call(on)
		Settings.save_settings())))

func _choice(v: VBoxContainer, key: String, values: Array, names: Array = []) -> void:
	var selected := 0
	for i in values.size():
		if float(Settings.gfx[key]) >= float(values[i]) - 0.001:
			selected = i
	v.add_child(UiKit.row(Loc.t(key), UiKit.option(values if names.is_empty() else names, selected, func(i: int) -> void:
		Settings.set_gfx(key, values[i]))))
