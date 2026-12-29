extends Node
## The clear-weather look: a low warm sun, cool shade, hazy distance, and the trees by the
## road throwing shadows on it from the High preset up.
##   godot --headless --path . res://tools/light_test.tscn

var _failures := 0

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	_failures += 0 if ok else 1

func _casting(list: Array) -> int:
	return list.filter(func(m: MultiMeshInstance3D) -> bool: return m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF).size()

func _run() -> void:
	Settings.save_path = "user://light_test.cfg"
	Settings.use_default_assists()
	Settings.preset = 3
	Settings.gfx = Settings.PRESETS[3].duplicate()

	var sunny: Dictionary = EnvironmentController.LOOKS["sunny"]
	_check(sunny["sun_elevation"] >= 20.0 and sunny["sun_elevation"] <= 28.0, "the sun stands %.0f degrees up" % sunny["sun_elevation"])
	var warm: Color = sunny["sun_color"]
	_check(warm.r > warm.g and warm.g > warm.b and warm.b < 0.8, "its light is warm (%s)" % warm)
	for name: String in EnvironmentController.LOOKS:
		_check((EnvironmentController.LOOKS[name] as Dictionary).keys().size() == sunny.keys().size(), "%s has every key, so weather can blend" % name)

	var env := EnvironmentController.new()
	add_child(env)
	env.setup("sunny", false)
	var e := env.environment
	_check(e.ambient_light_sky_contribution < 1.0 and e.ambient_light_color.b > e.ambient_light_color.r, "shade is lit cool")
	_check(e.fog_aerial_perspective > 0.0, "distance fades into the sky")
	_check(env.sun.shadow_blur > 1.0, "shadow edges are soft on High")
	_check(e.tonemap_mode == Environment.TONE_MAPPER_FILMIC, "clear days use the gentler filmic curve")
	env.free()
	var wet := EnvironmentController.new()
	add_child(wet)
	wet.setup("rain", false)
	_check(wet.environment.tonemap_mode == Environment.TONE_MAPPER_ACES, "rain keeps its own")
	# Rain: a bright milky sky, clear close by, the distance lost in murk of the same colour.
	var rain: Dictionary = EnvironmentController.LOOKS["rain"]
	for key in ["horizon", "zenith"]:
		var c: Color = rain[key]
		_check(c.get_luminance() > 0.55 and c.s < 0.14, "the rain %s is a light neutral grey (%.2f, saturation %.2f)" % [key, c.get_luminance(), c.s])
	var w: Environment
	var again := EnvironmentController.new()
	add_child(again)
	again.setup("rain", false)
	w = again.environment
	_check(w.fog_mode == Environment.FOG_MODE_DEPTH and w.fog_depth_begin >= 50.0 and w.fog_depth_begin <= 80.0, "clear to %.0f m" % w.fog_depth_begin)
	_check(w.fog_depth_end >= 280.0 and w.fog_depth_end <= 420.0 and w.fog_density > 0.9, "gone by %.0f m" % w.fog_depth_end)
	_check(w.fog_light_color.is_equal_approx(rain["horizon"]), "the murk is the colour of the horizon")
	_check(w.ssr_depth_tolerance > 0.4, "reflections reach for thin things on the wet road")
	_check(w.ssr_max_steps >= 192 and w.ssr_fade_out <= 1.0, "and carry far enough to stretch down it (%d steps, fade %.1f)" % [w.ssr_max_steps, w.ssr_fade_out])
	again.free()
	var changing := EnvironmentController.new()
	add_child(changing)
	changing.setup("dynamic", false)
	var d := changing.environment
	_check(d.fog_mode == Environment.FOG_MODE_EXPONENTIAL and is_equal_approx(d.fog_density, sunny["fog"]) and d.ssr_depth_tolerance < 0.35, "a dry day is as before")
	changing.update_weather(70.0)
	var ends := d.fog_depth_end
	changing.update_weather(120.0)
	_check(d.fog_mode == Environment.FOG_MODE_DEPTH and d.fog_depth_end < ends, "the murk closes in as the rain arrives")
	changing.update_weather(299.0)
	_check(d.fog_mode == Environment.FOG_MODE_EXPONENTIAL, "and lifts again")
	changing.free()

	var track := TrackGenerator.new()
	add_child(track)
	track.build(0)
	var scenery: SceneryBuilder = track.get_children().filter(func(n: Node) -> bool: return n is SceneryBuilder)[0]
	var near: Array = scenery.roadside_vegetation()
	_check(near.size() > 0, "there are trees by the road")
	_check(_casting(near) == near.size(), "they cast shadows on High (%d of %d)" % [_casting(near), near.size()])
	var all: Array = scenery.vegetation()
	_check(_casting(all) == near.size(), "the woods behind do not (%d of %d cast)" % [_casting(all), all.size()])
	Settings.gfx = Settings.PRESETS[2].duplicate()
	scenery.apply_graphics()
	_check(_casting(all) == 0, "Medium casts none")

	print("LIGHT TEST: %d failure(s)" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)
