class_name PitPanel
extends HudCard
## The strategy card, and the pit wall's messages for the HUD's alert slot.

const CRITICAL_SHOWN := 6.0      # seconds a "tyres / damage critical" call stays up

var race: Node
var _menu: PanelContainer
var _rows: Array[Label] = []
var _show_time := 0.0
var pinned := false              # strategy panel held open with its own button
var selected := 0                # the row the D-pad is on
var _hint: Label
var _call := ""
var _call_box := false
var _call_time := 0.0
var _crew := ""
var _crew_time := 0.0
var _critical := ""
var _critical_time := 0.0
var _last := ""

func setup(race_node: Node) -> void:
	race = race_node
	slide = Vector2(48, 0)
	_menu = PanelContainer.new()
	_menu.add_theme_stylebox_override("panel", UiKit.box(PLATE, 3, 10, Color.TRANSPARENT, 0.08))
	var v := UiKit.vbox(1)
	_menu.add_child(v)
	v.add_child(UiKit.label(Loc.t("pit_title"), 13, UiKit.DIM))
	for i in 3:
		var l := UiKit.label("", 15)
		l.custom_minimum_size.x = 272
		v.add_child(l)
		_rows.append(l)
	_hint = UiKit.label(Loc.t("pit_menu_hint"), 12, UiKit.DIM)
	v.add_child(_hint)
	add_child(_menu)
	size = Vector2(300, 118)

## True while the driver has the strategy card open or has just changed something on it.
func menu_open() -> bool:
	return pinned or _show_time > 0.0

## The D-pad.  The first press only opens the menu, so a stray one changes nothing.
func navigate(rows: int, value: int) -> void:
	var open: bool = _menu.visible
	_show_time = 5.0
	if not open:
		wanted = true
		_menu.visible = true
		return
	selected = posmod(selected + rows, 3)
	if value == 0:
		return
	var car: FormulaCarController = race.local_car()
	match selected:
		0:
			race.toggle_box()
		1:
			race.choose_compound(value)
		2:
			car.repair_selected = not car.repair_selected

## The race engineer on the radio.
func radio_call(text: String, box: bool) -> void:
	_call = text
	_call_box = box
	_call_time = 3.5

## Radio line from the box crew.
func say(text: String, seconds: float) -> void:
	_crew = text
	_crew_time = seconds

func refresh(delta: float) -> void:
	_call_time = maxf(_call_time - delta, 0.0)
	_crew_time = maxf(_crew_time - delta, 0.0)
	var car: FormulaCarController = race.local_car()
	var critical := ""
	if car.damage_mode >= DamageModel.Mode.STANDARD and car.damage.needs_repair():
		critical = "damage_critical"
	elif car.tyres.wear > TireSet.CRITICAL_WEAR:
		critical = "tyre_critical"
	if critical != _critical:
		_critical_time = CRITICAL_SHOWN if critical != "" else 0.0
	_critical = critical
	_critical_time = maxf(_critical_time - delta, 0.0)

	var choice := "%s|%d|%s" % [car.pit_request, car.next_compound, car.repair_selected]
	if _last != "" and choice != _last:
		_show_time = 5.0
	_last = choice
	_show_time = maxf(_show_time - delta, 0.0)
	wanted = pinned or _show_time > 0.0 or (car.pit_request and car.pit_state != PitSystem.State.SERVICE)
	_menu.visible = wanted
	if wanted:
		var pad: bool = race.driver_input.using_pad
		var texts := ["%s: %s" % [Loc.t("pit_stop"), Loc.t("box_on") if car.pit_request and not car.pit_cancel else Loc.t("box_off")],
			"%s: %s" % [Loc.t("pit_tyre"), Loc.t("tyre_%d" % car.next_compound)],
			"%s: %s" % [Loc.t("pit_repair_label"), Loc.t("on") if car.repair_selected else Loc.t("off")]]
		var keys := ["B", "Q / E", "V"]
		for i in 3:
			if pad:
				_rows[i].text = "%s  ◀ %s ▶" % ["▸" if i == selected else "   ", texts[i]]
			else:
				_rows[i].text = "[%s]  %s" % [keys[i], texts[i]]
		_rows[1].add_theme_color_override("font_color", TireSet.COLORS[car.next_compound].lerp(Color.WHITE, 0.25))
		_hint.visible = pad
	animate(delta)

## Messages that want the alert slot, as [priority, text, colour].
func alerts() -> Array:
	var car: FormulaCarController = race.local_car()
	var out: Array = []
	var yellow := Color(1.0, 0.82, 0.1)
	if _call_time > 0.0:
		out.append([90, _call, yellow if _call_box else Color(0.95, 0.3, 0.25)])
	var status := ""
	if car.pit_state == PitSystem.State.SERVICE:
		status = "%s  %.1f" % [Loc.t("pit_working"), maxf(car.pit_timer, 0.0)]
	elif car.pit_state == PitSystem.State.EXIT and car.speed() < 8.0 and car.pit_stops > 0:
		status = Loc.t("pit_go")
	elif car.speed_limit > 0.0 and car.speed_limit < 30.0:
		status = Loc.t("pit_limiter")
	if status != "":
		out.append([80, status, Color.WHITE])
	if car.pit_state == PitSystem.State.NONE:
		if car.pit_request:
			# Metres to the mouth of the pit road, nought while driving down it.
			var distance := fposmod(race.track.pit_start - car.s, race.track.length)
			if race.track.pit_u(car.s) < TrackGenerator.PIT_TAPER:
				distance = 0.0
			out.append([70, Loc.t("box_banner") + "\n" + Loc.t("pit_entry_in") % ["◀" if race.track.pit_side < 0.0 else "▶", int(distance)], yellow])
		elif _critical_time > 0.0:
			out.append([70, Loc.t("box_banner") + "\n" + Loc.t(_critical), yellow])
	if _crew_time > 0.0:
		out.append([60, _crew, yellow])
	if car.ghost:
		out.append([50, Loc.t("ghost_mode"), Color(0.45, 0.85, 1.0)])
	return out
