extends Node
## Plays the race mix through a rev sweep with every effect active and inspects what comes
## out of the master bus.
##   godot --headless --path . res://tools/audio_runtime_test.tscn [-- mix.f32]
## With a path argument the captured master output is saved as raw 32-bit floats, for
##   python tools/verify_audio.py --mix mix.f32

var failures := 0

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + message)
	failures += 0 if ok else 1

func _run() -> void:
	AudioBank.ensure_buses()
	AudioBank.apply_mix(0.8, 0.85, 0.9, 0.7)
	for bus_name in ["Engine", "Effects", "Weather"]:
		_check(AudioServer.get_bus_index(bus_name) > 0, "bus %s exists" % bus_name)
	for name in AudioBank.LOOPS:
		var wav := AudioBank.stream(name)
		_check(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_end > 20000, "%s loops over %d frames" % [name, wav.loop_end])
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 0.5
	AudioServer.add_bus_effect(0, capture)
	var audio := RaceAudio.new()
	add_child(audio)
	var frames := PackedVector2Array()
	var gaps := 0
	var time := 0.0
	var events := {1.0: "up", 2.0: "crash", 2.6: "down", 3.2: "lift"}
	var fired := {}
	while time < 8.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		time += dt
		audio.rpm = lerpf(4000.0, 15400.0, fmod(time, 2.5) / 2.5)
		audio.speed = minf(time * 18.0, 90.0)
		audio.throttle = 0.0 if time > 3.2 and time < 3.8 else 1.0
		audio.rain = 0.6 if time > 4.0 else 0.0
		audio.kerb = 1.0 if time > 4.0 else 0.0
		audio.squeal = 0.8 if time > 4.4 else 0.0
		for at in events:
			if time >= at and not fired.has(at):
				fired[at] = true
				match events[at]:
					"up": audio.shift(true)
					"down": audio.shift(false)
					"crash": audio.impact(14.0)
		# From 5 s on everything is loud at once: the worst case for the limiter.
		if time > 5.0:
			audio.kerb = 1.0
			audio.squeal = 1.0
			audio.scrub = 1.0
			audio.scrape = 1.0
			audio.rain = 1.0
			audio.speed = 95.0
			if Engine.get_process_frames() % 12 == 0:
				audio.play("crash_heavy")
				audio.shift(true)
		audio.update(dt)
		var got := capture.get_buffer(capture.get_frames_available())
		frames.append_array(got)
	var peak := 0.0
	var total := 0.0
	var window := 2048
	var bad := false
	for i in frames.size():
		var v := frames[i].x
		bad = bad or not is_finite(v)
		peak = maxf(peak, absf(v))
		total += v * v
	for start in range(window * 20, frames.size() - window, window):
		var energy := 0.0
		for i in window:
			energy += frames[start + i].x * frames[start + i].x
		if sqrt(energy / window) < 0.01:
			gaps += 1
	var rms := sqrt(total / maxi(frames.size(), 1))
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var file := FileAccess.open(args[0], FileAccess.WRITE)
		for frame in frames:
			file.store_float(frame.x)
		file.close()
	_check(frames.size() > 40000, "captured %d frames" % frames.size())
	_check(not bad, "no NaN samples")
	_check(rms > 0.05 and rms < 0.5, "mix RMS %.3f" % rms)
	_check(peak <= db_to_linear(AudioBank.CEILING_DB) + 0.002, "mix peak %.2f dBFS (limiter holds -1.5)" % linear_to_db(peak))
	_check(AudioServer.get_mix_rate() == 48000.0, "mix rate %d Hz" % int(AudioServer.get_mix_rate()))
	_check(gaps == 0, "no silent gaps while driving (%d)" % gaps)
	_check(RaceAudio.band_blend(9750.0, AudioBank.BANDS) == Vector2(3, 0.5), "RPM crossfade picks neighbouring bands")
	audio.free()
	await get_tree().create_timer(0.3).timeout
	print("AUDIO RUNTIME TEST: %d failure(s)" % failures)
	get_tree().quit(1 if failures > 0 else 0)
