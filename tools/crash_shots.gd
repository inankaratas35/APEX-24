extends Node
## Contact sheets of each accident: six moments from a fixed side-on camera.
##   godot --path . res://tools/crash_shots.tscn -- <out dir> [types,comma] [level]

const MOMENTS := [0, 9, 21, 36, 60, 108]     # frames at 60 Hz
const TILE := Vector2i(640, 360)

func _ready() -> void:
	Settings.use_default_assists()
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://"
	var types: Array = args[1].split(",") if args.size() > 1 and args[1] != "all" else CrashScenarios.TYPES
	var level := int(args[2]) if args.size() > 2 else 2
	DirAccess.make_dir_recursive_absolute(out)
	GameState.config = {"track": 0, "laps": 3, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": true, "damage": DamageModel.Mode.STANDARD}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, true, 1)
	var race: Node = load("res://scenes/race.tscn").instantiate()
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	var camera := Camera3D.new()
	camera.fov = 45.0
	add_child(camera)
	for i in 150:
		await get_tree().process_frame
	for i in 600:
		race.sim_step(CrashScenarios.DT)
	race.hud.visible = false
	for type: String in types:
		var info := CrashScenarios.setup(race, type, level)
		var a: FormulaCarController = info["a"]
		var along := a.forward()
		var across := a.side()
		var sheet := Image.create(TILE.x * 3, TILE.y * 2, false, Image.FORMAT_RGB8)
		var frame := 0
		var shot := 0
		while shot < MOMENTS.size():
			var middle: Vector3 = Vector3.ZERO
			for car: FormulaCarController in info["cars"]:
				middle += car.position
			middle /= info["cars"].size()
			# From the side of the car doing the hitting's far flank, a little behind.
			camera.position = middle - across * 8.5 - along * 5.0 + Vector3.UP * 4.2
			camera.look_at(middle + Vector3.UP * 0.4)
			camera.make_current()
			for car: FormulaCarController in info["cars"]:
				car.update_visuals(CrashScenarios.DT, false, true)
			if frame == MOMENTS[shot]:
				await get_tree().process_frame
				camera.make_current()
				await RenderingServer.frame_post_draw
				var image := get_viewport().get_texture().get_image()
				image.convert(Image.FORMAT_RGB8)
				image.resize(TILE.x, TILE.y, Image.INTERPOLATE_BILINEAR)
				sheet.blit_rect(image, Rect2i(Vector2i.ZERO, TILE), Vector2i((shot % 3) * TILE.x, (shot / 3) * TILE.y))
				shot += 1
			CrashScenarios.step(race, info)
			frame += 1
		var path := out.path_join("%s_%d.png" % [type, level])
		sheet.save_png(path)
		var r := CrashScenarios.report(info)
		print("%s level %d: height %.2f roll %.0f turn a %.0f b %.0f speed a %.0f b %.0f -> %s" % [type, level, r["height"], r["roll"], r["turn_a"], r["turn_b"], r["speed_a"] * 3.6, r["speed_b"] * 3.6, path])
	get_tree().quit()
