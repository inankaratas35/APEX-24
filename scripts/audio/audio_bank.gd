class_name AudioBank
extends RefCounted
## Loads the generated sounds and owns the mixer buses (Master, Engine, Effects, Weather).

const DIR := "res://assets/audio/"
const BANDS := [3500, 6000, 8500, 11000, 13500, 15500]
const BUSES := ["Engine", "Effects", "Weather"]
const LOOPS := ["gear_whine", "turbo_whistle", "tyre_squeal", "tyre_scrub", "kerb", "wind", "rain", "scrape"]

static var _cache: Dictionary = {}

static func stream(name: String) -> AudioStreamWAV:
	if not _cache.has(name):
		var wav := load(DIR + name + ".wav") as AudioStreamWAV
		if LOOPS.has(name) or name.begins_with("engine_"):
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(round(wav.get_length() * wav.mix_rate))
		_cache[name] = wav
	return _cache[name]

## Drops the loaded streams so nothing is still referenced when the game exits.
static func release() -> void:
	_cache.clear()

static func ensure_buses() -> void:
	for bus_name in BUSES:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, "Master")
		if bus_name != "Weather":
			var filter := AudioEffectLowPassFilter.new()
			filter.cutoff_hz = 2600.0
			AudioServer.add_bus_effect(index, filter)
			AudioServer.set_bus_effect_enabled(index, 0, false)
	if AudioServer.get_bus_effect_count(0) == 0:
		# A limiter on the master keeps crashes on top of a full-throttle engine clean.
		var limiter := AudioEffectLimiter.new()
		limiter.ceiling_db = -0.6
		AudioServer.add_bus_effect(0, limiter)

static func apply_mix(master: float, engine: float, effects: float, weather: float) -> void:
	ensure_buses()
	var levels := {"Master": master, "Engine": engine, "Effects": effects, "Weather": weather}
	for bus_name in levels:
		var index := AudioServer.get_bus_index(bus_name)
		AudioServer.set_bus_mute(index, levels[bus_name] <= 0.001)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(levels[bus_name], 0.001)))

## Muffles engine and effects as heard from inside the helmet.
static func set_cockpit(inside: bool) -> void:
	for bus_name in ["Engine", "Effects"]:
		var index := AudioServer.get_bus_index(bus_name)
		if index >= 0 and AudioServer.get_bus_effect_count(index) > 0:
			AudioServer.set_bus_effect_enabled(index, 0, inside)
