class_name CarFx
extends Node3D
## Per-car particle rig, attached to the car node.

var spray: GPUParticles3D
var sparks: GPUParticles3D
var smoke: GPUParticles3D
var engine_smoke: GPUParticles3D

func _ready() -> void:
	spray = ParticleFactory.spray(int(Settings.gfx["spray"]))
	spray.position = Vector3(0, 0.15, 2.25)
	add_child(spray)
	sparks = ParticleFactory.sparks()
	sparks.position = Vector3(0, 0.08, 1.6)
	add_child(sparks)
	smoke = ParticleFactory.smoke()
	smoke.position = Vector3(0, 0.12, -1.8)
	add_child(smoke)
	engine_smoke = ParticleFactory.smoke()
	engine_smoke.position = Vector3(0, 0.7, 1.7)
	engine_smoke.lifetime = 1.8
	add_child(engine_smoke)

## near is false for cars too far away to be worth simulating.
func update_fx(speed: float, wetness: float, on_kerb: bool, lockup: bool, near: bool, engine_damaged: bool = false, scraping: bool = false) -> void:
	engine_smoke.emitting = engine_damaged
	var spraying := near and wetness > 0.15 and speed > 8.0
	spray.emitting = spraying
	spray.visible = spraying
	if spraying:
		spray.amount_ratio = clampf(wetness * speed / 60.0, 0.1, 1.0)
	sparks.emitting = near and ((speed > 45.0 and on_kerb and wetness < 0.6) or scraping)
	smoke.emitting = near and lockup and wetness < 0.4
