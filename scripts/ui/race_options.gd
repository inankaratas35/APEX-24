class_name RaceOptions
extends RefCounted
## Track / laps / weather / rules rows, shared by solo setup and the multiplayer lobby.

const LAPS := [1, 2, 3, 5, 8, 12, 20]

static func build(v: VBoxContainer, setter: Callable, editable: bool) -> void:
	var config: Dictionary = GameState.config
	var tracks: Array = []
	for t in TracksData.TRACKS:
		tracks.append(t["name"])
	var weather: Array = []
	for w in TracksData.WEATHER:
		weather.append(Loc.t(w))
	var track := UiKit.option(tracks, config["track"], func(i: int) -> void: setter.call("track", i))
	var laps := UiKit.option(LAPS, maxi(LAPS.find(config["laps"]), 0), func(i: int) -> void: setter.call("laps", LAPS[i]))
	var sky := UiKit.option(weather, maxi(TracksData.WEATHER.find(config["weather"]), 0), func(i: int) -> void: setter.call("weather", TracksData.WEATHER[i]))
	var difficulty := UiKit.option([Loc.t("easy"), Loc.t("medium"), Loc.t("hard")], config["difficulty"], func(i: int) -> void: setter.call("difficulty", i))
	var equal := UiKit.toggle(config["equal"], func(on: bool) -> void: setter.call("equal", on))
	var fill := UiKit.toggle(config["ai_fill"], func(on: bool) -> void: setter.call("ai_fill", on))
	var damage := UiKit.option([Loc.t("off"), Loc.t("damage_visual"), Loc.t("damage_standard"), Loc.t("damage_realistic")], int(config.get("damage", 2)), func(i: int) -> void: setter.call("damage", i))
	for control in [track, laps, sky, difficulty, damage]:
		control.disabled = not editable
	var ghost := UiKit.option([Loc.t("ghost_smart"), Loc.t("ghost_pileup"), Loc.t("ghost_off"), Loc.t("ghost_full")], int(config.get("ghost_rule", 0)), func(i: int) -> void: setter.call("ghost_rule", i))
	for control in [equal, fill, ghost]:
		control.disabled = not editable
	v.add_child(UiKit.row(Loc.t("track"), track, 230))
	v.add_child(UiKit.row(Loc.t("laps"), laps, 230))
	v.add_child(UiKit.row(Loc.t("weather"), sky, 230))
	v.add_child(UiKit.row(Loc.t("ai_difficulty"), difficulty, 230))
	v.add_child(UiKit.row(Loc.t("equal_perf"), equal, 230))
	v.add_child(UiKit.row(Loc.t("ai_fill"), fill, 230))
	v.add_child(UiKit.row(Loc.t("damage_system"), damage, 230))
	v.add_child(UiKit.row(Loc.t("ghost_option"), ghost, 230))
	# Each player's own choice, so it stays editable for lobby guests.
	var tyres: Array = [Loc.t("tyre_auto")]
	for i in 5:
		tyres.append(Loc.t("tyre_%d" % i))
	v.add_child(UiKit.row(Loc.t("start_tyre"), UiKit.option(tyres, Settings.start_tyre + 1, func(i: int) -> void:
		Settings.start_tyre = i - 1
		Settings.save_settings()), 230))
