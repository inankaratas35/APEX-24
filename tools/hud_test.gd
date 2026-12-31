extends Node
## The race HUD: what is always on screen, what only comes when it is needed, one big
## message at a time, and nothing over the road.
##   godot --headless --path . res://tools/hud_test.tscn

const DT := 1.0 / 60.0

var _failures := 0
var race: Node
var hud: CanvasLayer
var car: FormulaCarController

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	_failures += 0 if ok else 1

## Lets the HUD live for `seconds` without moving the cars.
func _wait(seconds: float) -> void:
	for i in int(seconds / DT) + 1:
		hud.refresh(DT)

func _shown(name: String) -> bool:
	return hud.visible_rects().has(name)

func _damage(zone: int, health: float) -> void:
	var lost: float = car.damage.zones[zone] - health
	car.damage.zones[zone] = health
	car.damage.changed.emit(maxf(lost, 0.0))

## No two parts on top of each other, all on screen, the road and front tyres clear.
func _layout(size: Vector2, state: String) -> void:
	hud.fit(size)
	_wait(0.5)
	var rects: Dictionary = hud.visible_rects()
	var road := Rect2(size.x * 0.30, size.y * 0.26, size.x * 0.40, size.y * 0.52)
	var bad: Array[String] = []
	var names: Array = rects.keys()
	for i in names.size():
		var a: Rect2 = rects[names[i]]
		if not Rect2(Vector2.ZERO, size).grow(1.0).encloses(a):
			bad.append("%s off screen %s" % [names[i], a])
		if names[i] != "alert" and a.intersects(road):
			bad.append("%s over the road" % names[i])
		for j in range(i + 1, names.size()):
			if a.intersects(rects[names[j]]):
				bad.append("%s on %s" % [names[i], names[j]])
	_check(bad.is_empty(), "%s at %dx%d: clean layout %s" % [state, size.x, size.y, bad])

func _run() -> void:
	Settings.save_path = "user://hud_test.cfg"
	Settings.use_default_assists()
	_check(Settings.hud_mode == Settings.Hud.SIMPLE and Settings.hud_scale == 1.0 and Settings.hud_shake, "the HUD starts simple, full size, with shake")
	Settings.hud_mode = Settings.Hud.FULL
	Settings.hud_scale = 1.15
	Settings.hud_shake = false
	Settings.save_settings()
	Settings.use_default_assists()
	Settings.load_settings()
	_check(Settings.hud_mode == Settings.Hud.FULL and is_equal_approx(Settings.hud_scale, 1.15) and not Settings.hud_shake, "and the choices are remembered")
	Settings.use_default_assists()

	var font: Font = UiKit.font()
	var width := func(text: String) -> float: return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	_check(is_equal_approx(width.call("111"), width.call("888")) and is_equal_approx(width.call("000"), width.call("749")), "digits keep their width")
	_check(Array("İŞşĞğÇçÖöÜüı".split("")).all(func(c: String) -> bool: return font.has_char(c.unicode_at(0))), "Turkish letters are there")

	GameState.config = {"track": 0, "laps": 5, "weather": "sunny", "equal": true, "difficulty": 1, "ai_fill": true, "damage": DamageModel.Mode.STANDARD}
	GameState.local_driver = 0
	GameState.grid = GameState.build_grid({1: 0}, true, 12)
	race = load("res://scenes/race.tscn").instantiate()
	race.force_visuals = true
	race.end_enabled = false
	add_child(race)
	race.set_physics_process(false)
	race.set_process(false)
	race._place_beacon()
	hud = race.hud
	car = race.local_car()
	for i in 60 * 8:
		race.sim_step(DT)
	hud.lights_out()
	hud.show_banner("", 0.0)
	# The field may have rubbed the parked player on the way past.
	car.damage.repair()
	car.damage.changed.emit(0.0)
	car.tyres.wear = 0.0
	car.ghost = false
	hud.fit(Vector2(1600, 900))
	_wait(6.0)

	# --- only what is needed ---
	for name in ["position", "tower", "map", "speed", "mirror"]:
		_check(_shown(name), "%s is always there" % name)
	for name in ["damage", "tyre", "pit", "alert", "timing", "sector"]:
		_check(not _shown(name), "%s stays away from a healthy car" % name)

	# The widest it gets: two-digit place in a two-digit field must stop short of the lap.
	hud._position.place = 24
	_check(hud._position.place_end() < HudPosition.LAP_X - 4.0, "P24 /24 leaves room for the lap (%.0f of %.0f)" % [hud._position.place_end(), HudPosition.LAP_X])

	# --- the mirror ---
	_check(not _shown("turn"), "the corner arrow is gone")
	for screen: Vector2 in [Vector2(1280, 720), Vector2(1600, 900), Vector2(1920, 1080), Vector2(2560, 1440), Vector2(3440, 1440)]:
		hud.fit(screen)
		_wait(0.3)
		var glass: Rect2 = hud.visible_rects().get("mirror", Rect2())
		_check(glass.size.x >= screen.x * 0.22 and glass.size.x <= screen.x * 0.25 and glass.size.x > glass.size.y * 3.5 \
				and absf(glass.get_center().x - screen.x * 0.5) < 2.0 and glass.position.y < screen.y * 0.03, \
				"a wide thin mirror top centre at %dx%d (%s)" % [screen.x, screen.y, glass])
	hud.fit(Vector2(1600, 900))
	# The start lights, race control's words and a message all make room for it.
	# The lights are only ever up before the race, when no flag is flown.
	hud.set_lights(3)
	var columns: Array = hud.light_columns()
	var red: Array = columns.map(func(pair: Array) -> int: return pair.filter(func(lamp: Panel) -> bool: return (lamp.get_theme_stylebox("panel") as StyleBoxFlat).bg_color.r > 0.8).size())
	_check(red == [2, 2, 2, 0, 0], "a gantry of five pairs, three lit (%s)" % [red])
	hud.show_banner(Loc.t("final_lap"), 30.0)
	_layout(Vector2(1600, 900), "lights and message")
	_layout(Vector2(1280, 720), "lights and message")
	_check(_shown("lights") and _shown("alert") and _shown("mirror"), "with the mirror still up")
	hud.lights_out()
	race.control.blue[race.local_index] = 1
	_layout(Vector2(1600, 900), "flag and message")
	_layout(Vector2(1280, 720), "flag and message")
	_check(_shown("flag") and _shown("alert"), "both up")
	race.control.blue[race.local_index] = 0
	hud.show_banner("", 0.0)
	hud.fit(Vector2(1600, 900))
	_wait(1.0)
	var rear: RearMirror = hud.mirror
	_check(rear.drawing() and rear.pixels().x <= 400, "drawn small (%s)" % rear.pixels())
	# It draws the road behind again, shadows and all, so what cannot be made out in it is left out.
	var unseen: int = RearMirror.UNSEEN
	_check(rear.lens().cull_mask & unseen == 0, "the mirror skips the fine-detail layer")
	# The sun shadows are worked out again for every view that looks: a long one costs frames.
	_check(rear.lens().far <= 80.0, "the mirror only looks a short way (%.0f m)" % rear.lens().far)
	var fences: Array = race.track.find_children("Fence*", "MeshInstance3D", true, false)
	_check(not fences.is_empty() and fences.all(func(n: MeshInstance3D) -> bool: return n.layers == unseen), "fence wire is not in it (%d pieces)" % fences.size())
	for kind: String in ["Crowd", "VergeGrass"]:
		var parts := []
		for owner_node in race.track.find_children("*", "Node3D", true, false):
			if owner_node.get_script() != null and owner_node.get_script().get_global_name() == kind:
				parts.append_array(owner_node.find_children("*", "MultiMeshInstance3D", true, false))
		_check(not parts.is_empty() and parts.all(func(n: MultiMeshInstance3D) -> bool: return n.layers == unseen), "%s is not in it (%d pieces)" % [kind, parts.size()])
	var suit: MeshInstance3D = race.cars[1].visual.driver_suit()
	_check(suit.layers == unseen, "nor the drivers' arms")
	var behind: CarVisual = race.cars[1].visual
	var small: Array = behind._wheel_parts.duplicate()
	for pivot: Node3D in behind._susp:
		small.append_array(pivot.find_children("*", "MeshInstance3D", true, false))
	_check(small.size() > 8 and small.all(func(n: VisualInstance3D) -> bool: return n.layers == unseen), "nor cockpit and suspension parts (%d)" % small.size())
	_check(behind.find_children("*", "MeshInstance3D", true, false).any(func(n: MeshInstance3D) -> bool: return n.layers != unseen), "the body is")
	# Its sky and light follow the weather without being made anew, which would stutter.
	var kept: Environment = rear.lens().environment
	var sky: Environment = race.env.environment
	var was := sky.fog_density
	sky.fog_density = 0.0123
	_wait(1.2)
	_check(rear.lens().environment == kept and is_equal_approx(kept.fog_density, 0.0123) and not kept.glow_enabled and not kept.ssr_enabled,
			"one environment, kept up to date (%s %.4f)" % [rear.lens().environment == kept, rear.lens().environment.fog_density])
	sky.fog_density = was
	race.rig.look_back = true
	_wait(0.1)
	_check(not _shown("mirror") and not rear.drawing(), "gone while looking back")
	race.rig.look_back = false
	hud.toggle_pit_menu()
	_wait(0.5)
	_check(not _shown("mirror"), "gone while the pit menu is open")
	hud.toggle_pit_menu()
	_wait(6.0)
	_check(_shown("mirror"), "back when it closes")
	Settings.mirror = false
	_wait(0.1)
	_check(not _shown("mirror") and not rear.drawing(), "switched off in the settings, not drawn at all")
	Settings.save_settings()
	Settings.mirror = true
	Settings.load_settings()
	_check(not Settings.mirror, "and that is remembered")
	Settings.mirror = true
	_wait(0.2)

	# --- standings ---
	var order: Array = race.director.order()
	var place := order.find(race.local_index)
	var rows: Array = hud._tower.rows()
	_check(rows.size() == 5 and rows.has(place) and rows == range(clampi(place - 2, 0, order.size() - 5), clampi(place - 2, 0, order.size() - 5) + 5), "you and two either side (%s, you %d)" % [rows, place])
	hud.toggle_tower()
	_wait(0.5)
	_check(hud._tower.rows().size() == order.size(), "the key opens the whole field")
	_layout(Vector2(1600, 900), "full standings")
	hud.toggle_tower()

	# --- damage ---
	_damage(DamageModel.Zone.FRONT_WING_L, 0.7)
	_wait(0.5)
	_check(_shown("damage") and hud._damage.expanded(), "a hit brings the damage card")
	_check(hud._damage.headline() == "ÖN KANAT HASARLI", "it names the part (%s)" % hud._damage.headline())
	_check(not hud._damage.box_call(), "a scrape needs no stop")
	_layout(Vector2(1600, 900), "light damage")
	_wait(4.5)
	_check(_shown("damage") and not hud._damage.expanded(), "then shrinks to an icon")
	_damage(DamageModel.Zone.FRONT_WING_L, 0.0)
	_wait(6.0)
	_check(hud._damage.expanded() and hud._damage.box_call(), "heavy damage stays up and calls you in")
	_check(hud._damage.headline() == "ÖN KANAT KOPTU", "and says it is gone (%s)" % hud._damage.headline())
	_layout(Vector2(1600, 900), "heavy damage")
	_layout(Vector2(1920, 1080), "heavy damage")
	car.damage.repair()
	car.damage.changed.emit(0.0)
	_wait(0.3)
	_check(_shown("damage") and hud._damage.repaired(), "a repair is confirmed")
	_wait(3.0)
	_check(not _shown("damage"), "and the card leaves")

	# --- tyres ---
	car.tyres.wear = 0.65
	_wait(0.5)
	_check(_shown("tyre") and "65" in hud._tyre.headline(), "wear past 60%% brings the tyre card (%s)" % hud._tyre.headline())
	_wait(5.0)
	_check(not hud._tyre.expanded(), "which shrinks again")
	car.damage.zones[DamageModel.Zone.WHEEL_FL] = 0.3
	car.damage.changed.emit(0.3)
	_wait(6.0)
	_check(hud._tyre.expanded() and "PATLAK" in hud._tyre.headline(), "a puncture stays up (%s)" % hud._tyre.headline())
	car.damage.repair()
	car.damage.changed.emit(0.0)
	car.tyres.wear = 0.0
	car.wetness = 0.6
	_wait(0.5)
	_check("YAĞMUR" in hud._tyre.headline(), "slicks in the wet are flagged (%s)" % hud._tyre.headline())
	car.wetness = 0.0
	_wait(4.0)

	# --- one message at a time ---
	race.toggle_box()
	_wait(0.2)
	_check(hud.alert_text() == Loc.t("radio_box"), "the engineer answers (%s)" % hud.alert_text())
	hud.show_banner(Loc.t("final_lap"), 2.0)
	_wait(0.2)
	_check(hud.alert_text() == Loc.t("final_lap"), "a bigger message takes its place (%s)" % hud.alert_text())
	_wait(5.0)
	_check(hud.alert_text().begins_with(Loc.t("box_banner")), "then the standing order returns (%s)" % hud.alert_text())
	_layout(Vector2(1600, 900), "box called")
	race.toggle_box()
	_wait(12.0)

	# --- modes ---
	Settings.hud_mode = Settings.Hud.FULL
	car.tyres.wear = 0.2
	_wait(0.5)
	_check(hud._tyre.headline() == "Aşınma %20", "Turkish writes the percent first (%s)" % hud._tyre.headline())
	_check(_shown("tyre") and _shown("timing"), "the full HUD keeps tyres and lap times up")
	_layout(Vector2(1600, 900), "full HUD")
	Settings.hud_mode = Settings.Hud.OFF
	_wait(0.5)
	_check(hud.visible_rects().is_empty() and not hud.mirror.drawing(), "off means off (%s)" % [hud.visible_rects().keys()])
	Settings.hud_mode = Settings.Hud.SIMPLE
	Settings.hud_scale = 1.3
	_layout(Vector2(1600, 900), "large HUD")
	Settings.hud_scale = 1.0

	# --- the gauge ---
	var dial: SpeedCluster = hud._speed
	car.gear = 4
	car.rpm = 12000.0
	car.vx = 50.0
	car.throttle = 0.7
	car.brake = 0.0
	car.ers = 0.8
	car.ers_active = false
	car.drs_open = false
	car.drs_broken = false
	car.speed_limit = 0.0
	dial.refresh(DT, false)
	_check(dial.gear == "4" and dial.speed == 180 and is_equal_approx(dial.throttle, 0.7) and dial.brake == 0.0, "gear, speed and both pedals")
	_check(dial.ers_state == "idle" and dial.drs_state == "off" and not dial.limiter and not dial.shift_now, "nothing lit on a quiet straight")
	car.ers_active = true
	dial.refresh(DT, true)
	_check(dial.ers_state == "deploy" and dial.drs_state == "ready", "spending the store, DRS on offer")
	car.ers_active = false
	car.brake = 0.9
	car.throttle = 0.0
	dial.refresh(DT, false)
	_check(dial.ers_state == "charge" and is_equal_approx(dial.brake, 0.9), "braking fills it")
	car.drs_open = true
	car.drs_broken = false
	dial.refresh(DT, true)
	_check(dial.drs_state == "open", "DRS open")
	car.drs_open = false
	car.drs_broken = true
	dial.refresh(DT, true)
	_check(dial.drs_state == "off", "a broken DRS is never on offer")
	car.drs_broken = false
	car.speed_limit = TrackGenerator.PIT_SPEED
	dial.refresh(DT, false)
	_check(dial.limiter, "the pit limiter shows")
	car.speed_limit = 0.0
	car.rpm = 14450.0
	dial.refresh(DT, false)
	_check(dial.shift_now, "and the change-up warning near the top of the revs")
	var before := dial.digit_positions()
	car.vx = 20.0
	dial.refresh(DT, false)
	_check(before.size() == 3 and before == dial.digit_positions(), "digits keep their places as the speed changes")
	# It is on screen every frame, so it is cheap: its shapes are one shader, and its
	# lettering is only drawn again when something written on it changes.
	car.brake = 0.6
	car.throttle = 0.25
	car.rpm = 12500.0
	car.ers = 0.4
	for i in 40:
		dial.refresh(DT, false)
	var face: ShaderMaterial = dial.face().material
	_check(is_equal_approx(face.get_shader_parameter("brake"), 0.6) and is_equal_approx(face.get_shader_parameter("throttle"), 0.25)
			and is_equal_approx(face.get_shader_parameter("ers"), 0.4) and absf(float(face.get_shader_parameter("revs")) - 0.5) < 0.02,
			"the arcs and bar follow the car through the shader")
	var written := dial.writes
	for i in 20:
		dial.refresh(DT, false)
	_check(dial.writes == written, "a steady dial writes nothing anew (%d)" % (dial.writes - written))
	car.vx = 33.0
	dial.refresh(DT, false)
	_check(dial.writes > written, "a new speed is written")
	car.brake = 0.0
	car.vx = 0.0
	# Room for it on every screen, at the largest HUD too, with every card out.
	Settings.hud_mode = Settings.Hud.FULL
	_damage(DamageModel.Zone.FRONT_WING_L, 0.5)
	for scale_: float in [1.0, 1.3]:
		Settings.hud_scale = scale_
		for screen: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1440), Vector2(3440, 1440)]:
			_layout(screen, "gauge at %d%%" % int(scale_ * 100.0))
	Settings.hud_scale = 1.0
	Settings.hud_mode = Settings.Hud.SIMPLE
	car.damage.repair()
	car.damage.changed.emit(0.0)
	hud.fit(Vector2(1600, 900))
	_wait(5.0)

	# --- shake ---
	_wait(1.0)
	_damage(DamageModel.Zone.SIDEPOD_R, 0.5)
	hud.refresh(DT)
	_check(hud.shake_offset().length() > 0.5, "a hard knock shakes the HUD")
	_wait(1.0)
	_check(hud.shake_offset() == Vector2.ZERO, "and it settles")
	Settings.hud_shake = false
	_damage(DamageModel.Zone.SIDEPOD_L, 0.4)
	hud.refresh(DT)
	_check(hud.shake_offset() == Vector2.ZERO, "unless turned off")

	print("HUD TEST: %d failure(s)" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)
