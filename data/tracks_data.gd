class_name TracksData
extends RefCounted
## Ten circuits under invented names, laid out on real centrelines (data/circuits.gd,
## see THIRD_PARTY.md).  "width" is metres of road, "narrow" lists [from, to, width] in metres
## round the lap, "runoff" is street, gravel or tarmac, "drs" the number of zones,
## "laps_real" a full race and "lap_time" the dry racing lap in seconds the game is tuned to.
## "grip" (surface) and "wing" (downforce run there) default to 1.

const WEATHER: Array[String] = ["sunny", "overcast", "rain", "dynamic", "night"]

const TRACKS: Array[Dictionary] = [
	{"id": "schwarzwald", "name": "Schwarzwald Ring", "biome": "pine", "width": 13.5, "bank": 0.05, "weather": "rain",
	"runoff": "gravel", "drs": 2, "laps_real": 67, "lap_time": 76.0, "grip": 1.015},
	{"id": "monte_azur", "name": "Monte Azur", "biome": "coast", "width": 11.5, "bank": 0.02, "weather": "sunny", "tunnel": [0.444, 0.611],
	"narrow": [[880, 1450, 9.4], [2060, 2200, 10.0], [2520, 2780, 9.6], [2880, 3020, 10.0]],
	"runoff": "street", "drs": 1, "laps_real": 78, "lap_time": 74.0},
	{"id": "al_sahra", "name": "Al-Sahra Night", "biome": "desert", "width": 15.0, "bank": 0.03, "weather": "night",
	"runoff": "tarmac", "drs": 3, "laps_real": 57, "lap_time": 93.0},
	{"id": "kyoto", "name": "Kyoto Driftway", "biome": "sakura", "width": 12.5, "bank": 0.04, "weather": "overcast",
	"runoff": "gravel", "drs": 1, "laps_real": 53, "lap_time": 92.0, "grip": 1.02},
	{"id": "alps", "name": "Alps Summit", "biome": "alpine", "width": 13.0, "bank": 0.04, "weather": "dynamic",
	"runoff": "gravel", "drs": 3, "laps_real": 71, "lap_time": 67.0},
	{"id": "strada", "name": "Strada Veloce", "biome": "park", "width": 13.0, "bank": 0.03, "weather": "sunny",
	"runoff": "gravel", "drs": 2, "laps_real": 53, "lap_time": 82.0},
	{"id": "neo_tokyo", "name": "Neo Tokyo Bay", "biome": "city", "width": 12.5, "bank": 0.02, "weather": "rain", "bridge": [0.57, 0.63],
	"runoff": "street", "drs": 3, "laps_real": 62, "lap_time": 95.0},
	{"id": "canyon", "name": "Canyon Apex", "biome": "canyon", "width": 15.0, "bank": 0.04, "weather": "sunny", "sunset": true,
	"runoff": "tarmac", "drs": 2, "laps_real": 56, "lap_time": 97.0, "grip": 1.17, "wing": 1.3},
	{"id": "moorland", "name": "Moorland GP", "biome": "moor", "width": 15.0, "bank": 0.04, "weather": "dynamic",
	"runoff": "tarmac", "drs": 2, "laps_real": 52, "lap_time": 89.0, "grip": 1.09, "wing": 1.25},
	{"id": "serra", "name": "Serra Ridge", "biome": "jungle", "width": 12.5, "bank": 0.06, "weather": "dynamic",
	"runoff": "gravel", "drs": 2, "laps_real": 71, "lap_time": 72.0},
]

const MAX_LAPS := 78

static func get_track(index: int) -> Dictionary:
	return TRACKS[clampi(index, 0, TRACKS.size() - 1)]

## The laps a setup means: "lap_mode" is laps (the number in "laps"), custom (the same,
## typed), quarter, half or full (of this circuit's real race).
static func race_laps(config: Dictionary) -> int:
	var real: int = get_track(int(config["track"]))["laps_real"]
	match String(config.get("lap_mode", "laps")):
		"quarter": return maxi(roundi(real * 0.25), 1)
		"half": return maxi(roundi(real * 0.5), 1)
		"full": return real
	return clampi(int(config["laps"]), 1, MAX_LAPS)

## Seconds a race of this many laps takes, with a stop for tyres in the longer ones.
static func race_seconds(index: int, laps: int) -> float:
	var data := get_track(index)
	var stops := 1 if laps >= int(data["laps_real"]) / 2 else 0
	return laps * float(data["lap_time"]) * 1.02 + stops * 24.0
