class_name AudioSynth
extends Node
## All sound is synthesised: V6 turbo-hybrid engine, a rival engine, gearshift pops,
## wind, rain, kerb rumble, tyre squeal and start-light beeps.

const RATE := 22050.0

var rpm := 4000.0
var throttle := 0.0
var speed := 0.0
var rain := 0.0
var kerb := 0.0
var screech := 0.0
var rival_rpm := 4000.0
var rival_gain := 0.0
var active := true

var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _ph1 := 0.0
var _ph2 := 0.0
var _ph3 := 0.0
var _turbo := 0.0
var _rival := 0.0
var _kerb_ph := 0.0
var _squeal := 0.0
var _lp := 0.0
var _lp2 := 0.0
var _wind := 0.0
var _rain_lp := 0.0
var _rpm_s := 4000.0
var _thr_s := 0.0
var _pop := 0.0
var _beep := 0.0
var _beep_freq := 660.0
var _beep_ph := 0.0
var _noise_state := 12345

func _ready() -> void:
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = RATE
	stream.buffer_length = 0.12
	_player = AudioStreamPlayer.new()
	_player.stream = stream
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback()

func pop() -> void:
	_pop = 1.0

func beep(freq: float, seconds: float) -> void:
	_beep_freq = freq
	_beep = seconds

func _noise() -> float:
	_noise_state = (_noise_state * 1103515245 + 12345) & 0x7fffffff
	return float(_noise_state) / 1073741824.0 - 1.0

func _process(_delta: float) -> void:
	if _playback == null:
		return
	var frames := _playback.get_frames_available()
	if frames <= 0:
		return
	var buffer := PackedVector2Array()
	buffer.resize(frames)
	var master := Settings.volume if active else 0.0
	var wind_gain := clampf(speed / 100.0, 0.0, 1.0)
	wind_gain *= wind_gain * 0.5
	for i in frames:
		_rpm_s += (rpm - _rpm_s) * 0.004
		_thr_s += (throttle - _thr_s) * 0.003
		# A V6 four-stroke fires three times per revolution.
		var fire := _rpm_s / 60.0 * 3.0
		_ph1 = fmod(_ph1 + fire / RATE, 1.0)
		_ph2 = fmod(_ph2 + fire * 0.5 / RATE, 1.0)
		_ph3 = fmod(_ph3 + fire * 2.01 / RATE, 1.0)
		var saw := _ph1 * 2.0 - 1.0
		var sub := 1.0 if _ph2 < 0.5 else -1.0
		var high := sin(_ph3 * TAU)
		var raw := saw * 0.55 + sub * 0.25 + high * 0.30 + _noise() * 0.08 * _thr_s
		var cutoff := 0.10 + 0.34 * _thr_s + 0.18 * (_rpm_s / 12500.0)
		_lp += (raw - _lp) * cutoff
		_lp2 += (_lp - _lp2) * cutoff
		_turbo = fmod(_turbo + (1800.0 + _rpm_s * 0.34) / RATE, 1.0)
		var out := _lp2 * (0.20 + 0.20 * _thr_s) + sin(_turbo * TAU) * 0.028 * _thr_s
		if rival_gain > 0.01:
			_rival = fmod(_rival + rival_rpm / 20.0 / RATE, 1.0)
			out += (_rival * 2.0 - 1.0) * 0.12 * rival_gain
		var n := _noise()
		_wind += (n - _wind) * 0.06
		out += _wind * wind_gain
		if rain > 0.02:
			_rain_lp += (n - _rain_lp) * 0.5
			out += (n - _rain_lp) * 0.13 * rain
		if kerb > 0.02:
			_kerb_ph = fmod(_kerb_ph + (18.0 + speed * 0.7) / RATE, 1.0)
			out += (0.22 if _kerb_ph < 0.3 else -0.08) * kerb
		if screech > 0.02:
			_squeal = fmod(_squeal + (880.0 + _wind * 500.0) / RATE, 1.0)
			out += (sin(_squeal * TAU) * 0.11 + n * 0.05) * screech
		if _pop > 0.001:
			out += n * _pop * 0.4
			_pop *= 0.994
		if _beep > 0.0:
			_beep -= 1.0 / RATE
			_beep_ph = fmod(_beep_ph + _beep_freq / RATE, 1.0)
			out += sin(_beep_ph * TAU) * 0.3
		out = clampf(out * master, -1.0, 1.0)
		buffer[i] = Vector2(out, out)
	_playback.push_buffer(buffer)
