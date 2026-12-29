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
	wet.free()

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
