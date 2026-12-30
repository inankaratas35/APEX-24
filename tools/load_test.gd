extends Node
## Every circuit, with scenery and 24 cars, is ready in under 20 seconds.
##   godot --path . res://tools/load_test.tscn -- [tracks e.g. 0,1]

const LIMIT_MS := 20000

var failures := 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var list: Array = Array(args[0].split(",")) if not args.is_empty() else range(TracksData.TRACKS.size())
	for entry in list:
		var track := int(entry)
		GameState.config = {"track": track, "laps": 3, "weather": "sunny", "equal": true, "difficulty": 2, "ai_fill": true}
		GameState.local_driver = 0
		GameState.grid = GameState.build_grid({1: 0}, true, 2)
		var started := Time.get_ticks_msec()
		var race: Node = load("res://scenes/race.tscn").instantiate()
		add_child(race)
		await get_tree().process_frame
		await get_tree().process_frame
		var taken := Time.get_ticks_msec() - started
		var ok := taken < LIMIT_MS
		failures += 0 if ok else 1
		print(("  ok   " if ok else "  FAIL ") + "%s loads in %.1f s" % [TracksData.TRACKS[track]["id"], taken / 1000.0])
		race.queue_free()
		await get_tree().process_frame
	print("load_test: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)
