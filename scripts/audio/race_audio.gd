class_name RaceAudio
extends Node3D
## Race mix: a twelve-layer engine (six RPM bands, on and off throttle) crossfaded by revs
## and load, gear whine, turbo, tyre, kerb, wind and rain loops, event one-shots and
## positional engines for the three closest rivals.

const RIVALS := 3
const RIVAL_BANDS := [6000, 11000, 15500]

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
var _rivals: Array = []
var _shot_index := 0
var _rpm := 4000.0
var _load := 0.0
var _boost := 0.0
var _liftoff_cooldown := 0.0
var _crash_cooldown := 0.0
var _pending: Array = []        # [delay, name, volume_db, pitch]
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	AudioBank.ensure_buses()
	for band in AudioBank.BANDS:
		_on.append(_loop("engine_on_%d" % band, "Engine"))
		_off.append(_loop("engine_off_%d" % band, "Engine"))
	for entry in [["gear_whine", "Engine"], ["turbo_whistle", "Engine"], ["tyre_squeal", "Effects"], ["tyre_scrub", "Effects"],
			["kerb", "Effects"], ["scrape", "Effects"], ["wind", "Effects"], ["rain", "Weather"]]:
		_loops[entry[0]] = _loop(entry[0], entry[1])
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		add_child(p)
		_shots.append(p)
	for i in RIVALS:
		var emitter := Node3D.new()
		add_child(emitter)
		var players: Array = []
		for band in RIVAL_BANDS:
			var p := AudioStreamPlayer3D.new()
			p.stream = AudioBank.stream("engine_on_%d" % band)
			p.bus = "Engine"
			p.unit_size = 9.0
			p.max_distance = 140.0
			p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
			p.volume_db = -80.0
			emitter.add_child(p)
			p.play(_rng.randf())
			players.append(p)
		_rivals.append({"node": emitter, "players": players})

func _exit_tree() -> void:
	for p in find_children("*", "AudioStreamPlayer", true, false):
		(p as AudioStreamPlayer).stop()
	AudioBank.release()

func _loop(name: String, bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = AudioBank.stream(name)
	p.bus = bus
	p.volume_db = -80.0
	add_child(p)
	p.play()
	return p

static func _set_gain(p: AudioStreamPlayer, gain: float, pitch: float = 1.0) -> void:
	p.volume_db = linear_to_db(maxf(gain, 0.0001))
	p.pitch_scale = clampf(pitch, 0.25, 3.0)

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
	_rpm = lerpf(_rpm, rpm, minf(dt * 18.0, 1.0))
	var previous_load := _load
	_load = lerpf(_load, throttle, minf(dt * 12.0, 1.0))
	_boost = lerpf(_boost, throttle * clampf((_rpm - 6000.0) / 7000.0, 0.0, 1.0), minf(dt * 3.0, 1.0))

	var blend := band_blend(_rpm, AudioBank.BANDS)
	var low := int(blend.x)
	var on_gain := sqrt(_load)
	var off_gain := sqrt(1.0 - _load) * 0.85
	for i in AudioBank.BANDS.size():
		var weight := 0.0
		if i == low:
			weight = cos(blend.y * PI * 0.5)
		elif i == low + 1:
			weight = sin(blend.y * PI * 0.5)
		var pitch: float = _rpm / AudioBank.BANDS[i]
		_set_gain(_on[i], weight * on_gain * 0.75, pitch)
		_set_gain(_off[i], weight * off_gain * 0.7, pitch)

	var pace := clampf(speed / 90.0, 0.0, 1.0)
	_set_gain(_loops["gear_whine"], 0.10 * pace * (0.6 + 0.4 * _load), 0.35 + speed / 62.0)
	_set_gain(_loops["turbo_whistle"], 0.16 * _boost * _boost, 0.65 + _boost * 0.6)
	_set_gain(_loops["tyre_squeal"], 0.5 * squeal, 0.92 + 0.16 * pace)
	_set_gain(_loops["tyre_scrub"], 0.55 * scrub, 0.8 + 0.5 * pace)
	_set_gain(_loops["kerb"], 0.75 * kerb, clampf(speed / 40.0, 0.4, 2.2))
	_set_gain(_loops["scrape"], 0.6 * scrape, 0.8 + 0.4 * pace)
	_set_gain(_loops["wind"], 0.85 * pace * pace, 0.8 + 0.4 * pace)
	_set_gain(_loops["rain"], 0.8 * rain, 1.0 + 0.12 * pace)

	_liftoff_cooldown -= dt
	_crash_cooldown -= dt
	if previous_load > 0.6 and throttle < 0.2 and _rpm > 9000.0 and _liftoff_cooldown <= 0.0:
		_liftoff_cooldown = 0.9
		play("wastegate", -7.0, _rng.randf_range(0.92, 1.08))
		for i in _rng.randi_range(2, 4):
			_pending.append([0.12 + i * _rng.randf_range(0.07, 0.14), "crackle_%d" % _rng.randi_range(1, 3), -6.0, _rng.randf_range(0.85, 1.15)])
	for i in range(_pending.size() - 1, -1, -1):
		_pending[i][0] -= dt
		if _pending[i][0] <= 0.0:
			play(_pending[i][1], _pending[i][2], _pending[i][3])
			_pending.remove_at(i)

## Moves the positional engines to the closest cars.
func update_rivals(cars: Array, listener: FormulaCarController) -> void:
	var near: Array = []
	for car in cars:
		if car != listener:
			var d: float = car.position.distance_squared_to(listener.position)
			if d < 19600.0:
				near.append([d, car])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in RIVALS:
		var rival: Dictionary = _rivals[i]
		var players: Array = rival["players"]
		if i >= near.size():
			for p in players:
				p.volume_db = -80.0
			continue
		var car: FormulaCarController = near[i][1]
		(rival["node"] as Node3D).global_position = car.global_position
		var blend := band_blend(car.rpm, RIVAL_BANDS)
		for k in RIVAL_BANDS.size():
			var weight := 0.0
			if k == int(blend.x):
				weight = cos(blend.y * PI * 0.5)
			elif k == int(blend.x) + 1:
				weight = sin(blend.y * PI * 0.5)
			var p: AudioStreamPlayer3D = players[k]
			p.volume_db = linear_to_db(maxf(weight * (0.55 + 0.45 * car.throttle), 0.0001))
			p.pitch_scale = clampf(car.rpm / RIVAL_BANDS[k], 0.25, 3.0)

func play(name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var p := _shots[_shot_index]
	_shot_index = (_shot_index + 1) % _shots.size()
	p.stream = AudioBank.stream(name)
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()

func shift(up: bool) -> void:
	if up:
		play("shift_up", -4.0, _rng.randf_range(0.95, 1.05))
	else:
		play("shift_down", -5.0, _rng.randf_range(0.93, 1.07))

func impact(hit: float) -> void:
	if _crash_cooldown > 0.0 or hit < 1.5:
		return
	_crash_cooldown = 0.25
	if hit > 9.0:
		play("crash_heavy", 0.0, _rng.randf_range(0.9, 1.05))
	else:
		play("crash_light", linear_to_db(clampf(hit / 9.0, 0.2, 1.0)), _rng.randf_range(0.9, 1.15))
