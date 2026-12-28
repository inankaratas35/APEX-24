extends Node
## Renders game screens to PNG files for visual QA.
##   godot --path . res://tools/screenshot.tscn -- <out_dir> <shot> [track] [weather]
## shot: menu | garage | race | setup | lobby | results

var out_dir := "user://"
var shot := "race"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else out_dir
	shot = args[1] if args.size() > 1 else shot
	var track := int(args[2]) if args.size() > 2 else 0
	var weather: String = args[3] if args.size() > 3 else "sunny"
	GameState.config = {"track": track, "laps": 3, "weather": weather, "equal": false, "difficulty": 2, "ai_fill": true}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, true, 3)
	if shot == "results":
		for i in 24:
			GameState.results.append({"driver": i, "finished": true, "time": 180.0 + i, "best": 58.0 + i * 0.1, "laps": 3})
	_run.call_deferred(track, weather)

func _capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _run(track: int, weather: String) -> void:
	var path: String = GameState.SCENES[{"menu": "menu", "garage": "garage", "setup": "setup", "lobby": "lobby", "results": "results"}.get(shot, "race")]
	var scene: Node = load(path).instantiate()
	if shot == "race":
		scene.autopilot = true
		scene.end_enabled = false
	add_child(scene)
	var tag := "%s_%d_%s" % [shot, track, weather]
	if shot != "race":
		await _frames(60)
		await _capture(shot)
		get_tree().quit()
		return
	await _frames(90)
	await _capture(tag + "_grid")
	# Fast-forward the simulation, then let particles and reflections settle.
	for i in 60 * 16:
		scene.sim_step(1.0 / 60.0)
	await _frames(150)
	await _capture(tag + "_chase")
	print("fps ", Engine.get_frames_per_second(), " draw_calls ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " primitives ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	scene.rig.cycle()
	await _frames(20)
	await _capture(tag + "_tcam")
	scene.rig.cycle()
	await _frames(20)
	await _capture(tag + "_cockpit")
	get_tree().quit()
