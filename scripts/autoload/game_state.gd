extends Node
## Autoload "GameState": race configuration, grid and scene switching.

const SCENES := {
	"menu": "res://scenes/main_menu.tscn",
	"garage": "res://scenes/garage.tscn",
	"setup": "res://scenes/race_setup.tscn",
	"lobby": "res://scenes/lobby.tscn",
	"race": "res://scenes/race.tscn",
	"results": "res://scenes/results.tscn",
}

var config := {"track": 0, "laps": 3, "lap_mode": "laps", "weather": "rain", "equal": false, "difficulty": 1, "ai_fill": true, "damage": 2, "ghost_rule": 0, "safety_car": 2, "rules": 1}
## Each entry: {"driver": int, "peer": int (0 = AI), "custom": design (players only)}
var grid: Array[Dictionary] = []
var local_driver := 0
var results: Array[Dictionary] = []

func goto(scene: String) -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred(SCENES[scene])

## Builds the starting grid: humans keep their driver, AI fills the remaining drivers.
func build_grid(humans: Dictionary, ai_fill: bool, shuffle_seed: int, designs: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var used := {}
	for peer in humans:
		used[int(humans[peer])] = true
	if ai_fill:
		var ai: Array = []
		for i in RosterData.DRIVERS.size():
			if not used.has(i):
				ai.append(i)
		var rng := RandomNumberGenerator.new()
		rng.seed = shuffle_seed
		var score := {}
		for i in ai:
			score[i] = float(RosterData.driver(i)["skill"]) + float(RosterData.team_of(i)["perf"]) + rng.randf() * 0.04
		ai.sort_custom(func(a: int, b: int) -> bool: return score[a] > score[b])
		for i in ai:
			out.append({"driver": i, "peer": 0})
	# Humans start in the middle of the pack.
	var peers: Array = humans.keys()
	peers.sort()
	var slot: int = mini(out.size(), 11)
	for peer in peers:
		out.insert(mini(slot, out.size()), {"driver": int(humans[peer]), "peer": int(peer), "custom": CarCustom.sanitize(designs.get(peer))})
		slot += 1
	return out

## The design a player brought for this driver; AI cars have none.
func design_of(driver: int) -> Dictionary:
	for entry in grid:
		if int(entry["driver"]) == driver and int(entry["peer"]) != 0:
			return CarCustom.sanitize(entry.get("custom"))
	return CarCustom.defaults()

## Three letters for the timing tower.
func code_of(driver: int) -> String:
	var design := design_of(driver)
	return design["tag"] if design["custom"] and design["tag"] != "" else RosterData.short_code(driver)

## The car's main colour, for the map and the tower.
func colour_of(driver: int) -> Color:
	var design := design_of(driver)
	return design["primary"] if design["custom"] else RosterData.team_of(driver)["primary"]

func start_solo(driver_index: int) -> void:
	local_driver = driver_index
	grid = build_grid({1: driver_index}, config["ai_fill"], randi(), {1: Settings.custom_car})
	goto("race")
