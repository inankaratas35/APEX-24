class_name UiKit
extends RefCounted
## Small helpers that give every screen the same broadcast look.

const RED := Color(0.88, 0.02, 0.06)
const INK := Color(0.04, 0.05, 0.07, 0.88)
const DIM := Color(0.65, 0.68, 0.74)

static var _font: FontVariation

## The racing face: the built-in font made heavy and leaning, with figures of one width.
## No font file is shipped; Turkish letters come with the built-in one.
static func font() -> Font:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = ThemeDB.fallback_font
		_font.variation_embolden = 0.65
		_font.variation_transform = Transform2D(Vector2(1.0, 0.2), Vector2(0.0, 1.0), Vector2.ZERO)
		_font.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	return _font

## A car's colour made bright enough to read over a dark plate.
static func accent(colour: Color) -> Color:
	var out := colour
	for i in 4:
		if out.get_luminance() >= 0.42:
			break
		out = out.lerp(Color.WHITE, 0.3)
	return out

## A leaning plate: the shape every HUD part sits on.
static func slab(canvas: CanvasItem, rect: Rect2, colour: Color, lean: float = 12.0) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([rect.position + Vector2(lean, 0), Vector2(rect.end.x, rect.position.y),
		rect.end - Vector2(lean, 0), Vector2(rect.position.x, rect.end.y)]), colour)

## Text in the racing face, shrunk if need be to fit `width`.  `at` is the baseline.
static func write(canvas: CanvasItem, at: Vector2, text: String, size: int, colour: Color = Color.WHITE,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	var face := font()
	while width > 0.0 and size > 9 and face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
		size -= 1
	canvas.draw_string_outline(face, at, text, align, width, size, maxi(size / 7, 3), Color(0, 0, 0, 0.55 * colour.a))
	canvas.draw_string(face, at, text, align, width, size, colour)

static func box(color: Color, radius: int = 6, pad: int = 10, accent: Color = Color.TRANSPARENT, lean: float = 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.skew = Vector2(lean, 0.0)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	if accent.a > 0.0:
		s.border_width_left = 5
		s.border_color = accent
	return s

static func label(text: String, size: int = 20, color: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	if size >= 22:
		l.add_theme_font_override("font", font())
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	return l

## Dimmed wrapping paragraph.
static func note(text: String, width: float, size: int = 14) -> Label:
	var l := label(text, size, DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	return l

static func button(text: String, action: Callable, width: float = 320.0, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 46)
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_font_override("font", font())
	var base := RED if primary else Color(0.10, 0.11, 0.15, 0.94)
	b.add_theme_stylebox_override("normal", box(base, 2, 10, Color.WHITE if primary else RED, 0.18))
	b.add_theme_stylebox_override("hover", box(base.lightened(0.15), 2, 10, Color.WHITE, 0.18))
	b.add_theme_stylebox_override("pressed", box(RED.darkened(0.2), 2, 10, Color.WHITE, 0.18))
	b.add_theme_stylebox_override("disabled", box(Color(0.08, 0.08, 0.1, 0.7), 2, 10, Color.TRANSPARENT, 0.18))
	b.add_theme_stylebox_override("focus", box(Color(1, 1, 1, 0.08), 2, 10, Color.WHITE, 0.18))
	b.pressed.connect(action)
	return b

static func panel(padding: int = 18) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(Color(INK, 0.82), 4, padding, RED, 0.025))
	return p

static func vbox(separation: int = 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", separation)
	return v

static func hbox(separation: int = 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", separation)
	return h

static func row(title: String, control: Control, title_width: float = 260.0) -> HBoxContainer:
	var h := hbox(14)
	var l := label(title, 18, DIM)
	l.custom_minimum_size.x = title_width
	h.add_child(l)
	control.custom_minimum_size.x = maxf(control.custom_minimum_size.x, 240.0)
	h.add_child(control)
	return h

static func option(items: Array, selected: int, on_change: Callable) -> OptionButton:
	var o := OptionButton.new()
	for item in items:
		o.add_item(str(item))
	o.selected = selected
	o.item_selected.connect(on_change)
	return o

static func toggle(value: bool, on_change: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.button_pressed = value
	c.toggled.connect(on_change)
	return c

## Full-screen root that survives window resizing.
static func screen(parent: Node) -> Control:
	var layer := CanvasLayer.new()
	layer.layer = 2
	parent.add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	var pad := PadFocus.new()
	pad.name = "Pad"
	root.add_child(pad)
	return root

static func place(control: Control, preset: Control.LayoutPreset, margin: int = 24) -> void:
	control.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, margin)
	var left := preset in [Control.PRESET_TOP_LEFT, Control.PRESET_BOTTOM_LEFT, Control.PRESET_CENTER_LEFT]
	var right := preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_RIGHT]
	var top := preset in [Control.PRESET_TOP_LEFT, Control.PRESET_TOP_RIGHT, Control.PRESET_CENTER_TOP]
	var bottom := preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_BOTTOM]
	control.grow_horizontal = Control.GROW_DIRECTION_END if left else (Control.GROW_DIRECTION_BEGIN if right else Control.GROW_DIRECTION_BOTH)
	control.grow_vertical = Control.GROW_DIRECTION_END if top else (Control.GROW_DIRECTION_BEGIN if bottom else Control.GROW_DIRECTION_BOTH)
