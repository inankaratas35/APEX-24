extends CanvasLayer
## Solo races pause the tree.  Multiplayer races keep running behind the menu.

var _root: Control

func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

func toggle() -> void:
	visible = not visible
	get_tree().paused = visible and not Net.is_active()
	if visible:
		_build()

func _unhandled_input(event: InputEvent) -> void:
	# The race node is paused, so closing with ESC is handled here.
	if visible and get_tree().paused and event.is_action_pressed("pause"):
		toggle()
		get_viewport().set_input_as_handled()

func _build() -> void:
	if _root != null:
		_root.queue_free()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var pad := PadFocus.new()
	_root.add_child(pad)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(centre)
	var v := UiKit.vbox(10)
	centre.add_child(v)
	v.add_child(UiKit.label(Loc.t("paused"), 42))
	var resume := UiKit.button(Loc.t("resume"), toggle, 360, true)
	v.add_child(resume)
	resume.grab_focus.call_deferred()
	PadFocus.wire_column.call_deferred(v)
	if not Net.is_active():
		v.add_child(UiKit.button(Loc.t("restart"), func() -> void: GameState.goto("race"), 360))
	v.add_child(UiKit.button(Loc.t("settings"), func() -> void: _root.add_child(SettingsPanel.new()), 360))
	pad.back = func() -> void:
		if visible:
			toggle()
	v.add_child(UiKit.button(Loc.t("main_menu"), func() -> void:
		Net.leave()
		GameState.goto("menu"), 360))
	v.add_child(UiKit.note(Loc.t("controls"), 760, 14))
