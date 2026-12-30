class_name RaceAudio
extends Node3D
## Race mix: a fourteen-layer engine (seven rev bands, on and off throttle) crossfaded by
## revs and load, gear whine, turbo, tyre, kerb, wind and rain loops, event one-shots and
## muted positional engines for the closest rivals.  Every level and pitch glides towards
## its target, so nothing steps or clicks.

const RIVALS := 5
const RIVAL_BANDS := [4500, 8500, 13500]
const RIVAL_RANGE := 140.0
const SHOTS := 10
const GAIN_RATE := 25.0        # how quickly levels follow, per second
const PITCH_RATE := 22.0

# Fed by the race scene every frame.
var rpm := 4000.0
var throttle := 0.0
var speed := 0.0
var rain := 0.0
var kerb := 0.0
var squeal := 0.0
var scrub := 0.0
var scrape := 0.0

var _on: Array[AudioStreamPlayer] = []
var _off: Array[AudioStreamPlayer] = []
var _loops: Dictionary = {}
var _shots: Array[AudioStreamPlayer] = []
var _rivals: Array = []          # {node, players, car, fade}
var _gains: Dictionary = {}
var _pitches: Dictionary = {}
var _rpm := 4000.0
var _load := 0.0
var _boost := 0.0
var _crash_cooldown := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	AudioBank.ensure_buses()
	# All engine layers start in the same mix step and stay phase locked from then on.
	for band in AudioBank.BANDS:
		_on.append(_loop("engine_on_%d" % band, "Engine"))
		_off.append(_loop("engine_off_%d" % band, "Engine"))
	for entry in [["gear_whine", "Engine"], ["turbo_whistle", "Engine"], ["tyre_squeal", "Effects"], ["tyre_scrub", "Effects"],
			["kerb", "Effects"], ["scrape", "Effects"], ["wind", "Effects"], ["rain", "Weather"]]:
		_loops[entry[0]] = _loop(entry[0], entry[1])
	for i in SHOTS:
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		add_child(p)
		_shots.append(p)
	for i in RIVALS:
		var emitter := Node3D.new()
		add_child(emitter)
		var players: Array = []
		var offset := _rng.randf() * 1.5
		for band in RIVAL_BANDS:
			var p := AudioStreamPlayer3D.new()
			p.stream = AudioBank.stream("engine_on_%d" % band)
			p.bus = "Engine"
			p.unit_size = 8.0
			p.max_distance = RIVAL_RANGE
			p.max_db = -4.0
			p.attenuation_filter_cutoff_hz = 3500.0
			p.volume_db = -80.0
			emitter.add_child(p)
			p.play(offset)
			players.append(p)
		_rivals.append({"node": emitter, "players": players, "car": null, "fade": 0.0})

func _exit_tree() -> void:
	for p in find_children("*", "AudioStreamPlayer", true, false):
		(p as AudioStreamPlayer).stop()
	AudioBank.set_cockpit(false)
	AudioBank.set_tunnel(false)
	AudioBank.glide_filters(10.0)
	AudioBank.release()

func _loop(name: String, bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = AudioBank.stream(name)
	p.bus = bus
	p.volume_db = -80.0
	add_child(p)
	p.play()
	return p

## Moves one loop towards a level and pitch.
func _set_gain(p: AudioStreamPlayer, gain: float, pitch: float, dt: float, pitch_rate: float = PITCH_RATE) -> void:
	var level: float = lerpf(_gains.get(p, 0.0), gain, 1.0 - exp(-dt * GAIN_RATE))
	_gains[p] = level
	p.volume_db = linear_to_db(maxf(level, 0.0001))
	var wanted := clampf(pitch, 0.25, 3.0)
	var now: float = wanted if pitch_rate <= 0.0 else lerpf(_pitches.get(p, wanted), wanted, 1.0 - exp(-dt * pitch_rate))
	_pitches[p] = now
	p.pitch_scale = now

## Index of the band at or below `value` and the blend towards the next one.
static func band_blend(value: float, bands: Array) -> Vector2:
	var last := bands.size() - 1
	if value <= bands[0]:
		return Vector2(0, 0)
	for i in last:
		if value < bands[i + 1]:
			return Vector2(i, (value - bands[i]) / float(bands[i + 1] - bands[i]))
	return Vector2(last, 0)

func update(dt: float) -> void:
	_rpm = lerpf(_rpm, rpm, 1.0 - exp(-dt * PITCH_RATE))
	_load = lerpf(_load, throttle, 1.0 - exp(-dt * 14.0))
	_boost = lerpf(_boost, throttle * clampf((_rpm - 6000.0) / 7000.0, 0.0, 1.0), 1.0 - exp(-dt * 3.0))
	AudioBank.glide_filters(dt)

	var blend := band_blend(_rpm, AudioBank.BANDS)
	var low := int(blend.x)
	for i in AudioBank.BANDS.size():
		# The layers are phase aligned, so straight linear crossfades keep the level.
		var weight := 0.0
		if i == low:
			weight = 1.0 - blend.y
		elif i == low + 1:
			weight = blend.y
		# Engine pitch comes from the already smoothed revs, so all layers move as one.
		var pitch: float = _rpm / AudioBank.BANDS[i]
		_set_gain(_on[i], weight * _load * 0.72, pitch, dt, 0.0)
		_set_gain(_off[i], weight * (1.0 - _load) * 0.72, pitch, dt, 0.0)

	var pace := clampf(speed / 90.0, 0.0, 1.0)
	_set_gain(_loops["gear_whine"], 0.12 * pace * (0.6 + 0.4 * _load), 0.4 + speed / 65.0, dt)
	_set_gain(_loops["turbo_whistle"], 0.20 * _boost * _boost, 0.65 + _boost * 0.55, dt)
	_set_gain(_loops["tyre_squeal"], 0.45 * squeal, 0.92 + 0.16 * pace, dt)
	_set_gain(_loops["tyre_scrub"], 0.55 * scrub, 0.8 + 0.5 * pace, dt)
	_set_gain(_loops["kerb"], 0.7 * kerb, clampf(speed / 40.0, 0.4, 2.0), dt)
	_set_gain(_loops["scrape"], 0.55 * scrape, 0.8 + 0.4 * pace, dt)
	_set_gain(_loops["wind"], 0.7 * pace * pace, 0.8 + 0.4 * pace, dt)
	_set_gain(_loops["rain"], 0.75 * rain, 1.0 + 0.12 * pace, dt)
	_crash_cooldown -= dt

## Gives the closest rivals a voice each.  A voice stays with its car and fades out before
## it moves to another, so the engines never jump.
func update_rivals(cars: Array, listener: FormulaCarController, dt: float) -> void:
	var near: Array = []
	for car in cars:
		if car != listener:
			var d: float = car.position.distance_squared_to(listener.position)
			if d < RIVAL_RANGE * RIVAL_RANGE:
				near.append([d, car])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var wanted: Array = near.slice(0, RIVALS).map(func(entry: Array) -> FormulaCarController: return entry[1])
	for car: FormulaCarController in wanted:
		if _rivals.any(func(voice: Dictionary) -> bool: return voice["car"] == car):
			continue
		for voice in _rivals:
			if voice["car"] == null:
				voice["car"] = car
				break
	for voice in _rivals:
		var car: FormulaCarController = voice["car"]
		if car == null:
			continue
		var keep := wanted.has(car)
		voice["fade"] = move_toward(voice["fade"], 1.0 if keep else 0.0, dt * 4.0)
		(voice["node"] as Node3D).global_position = car.global_position
		var blend := band_blend(car.rpm, RIVAL_BANDS)
		for k in RIVAL_BANDS.size():
			var weight := 0.0
			if k == int(blend.x):
				weight = 1.0 - blend.y
			elif k == int(blend.x) + 1:
				weight = blend.y
			var p: AudioStreamPlayer3D = voice["players"][k]
			var gain: float = weight * (0.35 + 0.2 * car.throttle) * voice["fade"]
			p.volume_db = linear_to_db(maxf(gain, 0.0001))
			p.pitch_scale = lerpf(p.pitch_scale, clampf(car.rpm / RIVAL_BANDS[k], 0.25, 3.0), 1.0 - exp(-dt * 12.0))
		if not keep and voice["fade"] <= 0.0:
			voice["car"] = null

## A free player if there is one, otherwise the one furthest through its sound.
func _free_shot() -> AudioStreamPlayer:
	var oldest := _shots[0]
	for p in _shots:
		if not p.playing:
			return p
		if p.get_playback_position() > oldest.get_playback_position():
			oldest = p
	return oldest

func play(name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var p := _free_shot()
	p.stream = AudioBank.stream(name)
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()

func shift(up: bool) -> void:
	if up:
		play("shift_up", -6.0, _rng.randf_range(0.97, 1.03))
	else:
		play("shift_down", -7.0, _rng.randf_range(0.96, 1.04))

func impact(hit: float) -> void:
	if _crash_cooldown > 0.0 or hit < 1.5:
		return
	_crash_cooldown = 0.25
	if hit > 9.0:
		play("crash_heavy", 0.0, _rng.randf_range(0.9, 1.05))
	else:
		play("crash_light", linear_to_db(clampf(hit / 9.0, 0.2, 1.0)), _rng.randf_range(0.9, 1.15))
