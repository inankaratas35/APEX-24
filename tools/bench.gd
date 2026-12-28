extends Node
## Measures average frame time of a running race with individual effects switched off.
##   godot --path . res://tools/bench.tscn

func _ready() -> void:
	_run.call_deferred()

func _measure(label: String) -> void:
	for i in 40:
		await get_tree().process_frame
	var start := Time.get_ticks_usec()
	for i in 90:
		await get_tree().process_frame
	print("%-22s %.1f ms  draws=%d" % [label, (Time.get_ticks_usec() - start) / 90000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])

func _visible_trees(race: Node) -> int:
	var total := 0
	for node in race.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := node as MultiMeshInstance3D
		if mmi.multimesh.visible_instance_count >= 0:
			total += mmi.multimesh.visible_instance_count
	return total

## Measures every preset, then the High preset with effects removed one by one.
func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var had_file := FileAccess.file_exists(Settings.PATH)
	var backup := FileAccess.get_file_as_bytes(Settings.PATH) if had_file else PackedByteArray()
	Settings.preset = 2
	Settings.gfx = Settings.PRESETS[2].duplicate()
	GameState.config = {"track": 0, "laps": 3, "weather": "rain", "equal": false, "difficulty": 2, "ai_fill": true}
	GameState.grid = GameState.build_grid({1: 0}, true, 3)
	var race: Node = load("res://scenes/race.tscn").instantiate()
	race.autopilot = true
	add_child(race)
	for i in 60 * 12:
		race.sim_step(1.0 / 60.0)
	for preset in [0, 1, 3, 2]:
		Settings.set_preset(preset)
		await _measure(Settings.PRESET_NAMES[preset])
		print("   visible vegetation instances: ", _visible_trees(race))
	for key in ["ssil", "sdfgi", "ssao", "ssr", "motion_blur"]:
		Settings.gfx[key] = false
		Settings.graphics_changed.emit()
		await _measure("without " + key)
	Settings.gfx["shadows"] = 0
	Settings.graphics_changed.emit()
	await _measure("low shadows")
	Settings.gfx["clouds"] = 8
	Settings.graphics_changed.emit()
	await _measure("8 cloud steps")
	Settings.gfx["trees"] = 6000
	Settings.graphics_changed.emit()
	await _measure("6k trees")
	race.weather_fx.visible = false
	await _measure("no rain")
	for car in race.cars:
		car.fx.visible = false
	await _measure("no car particles")
	for car in race.cars:
		car.visual.visible = false
	await _measure("no cars")
	race.set_physics_process(false)
	await _measure("no physics")
	if had_file:
		FileAccess.open(Settings.PATH, FileAccess.WRITE).store_buffer(backup)
	else:
		DirAccess.remove_absolute(Settings.PATH)
	get_tree().quit()
