class_name PitPanel
extends VBoxContainer
## Radio card, pit-lane status and the in-race strategy panel.

var race: Node
var _radio: Label
var _status: Label
var _crew: Label
var _crew_time := 0.0
var _menu: PanelContainer
var _rows: Array[Label] = []
var _show_time := 0.0
var pinned := false              # strategy panel held open with its own button
var _call: PanelContainer
var _call_text: Label
var _call_bar: StyleBoxFlat
var _call_time := 0.0
var _last := ""
var _clock := 0.0

func setup(race_node: Node) -> void:
	race = race_node
	alignment = BoxContainer.ALIGNMENT_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	# Team radio card: a coloured bar, who is talking, and the message.
	_call = PanelContainer.new()
	_call_bar = UiKit.box(Color(0.03, 0.04, 0.07, 0.9), 4, 12, Color(1.0, 0.82, 0.1))
	_call.add_theme_stylebox_override("panel", _call_bar)
	_call.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var card := UiKit.vbox(0)
	_call.add_child(card)
	card.add_child(UiKit.label("● " + Loc.t("radio_engineer"), 13, UiKit.DIM))
	_call_text = UiKit.label("", 24)
	card.add_child(_call_text)
	add_child(_call)
	_call.visible = false
	_radio = _banner_label(30, Color(1.0, 0.85, 0.15))
	_status = _banner_label(26, Color.WHITE)
	_crew = _banner_label(24, Color(1.0, 0.86, 0.2))
	_menu = UiKit.panel(10)
	_menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var v := UiKit.vbox(1)
	_menu.add_child(v)
	v.add_child(UiKit.label(Loc.t("pit_title"), 13, UiKit.DIM))
	for i in 3:
		var l := UiKit.label("", 17)
		l.custom_minimum_size.x = 330
		v.add_child(l)
		_rows.append(l)
	add_child(_menu)
	_menu.visible = false

func _banner_label(size: int, colour: Color) -> Label:
	var l := UiKit.label("", size, colour)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 9)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = 420
	add_child(l)
	return l

func radio_call(text: String, box: bool) -> void:
	_call_text.text = text
	_call_bar.border_color = Color(1.0, 0.82, 0.1) if box else Color(0.95, 0.3, 0.25)
	_call_time = 3.5

## Radio line from the box crew.
func say(text: String, seconds: float) -> void:
	_crew.text = text
	_crew_time = seconds

func refresh(delta: float) -> void:
	_crew_time = maxf(_crew_time - delta, 0.0)
	_crew.visible = _crew_time > 0.0
	_call_time = maxf(_call_time - delta, 0.0)
	_call.visible = _call_time > 0.0
	var car: FormulaCarController = race.local_car()
	var choice := "%s|%d|%s" % [car.pit_request, car.next_compound, car.repair_selected]
	if _last != "" and choice != _last:
		_show_time = 5.0
	_last = choice
	_show_time = maxf(_show_time - delta, 0.0)
	_clock += delta
	_menu.visible = pinned or _show_time > 0.0 or (car.pit_request and car.pit_state != PitSystem.State.SERVICE)
	if _menu.visible:
		var pad: bool = race.driver_input.using_pad
		_rows[0].text = "[%s]  %s: %s" % ["Y / D-Pad →" if pad else "B", Loc.t("pit_stop"), Loc.t("box_on") if car.pit_request and not car.pit_cancel else Loc.t("box_off")]
		_rows[1].text = "[%s]  %s: %s" % ["D-Pad ←" if pad else "Q / E", Loc.t("pit_tyre"), Loc.t("tyre_%d" % car.next_compound)]
		_rows[1].add_theme_color_override("font_color", TireSet.COLORS[car.next_compound].lerp(Color.WHITE, 0.25))
		_rows[2].text = "[%s]  %s: %s" % ["D-Pad ↓" if pad else "V", Loc.t("pit_repair_label"), Loc.t("on") if car.repair_selected else Loc.t("off")]

	var radio := ""
	if car.pit_state == PitSystem.State.NONE:
		if car.pit_request:
			radio = Loc.t("box_banner")
			var distance: float = race.pit.distance_to_limit(car)
			if distance < 0.0:
				distance = fposmod(race.track.pit_start - car.s, race.track.length)
			radio += "\n" + Loc.t("pit_entry_in") % ["◀" if race.track.pit_side < 0.0 else "▶", int(distance)]
		elif car.damage_mode >= DamageModel.Mode.STANDARD and car.damage.needs_repair():
			radio = Loc.t("box_banner") + "\n" + Loc.t("damage_critical")
		elif car.tyres.wear > TireSet.CRITICAL_WEAR:
			radio = Loc.t("box_banner") + "\n" + Loc.t("tyre_critical")
	_radio.text = radio
	_radio.modulate.a = 0.75 + 0.25 * sin(_clock * 7.0)

	var status := ""
	if car.pit_state == PitSystem.State.SERVICE:
		status = "%s  %.1f" % [Loc.t("pit_working"), maxf(car.pit_timer, 0.0)]
	elif car.pit_state == PitSystem.State.EXIT and car.speed() < 8.0 and car.pit_stops > 0:
		status = Loc.t("pit_go")
	elif car.speed_limit > 0.0 and car.speed_limit < 30.0:
		status = Loc.t("pit_limiter")
	if status == "" and car.ghost:
		status = Loc.t("ghost_mode")
	_status.text = status
	_status.add_theme_color_override("font_color", Color(0.45, 0.85, 1.0) if status == Loc.t("ghost_mode") else Color.WHITE)
