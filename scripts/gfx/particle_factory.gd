class_name ParticleFactory
extends RefCounted
## Shared GPUParticles3D builders for rain, tyre spray, sparks and smoke.

static func _quad(size: Vector2, color: Color, billboard: int, emission: float = 0.0, textured: bool = true, fade_near: float = 0.0) -> QuadMesh:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = billboard
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	if textured:
		mat.albedo_texture = TextureFactory.soft_dot()
	if fade_near > 0.0:
		# Fade out particles close to the lens so they never fill the screen.
		mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		mat.distance_fade_min_distance = fade_near
		mat.distance_fade_max_distance = fade_near * 4.0
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(color.r, color.g, color.b)
		mat.emission_energy_multiplier = emission
	var mesh := QuadMesh.new()
	mesh.size = size
	mesh.material = mat
	return mesh

static func _emitter(amount: int, lifetime: float, process: ParticleProcessMaterial, mesh: Mesh) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(amount, 1)
	p.lifetime = lifetime
	p.process_material = process
	p.draw_pass_1 = mesh
	p.local_coords = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 30, 60))
	return p

static func _fade(alpha: float) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, alpha))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t

static func _grow(from: float, to: float) -> CurveTexture:
	var c := Curve.new()
	c.max_value = maxf(maxf(from, to), 1.0)
	c.add_point(Vector2(0, from))
	c.add_point(Vector2(1, to))
	var t := CurveTexture.new()
	t.curve = c
	return t

const RAIN_STREAK := preload("res://shaders/rain_streak.gdshader")
const SPRAY := preload("res://shaders/spray.gdshader")

static func rain(amount: int, area: float, streak: float, alpha: float) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(area, 1.0, area)
	pm.direction = Vector3(0.08, -1, 0.03)
	pm.spread = 2.0
	pm.initial_velocity_min = 24.0
	pm.initial_velocity_max = 30.0
	pm.gravity = Vector3(0, -4, 0)
	var material := ShaderMaterial.new()
	material.shader = RAIN_STREAK
	material.set_shader_parameter("tint", Color(0.75, 0.82, 0.93, alpha))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.008, streak)
	quad.material = material
	var p := _emitter(amount, 0.7, pm, quad)
	p.visibility_aabb = AABB(Vector3(-area, -30, -area), Vector3(area * 2, 40, area * 2))
	p.preprocess = 0.7
	return p

## The cloud behind the rear tyres.  Puffs stay in the world, start with much of the car's own
## speed and lose it to drag, so the cloud hangs back and swells.
static func spray(amount: int) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.85, 0.06, 0.2)
	pm.direction = Vector3(0, 0.55, 1)
	pm.spread = 20.0
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 8.0
	pm.inherit_velocity_ratio = 0.55
	pm.damping_min = 26.0
	pm.damping_max = 42.0
	pm.gravity = Vector3(0, -0.9, 0)
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_min = 0.7
	pm.scale_max = 1.35
	pm.scale_curve = _grow(0.85, 3.6)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.08, 0.45, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.68), Color(1, 1, 1, 0.36), Color(1, 1, 1, 0.0)])
	var fade := GradientTexture1D.new()
	fade.gradient = ramp
	pm.color_ramp = fade
	var material := ShaderMaterial.new()
	material.shader = SPRAY
	material.set_shader_parameter("puff", TextureFactory.puff())
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = material
	var p := _emitter(amount, 1.0, pm, quad)
	# Drawn after the road's other see-through things, and seen long after the car has moved on.
	p.visibility_aabb = AABB(Vector3(-45, -6, -45), Vector3(90, 18, 90))
	p.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	return p

static func sparks() -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.5, 0.02, 0.2)
	pm.direction = Vector3(0, 0.3, 1)
	pm.spread = 24.0
	pm.initial_velocity_min = 7.0
	pm.initial_velocity_max = 18.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.color_ramp = _fade(1.0)
	return _emitter(60, 0.45, pm, _quad(Vector2(0.05, 0.05), Color(1.0, 0.62, 0.18, 1.0), BaseMaterial3D.BILLBOARD_PARTICLES, 8.0))

static func smoke() -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.9, 0.05, 0.2)
	pm.direction = Vector3(0, 1, 0.5)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3(0, 0.6, 0)
	pm.scale_curve = _grow(0.4, 2.6)
	pm.color_ramp = _fade(0.3)
	return _emitter(48, 1.2, pm, _quad(Vector2(0.9, 0.9), Color(0.86, 0.86, 0.86, 1.0), BaseMaterial3D.BILLBOARD_PARTICLES))
