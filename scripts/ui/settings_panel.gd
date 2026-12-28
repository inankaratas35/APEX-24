class_name SettingsPanel
extends Control
## Overlay used by the main menu and the pause menu.

signal closed

var _holder: CenterContainer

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
	_build()

func _build() -> void:
	for c in _holder.get_children():
		c.queue_free()
	var panel := UiKit.panel(24)
	_holder.add_child(panel)
	var v := UiKit.vbox(8)
	panel.add_child(v)
	v.add_child(UiKit.label(Loc.t("settings"), 32))
	var presets := [Loc.t("low"), Loc.t("medium"), Loc.t("high"), Loc.t("ultra")]
	v.add_child(UiKit.row(Loc.t("graphics"), UiKit.option(presets, Settings.preset, func(i: int) -> void:
		Settings.set_preset(i)
		_build())))
	for key in ["ssr", "sdfgi", "motion_blur"]:
		v.add_child(UiKit.row(Loc.t(key), UiKit.toggle(Settings.gfx[key], func(on: bool) -> void: Settings.set_gfx(key, on))))
	_choice(v, "trees", [6000, 12000, 22000, 32000])
	_choice(v, "shadows", [0, 1, 2, 3], presets)
	_choice(v, "clouds", [8, 16, 28, 48])
	var slider := HSlider.new()
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = Settings.volume
	slider.value_changed.connect(func(value: float) -> void:
		Settings.volume = value
		Settings.save_settings())
	v.add_child(UiKit.row(Loc.t("volume"), slider))
	v.add_child(UiKit.row(Loc.t("fullscreen"), UiKit.toggle(Settings.fullscreen, func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.apply_window()
		Settings.save_settings())))
	v.add_child(UiKit.row(Loc.t("language"), UiKit.option(["Türkçe", "English"], 0 if Loc.lang == "tr" else 1, func(i: int) -> void:
		Loc.set_language("tr" if i == 0 else "en")
		Settings.save_settings()
		_build())))
	v.add_child(UiKit.button(Loc.t("close"), func() -> void:
		closed.emit()
		queue_free(), 240.0, true))

func _choice(v: VBoxContainer, key: String, values: Array, names: Array = []) -> void:
	var selected := 0
	for i in values.size():
		if int(Settings.gfx[key]) >= int(values[i]):
			selected = i
	v.add_child(UiKit.row(Loc.t(key), UiKit.option(values if names.is_empty() else names, selected, func(i: int) -> void:
		Settings.set_gfx(key, values[i]))))
