class_name SettingsPanel
extends Control
## Overlay used by the main menu and the pause menu.

signal closed

var _holder: CenterContainer
var _tab := 0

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
	add_child(PadFocus.new())
	_build()

func _build() -> void:
	for c in _holder.get_children():
		c.queue_free()
	var panel := UiKit.panel(24)
	_holder.add_child(panel)
	var v := UiKit.vbox(10)
	panel.add_child(v)
	v.add_child(UiKit.label(Loc.t("settings"), 32))
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(640, 560)
	v.add_child(tabs)
	_graphics_tab(_page(tabs, "tab_graphics"))
	_driving_tab(_page(tabs, "tab_driving"))
	_audio_tab(_page(tabs, "tab_audio"))
	_general_tab(_page(tabs, "tab_general"))
	tabs.current_tab = _tab
	tabs.tab_changed.connect(func(i: int) -> void: _tab = i)
	v.add_child(UiKit.button(Loc.t("close"), func() -> void:
		closed.emit()
		queue_free(), 240.0, true))

func _page(tabs: TabContainer, key: String) -> VBoxContainer:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	tabs.add_child(margin)
	tabs.set_tab_title(tabs.get_tab_count() - 1, Loc.t(key))
	var v := UiKit.vbox(8)
	margin.add_child(v)
	return v

func _graphics_tab(v: VBoxContainer) -> void:
	var presets := [Loc.t("low"), Loc.t("medium"), Loc.t("high"), Loc.t("ultra")]
	v.add_child(UiKit.row(Loc.t("graphics"), UiKit.option(presets, Settings.preset, func(i: int) -> void:
		Settings.set_preset(i)
		_build())))
	for key in ["ssr", "sdfgi", "motion_blur"]:
		v.add_child(UiKit.row(Loc.t(key), UiKit.toggle(Settings.gfx[key], func(on: bool) -> void: Settings.set_gfx(key, on))))
	_choice(v, "trees", [6000, 12000, 22000, 32000])
	_choice(v, "shadows", [0, 1, 2, 3], presets)
	_choice(v, "clouds", [8, 16, 28, 48])
	v.add_child(UiKit.row(Loc.t("fullscreen"), UiKit.toggle(Settings.fullscreen, func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.apply_window()
		Settings.save_settings())))

func _driving_tab(v: VBoxContainer) -> void:
	v.add_child(UiKit.row(Loc.t("traction"), UiKit.option([Loc.t("tc_off"), Loc.t("medium"), Loc.t("tc_full")], Settings.traction, func(i: int) -> void:
		Settings.traction = i
		Settings.save_settings())))
	_switch(v, "stability", Settings.stability, func(on: bool) -> void: Settings.stability = on)
	_switch(v, "abs", Settings.abs_on, func(on: bool) -> void: Settings.abs_on = on)
	_switch(v, "vibration", Settings.vibration, func(on: bool) -> void: Settings.vibration = on)
	_switch(v, "pit_limiter_auto", Settings.pit_limiter_auto, func(on: bool) -> void: Settings.pit_limiter_auto = on)
	_switch(v, "pit_assist", Settings.pit_assist, func(on: bool) -> void: Settings.pit_assist = on)
	v.add_child(UiKit.note(Loc.t("assist_hint"), 600, 15))
	v.add_child(UiKit.note(Loc.t("controls"), 600, 13))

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

func _switch(v: VBoxContainer, key: String, value: bool, setter: Callable) -> void:
	v.add_child(UiKit.row(Loc.t(key), UiKit.toggle(value, func(on: bool) -> void:
		setter.call(on)
		Settings.save_settings())))

func _choice(v: VBoxContainer, key: String, values: Array, names: Array = []) -> void:
	var selected := 0
	for i in values.size():
		if int(Settings.gfx[key]) >= int(values[i]):
			selected = i
	v.add_child(UiKit.row(Loc.t(key), UiKit.option(values if names.is_empty() else names, selected, func(i: int) -> void:
		Settings.set_gfx(key, values[i]))))
