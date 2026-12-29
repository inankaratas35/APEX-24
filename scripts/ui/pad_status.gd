class_name PadStatus
extends Label
## "Controller connected: name", kept current as pads come and go.

func _init(size: int = 16) -> void:
	add_theme_font_size_override("font_size", size)
	add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))

func _ready() -> void:
	Input.joy_connection_changed.connect(_refresh)
	_refresh()

static func describe(names: Array) -> String:
	return Loc.t("pad_none") if names.is_empty() else Loc.t("pad_connected") % ", ".join(names)

func _refresh(_device: int = 0, _connected: bool = false) -> void:
	var names: Array = Input.get_connected_joypads().map(func(d: int) -> String: return Input.get_joy_name(d))
	text = describe(names)
	add_theme_color_override("font_color", UiKit.DIM if names.is_empty() else Color(0.3, 1.0, 0.55))
