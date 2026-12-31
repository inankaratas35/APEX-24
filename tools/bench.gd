extends Node
## Real frame-rate benchmark: a 24-car heavy-rain race rendered at 1600x900 on every preset.
##   godot --path . res://tools/bench.tscn [-- <preset,preset> <track> <weather> <out.csv>]
## BENCH_SECONDS=90 samples a whole lap: the fair way to compare two versions whose AI differs.
## BENCH_DEBRIS=1 first tears a piece off 18 cars, filling the debris pool for the whole sample.

const WARMUP := 4.0
const SAMPLE := 14.0

func _ready() -> void:
	_run.call_deferred()

func _frames(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	var stop := last + int(seconds * 1000000.0)
	while last < stop:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		out.append((now - last) / 1000.0)
		last = now
	return out

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var presets: Array = range(Settings.PRESETS.size())
	if args.size() > 0 and args[0] != "all":
		presets = Array(args[0].split(",")).map(func(v: String) -> int: return int(v))
	var track := int(args[1]) if args.size() > 1 else 0
	var weather: String = args[2] if args.size() > 2 else "rain"
	var had_file := FileAccess.file_exists(Settings.PATH)
	var backup := FileAccess.get_file_as_bytes(Settings.PATH) if had_file else PackedByteArray()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	print("GPU: ", RenderingServer.get_video_adapter_name())
	var lines: Array[String] = []
	for preset in presets:
		Settings.set_preset(preset)
		# BENCH_SET="sdfgi=false,clouds=10" overrides single settings for ablation runs.
		for pair in OS.get_environment("BENCH_SET").split(",", false):
			var kv := pair.split("=")
			Settings.gfx[kv[0]] = str_to_var(kv[1])
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		GameState.config = {"track": track, "laps": 5, "weather": weather, "equal": false, "difficulty": 2, "ai_fill": true, "damage": 2}
		seed(7)
		GameState.grid = GameState.build_grid({1: 0}, true, 3)
		var race: Node = load("res://scenes/race.tscn").instantiate()
		race.autopilot = true
		race.end_enabled = false
		add_child(race)
		# Skip the start so the field is moving, spraying and spread as in a real race.
		for i in 60 * 12:
			race.sim_step(1.0 / 60.0)
		if OS.get_environment("BENCH_DEBRIS") == "1":
			for i in TrackDebrisManager.MAX:
				race.track_debris.spawn(i % DamageModel.COUNT, race.cars[i])
		await _frames(WARMUP)
		var frames := await _frames(float(OS.get_environment("BENCH_SECONDS")) if OS.get_environment("BENCH_SECONDS") != "" else SAMPLE)
		var total := 0.0
		for f in frames:
			total += f
		var sorted := frames.duplicate()
		sorted.sort()
		var worst := 0.0
		var count := maxi(sorted.size() / 100, 1)
		for i in count:
			worst += sorted[sorted.size() - 1 - i]
		var line := "%-9s avg %6.1f fps   1%% low %6.1f fps   draws %5d   prims %8d   vram %5.0f MB" % [
			Settings.PRESET_NAMES[preset], 1000.0 * frames.size() / total, 1000.0 * count / worst,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]
		print(line)
		if OS.get_environment("BENCH_DEBRIS") == "1":
			line += "   debris %d" % race.track_debris.active_count()
			print("          debris still active: ", race.track_debris.active_count())
		lines.append(line)
		race.free()
		await get_tree().process_frame
	if args.size() > 3:
		FileAccess.open(args[3], FileAccess.WRITE).store_string("\n".join(lines) + "\n")
	if had_file:
		FileAccess.open(Settings.PATH, FileAccess.WRITE).store_buffer(backup)
	else:
		DirAccess.remove_absolute(Settings.PATH)
	get_tree().quit()
