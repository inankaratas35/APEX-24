extends Node
## Race length: the lap choices follow the circuit, the setup screen says how long it will
## take, and tyres wear in proportion to the race.
##   godot --headless --path . res://tools/race_length_test.tscn

var failures := 0

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	if not ok:
		failures += 1

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	_laps()
	_tyres()
	_flag()
	await _screen()
	print("race_length_test: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)

func _laps() -> void:
	var config := {"track": 1, "laps": 3, "lap_mode": "laps"}      # Monte Azur, 78 laps
	_check(TracksData.race_laps(config) == 3, "a plain number of laps")
	config["lap_mode"] = "quarter"
	_check(TracksData.race_laps(config) == 20, "25 %% of 78 laps (%d)" % TracksData.race_laps(config))
	config["lap_mode"] = "half"
	_check(TracksData.race_laps(config) == 39, "half of 78 laps")
	config["lap_mode"] = "full"
	_check(TracksData.race_laps(config) == 78, "the whole race")
	config["track"] = 5                                             # Strada, 53 laps
	_check(TracksData.race_laps(config) == 53, "and it follows the circuit")
	_check(TracksData.race_laps({"track": 0, "laps": 3}) == 3, "a setup without a mode still works")
	_check(TracksData.race_laps({"track": 0, "laps": 200, "lap_mode": "custom"}) == 78, "typed laps stop at 78")
	_check(TracksData.race_laps({"track": 0, "laps": 0, "lap_mode": "custom"}) == 1, "and at 1")

## Laps a compound lasts before it is finished, at this race length.
func _life(track: int, laps: int, compound: int) -> float:
	var tyres := TireSet.new()
	tyres.plan_race(track, laps)
	tyres.fit(compound)
	var data: Dictionary = TracksData.TRACKS[track]
	var lap_km: float = Circuits.DATA[data["id"]][0] / 1000.0
	var speed := 60.0
	var time := 0.0
	while tyres.wear < TireSet.CRITICAL_WEAR and time < 40000.0:
		tyres.update(1.0, speed, 0.0, 0.0)
		time += 1.0
	return time * speed / 1000.0 / lap_km

func _tyres() -> void:
	for track in TracksData.TRACKS.size():
		var real: int = TracksData.TRACKS[track]["laps_real"]
		var soft := _life(track, real, TireSet.Compound.SOFT)
		var medium := _life(track, real, TireSet.Compound.MEDIUM)
		var hard := _life(track, real, TireSet.Compound.HARD)
		var ok := soft >= 14.0 and soft < medium and medium < hard and hard <= 46.0
		_check(ok, "%s full race: soft %.0f, medium %.0f, hard %.0f laps" % [TracksData.TRACKS[track]["id"], soft, medium, hard])
		_check(medium + hard >= real and soft + medium < real * 1.01, "  one stop on medium and hard, never none")
	for laps in [3, 5]:
		var soft := _life(0, laps, TireSet.Compound.SOFT)
		var hard := _life(0, laps, TireSet.Compound.HARD)
		_check(soft >= laps * 0.85 and soft <= laps * 1.3, "%d laps: softs only just last (%.1f laps)" % [laps, soft])
		_check(hard > laps * 1.8, "%d laps: hards last easily (%.1f laps)" % [laps, hard])

## After the winner is home, everyone still running gets to finish the lap they are on,
## however long the lap is and however slowly they are driving it in the wet.
func _flag() -> void:
	for track in TracksData.TRACKS.size():
		var lap: float = TracksData.TRACKS[track]["lap_time"]
		var director := RaceDirector.new()
		director.info = [{"finished": true, "dnf": false}, {"finished": false, "dnf": false}]
		director.total_laps = 3
		director.winner_time = lap * 3.0
		director.race_time = lap * 4.25
		var waits := not director.should_close()
		director.race_time = lap * 5.2
		_check(waits and director.should_close(), "%s: a car a lap time and a quarter behind still finishes, and the race does end" % TracksData.TRACKS[track]["id"])

## The setup rows, as solo and the lobby build them.
func _screen() -> void:
	GameState.config = {"track": 1, "laps": 3, "lap_mode": "laps", "weather": "sunny", "equal": false, "difficulty": 1, "ai_fill": true}
	var box := VBoxContainer.new()
	add_child(box)
	RaceOptions.build(box, func(key: String, value: Variant) -> void: GameState.config[key] = value, true)
	await get_tree().process_frame
	var laps: OptionButton = box.find_child("Laps", true, false)
	var track: OptionButton = box.find_child("Track", true, false)
	var info: Label = box.find_child("RaceInfo", true, false)
	var custom: HSlider = box.find_child("CustomLaps", true, false)
	_check(laps != null and track != null and info != null and custom != null, "lap, track, estimate and typed-lap controls")
	if laps == null or track == null or info == null or custom == null:
		return
	_check(laps.item_count == RaceOptions.LAPS.size() + 4, "7 numbers, a quarter, half, full race and typed (%d)" % laps.item_count)
	_check(not custom.get_parent().get_parent().visible, "the slider shows only for typed laps")
	laps.select(RaceOptions.LAPS.size() + 2)
	laps.item_selected.emit(RaceOptions.LAPS.size() + 2)
	_check(GameState.config["lap_mode"] == "full", "full race chosen")
	_check(info.text.contains("78") and info.text.contains("1 saat 3") or info.text.contains("1 h 3"), "says how long: %s" % info.text.replace("\n", " / "))
	track.select(5)
	track.item_selected.emit(5)
	_check(info.text.contains("53") and TracksData.race_laps(GameState.config) == 53, "a new circuit brings its own count: %s" % info.text.replace("\n", " / "))
	laps.select(RaceOptions.LAPS.size() + 3)
	laps.item_selected.emit(RaceOptions.LAPS.size() + 3)
	custom.value = 33
	_check(custom.get_parent().get_parent().visible and TracksData.race_laps(GameState.config) == 33 and info.text.contains("33"), "typed: %d laps" % TracksData.race_laps(GameState.config))
