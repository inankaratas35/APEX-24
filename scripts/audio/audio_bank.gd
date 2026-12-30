class_name AudioBank
extends RefCounted
## Loads the generated sounds and owns the mixer buses (Master, Engine, Effects, Weather).
## Master: gentle compressor, then a hard limiter, so nothing can ever clip.  Engine and
## Effects: a low-pass that rolls the top off, and closes further inside the helmet.

const DIR := "res://assets/audio/"
const BANDS := [3000, 4500, 6500, 8500, 11000, 13500, 15500]
const GUARD := 4                     # copies of the loop's first samples at the end of the file
const OPEN_CUTOFF := 11000.0
const COCKPIT_CUTOFF := 2600.0
const CEILING_DB := -1.5
const BUSES := ["Engine", "Effects", "Weather"]
const LOOPS := ["gear_whine", "turbo_whistle", "tyre_squeal", "tyre_scrub", "kerb", "wind", "rain", "scrape"]

static var cutoff_target := OPEN_CUTOFF
static var _cache: Dictionary = {}

static func stream(name: String) -> AudioStreamWAV:
	if not _cache.has(name):
		var wav := load(DIR + name + ".wav") as AudioStreamWAV
		if LOOPS.has(name) or name.begins_with("engine_"):
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(round(wav.get_length() * wav.mix_rate)) - GUARD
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
			filter.cutoff_hz = OPEN_CUTOFF
			filter.db = AudioEffectFilter.FILTER_12DB
			AudioServer.add_bus_effect(index, filter)
			var reverb := AudioEffectReverb.new()
			reverb.room_size = 0.75
			reverb.damping = 0.35
			reverb.predelay_msec = 45.0
			reverb.dry = 1.0
			reverb.wet = 0.0
			AudioServer.add_bus_effect(index, reverb)
			AudioServer.set_bus_effect_enabled(index, AudioServer.get_bus_effect_count(index) - 1, false)
	if AudioServer.get_bus_effect_count(0) == 0:
		var compressor := AudioEffectCompressor.new()
		compressor.threshold = -12.0
		compressor.ratio = 2.5
		compressor.attack_us = 20000.0
		compressor.release_ms = 250.0
		AudioServer.add_bus_effect(0, compressor)
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = CEILING_DB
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
	cutoff_target = COCKPIT_CUTOFF if inside else OPEN_CUTOFF

static var echo_target := 0.0
static var _echo := 0.0

## Under a roof the engine and tyres ring back off the walls.
static func set_tunnel(inside: bool) -> void:
	echo_target = 1.0 if inside else 0.0

static func _glide_echo(dt: float) -> void:
	_echo = move_toward(_echo, echo_target, dt * 4.0)
	for bus_name in ["Engine", "Effects"]:
		var index := AudioServer.get_bus_index(bus_name)
		if index < 0:
			continue
		for k in AudioServer.get_bus_effect_count(index):
			var reverb := AudioServer.get_bus_effect(index, k) as AudioEffectReverb
			if reverb != null:
				reverb.wet = 0.42 * _echo
				AudioServer.set_bus_effect_enabled(index, k, _echo > 0.01)

## Glides the bus filters towards the camera's setting; a jump would click.
static func glide_filters(dt: float) -> void:
	_glide_echo(dt)
	for bus_name in ["Engine", "Effects"]:
		var index := AudioServer.get_bus_index(bus_name)
		if index >= 0 and AudioServer.get_bus_effect_count(index) > 0:
			var filter := AudioServer.get_bus_effect(index, 0) as AudioEffectLowPassFilter
			filter.cutoff_hz = lerpf(filter.cutoff_hz, cutoff_target, 1.0 - exp(-dt * 10.0))
