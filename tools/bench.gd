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

func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Settings.preset = 2
	Settings.gfx = Settings.PRESETS[2].duplicate()
	GameState.config = {"track": 0, "laps": 3, "weather": "rain", "equal": false, "difficulty": 2, "ai_fill": true}
	GameState.grid = GameState.build_grid({1: 0}, true, 3)
	var race: Node = load("res://scenes/race.tscn").instantiate()
	race.autopilot = true
	add_child(race)
	for i in 60 * 12:
		race.sim_step(1.0 / 60.0)
	await _measure("high")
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
	get_tree().quit()
