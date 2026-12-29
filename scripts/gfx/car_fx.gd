class_name CarFx
extends Node3D
## Per-car particle rig, attached to the car node.

var spray: GPUParticles3D
var sparks: GPUParticles3D
var smoke: GPUParticles3D
var engine_smoke: GPUParticles3D

const SPRAY_SLOW := 22.0    # 80 km/h: only a little below this
const SPRAY_FAST := 55.6    # 200 km/h: as thick as it gets

func _ready() -> void:
	spray = ParticleFactory.spray(int(Settings.gfx["spray"]))
	spray.position = Vector3(0, 0.18, 2.2)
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
		var pace := clampf((speed - SPRAY_SLOW) / (SPRAY_FAST - SPRAY_SLOW), 0.0, 1.0)
		spray.amount_ratio = clampf(lerpf(0.1, 1.0, pace) * wetness, 0.05, 1.0)
		var cloud := spray.draw_pass_1.surface_get_material(0) as ShaderMaterial
		cloud.set_shader_parameter("thickness", lerpf(0.5, 1.0, pace))
		cloud.set_shader_parameter("lamp", 1.0 if wetness > 0.2 else 0.0)
		cloud.set_shader_parameter("lamp_world", global_transform * Vector3(0.0, 0.4, 2.7))
	sparks.emitting = near and ((speed > 45.0 and on_kerb and wetness < 0.6) or scraping)
	smoke.emitting = near and lockup and wetness < 0.4
