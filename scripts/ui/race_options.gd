class_name RaceOptions
extends RefCounted
## Track / laps / weather / rules rows, shared by solo setup and the multiplayer lobby.

const LAPS := [1, 2, 3, 5, 8, 12, 20]
## Choices after the plain numbers, in order.
const MODES := ["quarter", "half", "full", "custom"]

static func build(v: VBoxContainer, setter: Callable, editable: bool) -> void:
	var config: Dictionary = GameState.config
	var tracks: Array = []
	for t in TracksData.TRACKS:
		tracks.append(t["name"])
	var weather: Array = []
	for w in TracksData.WEATHER:
		weather.append(Loc.t(w))
	var choices: Array = LAPS.duplicate()
	for mode in MODES:
		choices.append(Loc.t("lap_" + mode))
	var mode: String = config.get("lap_mode", "laps")
	var chosen: int = maxi(LAPS.find(int(config["laps"])), 0) if mode == "laps" else LAPS.size() + MODES.find(mode)

	var info := UiKit.label("", 15, UiKit.DIM)
	info.name = "RaceInfo"
	var typed := HSlider.new()
	typed.name = "CustomLaps"
	typed.min_value = 1
	typed.max_value = TracksData.MAX_LAPS
	typed.step = 1
	typed.value = TracksData.race_laps(config)
	typed.focus_mode = Control.FOCUS_ALL
	typed.editable = editable
	var count := UiKit.label(str(int(typed.value)), 18)
	count.custom_minimum_size.x = 34
	var typed_box := UiKit.hbox(10)
	typed.custom_minimum_size = Vector2(200, 24)
	typed_box.add_child(typed)
	typed_box.add_child(count)
	var typed_row := UiKit.row(Loc.t("custom_laps"), typed_box, 230)
	var refresh := func() -> void:
		if is_instance_valid(info):
			info.text = race_info(GameState.config)
			typed_row.visible = String(GameState.config.get("lap_mode", "laps")) == "custom"
			count.text = str(int(typed.value))

	var track := UiKit.option(tracks, config["track"], func(i: int) -> void:
		setter.call("track", i)
		refresh.call())
	track.name = "Track"
	var laps := UiKit.option(choices, chosen, func(i: int) -> void:
		if i < LAPS.size():
			setter.call("lap_mode", "laps")
			setter.call("laps", LAPS[i])
		else:
			var picked: String = MODES[i - LAPS.size()]
			if picked == "custom":
				setter.call("laps", int(typed.value))
			setter.call("lap_mode", picked)
		refresh.call())
	laps.name = "Laps"
	typed.value_changed.connect(func(value: float) -> void:
		setter.call("laps", int(value))
		refresh.call())
	var sky := UiKit.option(weather, maxi(TracksData.WEATHER.find(config["weather"]), 0), func(i: int) -> void: setter.call("weather", TracksData.WEATHER[i]))
	var difficulty := UiKit.option([Loc.t("easy"), Loc.t("medium"), Loc.t("hard")], config["difficulty"], func(i: int) -> void: setter.call("difficulty", i))
	var equal := UiKit.toggle(config["equal"], func(on: bool) -> void: setter.call("equal", on))
	var fill := UiKit.toggle(config["ai_fill"], func(on: bool) -> void: setter.call("ai_fill", on))
	var damage := UiKit.option([Loc.t("off"), Loc.t("damage_visual"), Loc.t("damage_standard"), Loc.t("damage_realistic")], int(config.get("damage", 2)), func(i: int) -> void: setter.call("damage", i))
	for control in [track, laps, sky, difficulty, damage]:
		control.disabled = not editable
	var ghost := UiKit.option([Loc.t("ghost_smart"), Loc.t("ghost_pileup"), Loc.t("ghost_off"), Loc.t("ghost_full")], int(config.get("ghost_rule", 0)), func(i: int) -> void: setter.call("ghost_rule", i))
	var safety := UiKit.option([Loc.t("off"), Loc.t("sc_few"), Loc.t("sc_normal")], int(config.get("safety_car", 2)), func(i: int) -> void: setter.call("safety_car", i))
	safety.name = "SafetyCar"
	var rules := UiKit.option([Loc.t("off"), Loc.t("rules_simple"), Loc.t("rules_full")], int(config.get("rules", 1)), func(i: int) -> void: setter.call("rules", i))
	rules.name = "Rules"
	for control in [equal, fill, ghost, safety, rules]:
		control.disabled = not editable
	v.add_child(UiKit.row(Loc.t("track"), track, 230))
	v.add_child(UiKit.row(Loc.t("laps"), laps, 230))
	v.add_child(typed_row)
	v.add_child(info)
	refresh.call()
	v.add_child(UiKit.row(Loc.t("weather"), sky, 230))
	v.add_child(UiKit.row(Loc.t("ai_difficulty"), difficulty, 230))
	v.add_child(UiKit.row(Loc.t("equal_perf"), equal, 230))
	v.add_child(UiKit.row(Loc.t("ai_fill"), fill, 230))
	v.add_child(UiKit.row(Loc.t("damage_system"), damage, 230))
	v.add_child(UiKit.row(Loc.t("ghost_option"), ghost, 230))
	v.add_child(UiKit.row(Loc.t("safety_car_option"), safety, 230))
	v.add_child(UiKit.row(Loc.t("rules_option"), rules, 230))
	# Each player's own choice, so it stays editable for lobby guests.
	var tyres: Array = [Loc.t("tyre_auto")]
	for i in 5:
		tyres.append(Loc.t("tyre_%d" % i))
	v.add_child(UiKit.row(Loc.t("start_tyre"), UiKit.option(tyres, Settings.start_tyre + 1, func(i: int) -> void:
		Settings.start_tyre = i - 1
		Settings.save_settings()), 230))

## Two lines under the lap choice: the circuit, then how long the race will take.
static func race_info(config: Dictionary) -> String:
	var index := int(config["track"])
	var data := TracksData.get_track(index)
	var laps := TracksData.race_laps(config)
	var lap: float = data["lap_time"]
	var minutes := maxi(roundi(TracksData.race_seconds(index, laps) / 60.0), 1)
	var length: String = Loc.t("minutes") % minutes if minutes < 60 else Loc.t("hours_minutes") % [minutes / 60, minutes % 60]
	var text: String = Loc.t("track_info") % [float(Circuits.DATA[data["id"]][0]) / 1000.0, data["laps_real"], "%d:%02d" % [int(lap) / 60, int(lap) % 60]] \
			+ "\n" + Loc.t("race_estimate") % [laps, length]
	var kept: Array[String] = []
	for wet in [false, true]:
		var best := Settings.best_lap(String(data["id"]), wet)
		if best > 0.0:
			kept.append(Loc.t("record_wet" if wet else "record_dry") % RaceDirector.format_time(best))
	if not kept.is_empty():
		text += "\n" + Loc.t("record_line") % " · ".join(kept)
	return text
