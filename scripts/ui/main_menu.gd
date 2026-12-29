extends Node3D

var _root: Control
var _showroom: Showroom
var _status: Label
var _download: Button
var _url := ""

func _ready() -> void:
	Net.leave()
	_showroom = Showroom.new()
	add_child(_showroom)
	_showroom.show_car(Settings.driver_index)
	_showroom.frame(Vector3(7.6, 2.2, -6.4), Vector3(-1.2, 0.5, 1.6))
	GameState.local_driver = Settings.driver_index
	_root = UiKit.screen(self)
	_build()
	Loc.language_changed.connect(_build)
	var checker := UpdateChecker.new()
	add_child(checker)
	checker.result.connect(_on_update)
	checker.check()

func _build() -> void:
	for c in _root.get_children():
		c.queue_free()
	var menu := UiKit.vbox(10)
	var title := UiKit.label(GameConfig.GAME_TITLE, 92)
	title.add_theme_color_override("font_outline_color", UiKit.RED)
	title.add_theme_constant_override("outline_size", 14)
	menu.add_child(title)
	menu.add_child(UiKit.label("FORMULA SIMCADE · 24", 20, UiKit.DIM))
	var solo := UiKit.button(Loc.t("solo"), func() -> void: GameState.goto("setup"), 360, true)
	menu.add_child(solo)
	menu.add_child(UiKit.button(Loc.t("multiplayer"), func() -> void: GameState.goto("lobby"), 360))
	menu.add_child(UiKit.button(Loc.t("garage"), func() -> void: GameState.goto("garage"), 360))
	menu.add_child(UiKit.button(Loc.t("settings"), func() -> void: _root.add_child(SettingsPanel.new()), 360))
	menu.add_child(UiKit.button(Loc.t("quit"), func() -> void: get_tree().quit(), 360))
	_root.add_child(menu)
	UiKit.place(menu, Control.PRESET_CENTER_LEFT, 70)
	solo.grab_focus.call_deferred()

	var footer := UiKit.hbox(14)
	footer.add_child(UiKit.label("v" + GameConfig.version(), 18, UiKit.DIM))
	_status = UiKit.label("", 18, Color(1.0, 0.82, 0.2))
	footer.add_child(_status)
	_download = UiKit.button(Loc.t("download"), func() -> void: OS.shell_open(_url), 140)
	_download.visible = false
	footer.add_child(_download)
	footer.add_child(PadStatus.new(18))
	_root.add_child(footer)
	UiKit.place(footer, Control.PRESET_BOTTOM_LEFT, 20)

func _on_update(tag: String, url: String) -> void:
	_url = url
	if tag == "":
		_status.text = Loc.t("up_to_date")
	else:
		_status.text = Loc.t("update_available") % tag
		_download.visible = url.begins_with("https://github.com/")
