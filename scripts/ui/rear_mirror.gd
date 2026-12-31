class_name RearMirror
extends Control
## The mirror at the top of the screen: a second, small view of the road behind, flipped as
## a mirror would show it.  It is drawn at half rate, without the dearer screen effects, and
## not at all while it is hidden.

const SHADER := "
shader_type canvas_item;
uniform vec2 extent = vec2(400.0, 90.0);
uniform float corner = 18.0;
uniform float frame = 3.0;

void fragment() {
	vec2 p = (UV - 0.5) * extent;
	vec2 q = abs(p) - extent * 0.5 + corner;
	float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
	// Left is left: what is on the car's left shows on the left of the glass.
	vec3 glass = texture(TEXTURE, vec2(1.0 - UV.x, UV.y)).rgb;
	glass *= 1.0 - 0.28 * smoothstep(0.30, 0.52, abs(UV.x - 0.5)) - 0.12 * smoothstep(0.2, 0.5, abs(UV.y - 0.5));
	vec3 rim = mix(vec3(0.035, 0.038, 0.048), vec3(0.20, 0.21, 0.25), smoothstep(1.3, 0.0, abs(edge + frame - 0.6)));
	COLOR = vec4(mix(glass, rim, smoothstep(-frame - 0.6, -frame + 0.6, edge)), 1.0 - smoothstep(-0.7, 0.7, edge));
}
"
const WIDTH_SHARE := 0.235          # of the screen
const ASPECT := 4.6                 # width over height
const RATE := 1.0 / 30.0
const RESOLUTION := 1.0             # of the pixels it covers
const FOV := 54.0                   # across
const EYE := Vector3(0.0, 1.12, 2.95)   # just behind the rear wing: the own car is not in it
const REACH := 75.0               # the sun shadows are drawn again for this view: keep it short
const COSTLY: Array[String] = ["glow_enabled", "ssr_enabled", "ssao_enabled", "ssil_enabled", "sdfgi_enabled", "volumetric_fog_enabled"]
## Render layer of what cannot be made out in the glass: crowd, grass, fence wire, the
## drivers' arms.  The mirror does not draw it.
const UNSEEN := 1 << 9

var _viewport: SubViewport
var _camera: Camera3D
var _view: TextureRect
var _material: ShaderMaterial
var _environment: Environment    # the world's, less the dearer effects
var _source: Environment         # the one it was taken from
var _follow: Array = []          # the settings kept in step with it
var _clock := RATE
var _stale := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(360, 78)
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	_viewport.positional_shadow_atlas_size = 0
	_viewport.gui_disable_input = true
	_viewport.handle_input_locally = false
	_viewport.audio_listener_enable_3d = false
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = FOV
	_camera.near = 0.2
	_camera.far = REACH
	_camera.cull_mask = 0xFFFFF & ~UNSEEN
	_viewport.add_child(_camera)
	_camera.make_current()
	_view = TextureRect.new()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.texture = _viewport.get_texture()
	var shader := Shader.new()
	shader.code = SHADER
	_material = ShaderMaterial.new()
	_material.shader = shader
	_view.material = _material
	add_child(_view)

## The size it takes on a screen `wide` logical pixels across.
static func size_for(wide: float) -> Vector2:
	var across := roundf(wide * WIDTH_SHARE)
	return Vector2(across, roundf(across / ASPECT))

func place(wide: float, top: float, scale_: float) -> void:
	size = size_for(wide)
	position = Vector2(roundf((wide - size.x) * 0.5), top)
	_view.size = size
	_material.set_shader_parameter("extent", size)
	var pixels := Vector2i((size * scale_ * RESOLUTION).max(Vector2(96, 24)))
	if _viewport.size != pixels:
		_viewport.size = pixels

## The camera that looks back.
func lens() -> Camera3D:
	return _camera

## True while it is being drawn, so the race keeps dressing the cars behind.
func drawing() -> bool:
	return visible

## The size of the picture it renders.
func pixels() -> Vector2i:
	return _viewport.size

func _copy(world: Environment) -> void:
	_source = world
	_environment = world.duplicate()
	for key: String in COSTLY:
		_environment.set(key, false)
	_follow = world.get_property_list().filter(func(p: Dictionary) -> bool:
		return p["usage"] & PROPERTY_USAGE_STORAGE and not COSTLY.has(p["name"]) and not String(p["name"]).begins_with("resource_") and p["name"] != "script"
	).map(func(p: Dictionary) -> String: return p["name"])
	_camera.environment = _environment

## Shows or hides it and, while shown, follows `car`, a new picture 30 times a second.
func refresh(delta: float, on: bool, car: Node3D, world: Environment) -> void:
	if on != visible:
		visible = on
		_clock = RATE
		_stale = 0.0
		if not on:
			_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if not on:
		return
	_stale -= delta
	if world != null and world != _source:
		_copy(world)
	elif world != null and _stale <= 0.0:
		# The weather moves the sky and fog about: follow what has changed.  A fresh copy
		# each time would cost a stutter.
		_stale = 0.5
		for key: String in _follow:
			var value: Variant = world.get(key)
			if _environment.get(key) != value:
				_environment.set(key, value)
	_clock += delta
	if _clock < RATE:
		return
	_clock = fmod(_clock, RATE)
	var basis := car.global_transform.basis
	_camera.global_transform = Transform3D(basis * Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.05),
		car.global_position + basis * EYE)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
