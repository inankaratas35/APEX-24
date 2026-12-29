class_name Customizer
extends PanelContainer
## The "Araç Kişiselleştirme" panel of the paddock garage.  Works with mouse and gamepad:
## colours cycle through a palette with the arrows, or open a full picker.

signal changed

var data: Dictionary
var driver := 0
var path := CarCustom.PATH
var _livery: OptionButton
var _pattern: OptionButton
var _finish: OptionButton
var _aero: OptionButton
var _number: HSlider
var _number_label: Label
var _tag: LineEdit
var _swatches: Dictionary = {}
var _filling := false

func setup(for_driver: int) -> void:
	driver = for_driver
	data = Settings.custom_car.duplicate()
	add_theme_stylebox_override("panel", UiKit.box(UiKit.INK, 8, 16))
	var v := UiKit.vbox(5)
	add_child(v)
	v.add_child(UiKit.label(Loc.t("customize"), 24))
	_livery = UiKit.option([Loc.t("livery_official"), Loc.t("livery_custom")], 0, func(i: int) -> void: _change("custom", i == 1, false))
	v.add_child(UiKit.row(Loc.t("livery"), _livery, 150))
	_pattern = UiKit.option(CarCustom.PATTERNS.map(func(k: String) -> String: return Loc.t(k)), 0, func(i: int) -> void: _change("pattern", i))
	v.add_child(UiKit.row(Loc.t("pattern"), _pattern, 150))
	_finish = UiKit.option(CarCustom.FINISHES.map(func(k: String) -> String: return Loc.t(k)), 0, func(i: int) -> void: _change("finish", i))
	v.add_child(UiKit.row(Loc.t("finish"), _finish, 150))
	for key: String in CarCustom.COLOUR_KEYS:
		var line := UiKit.hbox(6)
		var back := UiKit.button("‹", cycle.bind(key, -1), 44)
		var picker := ColorPickerButton.new()
		picker.custom_minimum_size = Vector2(140, 34)
		picker.edit_alpha = false
		picker.color_changed.connect(func(c: Color) -> void: _change(key, c))
		var next := UiKit.button("›", cycle.bind(key, 1), 44)
		for b: Button in [back, next]:
			b.custom_minimum_size.y = 34
		line.add_child(back)
		line.add_child(picker)
		line.add_child(next)
		_swatches[key] = picker
		v.add_child(UiKit.row(Loc.t("colour_" + key), line, 150))
	var number_line := UiKit.hbox(8)
	_number = HSlider.new()
	_number.min_value = 1
	_number.max_value = 99
	_number.step = 1
	_number.custom_minimum_size = Vector2(190, 24)
	_number.value_changed.connect(func(value: float) -> void: _change("number", int(value)))
	_number_label = UiKit.label("", 22)
	number_line.add_child(_number)
	number_line.add_child(_number_label)
	v.add_child(UiKit.row(Loc.t("car_number"), number_line, 150))
	_tag = LineEdit.new()
	_tag.max_length = 3
	_tag.placeholder_text = RosterData.short_code(driver)
	_tag.text_changed.connect(func(text: String) -> void: _change("tag", CarCustom.clean_tag(text)))
	v.add_child(UiKit.row(Loc.t("tag"), _tag, 150))
	_aero = UiKit.option(CarCustom.AEROS.map(func(k: String) -> String: return Loc.t(k)), 0, func(i: int) -> void: _change("aero", i, false))
	v.add_child(UiKit.row(Loc.t("aero"), _aero, 150))
	v.add_child(UiKit.note(Loc.t("aero_note"), 420))
	v.add_child(UiKit.button(Loc.t("reset_design"), reset, 240))
	_fill()

## Steps a colour through the palette.
func cycle(key: String, step: int) -> void:
	var current: Color = data[key]
	var nearest := 0
	var best := INF
	for i in CarCustom.COLOURS.size():
		var c := CarCustom.COLOURS[i]
		var d := Vector3(c.r - current.r, c.g - current.g, c.b - current.b).length_squared()
		if d < best:
			best = d
			nearest = i
	_change(key, CarCustom.COLOURS[posmod(nearest + step, CarCustom.COLOURS.size())])

func reset() -> void:
	data = CarCustom.defaults()
	_store()
	_fill()

## Touching the design switches to it: nobody picks a colour to keep the team's paint.
func _change(key: String, value: Variant, designs: bool = true) -> void:
	if _filling:
		return
	data[key] = value
	if designs:
		data["custom"] = true
	_store()
	_fill()

func _store() -> void:
	data = CarCustom.sanitize(data)
	Settings.custom_car = data.duplicate()
	CarCustom.save_file(data, path)
	changed.emit()

func _fill() -> void:
	_filling = true
	_livery.selected = 1 if data["custom"] else 0
	_pattern.selected = data["pattern"]
	_finish.selected = data["finish"]
	_aero.selected = data["aero"]
	for key: String in _swatches:
		(_swatches[key] as ColorPickerButton).color = data[key]
	var number: int = data["number"] if data["number"] > 0 else int(RosterData.driver(driver)["number"])
	_number.value = number
	_number_label.text = "#%d" % number
	if CarCustom.clean_tag(_tag.text) != data["tag"]:
		_tag.text = data["tag"]
	_filling = false
