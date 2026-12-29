class_name CameraRig
extends Node3D
## Broadcast chase camera, T-cam and cockpit view, with speed FOV and radial blur.

const BLUR := preload("res://shaders/motion_blur.gdshader")
const MODES := ["chase", "tcam", "cockpit"]
## The T-cam on the air intake.  Fixed to the car, so the halo and front tyres sit still in
## the frame and the world moves: on 16:9 the horizon is a little over a quarter down, the top
## of the halo is mid screen and both front tyres are whole.
const TCAM_EYE := Vector3(0.0, 1.22, 0.60)
const TCAM_PITCH := 14.0
const TCAM_FOV := 58.5

var camera: Camera3D
var mode := 0
var look_back := false
var _looked_back := false
var target: FormulaCarController
var _yaw := 0.0
var _shake_time := 0.0
var _blur_material: ShaderMaterial
var _blur_rect: ColorRect

func _ready() -> void:
	camera = Camera3D.new()
	camera.near = 0.12
	camera.far = 2600.0
	add_child(camera)
	camera.doppler_tracking = Camera3D.DOPPLER_TRACKING_IDLE_STEP
	camera.make_current()
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	_blur_rect = ColorRect.new()
	_blur_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blur_material = ShaderMaterial.new()
	_blur_material.shader = BLUR
	_blur_rect.material = _blur_material
	_blur_rect.visible = false
	layer.add_child(_blur_rect)

func set_target(car: FormulaCarController) -> void:
	target = car
	_yaw = car.yaw

func cycle() -> void:
	mode = (mode + 1) % MODES.size()

## Rigid on the body: it leans with the springs in a corner, dips under braking and shivers
## on a kerb, without any lag of its own.
func _tcam(speed_k: float, facing: float, shake: Vector3, basis: Basis) -> void:
	# Looking back, the camera rises to see over its own rear wing.
	var eye := Vector3(0.0, 1.55, 0.9) if look_back else TCAM_EYE
	var pitch := deg_to_rad(9.0 if look_back else TCAM_PITCH)
	camera.global_transform = Transform3D(
		basis * Basis(Vector3.UP, 0.0 if facing > 0.0 else PI) * Basis(Vector3.RIGHT, -pitch),
		target.global_position + basis * eye + basis * shake * 0.5)
	camera.fov = TCAM_FOV + 5.0 * speed_k

func update_camera(delta: float) -> void:
	if target == null:
		return
	var v := target.speed()
	var speed_k := clampf(v / 95.0, 0.0, 1.0)
	_shake_time += delta
	var shake := Vector3.ZERO
	if target.on_kerb or target.off_track:
		shake = Vector3(sin(_shake_time * 71.0), sin(_shake_time * 93.0), 0) * 0.022 * clampf(v / 30.0, 0.0, 1.0)
	var basis := target.global_transform.basis
	if target.visual != null:
		target.visual.set_helmet_visible(mode != 2)
	var facing := -1.0 if look_back else 1.0
	match mode:
		0:
			_yaw = lerp_angle(_yaw, target.yaw, 1.0 - exp(-delta * 11.0))
			# Snap the chase camera round instead of swinging it through the car.
			if look_back != _looked_back:
				_yaw = target.yaw
				_looked_back = look_back
			var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw)) * facing
			var eye := target.global_position - fwd * (7.0 - speed_k * 0.9) + Vector3.UP * (2.05 - speed_k * 0.2)
			camera.global_position = eye + shake
			camera.look_at(target.global_position + fwd * 6.0 + Vector3.UP * 0.55)
			camera.fov = 60.0 + 20.0 * speed_k
		1:
			_tcam(speed_k, facing, shake, basis)
		_:
			camera.global_position = target.global_position + basis * Vector3(0, 0.845, 0.08) + shake
			if look_back:
				camera.global_position = target.global_position + basis * Vector3(0, 1.2, 0.9) + shake
			camera.look_at(target.global_position + basis * Vector3(0, 0.66, -8.0 * facing))
			camera.fov = 72.0 + 12.0 * speed_k
	var strength := 0.075 * clampf((v - 35.0) / 60.0, 0.0, 1.0) if Settings.gfx["motion_blur"] else 0.0
	_blur_rect.visible = strength > 0.004
	_blur_material.set_shader_parameter("strength", strength)
