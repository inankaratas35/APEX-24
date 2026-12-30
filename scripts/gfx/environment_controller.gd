class_name EnvironmentController
extends Node3D
## Sky, sun, fog, GI and post processing.  Weather is a dictionary of numbers/colours so
## presets can be blended smoothly for dynamic races.

const SKY := preload("res://shaders/sky_clouds.gdshader")
const SKY_FLAT := preload("res://shaders/sky_flat.gdshader")

const LOOKS := {
	"sunny": {"zenith": Color(0.10, 0.28, 0.66), "horizon": Color(0.62, 0.74, 0.90), "cloud_light": Color(1.0, 0.98, 0.95), "cloud_dark": Color(0.52, 0.58, 0.70),
		"coverage": 0.36, "density": 0.9, "sun_color": Color(1.0, 0.86, 0.66), "sun_energy": 2.5, "sun_elevation": 24.0, "ambient": 1.0, "fog": 0.00065, "wet": 0.0, "rain": 0.0, "stars": 0.0, "night": 0.0, "exposure": 1.0, "shade": Color(0.30, 0.48, 0.95), "shade_mix": 0.45, "aerial": 0.75, "scatter": 0.22, "filmic": 1.0, "murk": 0.0},
	"overcast": {"zenith": Color(0.30, 0.36, 0.46), "horizon": Color(0.58, 0.62, 0.68), "cloud_light": Color(0.80, 0.82, 0.86), "cloud_dark": Color(0.34, 0.37, 0.43),
		"coverage": 0.78, "density": 1.2, "sun_color": Color(0.85, 0.88, 0.95), "sun_energy": 0.7, "sun_elevation": 52.0, "ambient": 1.1, "fog": 0.0007, "wet": 0.0, "rain": 0.0, "stars": 0.0, "night": 0.0, "exposure": 1.0, "shade": Color(0.0, 0.0, 0.0), "shade_mix": 1.0, "aerial": 0.0, "scatter": 0.0, "filmic": 0.0, "murk": 0.0},
	"rain": {"zenith": Color(0.57, 0.60, 0.64), "horizon": Color(0.70, 0.72, 0.75), "cloud_light": Color(0.93, 0.94, 0.96), "cloud_dark": Color(0.36, 0.39, 0.45),
		"coverage": 0.95, "density": 1.5, "sun_color": Color(0.84, 0.86, 0.90), "sun_energy": 0.75, "sun_elevation": 55.0, "ambient": 1.05, "fog": 0.0024, "wet": 1.0, "rain": 1.0, "stars": 0.0, "night": 0.0, "exposure": 1.0, "shade": Color(0.0, 0.0, 0.0), "shade_mix": 1.0, "aerial": 0.0, "scatter": 0.0, "filmic": 0.0, "murk": 1.0},
	"sunset": {"zenith": Color(0.14, 0.18, 0.45), "horizon": Color(0.98, 0.52, 0.24), "cloud_light": Color(1.0, 0.68, 0.45), "cloud_dark": Color(0.36, 0.22, 0.36),
		"coverage": 0.42, "density": 1.0, "sun_color": Color(1.0, 0.56, 0.28), "sun_energy": 1.7, "sun_elevation": 11.0, "ambient": 0.9, "fog": 0.0006, "wet": 0.0, "rain": 0.0, "stars": 0.0, "night": 0.0, "exposure": 1.0, "shade": Color(0.0, 0.0, 0.0), "shade_mix": 1.0, "aerial": 0.0, "scatter": 0.0, "filmic": 0.0, "murk": 0.0},
	"night": {"zenith": Color(0.004, 0.007, 0.022), "horizon": Color(0.045, 0.055, 0.11), "cloud_light": Color(0.09, 0.10, 0.16), "cloud_dark": Color(0.02, 0.025, 0.045),
		"coverage": 0.30, "density": 0.8, "sun_color": Color(0.55, 0.66, 1.0), "sun_energy": 0.35, "sun_elevation": 38.0, "ambient": 1.4, "fog": 0.0007, "wet": 0.0, "rain": 0.0, "stars": 1.0, "night": 1.0, "exposure": 1.1, "shade": Color(0.0, 0.0, 0.0), "shade_mix": 1.0, "aerial": 0.0, "scatter": 0.0, "filmic": 0.0, "murk": 0.0},
}

var environment: Environment
var sun: DirectionalLight3D
var sky_material: ShaderMaterial
var weather := "sunny"
var wetness := 0.0
var rain := 0.0
var night := 0.0
var look: Dictionary = {}
var _sunset_track := false

func setup(weather_name: String, sunset_track: bool) -> void:
	weather = weather_name
	_sunset_track = sunset_track
	sky_material = ShaderMaterial.new()
	sky_material.shader = SKY
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 6.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.7
	environment.glow_bloom = 0.04
	environment.glow_hdr_threshold = 1.1
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	environment.fog_enabled = true
	environment.fog_sky_affect = 0.15
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.16
	sun.directional_shadow_split_3 = 0.42
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)

	Settings.graphics_changed.connect(apply_graphics)
	_apply_look(_look_for(weather, 0.0))
	apply_graphics()

func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("apex_wetness", 0.0)

func _clear_look() -> String:
	return "sunset" if _sunset_track else "sunny"

## Dynamic weather is a pure function of race time, so host and clients stay in step.
func _look_for(name: String, time: float) -> Dictionary:
	if name != "dynamic":
		if name == "sunny":
			return LOOKS[_clear_look()].duplicate()
		return LOOKS.get(name, LOOKS["sunny"]).duplicate()
	var cycle := [[0.0, _clear_look()], [45.0, "overcast"], [90.0, "rain"], [200.0, "rain"], [250.0, "overcast"], [300.0, _clear_look()]]
	var t := fmod(time, 300.0)
	for i in cycle.size() - 1:
		if t >= cycle[i][0] and t < cycle[i + 1][0]:
			var k := smoothstep(0.0, 1.0, (t - cycle[i][0]) / (cycle[i + 1][0] - cycle[i][0]))
			var out := blend(LOOKS[cycle[i][1]], LOOKS[cycle[i + 1][1]], k)
			# Track dries more slowly than the sky clears.
			if t > 200.0:
				out["wet"] = 1.0 - clampf((t - 200.0) / 95.0, 0.0, 1.0)
			return out
	return LOOKS[_clear_look()].duplicate()

static func blend(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for key in a:
		if a[key] is Color:
			out[key] = (a[key] as Color).lerp(b[key], k)
		else:
			out[key] = lerpf(a[key], b[key], k)
	return out

var eye := 1.0            # how far the viewer's eyes have opened up (see Riviera.adapt)

func set_eye(value: float) -> void:
	if value != eye:
		eye = value
		environment.tonemap_exposure = look["exposure"] * eye

func update_weather(race_time: float) -> void:
	if weather == "dynamic":
		_apply_look(_look_for(weather, race_time))

func _apply_look(l: Dictionary) -> void:
	look = l
	wetness = l["wet"]
	rain = l["rain"]
	night = l["night"]
	RenderingServer.global_shader_parameter_set("apex_wetness", wetness)
	_apply_sky()
	sun.light_color = l["sun_color"]
	sun.rotation_degrees = Vector3(-float(l["sun_elevation"]), 35.0, 0.0)
	_apply_brightness()
	_apply_fog(l)
	# Screen glow lets lamps bloom in the rain and at night without burning out the pale sky;
	# the dry daytime looks keep the gentler soft light.
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN if wetness > 0.2 or night > 0.5 else Environment.GLOW_BLEND_MODE_SOFTLIGHT
	environment.fog_light_color = (l["horizon"] as Color)
	# Far things take on the colour of the sky behind them, and glow towards the sun.
	environment.fog_aerial_perspective = l["aerial"]
	environment.fog_sun_scatter = l["scatter"]
	# Shade is lit by the blue of the sky, so it reads cool against the warm sunlight.
	environment.ambient_light_color = l["shade"]
	environment.ambient_light_sky_contribution = l["shade_mix"]
	environment.tonemap_exposure = l["exposure"] * eye
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC if float(l["filmic"]) > 0.5 else Environment.TONE_MAPPER_ACES
	RenderingServer.global_shader_parameter_set("apex_sky", (l["horizon"] as Color).lerp(l["zenith"], 0.35))
	_apply_ssr()

## Clear air thins evenly with distance.  Rain ("murk") is clear close by and then closes in:
## trees are fading from 150 m and lost by 300 m, in the colour of the horizon.
func _apply_fog(l: Dictionary) -> void:
	var murk: float = l["murk"]
	if murk <= 0.001:
		environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		environment.fog_density = l["fog"]
		environment.fog_sky_affect = 0.15
		return
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = 60.0 * murk
	environment.fog_depth_end = lerpf(1500.0, 320.0, murk)
	environment.fog_depth_curve = 1.0
	environment.fog_density = lerpf(0.65, 0.95, murk)     # the most it can hide
	environment.fog_sky_affect = lerpf(0.15, 0.2, murk)

## Presets without trackside lamps brighten the night so the road stays readable.
func _apply_brightness() -> void:
	var fill := 0.0 if Settings.gfx["lamps"] else night
	sun.light_energy = float(look["sun_energy"]) * (1.0 + 2.2 * fill)
	environment.ambient_light_energy = float(look["ambient"]) * (1.0 + 3.0 * fill)

func _apply_sky() -> void:
	var painted := int(Settings.gfx["clouds"]) <= 0
	sky_material.shader = SKY_FLAT if painted else SKY
	# A painted sky never changes on its own, so its reflection map is baked once.
	environment.sky.radiance_size = Sky.RADIANCE_SIZE_32 if painted else Sky.RADIANCE_SIZE_128
	environment.sky.process_mode = Sky.PROCESS_MODE_QUALITY if painted else Sky.PROCESS_MODE_INCREMENTAL
	for key in ["zenith", "horizon", "cloud_light", "cloud_dark", "coverage", "density", "stars"]:
		sky_material.set_shader_parameter(key, look[key])
	sky_material.set_shader_parameter("sun_glow", clampf(float(look["sun_energy"]) - 0.4, 0.05, 1.0))
	if not painted:
		sky_material.set_shader_parameter("cloud_steps", int(Settings.gfx["clouds"]))

func _apply_ssr() -> void:
	environment.ssr_enabled = Settings.gfx["ssr"]
	# A wet road is a mirror: march much further, fade later, and accept thinner things (fences,
	# trunks, wheels).  The step count sets how many pixels a reflection can reach down the road.
	# What the screen cannot see falls back to the sky's reflection.
	environment.ssr_max_steps = int(lerpf(20.0, 384.0 if Settings.gfx["sdfgi"] else 256.0, wetness))
	environment.ssr_fade_in = lerpf(0.1, 0.05, wetness)
	environment.ssr_fade_out = lerpf(2.5, 0.6, wetness)
	environment.ssr_depth_tolerance = lerpf(0.3, 0.7, wetness)
	# Without screen-space reflections the road fakes its own glare.
	RenderingServer.global_shader_parameter_set("apex_fake_gloss", 0.12 if Settings.gfx["ssr"] else 0.3)

func apply_graphics() -> void:
	if environment == null:
		return
	_apply_ssr()
	_apply_sky()
	_apply_brightness()
	environment.glow_enabled = Settings.gfx["glow"]
	environment.sdfgi_enabled = Settings.gfx["sdfgi"]
	environment.sdfgi_cascades = 2
	environment.sdfgi_min_cell_size = 2.0
	environment.sdfgi_use_occlusion = false
	environment.ssao_enabled = Settings.gfx["ssao"]
	environment.ssao_radius = 1.4
	environment.ssao_intensity = 2.4
	environment.ssil_enabled = Settings.gfx["ssil"]
	environment.ssil_radius = 4.0
	apply_viewport(get_viewport())
	var quality := int(Settings.gfx["shadows"])
	sun.shadow_enabled = quality > 0
	if quality > 0:
		RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 3072, 4096][quality - 1], true)
		sun.directional_shadow_max_distance = [60.0, 110.0, 170.0, 260.0][quality - 1]
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality <= 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_blend_splits = quality >= 3
		sun.shadow_blur = 1.8 if quality >= 3 else 1.0

## Render scale, upscaler and anti-aliasing.  The HUD stays at native resolution.
static func apply_viewport(viewport: Viewport) -> void:
	var scale := clampf(float(Settings.gfx["render_scale"]), 0.5, 1.0)
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if Settings.gfx["fsr"] and scale < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = scale
	viewport.fsr_sharpness = 0.25
	viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(int(Settings.gfx["msaa"]), 0, 2)]
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if Settings.gfx["fxaa"] else Viewport.SCREEN_SPACE_AA_DISABLED
