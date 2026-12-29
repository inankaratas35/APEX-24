extends Node
## Rain effects: rear lights and LED strips, red glow on the nearest cars, the spray cloud,
## rain that slants with speed, and drops on the lens.
##   godot --headless --path . res://tools/spray_test.tscn

var _failures := 0

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	_failures += 0 if ok else 1

func _run() -> void:
	Settings.save_path = "user://spray_test.cfg"
	Settings.use_default_assists()
	Settings.preset = 3
	Settings.gfx = Settings.PRESETS[3].duplicate()

	# The cloud behind a car: thin when slow, dense when fast, none on a dry road.
	var fx := CarFx.new()
	add_child(fx)
	fx.update_fx(15.0, 1.0, false, false, true)
	var slow := fx.spray.amount_ratio
	_check(fx.spray.emitting and slow < 0.2, "a little spray at 55 km/h (%.2f)" % slow)
	fx.update_fx(62.0, 1.0, false, false, true)
	_check(fx.spray.amount_ratio > 0.9, "a thick one at 220 km/h (%.2f)" % fx.spray.amount_ratio)
	fx.update_fx(62.0, 0.5, false, false, true)
	_check(fx.spray.amount_ratio < 0.7, "less on a drying road")
	fx.update_fx(62.0, 0.0, false, false, true)
	_check(not fx.spray.emitting, "none when dry")
	_check(fx.spray.amount == Settings.gfx["spray"], "particle count follows the preset")
	var cloud := fx.spray.draw_pass_1.surface_get_material(0) as ShaderMaterial
	_check(cloud != null and cloud.get_shader_parameter("puff") != null, "soft smoke puffs")
	var motion := fx.spray.process_material as ParticleProcessMaterial
	_check(motion.angle_max - motion.angle_min >= 180.0 and motion.inherit_velocity_ratio > 0.05, "turned at random and dragged along behind the wheels")
	fx.free()

	# Lamps bloom harder in the rain and at night; the dry look is left as it was.
	for entry in [["rain", Environment.GLOW_BLEND_MODE_SCREEN], ["night", Environment.GLOW_BLEND_MODE_SCREEN], ["sunny", Environment.GLOW_BLEND_MODE_SOFTLIGHT]]:
		var sky := EnvironmentController.new()
		add_child(sky)
		sky.setup(entry[0], false)
		_check(sky.environment.glow_blend_mode == entry[1], "glow mode in %s" % entry[0])
		sky.free()

	# Lamps and strips.
	var car := CarVisual.new()
	add_child(car)
	car.setup(0)
	car.rain_lights = false
	car.update_visual(0.016, 20.0, 0.0, false, false)
	_check(car.strips().size() == 2 and float(car.strip_material().get_shader_parameter("brightness")) == 0.0, "two endplate strips, dark in the dry")
	car.rain_lights = true
	car.update_visual(0.016, 20.0, 0.0, false, true)
	_check(float(car.strip_material().get_shader_parameter("brightness")) > 2.0, "lit in the rain, well over the glow threshold")
	car.free()

	var lights := RainLights.new()
	add_child(lights)
	var camera := Camera3D.new()
	add_child(camera)
	var cars: Array = []
	for i in 9:
		var node := Node3D.new()
		node.position = Vector3(0, 0, -i * 7.0)
		add_child(node)
		cars.append(node)
	camera.position = Vector3(0, 1.5, 6.0)
	lights.update(cars, 0, camera, 1.0)
	var lamps := lights.find_children("*", "OmniLight3D", true, false).filter(func(l: OmniLight3D) -> bool: return l.visible)
	_check(lamps.size() >= 3 and lamps.size() <= 5, "red light on the player and the nearest cars (%d)" % lamps.size())
	var first: OmniLight3D = lamps[0]
	_check(not first.shadow_enabled and first.omni_range <= 6.0 and first.light_color.r > 0.8 and first.light_color.g < 0.2, "short, red and shadowless")
	_check(first.global_position.distance_to(cars[0].position) < 3.5, "at the back of the car")
	var streaks := lights.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.visible)
	_check(streaks.size() == lamps.size(), "each leaving a streak on the road")
	lights.update(cars, 0, camera, 0.0)
	_check(lights.find_children("*", "OmniLight3D", true, false).filter(func(l: OmniLight3D) -> bool: return l.visible).is_empty(), "off in the dry")
	lights.free()

	# Rain slants against the way you are travelling, and drops sit on the lens.
	var weather := WeatherFx.new()
	add_child(weather)
	camera.position = Vector3.ZERO
	weather.update_weather(camera, 1.0, 0.016)
	_check(absf(weather.fall().z) < 2.0, "straight down when standing")
	for k in 40:
		camera.position.z -= 70.0 * 0.016
		weather.update_weather(camera, 1.0, 0.016)
	_check(weather.fall().z > 15.0 and weather.fall().y < -10.0, "slanting at speed (%s)" % weather.fall())
	_check(weather.drops_visible(), "drops on the lens")
	Settings.lens_drops = false
	weather.update_weather(camera, 1.0, 0.016)
	_check(not weather.drops_visible(), "which can be switched off")
	Settings.save_settings()
	Settings.lens_drops = true
	Settings.load_settings()
	_check(not Settings.lens_drops, "and stay off")
	Settings.lens_drops = true
	weather.update_weather(camera, 0.0, 0.016)
	_check(not weather.drops_visible(), "none in the dry")

	print("SPRAY TEST: %d failure(s)" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)
