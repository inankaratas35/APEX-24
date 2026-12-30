extends Node3D
## Host / join screen, then the 24-slot room with driver picker and ready checks.

var _root: Control
var _content: Control
var _status: Label
var _address: LineEdit
var _port: SpinBox

func _ready() -> void:
	var showroom := Showroom.new()
	add_child(showroom)
	showroom.show_car(Settings.driver_index)
	GameState.local_driver = Settings.driver_index if not Net.is_active() else GameState.local_driver
	_root = UiKit.screen(self)
	_content = Control.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_content)
	_status = UiKit.label("", 20, Color(1.0, 0.82, 0.2))
	_root.add_child(_status)
	UiKit.place(_status, Control.PRESET_BOTTOM_LEFT, 16)
	Net.lobby_changed.connect(_rebuild)
	Net.failed.connect(_on_failed)
	_rebuild()

func _on_failed(key: String) -> void:
	_status.text = Loc.t(key)
	_rebuild()

func _rebuild() -> void:
	# The room is rebuilt whenever anyone changes something: keep the player's place.
	var owner := get_viewport().gui_get_focus_owner()
	var place := PadFocus.focusables(_content).find(owner) if owner != null else 0
	_restore_focus.call_deferred(maxi(place, 0))
	(_root.get_node("Pad") as PadFocus).back = _back
	for c in _content.get_children():
		c.queue_free()
	if Net.is_active() and not Net.players.is_empty():
		_build_room()
	else:
		_build_entry()

func _restore_focus(place: int) -> void:
	var list := PadFocus.focusables(_content)
	if not list.is_empty():
		list[mini(place, list.size() - 1)].grab_focus()

func _build_entry() -> void:
	var panel := UiKit.panel(26)
	var v := UiKit.vbox(10)
	panel.add_child(v)
	_content.add_child(panel)
	v.add_child(UiKit.label(Loc.t("multiplayer"), 34))
	_port = SpinBox.new()
	_port.min_value = 1024
	_port.max_value = 65535
	_port.value = GameConfig.DEFAULT_PORT
	v.add_child(UiKit.row(Loc.t("port"), _port, 200))
	v.add_child(UiKit.button(Loc.t("host"), _host, 460, true))
	v.add_child(HSeparator.new())
	_address = LineEdit.new()
	_address.text = Settings.last_address
	_address.placeholder_text = "192.168.1.10:24240"
	_address.text_submitted.connect(func(_text: String) -> void: _join())
	v.add_child(UiKit.row(Loc.t("address"), _address, 200))
	v.add_child(UiKit.button(Loc.t("join"), _join, 460))
	v.add_child(UiKit.button(Loc.t("how_connect"), _show_help, 460))
	v.add_child(UiKit.button(Loc.t("back"), _back, 460))
	UiKit.place(panel, Control.PRESET_CENTER_LEFT, 40)

func _host() -> void:
	_status.text = ""
	if not Net.host(int(_port.value)):
		_status.text = Loc.t("host_failed")

func _join() -> void:
	Settings.last_address = _address.text.strip_edges()
	Settings.save_settings()
	_status.text = Loc.t("connecting")
	Net.join(Settings.last_address)

func _back() -> void:
	Net.leave()
	GameState.goto("menu")

func _build_room() -> void:
	_status.text = ""
	var is_host := Net.mode == Net.Mode.HOST
	var mine := Net.my_id()

	var left := UiKit.panel(14)
	var lv := UiKit.vbox(6)
	left.add_child(lv)
	lv.add_child(UiKit.label("%s %d/24" % [Loc.t("players"), Net.players.size()], 24))
	var slots := GridContainer.new()
	slots.columns = 2
	var owner_of := {}
	for p in Net.players:
		owner_of[int(Net.players[p]["driver"])] = p
	for i in RosterData.DRIVERS.size():
		var d := RosterData.driver(i)
		var tag := ""
		if owner_of.has(i):
			var p: int = owner_of[i]
			tag = " · %s %s" % ["★" if p == mine else "P%d" % (Net.players.keys().find(p) + 1), "✓" if Net.players[p]["ready"] else "…"]
		elif GameState.config["ai_fill"]:
			tag = " · " + Loc.t("ai")
		var b := UiKit.button("#%d %s%s" % [d["number"], d["name"], tag], Net.request_driver.bind(i), 270)
		b.custom_minimum_size.y = 34
		b.add_theme_font_size_override("font_size", 15)
		b.add_theme_stylebox_override("normal", UiKit.box(Color(0.25, 0.05, 0.08, 0.95) if owner_of.get(i, 0) == mine else Color(0.09, 0.1, 0.13, 0.95), 3, 7, RosterData.team_of(i)["primary"]))
		b.disabled = owner_of.has(i) and owner_of[i] != mine
		slots.add_child(b)
	lv.add_child(slots)
	_content.add_child(left)
	UiKit.place(left, Control.PRESET_CENTER_LEFT, 16)

	var right := UiKit.panel(18)
	var rv := UiKit.vbox(8)
	right.add_child(rv)
	RaceOptions.build(rv, Net.set_config, is_host)
	if is_host:
		# Every address this machine has, the Radmin VPN one on top; each copies itself.
		for address: String in Net.local_addresses().slice(0, 4):
			var label := Loc.t("copy_address") + "  " + address + ("  (Radmin VPN)" if address.begins_with("26.") else "")
			var copy := UiKit.button(label, func() -> void:
				DisplayServer.clipboard_set(address)
				_status.text = Loc.t("copied") + " " + address, 420)
			copy.add_theme_font_size_override("font_size", 15)
			rv.add_child(copy)
		rv.add_child(UiKit.button(Loc.t("start"), func() -> void:
			if not Net.start_race():
				_status.text = Loc.t("not_all_ready"), 420, true))
	else:
		var ready: bool = Net.players.get(mine, {}).get("ready", false)
		rv.add_child(UiKit.button(Loc.t("ready") if ready else Loc.t("not_ready"), func() -> void: Net.set_ready(not ready), 420, ready))
		rv.add_child(UiKit.label(Loc.t("waiting_host"), 18, UiKit.DIM))
	rv.add_child(UiKit.button(Loc.t("how_connect"), _show_help, 420))
	rv.add_child(UiKit.button(Loc.t("back"), _back, 420))
	_content.add_child(right)
	UiKit.place(right, Control.PRESET_CENTER_RIGHT, 16)

func _show_help() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.75)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(centre)
	var panel := UiKit.panel(28)
	var v := UiKit.vbox(14)
	panel.add_child(v)
	centre.add_child(panel)
	v.add_child(UiKit.label(Loc.t("how_connect"), 30))
	var text := UiKit.label(Loc.t("playit"), 18)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 760
	v.add_child(text)
	v.add_child(UiKit.button("playit.gg", func() -> void: OS.shell_open("https://playit.gg"), 300))
	v.add_child(UiKit.button(Loc.t("close"), shade.queue_free, 300, true))
