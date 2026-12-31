extends Node
## Best laps are kept per circuit, dry and wet, between sessions.
##   godot --headless --path . res://tools/records_test.tscn

const PATH := "user://records_test.cfg"

var _failures := 0

func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	_failures += 0 if ok else 1

func _ready() -> void:
	_run.call_deferred()

func _lap(race: Node, time: float, best: float) -> void:
	race.director.info[race.local_index]["best"] = best
	race.director.info[race.local_index]["completed"] = 1
	race.director.lap_completed.emit(race.local_index, time)

func _run() -> void:
	Settings.save_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Settings.records = {}
	_check(not Settings.submit_lap("monte_azur", false, 80.0), "a first lap is kept quietly")
	_check(Settings.submit_lap("monte_azur", false, 78.5), "a faster one is a new record")
	_check(not Settings.submit_lap("monte_azur", false, 79.0) and is_equal_approx(Settings.best_lap("monte_azur", false), 78.5), "a slower one changes nothing")
	_check(Settings.best_lap("monte_azur", true) == 0.0 and Settings.best_lap("al_sahra", false) == 0.0, "wet laps and other circuits are their own")
	Settings.records = {}
	Settings.load_settings()
	_check(is_equal_approx(Settings.best_lap("monte_azur", false), 78.5), "and it is remembered")
	var info := RaceOptions.race_info({"track": 1, "laps": 3, "weather": "sunny"})
	_check(info.contains("1:18.500"), "shown when setting up a race (%s)" % info.replace("\n", " / "))

	GameState.config = {"track": 1, "laps": 5, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": true, "damage": 1}
	GameState.grid = GameState.build_grid({1: 0}, true, 3)
	var race: Node = load("res://scenes/race.tscn").instantiate()
	race.force_visuals = true
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	race.set_process(false)
	_lap(race, 76.0, 76.0)
	_check(is_equal_approx(Settings.best_lap("monte_azur", false), 76.0), "the player's lap in a race counts")
	_check(race.hud.banner_text().contains("1:16.000") and race.hud.banner_text().contains(Loc.t("new_record").split("%")[0].strip_edges()), "and is announced (%s)" % race.hud.banner_text())
	_lap(race, 70.0, 76.0)
	_check(is_equal_approx(Settings.best_lap("monte_azur", false), 76.0), "not one struck out for track limits")
	race.autopilot = true
	_lap(race, 60.0, 60.0)
	_check(is_equal_approx(Settings.best_lap("monte_azur", false), 76.0), "nor one the computer drove")
	race.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	print("RECORDS TEST: %d failure(s)" % _failures)
	get_tree().quit(_failures)
