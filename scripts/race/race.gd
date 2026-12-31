extends Node3D
## Race scene: builds the world, runs the simulation for solo, host and client roles.

const HUD := preload("res://scripts/ui/hud.gd")
const ROLLOVER_WAIT := 3.0
const RECOVER_GHOST := 3.0
const RESET_HOLD := 1.5          # the back-to-track button is held this long
const RESET_SHOW := 0.35         # past this the press is no longer a menu tap
const DRIVABLE_SPEED := 30.0     # km/h: above it, on the road and upright, no help is given
const PAUSE := preload("res://scripts/ui/pause_menu.gd")

var track: TrackGenerator
var env: EnvironmentController
var director: RaceDirector
var cars: Array = []
var ais: Array = []              # AIDriverController or null, parallel to cars
var peers: Array[int] = []
var local_index := 0
var rig: CameraRig
var audio: RaceAudio
var track_debris: TrackDebrisManager
var _debris_clock := 0.0
var _debris_packets := 0
var _air_time: Dictionary = {}      # car -> seconds since it left the ground
var _scrape_clock := 0.0
var driver_input: DriverInput
var weather_fx: WeatherFx
var rain_lights: RainLights
var debris: DebrisPool
var guide: RacingLineRenderer
var pit: PitSystem
var ghosts: SmartGhostDirector
var control: RaceControl
var _pace_car: SafetyCarVisual
var _panels: FlagPanels
var contacts := ContactSolver.new()
var touches := 0                 # car to car contacts so far, for tests and statistics
var damage_mode: int = DamageModel.Mode.STANDARD
var hud: CanvasLayer
var pause_menu: CanvasLayer
var authority := true
var visuals := true
var force_visuals := false       # lets a headless test run the presentation code
var lap_record := 0.0            # the lap just done, when it beat the player's record
## Test hooks: drive the local car with the AI, or keep the scene open after the flag.
var autopilot := false
var end_enabled := true

var _snap_clock := 0.0
var _weather_clock := 0.0
var _load_wait := 0.0
var _seq := 0
var _history: Dictionary = {}
var _buffers: Array = []
var _server_time := 0.0
var _render_time := 0.0
var reset_progress := 0.0        # how full the ring is, 0..1
var _reset_held := 0.0           # how long the button has been down
var _reset_charge := 0.0         # how long of that a reset was allowed
var _reset_fired := false        # until the button is let go
var _reset_notice := 0.0
var _end_delay := 0.0
var _closed := false
var _scrape := 0.0
var _warned_troll := false
var _pit_seen: Array[int] = []
var _crews: Dictionary = {}       # car index -> PitCrewDuo
var _beacon: PitBeacon

func _ready() -> void:
	visuals = force_visuals or DisplayServer.get_name() != "headless"
	authority = Net.mode != Net.Mode.CLIENT
	if GameState.grid.is_empty():
		GameState.grid = GameState.build_grid({1: GameState.local_driver}, true, 1)
	var config: Dictionary = GameState.config
	var data := TracksData.get_track(config["track"])

	track = TrackGenerator.new()
	add_child(track)
	track.floodlit = config["weather"] == "night"
	track.build(config["track"], visuals)
	env = EnvironmentController.new()
	add_child(env)
	env.setup(config["weather"], data.get("sunset", false))
	track.compute_speed_profile(1.0)
	pit = PitSystem.new(track)
	ghosts = SmartGhostDirector.new(track, int(config.get("ghost_rule", SmartGhostDirector.Rule.SMART)))

	damage_mode = int(config.get("damage", DamageModel.Mode.STANDARD))
	if visuals:
		debris = DebrisPool.new()
		add_child(debris)
		guide = RacingLineRenderer.new()
		add_child(guide)
		guide.build(track)
		_beacon = PitBeacon.new()
		add_child(_beacon)

	for i in GameState.grid.size():
		var entry: Dictionary = GameState.grid[i]
		var car := FormulaCarController.new()
		add_child(car)
		car.setup(entry["driver"], track, config["equal"], visuals, entry.get("custom", {}))
		var slot := track.grid_slot(i)
		car.idx = track.index_at(slot["s"])
		car.place(slot["pos"], slot["yaw"])
		car.wetness = env.wetness
		car.damage_mode = damage_mode
		car.impacted.connect(_on_wall_impact.bind(car))
		car.damage.changed.connect(_on_damage.bind(car))
		car.damage.detached.connect(_on_detached.bind(car))
		var tyre := TireSet.suited(env.wetness)
		if int(entry["peer"]) == 0:
			tyre = TireSet.suited(env.wetness, [TireSet.Compound.SOFT, TireSet.Compound.MEDIUM, TireSet.Compound.MEDIUM, TireSet.Compound.HARD][car.driver_index % 4])
		# The set this player picked before the race; a client's choice reaches the host with its inputs.
		if int(entry["peer"]) == Net.my_id() and Settings.start_tyre >= 0:
			tyre = Settings.start_tyre
		car.tyres.fit(tyre)
		car.next_compound = tyre
		_pit_seen.append(PitSystem.State.NONE)
		cars.append(car)
		peers.append(int(entry["peer"]))
		ais.append(_new_ai(car) if authority and int(entry["peer"]) == 0 else null)
		_buffers.append(SnapshotBuffer.new())
		if int(entry["peer"]) == Net.my_id():
			local_index = i

	director = RaceDirector.new()
	var laps := TracksData.race_laps(config)
	for car: FormulaCarController in cars:
		car.tyres.plan_race(int(config["track"]), laps)
	director.setup(track, cars, laps, int(config["track"]) * 977 + GameState.grid.size())
	director.lights_changed.connect(_on_lights)
	director.race_started.connect(_on_go)
	director.car_finished.connect(_on_car_finished)
	director.car_retired.connect(_on_car_retired)
	director.lap_completed.connect(_keep_record)     # before the HUD hears of the lap

	track_debris = TrackDebrisManager.new()
	add_child(track_debris)
	track_debris.setup(track, authority)
	track_debris.harmless = no_contact()
	track_debris.struck.connect(_on_debris_hit)
	track_debris.removed.connect(func(slot: int) -> void:
		if authority and Net.is_active():
			Net.broadcast_event({"type": "debris_gone", "slot": slot}))

	control = RaceControl.new()
	control.setup(track, director, cars, config)
	control.debris = track_debris
	control.said.connect(_on_race_control)
	if visuals:
		_pace_car = SafetyCarVisual.new()
		add_child(_pace_car)
		_panels = FlagPanels.new()
		add_child(_panels)
		_panels.build(track)
	for i in cars.size():
		if ais[i] != null:
			_brief(ais[i], i)

	driver_input = DriverInput.new()
	add_child(driver_input)
	rig = CameraRig.new()
	add_child(rig)
	rig.mode = Settings.camera_mode
	rig.set_target(cars[local_index])
	rig.update_camera(1.0)
	audio = RaceAudio.new()
	add_child(audio)
	cars[local_index].shifted.connect(audio.shift)
	weather_fx = WeatherFx.new()
	add_child(weather_fx)
	rain_lights = RainLights.new()
	add_child(rain_lights)
	hud = HUD.new()
	add_child(hud)
	hud.setup(self)
	pause_menu = PAUSE.new()
	add_child(pause_menu)
	if visuals:
		var warm := Prewarm.new()
		add_child(warm)
		warm.setup(rig.camera, debris)

	if Net.is_active():
		Net.snapshot_received.connect(_on_snapshot)
		Net.debris_received.connect(track_debris.apply_states)
		Net.race_event.connect(_on_race_event)
		Net.report_loaded()
	else:
		director.start_lights()

func _exit_tree() -> void:
	AudioBank.set_cockpit(false)
	AudioBank.set_tunnel(false)

func _on_wall_impact(hit: float, local: Vector2, car: FormulaCarController) -> void:
	if hit > 5.0:
		car.hit_timer = 1.5
	if car == local_car() and audio != null:
		audio.impact(hit)
	if debris != null:
		var dir := car.side() * local.x + car.forward() * local.y
		debris.spark(car.position + dir * 1.2 + Vector3.UP * 0.3, car.yaw)
	if authority:
		car.damage.impact(hit, local, damage_mode, false)

## Two cars touched: the solver has moved them; this is the damage, noise and sparks.
func _on_car_contact(hit: Dictionary) -> void:
	if authority:
		control.on_contact(hit)
	var a: FormulaCarController = hit["a"]
	var b: FormulaCarController = hit["b"]
	var approach: float = hit["approach"]
	touches += 1
	if approach > 8.0:
		a.hit_timer = 1.5
		b.hit_timer = 1.5
	# Rubbing is heard and felt too, just faintly.
	var loudness := approach + float(hit["slide"]) * 0.06
	var me := local_car()
	if a == me or b == me:
		if audio != null:
			audio.impact(loudness)
		driver_input.bump(loudness)
	if debris != null and loudness > 2.0:
		debris.spark(hit["point"], a.yaw)
	if not authority:
		return
	_damage_from(a, int(hit["zone_a"]), int(hit["kind_b"]), hit)
	_damage_from(b, int(hit["zone_b"]), int(hit["kind_a"]), hit)

## `zone` of `car` met a part of kind `from`.
func _damage_from(car: FormulaCarController, zone: int, from: int, hit: Dictionary) -> void:
	var speed: float = float(hit["approach"]) + float(hit["slide"]) * 0.1
	var wheel := zone >= DamageModel.Zone.WHEEL_FL
	# A wing's end plate is a blade to a tyre.
	if wheel and from == ContactSolver.Kind.WING_TIP:
		car.damage.cut(zone, speed, damage_mode)
		return
	car.damage.strike(zone, speed, damage_mode)
	# The blow carries on into what the struck part is bolted to.
	match zone:
		DamageModel.Zone.FRONT_WING_L, DamageModel.Zone.FRONT_WING_R:
			if not hit["soft"]:
				car.damage.strike(DamageModel.Zone.NOSE, speed, damage_mode)
		DamageModel.Zone.REAR_WING:
			car.damage.strike(DamageModel.Zone.FLOOR, speed, damage_mode)
			car.damage.strike(DamageModel.Zone.ENGINE_COVER, speed, damage_mode)
		DamageModel.Zone.SIDEPOD_L, DamageModel.Zone.SIDEPOD_R:
			car.damage.strike(DamageModel.Zone.FLOOR, speed, damage_mode)

func _on_damage(lost: float, car: FormulaCarController) -> void:
	if debris != null and lost > 0.05:
		debris.shatter(car.position + car.forward() * 1.8, car.velocity(), clampi(int(lost * 30.0), 3, 30))

## A part has just been torn off a car.
func _on_detached(zone: int, car: FormulaCarController) -> void:
	if authority and track_debris != null:
		var event := track_debris.spawn(zone, car)
		if Net.is_active():
			Net.broadcast_event(event)
	var at := car.position + Vector3.UP * 0.4 + car.forward() * (1.8 if zone <= DamageModel.Zone.NOSE else -0.4)
	if debris != null:
		debris.shatter(at, car.velocity(), 14)
		debris.spark(at, car.yaw)
	if audio != null and (car == local_car() or car.position.distance_to(local_car().position) < 60.0):
		# A layered crunch: the blow and the carbon giving way.
		audio.play("crash_heavy", -3.0, 1.15)
		audio.play("crash_light", -2.0, 0.72)

## A car has run into a piece of another one: a jolt and some damage.  Only something as
## heavy as a wheel, met very fast, can throw the car.
func _on_debris_hit(car: FormulaCarController, slot: int, closing: float) -> void:
	if closing < 4.0:
		return
	var piece: Dictionary = track_debris.slots[slot]
	var zone: int = piece["zone"]
	var wheel := zone >= DamageModel.Zone.WHEEL_FL
	var weight := 1.0 if wheel else (0.6 if piece["big"] else 0.3)
	var right := signf((track_debris.position_of(slot) - car.position).dot(car.side()) + 0.001)
	car.damage.wear(DamageModel.Zone.FRONT_WING_R if right > 0.0 else DamageModel.Zone.FRONT_WING_L, 0.004 * closing * weight, damage_mode)
	car.damage.wear(DamageModel.Zone.FLOOR, 0.004 * closing * weight, damage_mode)
	# Carbon shards under a tyre at speed cut it.
	if piece["big"] and closing > 35.0:
		car.damage.wear(DamageModel.Zone.WHEEL_FR if right > 0.0 else DamageModel.Zone.WHEEL_FL, 0.004 * closing * weight, damage_mode)
	car.tyres.wear = minf(car.tyres.wear + 0.0012 * closing * weight, 1.0)
	car.upset(-right * 0.006 * closing * weight, -right * 0.01 * closing * weight, 0.3, clampf(closing * weight / 90.0, 0.0, 0.8))
	car.kickback(-right * 0.0006 * closing * weight)
	car.vx *= 1.0 - 0.04 * weight
	var up := minf(closing * weight * 0.025, 1.0)
	if wheel:
		up = maxf((closing - 25.0) * 0.12, up)
	if up > ContactSolver.CLIMB_AIR:
		car.launch(up, 0.1 * up, -right * 0.08 * up, 0.0)
	else:
		car.hop(up)
	_impact_effects(car, closing)

## Sound, sparks and rumble for a knock on one car.
func _impact_effects(car: FormulaCarController, closing: float) -> void:
	if car == local_car():
		if audio != null:
			audio.impact(closing)
		driver_input.bump(closing)
	if debris != null:
		debris.spark(car.position + car.forward() * 2.0 + Vector3.UP * 0.2, car.yaw)

func _new_ai(car: FormulaCarController) -> AIDriverController:
	var ai := AIDriverController.new(car, GameState.config["difficulty"])
	ai.no_contact = no_contact()
	return ai

## Computer drivers are told what race control says.
func _brief(ai: AIDriverController, i: int) -> void:
	ai.control = control
	ai.index = i

func _on_race_control(key: String, car: int, value: float) -> void:
	if authority and Net.is_active():
		Net.broadcast_event({"type": "control", "key": key, "car": car, "value": value})
	_announce(key, car, value)

## Puts a race control message on screen.
func _announce(key: String, car: int, value: float) -> void:
	if hud != null:
		hud.race_control(key, car, value)

func local_car() -> FormulaCarController:
	return cars[local_index]

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera"):
		rig.cycle()
		Settings.camera_mode = rig.mode
		Settings.save_settings()
	elif event.is_action_pressed("tower"):
		hud.toggle_tower()
	elif event.is_action_pressed("pause"):
		pause_menu.toggle()
	elif event.is_action_released("menu_up"):
		# Up is also the back-to-track button: only a short press walks the menu.
		if _reset_held < RESET_SHOW:
			hud.race_menu(-1, 0)
	elif event.is_action_pressed("menu_down"):
		hud.race_menu(1, 0)
	elif event.is_action_pressed("menu_left"):
		hud.race_menu(0, -1)
	elif event.is_action_pressed("menu_right"):
		hud.race_menu(0, 1)
	elif event.is_action_pressed("pit_request"):
		toggle_box()
	elif event.is_action_pressed("pit_prev"):
		choose_compound(-1)
	elif event.is_action_pressed("pit_next"):
		choose_compound(1)
	elif event.is_action_pressed("pit_repair"):
		local_car().repair_selected = not local_car().repair_selected
	elif event.is_action_pressed("pit_menu"):
		hud.toggle_pit_menu()
	elif event.is_action_pressed("pit_limiter"):
		# Out on the circuit a stray click would put the car to 80 km/h.
		var mine := local_car()
		if mine.manual_limiter or _near_pit_road(mine):
			mine.manual_limiter = not mine.manual_limiter

## "BOX BOX": ask for a stop, or wave it off (also while already in the pit lane).
func toggle_box() -> void:
	var car := local_car()
	var called := false
	if car.pit_state == PitSystem.State.ENTRY:
		car.pit_cancel = not car.pit_cancel
		called = not car.pit_cancel
	elif car.pit_state == PitSystem.State.NONE:
		car.pit_request = not car.pit_request
		called = car.pit_request
	else:
		return
	if hud != null:
		hud.radio_call(Loc.t("radio_box" if called else "radio_stay_out"), called)
	if audio != null:
		audio.play("radio_box", -8.0, 1.0 if called else 0.75)

## Picks the next set.  Before the lights it changes the set the car starts on.
func choose_compound(step: int) -> void:
	var car := local_car()
	car.next_compound = posmod(car.next_compound + step, 5)
	if director.state == "grid" or director.state == "lights":
		car.tyres.fit(car.next_compound)

func _near_pit_road(car: FormulaCarController) -> bool:
	return track.pit_u(car.s) <= TrackGenerator.PIT_LENGTH or fposmod(track.pit_start - car.s, track.length) < 250.0

## A car that can simply be driven away gets no help: on the road, upright, facing the
## right way and moving.
func drivable(car: FormulaCarController) -> bool:
	return not car.air and not car.off_track and car.speed_kmh() > DRIVABLE_SPEED \
		and absf(angle_difference(car.yaw, track.yaw_at(car.s))) < PI * 0.5

func can_reset(i: int) -> bool:
	var car: FormulaCarController = cars[i]
	if director.state != "racing" and director.state != "finished":
		return false
	return not (car.wrecked or car.reset_wanted or car.pit_state != PitSystem.State.NONE \
		or director.info[i]["finished"] or drivable(car))

## Holding the button fills the ring; a full ring asks the host for the reset.
func _update_reset_button(delta: float) -> void:
	_reset_notice = maxf(_reset_notice - delta, 0.0)
	if not Input.is_action_pressed("reset_car"):
		_reset_held = 0.0
		_reset_charge = 0.0
		_reset_fired = false
		reset_progress = 0.0
		return
	_reset_held += delta
	if _reset_fired or not can_reset(local_index):
		_reset_charge = 0.0
		reset_progress = 0.0
		return
	_reset_charge += delta
	reset_progress = minf(_reset_charge / RESET_HOLD, 1.0)
	if _reset_charge < RESET_HOLD - 0.001:
		return
	_reset_fired = true
	reset_progress = 0.0
	if authority:
		local_car().reset_wanted = true
	else:
		_reset_notice = 3.0
		Net.request_reset()

## The ring is on screen from the moment a press stops being a tap.
func reset_ring() -> float:
	return reset_progress if _reset_held >= RESET_SHOW else 0.0

func reset_waiting() -> bool:
	return local_car().reset_wanted or _reset_notice > 0.0

## Host: put waiting cars back once nothing is about to arrive there.
func _step_resets() -> void:
	for i in cars.size():
		var car: FormulaCarController = cars[i]
		if not car.reset_wanted:
			continue
		if car.wrecked or car.pit_state != PitSystem.State.NONE or drivable(car):
			car.reset_wanted = false
		elif _road_clear(car):
			car.reset_wanted = false
			car.reset_to_track()
			car.recover_timer = RECOVER_GHOST
			car.ghost = true

## Nobody alongside the spot or within two seconds of it.
func _road_clear(car: FormulaCarController) -> bool:
	for other: FormulaCarController in cars:
		if other == car or other.wrecked or other.pit_state != PitSystem.State.NONE:
			continue
		var closing := other.velocity().dot(track.tangent[other.idx])
		var behind := wrapf(car.s - other.s, -track.length * 0.5, track.length * 0.5)
		if closing > 3.0 and behind > -6.0 and behind < 10.0 + closing * 2.0:
			return false
	return true

func _physics_process(delta: float) -> void:
	sim_step(delta)

func sim_step(delta: float) -> void:
	if authority and Net.is_active() and director.state == "grid":
		_load_wait += delta
		if (Net.everyone_loaded() and _load_wait > 1.0) or _load_wait > 25.0:
			director.start_lights()
	var racing := director.state == "racing" or director.state == "finished"

	_weather_clock += delta
	if _weather_clock > 0.5:
		_weather_clock = 0.0
		env.update_weather(director.race_time)

	var me := local_car()
	if autopilot:
		if ais[local_index] == null:
			ais[local_index] = _new_ai(me)
			_brief(ais[local_index], local_index)
		ais[local_index].update(cars, delta, racing)
	else:
		_update_reset_button(delta)
		driver_input.apply(me, delta)
		# Once across the line the car cruises itself in.
		if director.info[local_index]["finished"]:
			me.throttle = 0.2
			me.brake = 0.4 if me.speed() > 40.0 else 0.0

	_update_draft()
	if authority:
		_step_authority(delta, racing)
	else:
		_step_client(delta, racing)

	director.update(delta, authority)
	control.update(delta, authority)
	if _pace_car != null:
		if not authority:
			# Between snapshots it is carried on at its own speed.
			control.safety_car.s = fposmod(control.safety_car.s + control.safety_car.speed * delta, track.length)
		_pace_car.show_state(track, control.safety_car, delta)
		_panels.show_state(control.flags, control.phase, delta)
	if authority:
		if Net.is_active():
			_snap_clock += delta
			if _snap_clock >= 1.0 / GameConfig.SNAPSHOT_HZ:
				_snap_clock = 0.0
				_send_snapshots()
		_check_end(delta)

func _step_authority(delta: float, racing: bool) -> void:
	for i in cars.size():
		var car: FormulaCarController = cars[i]
		car.wetness = env.wetness
		car.laps_left = director.total_laps - maxi(int(director.info[i]["completed"]), 0)
		if i != local_index:
			if peers[i] > 0 and Net.inputs.has(peers[i]):
				_apply_input(car, Net.inputs[peers[i]])
				if not racing and car.tyres.compound != car.next_compound:
					car.tyres.fit(car.next_compound)
			elif ais[i] != null:
				ais[i].update(cars, delta, racing)
		# Cars are held on the grid until the lights go out.
		if racing and not pit.update(car, cars, delta, true):
			car.step(delta)
		_check_rollover(i, delta)
	_step_resets()
	ghosts.update(cars, delta, racing, director.race_time)
	if racing:
		_collide(range(cars.size()), true)
	_step_debris(delta)

## A car left on its side or roof is put back after three seconds, or is out in Realistic.
func _check_rollover(i: int, delta: float) -> void:
	var car: FormulaCarController = cars[i]
	if not car.air or car.wrecked:
		_air_time.erase(car)
		return
	_air_time[car] = float(_air_time.get(car, 0.0)) + delta
	if car.upside_time < ROLLOVER_WAIT and _air_time[car] < 12.0:
		return
	_air_time.erase(car)
	if damage_mode == DamageModel.Mode.REALISTIC and car.overturned():
		director.retire(i)
	else:
		car.reset_wanted = true

func _on_car_retired(i: int) -> void:
	var car: FormulaCarController = cars[i]
	car.wrecked = true
	car.recover_timer = 1.0e9      # nobody crashes into the wreck again
	car.ghost = true
	if i == local_index and hud != null:
		hud.show_banner(Loc.t("dnf_banner"), 6.0)

func _step_debris(delta: float) -> void:
	track_debris.step(delta, cars)
	var lying: Array = track_debris.hazards() if track_debris.active_count() > 0 else []
	for ai in ais:
		if ai != null:
			ai.hazards = lying
	if Net.is_active():
		_debris_clock += delta
		if _debris_clock >= 1.0 / 15.0:
			_debris_clock = 0.0
			_debris_packets += 1
			# Once a second resting pieces are sent as well, in case their last move was lost.
			var moving := track_debris.states(_debris_packets % 15 == 0)
			if not moving.is_empty():
				Net.broadcast_debris(moving)

func _apply_input(car: FormulaCarController, input: Dictionary) -> void:
	car.throttle = input["throttle"]
	car.brake = input["brake"]
	car.steer_input = input["steer"]
	car.direct_steer = false
	InputFlags.apply(car, int(input["flags"]))

func _step_client(delta: float, racing: bool) -> void:
	var me := local_car()
	me.wetness = env.wetness
	_seq += 1
	Net.send_input(_seq, me.throttle, me.brake, me.steer_input, InputFlags.encode(me))
	if racing and not pit.update(me, cars, delta, false):
		me.step(delta)
		_history[_seq] = [me.position, me.yaw]
		_history.erase(_seq - 180)
	_render_time += delta
	var wanted := _server_time - GameConfig.INTERP_DELAY
	_render_time = wanted if absf(wanted - _render_time) > 0.3 else lerpf(_render_time, wanted, 0.05)
	_server_time += delta
	for i in cars.size():
		if i == local_index:
			continue
		var state: Dictionary = _buffers[i].sample(_render_time)
		if not state.is_empty():
			_apply_remote(cars[i], state, delta)
	if racing:
		_collide([local_index], false)
	track_debris.step(delta, cars)

func _apply_remote(car: FormulaCarController, state: Dictionary, delta: float) -> void:
	car.position = state["pos"]
	car.yaw = state["yaw"]
	car.vx = state["vx"]
	car.vy = state["vy"]
	car.yaw_rate = state["yaw_rate"]
	car.steer = state["steer"]
	var flags: int = state["flags"]
	car.drs_open = flags & 1 != 0
	car.brake = 1.0 if flags & 2 != 0 else 0.0
	car.lockup = flags & 4 != 0
	car.spinning = state["shaken"]
	car.air = flags & 32 != 0
	car.roof_scrape = flags & 128 != 0
	car.air_roll = state["roll"]
	car.air_pitch = state["pitch"]
	car.idx = track.nearest_index(car.position, car.idx)
	car.s = track.progress_of(car.position, car.idx)
	car.lateral = track.lateral(car.position, car.idx)
	car.gear = clampi(1 + int(absf(car.vx) / 13.0), 1, 8)
	car.rpm = lerpf(car.rpm, 6000.0 + fposmod(absf(car.vx), 13.0) * 450.0, clampf(delta * 8.0, 0.0, 1.0))
	if car.air:
		car.pose()
	else:
		car.rotation = Vector3(atan(track.tangent[car.idx].y) * signf(car.forward().dot(track.tangent[car.idx])), car.yaw, track.bank[car.idx])
		if car.visual != null:
			car.visual.position = Vector3.ZERO

func _update_draft() -> void:
	for car in cars:
		var best := 0.0
		if car.speed() > 30.0:
			for other in cars:
				if other == car:
					continue
				var gap: float = fposmod(other.s - car.s, track.length)
				if gap > 4.0 and gap < 38.0 and absf(other.lateral - car.lateral) < 2.2:
					best = maxf(best, 1.0 - gap / 38.0)
		car.draft = best

## The room's "full ghost" setting: cars pass through each other, walls stay solid.
func no_contact() -> bool:
	return ghosts.rule == SmartGhostDirector.Rule.FULL

## The host moves both cars, a client only moves its own.
func _collide(active: Array, both: bool) -> void:
	for hit: Dictionary in contacts.collide(cars, active, both, _solid_pair):
		_on_car_contact(hit)

## Ghosts, merging cars and cars in the pit lane pass through each other.
func _solid_pair(a: FormulaCarController, b: FormulaCarController) -> bool:
	if no_contact():
		return false
	return not (a.ghost or b.ghost or a.merging or b.merging or a.pit_state != PitSystem.State.NONE or b.pit_state != PitSystem.State.NONE)

func _send_snapshots() -> void:
	var body := StreamPeerBuffer.new()
	for i in cars.size():
		SnapshotBuffer.write_car(body, cars[i], director.info[i]["completed"], director.info[i]["finished"])
	control.write(body)
	for p in Net.players:
		if p == 1 or not Net.loaded.has(p):
			continue
		var packet := StreamPeerBuffer.new()
		packet.put_float(director.race_time)
		packet.put_u32(int(Net.inputs[p]["seq"]) if Net.inputs.has(p) else 0)
		packet.put_u8(cars.size())
		packet.put_data(body.data_array)
		Net.send_snapshot(p, packet.data_array)

func _on_snapshot(data: PackedByteArray) -> void:
	var packet := StreamPeerBuffer.new()
	packet.data_array = data
	var time := packet.get_float()
	var ack := int(packet.get_u32())
	var n := packet.get_u8()
	if n != cars.size():
		return
	_server_time = time if absf(time - _server_time) > 0.25 else lerpf(_server_time, time, 0.1)
	for i in n:
		var state := SnapshotBuffer.read_car(packet)
		state["t"] = time
		_apply_condition_state(i, state)
		if director.state != "grid" and director.state != "lights":
			director.info[i]["completed"] = state["completed"]
		if i == local_index:
			_reconcile(state, ack)
		else:
			_buffers[i].push(state)
	control.read(packet)

## Damage, tyres and pit state as the host reports them.
func _apply_condition_state(i: int, state: Dictionary) -> void:
	var car: FormulaCarController = cars[i]
	car.damage.from_bytes(state["damage"])
	if int(state["flags"]) & 64 != 0 and not director.info[i]["dnf"]:
		director.retire(i)
	car.tyres.compound = state["compound"]
	car.tyres.wear = state["wear"]
	var before := car.pit_state
	car.ghost = state["ghost"]
	car.troll_timer = 0.5 if state["troll"] else 0.0
	car.pit_state = state["pit"]
	car.pit_timer = state["pit_timer"]
	if i != local_index:
		car.next_compound = state["next_compound"]   # colours that car's crew and new tyres
	if i != local_index or before == car.pit_state:
		return
	# Mirror what the stop did to this driver's own requests.
	if before == PitSystem.State.SERVICE:
		car.pit_request = false
		car.pit_stops += 1
	if car.pit_state == PitSystem.State.NONE:
		car.pit_cancel = false

## Compare the server state with what we predicted for the acknowledged input and
## blend the difference in, shifting later predictions so it is not applied twice.
func _reconcile(state: Dictionary, ack: int) -> void:
	var me := local_car()
	var flags: int = state["flags"]
	# Tumbling is the host's alone: follow it exactly.
	if flags & 32 != 0 or me.air:
		me.position = state["pos"]
		me.yaw = state["yaw"]
		me.vx = state["vx"]
		me.vy = state["vy"]
		me.air = flags & 32 != 0
		me.air_roll = state["roll"]
		me.air_pitch = state["pitch"]
		me.pose()
		_history.clear()
		return
	# So is a slide after a blow: predicting it here would give a different crash.
	if state["shaken"]:
		me.position = me.position.lerp(state["pos"], 0.5)
		me.yaw = lerp_angle(me.yaw, state["yaw"], 0.5)
		me.vx = state["vx"]
		me.vy = state["vy"]
		me.yaw_rate = state["yaw_rate"]
		_history.clear()
		return
	if not _history.has(ack):
		if me.position.distance_to(state["pos"]) > 12.0:
			me.place(state["pos"], state["yaw"])
		return
	var error: Vector3 = (state["pos"] as Vector3) - (_history[ack][0] as Vector3)
	var yaw_error := angle_difference(_history[ack][1], state["yaw"])
	if error.length() > 10.0:
		me.place(state["pos"], state["yaw"])
		me.vx = state["vx"]
		me.vy = state["vy"]
		_history.clear()
		return
	var fix := error * 0.12
	var yaw_fix := yaw_error * 0.12
	me.position.x += fix.x
	me.position.z += fix.z
	me.yaw = wrapf(me.yaw + yaw_fix, -PI, PI)
	for key in _history:
		if key >= ack:
			_history[key][0] += fix
			_history[key][1] += yaw_fix

func _on_race_event(event: Dictionary) -> void:
	match String(event.get("type", "")):
		"lights":
			if not authority:
				director.state = "lights"
				director.lights = event["n"]
				_show_lights(event["n"])
		"go":
			if not authority:
				director.start_racing()
		"debris":
			if not authority:
				for car in cars:
					if car.driver_index == int(event["car"]):
						track_debris.place(event, car)
		"debris_gone":
			if not authority:
				track_debris.remove(int(event["slot"]))
		"control":
			if not authority:
				control.log.append([String(event["key"]), int(event["car"])])
				_announce(String(event["key"]), int(event["car"]), float(event["value"]))
		"finish":
			if not authority:
				var d: Dictionary = director.info[event["car"]]
				d["finished"] = true
				d["time"] = event["time"]
				if director.winner_time < 0.0:
					director.winner_time = event["time"]
					director.state = "finished"
				if int(event["car"]) == local_index:
					hud.show_banner(Loc.t("finished"), 6.0)
		"reset":
			if authority:
				var i := peers.find(int(event["peer"]))
				if i >= 0 and can_reset(i):
					cars[i].reset_wanted = true
		"left":
			# A player who leaves mid-race is taken over by the AI.
			var i := peers.find(int(event["peer"]))
			if authority and i >= 0:
				peers[i] = 0
				ais[i] = _new_ai(cars[i])
				_brief(ais[i], i)

func _show_lights(n: int) -> void:
	for i in track.start_lamps.size():
		track.start_lamps[i].emission_energy_multiplier = 7.0 if i < n else 0.0
	hud.set_lights(n)
	if n > 0:
		audio.play("start_light", -6.0)

func _on_lights(n: int) -> void:
	if director.state == "lights":
		_show_lights(n)
		Net.broadcast_event({"type": "lights", "n": n})

func _on_go() -> void:
	_show_lights(0)
	hud.lights_out()
	audio.play("start_go", -5.0)
	if authority:
		Net.broadcast_event({"type": "go"})

## A clean lap the player drove goes into the records if it is their best there.
func _keep_record(i: int, lap_time: float) -> void:
	lap_record = 0.0
	if i != local_index or autopilot or not visuals or not is_equal_approx(float(director.info[i]["best"]), lap_time):
		return
	if Settings.submit_lap(String(track.data["id"]), env.wetness > 0.2, lap_time):
		lap_record = lap_time

func _on_car_finished(i: int) -> void:
	if not authority:
		return
	Net.broadcast_event({"type": "finish", "car": i, "time": director.info[i]["time"]})
	if i == local_index:
		hud.show_banner(Loc.t("finished"), 6.0)

func _check_end(delta: float) -> void:
	if _closed or not end_enabled:
		return
	var me_done: bool = director.info[local_index]["finished"] or director.info[local_index]["dnf"]
	if director.winner_time < 0.0 and not director.all_done() and not (not Net.is_active() and director.info[local_index]["dnf"]):
		return
	# Solo players do not wait for the whole field.
	if director.should_close() or (not Net.is_active() and me_done):
		_end_delay += delta
		if _end_delay > 5.0:
			_closed = true
			if Net.is_active():
				Net.end_race(director.results())
			else:
				GameState.results = director.results()
				GameState.goto("results")

func _process(delta: float) -> void:
	if not visuals:
		return
	rig.update_camera(delta)
	var me := local_car()
	guide.set_route(wants_box(me), track.pit_box_u(PitSystem.team_index(me)))
	guide.update_for(me, Settings.racing_line)
	rig.look_back = Input.is_action_pressed("look_back")
	driver_input.feedback(me, delta)
	var cam := rig.camera.global_position
	_scrape_clock -= delta
	if _scrape_clock <= 0.0 and debris != null:
		_scrape_clock = 0.08
		for car: FormulaCarController in cars:
			if car.roof_scrape and car.position.distance_squared_to(cam) < 10000.0:
				debris.spark(car.position + Vector3.UP * 0.12, car.yaw)
	var raining := env.wetness > 0.2 or env.night > 0.5
	# Spray and sparks are only simulated for cars the camera can see and that are close.
	var view := -rig.camera.global_transform.basis.z
	var reach := 120.0 * float(Settings.gfx["draw"])
	for i in cars.size():
		var car: FormulaCarController = cars[i]
		var to := car.global_position - cam
		var near: bool = i == local_index or (to.length_squared() < reach * reach and to.dot(view) > -6.0)
		if car.visual != null:
			# In a little sooner than out, so a car on the line does not flicker between.
			var limit := float(Settings.gfx["lod"]) + (12.0 if car.visual.detailed() else 6.0)
			car.visual.set_detailed(i == local_index or to.length_squared() < limit * limit)
			# The player's car in full, the ones alongside nearly so, the rest lighter.
			var close := 22.0 if car.visual.level == CarMeshBuilder.NEAR else 18.0
			car.visual.set_level(CarMeshBuilder.PLAYER if i == local_index else (CarMeshBuilder.NEAR if to.length_squared() < close * close else CarMeshBuilder.MID))
		if car.visual != null:
			car.visual.rain_lights = env.wetness > 0.2
		car.update_visuals(delta, raining or car.brake > 0.2 or car.ers < 0.05, near)
		if car.visual != null and i != local_index and no_contact():
			# Nearby cars thin out smoothly so the road ahead can be read through them.
			var close_by := 1.0 - smoothstep(4.0, 14.0, car.position.distance_to(me.position))
			car.visual.set_see_through(0.65 * close_by)
		_present_pit(i, car)
	_pulse_pit_box()
	var trolled := me.troll_timer > 0.0
	if trolled and not _warned_troll:
		hud.show_banner(Loc.t("troll_shield"), 2.5)
	_warned_troll = trolled
	_place_beacon()
	var sheltered := track.in_tunnel(me.s)
	env.set_eye(Riviera.adapt(env.eye, sheltered, delta))
	AudioBank.set_tunnel(sheltered)
	weather_fx.update_weather(rig.camera, 0.0 if sheltered else env.rain, delta)
	rain_lights.update(cars, local_index, rig.camera, env.wetness)
	_update_audio(me, delta, sheltered)
	hud.refresh(delta)

## The driver's own box glows brighter while a stop is wanted.
func _pulse_pit_box() -> void:
	if track.pit_box_materials.is_empty():
		return
	var me := local_car()
	var wanted := me.pit_request or me.pit_state == PitSystem.State.ENTRY
	var mine := track.pit_box_materials[PitSystem.team_index(me)]
	mine.emission_energy_multiplier = 2.6 + 1.8 * sin(Time.get_ticks_msec() * 0.008) if wanted else 0.7

## A stop is wanted and not yet done: the pit guide replaces the racing line.
func wants_box(car: FormulaCarController) -> bool:
	return car.pit_request and not car.pit_cancel and car.pit_state != PitSystem.State.EXIT

## Where a car's stall is: its transform on the lane.
func box_transform(car: FormulaCarController) -> Transform3D:
	var s := track.pit_s(track.pit_box_u(PitSystem.team_index(car)))
	return Transform3D(Basis(Vector3.UP, track.yaw_at(s)), track.point_at(s, track.pit_lateral(TrackGenerator.PIT_BOX_OFFSET)))

func _place_beacon() -> void:
	var me := local_car()
	if not _beacon.has_meta("set"):
		_beacon.set_meta("set", true)
		_beacon.setup(RosterData.team_of(me.driver_index)["primary"])
		_beacon.transform = box_transform(me)
	var guiding := me.pit_state == PitSystem.State.ENTRY or (me.pit_state == PitSystem.State.NONE and me.pit_request)
	_beacon.show_for(guiding, me.pit_state == PitSystem.State.SERVICE)

## The crew appears as a car nears its box, works while it is held and cheers it away.
func _present_pit(i: int, car: FormulaCarController) -> void:
	var state := car.pit_state
	var held := state == PitSystem.State.SERVICE
	if car.visual != null:
		car.visual.position.y = move_toward(car.visual.position.y, 0.11 if held else 0.0, 0.02)
	var crew: PitCrewDuo = _crews.get(i) if is_instance_valid(_crews.get(i)) else null
	var closing := state == PitSystem.State.ENTRY and fposmod(track.pit_box_u(PitSystem.team_index(car)) - track.pit_u(car.s), track.length) < 60.0
	if crew == null and (held or closing):
		crew = PitCrewDuo.new()
		add_child(crew)
		var at := box_transform(car)
		# A second car of a team stops a little short of the shared box.
		if held:
			at.origin = car.position
		crew.transform = at
		crew.setup(track.pit_side, car.next_compound)
		crew.look_target = car
		crew.wheel_started.connect(_on_wheel_change.bind(i))
		_crews[i] = crew
		if i == local_index and not held:
			hud.crew_says(Loc.t("crew_hello"), 2.5)
	if state == _pit_seen[i]:
		return
	var before := _pit_seen[i]
	_pit_seen[i] = state
	if held:
		crew.start_service(maxf(car.pit_timer, PitSystem.TYRE_TIME), car.next_compound)
		if i == local_index:
			audio.play("car_jack", -4.0)
			hud.crew_says(Loc.t("crew_start"), 2.0)
	elif before == PitSystem.State.SERVICE:
		if crew != null:
			crew.release()
		if i == local_index:
			audio.play("car_jack", -5.0, 0.8)
			audio.play("pit_release", -5.0)
			hud.crew_says(Loc.t("crew_go"), 2.5)
	elif state == PitSystem.State.NONE and crew != null:
		crew.release()

## The robot has reached a wheel: gun sound and the new sidewall on that corner.
func _on_wheel_change(wheel: int, i: int) -> void:
	var car: FormulaCarController = cars[i]
	if car.visual != null:
		car.visual.preview_compound(wheel, car.next_compound)
	if i == local_index:
		audio.play("wheel_gun", -5.0, 1.0 + wheel * 0.04)

func _update_audio(me: FormulaCarController, delta: float, sheltered: bool) -> void:
	var moving := me.speed() > 8.0
	audio.rpm = me.rpm
	audio.throttle = me.throttle
	audio.speed = me.speed()
	audio.rain = 0.0 if sheltered else env.rain
	audio.kerb = (1.0 if me.on_kerb else (0.45 if me.off_track else 0.0)) if moving else 0.0
	var sliding := clampf((absf(me.slip_angle_rear) - 0.07) * 9.0, 0.0, 1.0)
	sliding = maxf(sliding, clampf((absf(me.slip_angle_front) - 0.11) * 8.0, 0.0, 1.0))
	if me.lockup or me.wheelspin:
		sliding = 1.0
	var dry := 1.0 - me.wetness * 0.75
	audio.squeal = sliding * dry if me.speed() > 4.0 else 0.0
	audio.scrub = clampf((absf(me.lat_accel) - 14.0) / 30.0, 0.0, 1.0) * dry
	_scrape = 1.0 if me.wall_hit > 0.0 or me.roof_scrape else maxf(_scrape - delta * 3.0, 0.0)
	audio.scrape = _scrape if moving else 0.0
	AudioBank.set_cockpit(rig.mode == 2)
	audio.update(delta)
	audio.update_rivals(cars, me, delta)
