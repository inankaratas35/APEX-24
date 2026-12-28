class_name WeatherFx
extends Node3D
## Two layers of rain that follow the active camera.

var _near: GPUParticles3D
var _far: GPUParticles3D

func _ready() -> void:
	_near = ParticleFactory.rain(2400, 12.0, 0.45, 0.34)
	_far = ParticleFactory.rain(4000, 42.0, 0.8, 0.18)
	add_child(_near)
	add_child(_far)

func update_weather(camera: Camera3D, amount: float) -> void:
	if camera == null:
		return
	var forward := -camera.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	_near.global_position = camera.global_position + forward * 8.0 + Vector3.UP * 10.0
	_far.global_position = camera.global_position + forward * 30.0 + Vector3.UP * 14.0
	for p in [_near, _far]:
		p.emitting = amount > 0.05
		if amount > 0.05:
			p.amount_ratio = clampf(amount, 0.1, 1.0)
