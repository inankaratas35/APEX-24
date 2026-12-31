extends CanvasLayer
## Race heads-up display.  Position, lap, speed, gear, rev lights and the map are always up;
## damage, tyres, strategy and sector times come when there is something to say, and only one
## big message shows at a time.  The mirror hangs at the top, everything else there under it.

const EDGE := 20.0
const MIRROR_TOP := 8.0
const LIGHTS := Vector2(226, 88)
const SHAKE_TIME := 0.35
const URGENT := 100              # finish, retirement, wrong way, lap calls
const WELCOME := 40              # the track's name at the start gives way to anything else
const CONTROL := 90              # race control: above everything but the finish and lap calls
const CONTROL_TIME := 4.0

var race: Node
var _root: Control
var _position: HudPosition
var _tower: Standings
var _speed: SpeedCluster
var _damage: DamageWidget
var _tyre: TyreWidget
var _pit: PitPanel
var _alert: HudAlert
var _timing: HudTiming
var _sector: HudTiming
var _map: Minimap
var mirror: RearMirror
var _ring: ResetRing
var _flag: FlagChip
var _said := ""                    # the latest word from race control
var _said_kind := ""
var _said_time := 0.0
var _lights: PanelContainer       # the start gantry: five pairs of red lamps
var _lamps: Array = []           # one pair per column
var _banner := ""
var _banner_time := 0.0
var _banner_priority := URGENT
var _screen := Vector2.ZERO        # set by fit(); the viewport otherwise
var _sector_times: Array = []
var _sector_line: Array = []
var _sector_time := 0.0
var _shake := 0.0
var _jolt := Vector2.ZERO
var _speed_before := 0.0
var _clock := 0.0

func setup(race_node: Node) -> void:
	race = race_node
	layer = 2
	var me: FormulaCarController = race.local_car()
	var accent := UiKit.accent(GameState.colour_of(me.driver_index))
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_position = HudPosition.new()
	_position.setup()
	_tower = Standings.new()
	_tower.setup(race.cars, race.local_index)
	_speed = SpeedCluster.new()
	_speed.setup(me)
	_damage = DamageWidget.new()
	_damage.setup(me)
	_tyre = TyreWidget.new()
	_tyre.setup(me)
	_pit = PitPanel.new()
	_pit.setup(race)
	_alert = HudAlert.new()
	_alert.setup()
	_timing = HudTiming.new()
	_timing.setup()
	_sector = HudTiming.new()
	_sector.setup()
	for card: HudCard in [_position, _tower, _speed, _damage, _tyre, _pit, _alert, _timing, _sector]:
		card.accent = accent
		_root.add_child(card)

	mirror = RearMirror.new()
	_root.add_child(mirror)
	_ring = ResetRing.new()
	_root.add_child(_ring)
	_flag = FlagChip.new()
	_root.add_child(_flag)
	_map = Minimap.new()
	_map.setup(race.track, race.cars, race.local_index)
	_map.control = race.control
	_map.accent = accent
	_root.add_child(_map)

	_lights = PanelContainer.new()
	_lights.add_theme_stylebox_override("panel", UiKit.box(Color(0.03, 0.035, 0.05, 0.92), 14, 10))
	var row := UiKit.hbox(14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_lights.add_child(row)
	for i in 5:
		var column := UiKit.vbox(8)
		row.add_child(column)
		var pair: Array = []
		for k in 2:
			var lamp := Panel.new()
			lamp.custom_minimum_size = Vector2(30, 30)
			column.add_child(lamp)
			pair.append(lamp)
		_lamps.append(pair)
	_root.add_child(_lights)
	set_lights(0)
	_lights.visible = false

	me.damage.changed.connect(_on_damage)
	show_banner(String(race.track.data["name"]), 4.0, WELCOME)
	race.director.lap_completed.connect(_on_lap)

## Short name of the gamepad button bound to an action.
static func pad_key(action: String) -> String:
	const NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "BACK",
		JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_RIGHT: "D-Pad →"}
	for button: int in Settings.pad_layout().get(action, []):
		return NAMES.get(button, "?")
	return "-"

func crew_says(text: String, seconds: float) -> void:
	_pit.say(text, seconds)

## The race engineer on the radio.
func radio_call(text: String, box: bool) -> void:
	_pit.radio_call(text, box)

func toggle_pit_menu() -> void:
	_pit.pinned = not _pit.pinned

## D-pad in the race: `rows` walks the menu, `value` changes the chosen row.
func race_menu(rows: int, value: int) -> void:
	_pit.navigate(rows, value)

func set_lights(n: int) -> void:
	_lights.visible = true
	for i in 5:
		var box := UiKit.box(Color(1.0, 0.05, 0.03) if i < n else Color(0.09, 0.02, 0.02), 15, 0)
		if i < n:
			box.shadow_color = Color(1.0, 0.1, 0.05, 0.55)    # the glow round a lit lamp
			box.shadow_size = 9
		for lamp: Panel in _lamps[i]:
			lamp.add_theme_stylebox_override("panel", box)

## The lamps of the start gantry, a pair per column.
func light_columns() -> Array:
	return _lamps

func lights_out() -> void:
	_lights.visible = false

func toggle_tower() -> void:
	_tower.full = not _tower.full

func show_banner(text: String, seconds: float, priority: int = URGENT) -> void:
	_banner = text
	_banner_priority = priority
	_banner_time = seconds

## A message from race control: what concerns everyone, or this driver.
func race_control(key: String, car: int, value: float) -> void:
	if car >= 0 and car != race.local_index:
		return
	if key == "car_removed":
		return
	var words := Loc.t(key)
	if words.contains("%d"):
		words = words % int(value)
	_said = words
	_said_time = CONTROL_TIME
	_said_kind = {"flag_yellow": "yellow", "flag_double_yellow": "double", "flag_green": "green", "flag_red": "red",
		"flag_blue": "blue", "vsc_out": "sc", "vsc_end": "green", "sc_out": "sc", "sc_in": "sc", "pen_added": "chequered"}.get(key, "warn")

## The flag that is out where this driver is, and its words.
func _flag_now(delta: float) -> void:
	var control: RaceControl = race.control
	var me: FormulaCarController = race.local_car()
	_said_time = maxf(_said_time - delta, 0.0)
	var kind := ""
	var words := ""
	var owed := control.penalty_pending(race.local_index)
	match control.phase:
		RaceControl.Phase.VSC:
			kind = "sc"
			words = "%s   %+.1f" % [Loc.t("vsc_short"), control.delta[race.local_index]]
		RaceControl.Phase.SC:
			kind = "sc"
			words = Loc.t("sc_in" if control.safety_car.coming_in else "sc_short")
		RaceControl.Phase.RED:
			kind = "red"
			words = Loc.t("flag_red")
		_:
			var sector: int = control.flags[control.sector_of(me.s)]
			if sector != RaceControl.Flag.NONE:
				kind = "double" if sector == RaceControl.Flag.DOUBLE_YELLOW else "yellow"
				words = Loc.t("slow_down")
			elif control.blue[race.local_index] != 0:
				kind = "blue"
				words = Loc.t("flag_blue")
	if owed > 0.0:
		words = (words + "   " if words != "" else "") + Loc.t("penalty_owed") % int(owed)
		kind = kind if kind != "" else "warn"
	_flag.show_flag(kind, words, delta)

## The big message on screen right now.
## The message across the top, if any.
func banner_text() -> String:
	return _banner if _banner_time > 0.0 else ""

func alert_text() -> String:
	return _alert.current()

## Lays the HUD out for a screen of this many logical pixels.
func fit(screen: Vector2) -> void:
	_screen = screen

func shake_offset() -> Vector2:
	return _jolt

## Screen rectangles of the parts that are up (countdown lights apart).
func visible_rects() -> Dictionary:
	var parts := {"position": _position, "tower": _tower, "speed": _speed, "damage": _damage, "tyre": _tyre,
		"pit": _pit, "alert": _alert, "timing": _timing, "sector": _sector}
	var out := {}
	for name: String in parts:
		var card: HudCard = parts[name]
		if card.wanted:
			var height: float = card.size.y
			if card == _alert:
				height = 40.0 if not _alert.current().contains("\n") else 60.0
			out[name] = Rect2(card.home * _root.scale.x, Vector2(card.size.x, height) * card.scale * _root.scale.x)
	for entry in [["map", _map], ["mirror", mirror], ["lights", _lights], ["flag", _flag]]:
		var control: Control = entry[1]
		if control.visible:
			out[entry[0]] = Rect2(control.position * _root.scale.x, control.size * _root.scale.x)
	return out

func _on_damage(lost: float) -> void:
	if lost >= 0.15:
		_shake = SHAKE_TIME

func _on_lap(i: int, lap_time: float) -> void:
	if i != race.local_index:
		return
	var left: int = race.director.total_laps - int(race.director.info[i]["completed"])
	var record := Loc.t("new_record") % RaceDirector.format_time(lap_time) if race.lap_record == lap_time else ""
	if left == 1:
		show_banner(Loc.t("final_lap") + ("" if record == "" else " · " + record), 3.0 if record == "" else 4.0)
	elif record != "":
		show_banner(record, 4.0)
	elif left > 1:
		show_banner(RaceDirector.format_time(lap_time), 2.5)

## Everything has its place in HUD units; the HUD size setting scales the lot.
func _place(screen: Vector2) -> void:
	_root.scale = Vector2.ONE * Settings.hud_scale
	_root.size = screen / Settings.hud_scale
	var w := _root.size.x
	var h := _root.size.y
	_position.home = Vector2(EDGE, 16)
	_tower.home = Vector2(EDGE, 104)
	var under := 104.0 + _tower.size.y + 8.0
	_timing.home = Vector2(EDGE, under)
	_sector.home = Vector2(EDGE, under + (_timing.size.y + 6.0 if _timing.wanted else 0.0))
	_map.position = Vector2(w - _map.size.x - EDGE, 12)
	_damage.home = Vector2(w - _damage.size.x - EDGE, 204)
	_tyre.home = Vector2(w - _tyre.size.x - EDGE, 444)
	# The dial gives up size before it gives up the view of the road on a small, large-HUD screen.
	var fit := minf(1.0, (h * 0.205) / SpeedCluster.SIZE.y)
	_speed.scale = Vector2.ONE * fit
	_speed.home = Vector2((w - _speed.size.x * fit) * 0.5, h - _speed.size.y * fit - 6.0)
	_pit.home = Vector2(w - _pit.size.x - EDGE, h - _pit.size.y - EDGE)
	mirror.place(w, MIRROR_TOP, _root.scale.x)
	# Messages hang just under the glass; without it they keep their old place.
	var under_mirror := mirror.position.y + mirror.size.y + 10.0 if mirror.visible else 102.0
	_lights.size = LIGHTS
	_lights.position = Vector2((w - LIGHTS.x) * 0.5, under_mirror)
	_ring.position = Vector2((w - _ring.size.x) * 0.5, h * 0.52)
	# Narrow enough to stay between the corner cards.
	_alert.size.x = minf(440.0, w - 2.0 * (EDGE + _position.size.x + 8.0))
	_alert.home = Vector2((w - _alert.size.x) * 0.5, _lights.position.y + LIGHTS.y + 14.0 if _lights.visible else under_mirror)
	_flag.position = Vector2((w - _flag.size.x) * 0.5, _alert.home.y + 66.0)

## The most important of the things there are to say.
func _message() -> Array:
	var messages: Array = _pit.alerts()
	if _banner_time > 0.0 and _banner != "":
		messages.append([_banner_priority, _banner, Color.WHITE])
	if _said_time > 0.0:
		messages.append([CONTROL, _said, FlagChip.COLOURS.get(_said_kind, Color.WHITE)])
	var best: Array = [0, "", Color.WHITE]
	for message: Array in messages:
		if message[0] > best[0]:
			best = message
	return best

func refresh(delta: float) -> void:
	_clock += delta
	var director: RaceDirector = race.director
	var me: FormulaCarController = race.local_car()
	var mode: int = Settings.hud_mode
	var full := mode == Settings.Hud.FULL
	var order: Array = director.order()
	var d: Dictionary = director.info[race.local_index]

	if _banner_time > 0.0:
		_banner_time -= delta
	elif director.state == "racing" and me.vx > 5.0 and me.forward().dot(race.track.tangent[me.idx]) < -0.3:
		show_banner(Loc.t("wrong_way"), 0.5)

	_position.wanted = true
	_position.refresh(delta, order.find(race.local_index) + 1, order.size(), director.current_lap(race.local_index), director.total_laps)
	_tower.wanted = true
	_tower.refresh(delta, director, race.cars)
	_speed.wanted = true
	_speed.refresh(delta, race.track.in_drs_zone(me.s))
	_damage.refresh(delta)
	_tyre.refresh(delta, full)
	_pit.refresh(delta)
	_flag_now(delta)
	var message := _message()
	_alert.refresh(delta, message[1], message[2])
	_ring.show_state(race.reset_ring(), race.reset_waiting())
	_map.everyone = full
	_map.queue_redraw()

	# A sector time flashes up as it is set.
	var sectors: Array = d["sectors"]
	if _sector_times.size() == sectors.size():
		for k in sectors.size():
			if sectors[k] > 0.0 and not is_equal_approx(sectors[k], _sector_times[k]):
				_sector_line = [["S%d" % (k + 1), "%.1f" % sectors[k]]]
				_sector_time = 3.0
	_sector_times = sectors.duplicate()
	_sector_time = maxf(_sector_time - delta, 0.0)
	var timing: Array = []
	if full and not _tower.full:
		timing = [["", RaceDirector.format_time(maxf(director.race_time - float(d["lap_start"]), 0.0))],
			[Loc.t("best_lap"), RaceDirector.format_time(d["best"])]]
		for k in sectors.size():
			timing.append(["S%d" % (k + 1), "%.1f" % sectors[k]])
		var pad: bool = race.driver_input.using_pad
		timing.append(["[%s]" % (pad_key("pit_menu") if pad else "P"), Loc.t("pit_title")])
	_timing.refresh(delta, timing)
	_sector.refresh(delta, _sector_line if _sector_time > 0.0 and not _tower.full else [])

	# Off means off: only the start lights are left.
	_root.modulate.a = 1.0
	if mode == Settings.Hud.OFF:
		for card: HudCard in [_position, _tower, _speed, _damage, _tyre, _pit, _alert, _timing, _sector]:
			card.wanted = false
			card.visible = false
		_map.visible = false
		_flag.visible = false
	else:
		_map.visible = true
	# Not while looking back anyway, nor while the driver is busy with the pit menu.
	var glass: bool = Settings.mirror and mode != Settings.Hud.OFF and not race.rig.look_back and not _pit.menu_open()
	mirror.refresh(delta, glass, me.visual if me.visual != null else me, race.env.environment if race.env != null else null)

	_place(_screen if _screen != Vector2.ZERO else get_viewport().get_visible_rect().size)
	for card: HudCard in [_position, _tower, _speed, _damage, _tyre, _pit, _alert, _timing, _sector]:
		card.animate(0.0)

	# A hard knock jolts the whole display.
	if _speed_before - me.speed() > 8.0:
		_shake = SHAKE_TIME
	_speed_before = me.speed()
	_shake = maxf(_shake - delta, 0.0)
	_jolt = Vector2.ZERO
	if Settings.hud_shake and _shake > 0.0:
		_jolt = Vector2(sin(_clock * 91.0), cos(_clock * 67.0)) * 11.0 * (_shake / SHAKE_TIME)
	_root.position = _jolt
