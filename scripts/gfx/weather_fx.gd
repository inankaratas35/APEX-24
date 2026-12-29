class_name WeatherFx
extends Node3D
## Two layers of rain that follow the active camera.

var _near: GPUParticles3D
var _far: GPUParticles3D

const DROPS := preload("res://shaders/lens_drops.gdshader")

var _fall := Vector3(0.0, -27.0, 0.0)     # how the rain moves past the viewer
var _last := Vector3.INF
var _lens: CanvasLayer
var _glass: ColorRect

func _ready() -> void:
	_near = ParticleFactory.rain(2400, 12.0, 0.45, 0.34)
	_far = ParticleFactory.rain(4000, 42.0, 0.8, 0.18)
	add_child(_near)
	add_child(_far)
	_lens = CanvasLayer.new()
	_lens.layer = 0
	add_child(_lens)
	_glass = ColorRect.new()
	_glass.set_anchors_preset(Control.PRESET_FULL_RECT)
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = DROPS
	_glass.material = material
	_lens.add_child(_glass)
	_lens.visible = false

func fall() -> Vector3:
	return _fall

func drops_visible() -> bool:
	return _lens.visible

func update_weather(camera: Camera3D, amount: float, delta: float = 0.016) -> void:
	_lens.visible = amount > 0.05 and Settings.lens_drops and camera != null
	if camera == null:
		return
	var at := camera.global_position
	var velocity := Vector3.ZERO
	# A camera cut is not a speed.
	if _last.is_finite() and delta > 0.0 and at.distance_to(_last) < 110.0 * delta:
		velocity = (at - _last) / delta
	_last = at
	_fall = _fall.lerp(Vector3(0.0, -27.0, 0.0) - velocity, clampf(delta * 8.0, 0.0, 1.0))
	if _lens.visible:
		(_glass.material as ShaderMaterial).set_shader_parameter("amount", clampf(amount, 0.0, 1.0))
	var forward := -camera.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	# Rain falls where the camera is about to be, not where it was.
	var lead := Vector3(velocity.x, 0.0, velocity.z) * 0.3
	_near.global_position = at + forward * 8.0 + lead + Vector3.UP * 10.0
	_far.global_position = at + forward * 30.0 + lead + Vector3.UP * 14.0
	var density := float(Settings.gfx["rain"])
	var stretch := 1.0 + clampf(Vector2(velocity.x, velocity.z).length() / 45.0, 0.0, 1.6)
	for p in [_near, _far]:
		var material := (p as GPUParticles3D).draw_pass_1.surface_get_material(0) as ShaderMaterial
		material.set_shader_parameter("fall", _fall)
		material.set_shader_parameter("stretch", stretch)
		# The distant sheet is the first thing to go on slow GPUs.
		p.emitting = amount > 0.05 and (p == _near or density > 0.4)
		p.visible = p.emitting
		if p.emitting:
			p.amount_ratio = clampf(amount * density, 0.1, 1.0)
