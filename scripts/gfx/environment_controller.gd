class_name EnvironmentController
extends Node3D
## Sky, sun, fog, GI and post processing.  Weather is a dictionary of numbers/colours so
## presets can be blended smoothly for dynamic races.

const SKY := preload("res://shaders/sky_clouds.gdshader")

const LOOKS := {
	"sunny": {"zenith": Color(0.10, 0.28, 0.66), "horizon": Color(0.62, 0.74, 0.90), "cloud_light": Color(1.0, 0.98, 0.95), "cloud_dark": Color(0.52, 0.58, 0.70),
		"coverage": 0.36, "density": 0.9, "sun_color": Color(1.0, 0.95, 0.86), "sun_energy": 1.6, "sun_elevation": 48.0, "ambient": 0.9, "fog": 0.0002, "wet": 0.0, "rain": 0.0, "stars": 0.0, "night": 0.0, "exposure": 1.0},
	"overcast": {"zenith": Color(0.30, 0.36, 0.46), "horizon": Color(0.58, 0.62, 0.68), "cloud_light": Color(0.80, 0.82, 0.86), "cloud_dark": Color(0.34, 0.37, 0.43),
		"coverage": 0.78, "density": 1.2, "sun_color": Color(0.85, 0.88, 0.95), "sun_energy": 0.7, "sun_elevation": 52.0, "ambient": 1.1, "fog": 0.0007, "wet": 0.0, "rain": 0.0, "stars": 0.0, "night": 0.0, "exposure": 1.0},
	"rain": {"zenith": Color(0.22, 0.27, 0.35), "horizon": Color(0.52, 0.57, 0.64), "cloud_light": Color(0.66, 0.70, 0.77), "cloud_dark": Color(0.22, 0.25, 0.30),
		"coverage": 0.95, "density": 1.5, "sun_color": Color(0.72, 0.78, 0.90), "sun_energy": 0.8, "sun_elevation": 55.0, "ambient": 1.5, "fog": 0.0024, "wet": 1.0, "rain": 1.0, "stars": 0.0, "night": 0.0, "exposure": 1.2},
	"sunset": {"zenith": Color(0.14, 0.18, 0.45), "horizon": Color(0.98, 0.52, 0.24), "cloud_light": Color(1.0, 0.68, 0.45), "cloud_dark": Color(0.36, 0.22, 0.36),
		"coverage": 0.42, "density": 1.0, "sun_color": Color(1.0, 0.56, 0.28), "sun_energy": 1.7, "sun_elevation": 11.0, "ambient": 0.9, "fog": 0.0006, "wet": 0.0, "rain": 0.0, "stars": 0.0, "night": 0.0, "exposure": 1.0},
	"night": {"zenith": Color(0.004, 0.007, 0.022), "horizon": Color(0.045, 0.055, 0.11), "cloud_light": Color(0.09, 0.10, 0.16), "cloud_dark": Color(0.02, 0.025, 0.045),
		"coverage": 0.30, "density": 0.8, "sun_color": Color(0.55, 0.66, 1.0), "sun_energy": 0.35, "sun_elevation": 38.0, "ambient": 1.4, "fog": 0.0007, "wet": 0.0, "rain": 0.0, "stars": 1.0, "night": 1.0, "exposure": 1.1},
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

func update_weather(race_time: float) -> void:
	if weather == "dynamic":
		_apply_look(_look_for(weather, race_time))

func _apply_look(l: Dictionary) -> void:
	look = l
	wetness = l["wet"]
	rain = l["rain"]
	night = l["night"]
	RenderingServer.global_shader_parameter_set("apex_wetness", wetness)
	for key in ["zenith", "horizon", "cloud_light", "cloud_dark", "coverage", "density", "stars"]:
		sky_material.set_shader_parameter(key, l[key])
	sky_material.set_shader_parameter("sun_glow", clampf(float(l["sun_energy"]) - 0.4, 0.05, 1.0))
	sun.light_color = l["sun_color"]
	sun.light_energy = l["sun_energy"]
	sun.rotation_degrees = Vector3(-float(l["sun_elevation"]), 35.0, 0.0)
	environment.ambient_light_energy = l["ambient"]
	environment.fog_density = l["fog"]
	environment.fog_light_color = (l["horizon"] as Color)
	environment.tonemap_exposure = l["exposure"]
	_apply_ssr()

func _apply_ssr() -> void:
	environment.ssr_enabled = Settings.gfx["ssr"]
	environment.ssr_max_steps = int(lerpf(24.0, 96.0 if Settings.preset == 3 else 48.0, wetness))
	environment.ssr_fade_in = 0.1
	environment.ssr_fade_out = 2.5
	environment.ssr_depth_tolerance = 0.3

func apply_graphics() -> void:
	if environment == null:
		return
	_apply_ssr()
	environment.sdfgi_enabled = Settings.gfx["sdfgi"]
	environment.sdfgi_cascades = 4 if Settings.preset == 3 else 2
	environment.sdfgi_min_cell_size = 0.8 if Settings.preset == 3 else 1.6
	environment.sdfgi_use_occlusion = false
	environment.ssao_enabled = Settings.gfx["ssao"]
	environment.ssao_radius = 1.4
	environment.ssao_intensity = 2.4
	environment.ssil_enabled = Settings.gfx["ssil"]
	environment.ssil_radius = 4.0
	sky_material.set_shader_parameter("cloud_steps", int(Settings.gfx["clouds"]))
	var viewport := get_viewport()
	viewport.msaa_3d = Viewport.MSAA_4X if Settings.preset == 3 else Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if Settings.preset == 3 else Viewport.SCREEN_SPACE_AA_FXAA
	var quality := int(Settings.gfx["shadows"])
	RenderingServer.directional_shadow_atlas_set_size([2048, 2048, 4096, 8192][quality], true)
	sun.directional_shadow_max_distance = [90.0, 140.0, 200.0, 340.0][quality]
