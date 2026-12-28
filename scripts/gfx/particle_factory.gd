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

static func rain(amount: int, area: float, streak: float, alpha: float) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(area, 1.0, area)
	pm.direction = Vector3(0.08, -1, 0.03)
	pm.spread = 2.0
	pm.initial_velocity_min = 24.0
	pm.initial_velocity_max = 30.0
	pm.gravity = Vector3(0, -4, 0)
	var p := _emitter(amount, 0.7, pm, _quad(Vector2(0.008, streak), Color(0.75, 0.82, 0.93, alpha), BaseMaterial3D.BILLBOARD_FIXED_Y, 0.0, false, 2.0))
	p.visibility_aabb = AABB(Vector3(-area, -30, -area), Vector3(area * 2, 40, area * 2))
	p.preprocess = 0.7
	return p

static func spray(amount: int) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.75, 0.05, 0.1)
	pm.direction = Vector3(0, 0.45, 1)
	pm.spread = 16.0
	pm.initial_velocity_min = 5.0
	pm.initial_velocity_max = 13.0
	pm.gravity = Vector3(0, -3.5, 0)
	pm.scale_min = 0.7
	pm.scale_max = 1.3
	pm.scale_curve = _grow(0.5, 2.6)
	pm.color_ramp = _fade(0.11)
	return _emitter(amount, 0.95, pm, _quad(Vector2(1.0, 1.0), Color(0.80, 0.84, 0.90, 1.0), BaseMaterial3D.BILLBOARD_PARTICLES, 0.0, true, 2.5))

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
