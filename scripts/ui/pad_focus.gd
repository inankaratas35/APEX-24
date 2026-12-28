class_name PadFocus
extends Node
## Gives a menu a focused button as soon as a gamepad or the arrow keys are used, so every
## screen can be driven without a mouse.

func _input(event: InputEvent) -> void:
	var wants := event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed
	wants = wants or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5)
	wants = wants or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up")
	if not wants or get_viewport().gui_get_focus_owner() != null:
		return
	var root := get_parent() as Control
	if root == null or not root.is_visible_in_tree():
		return
	for node in root.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		if button.is_visible_in_tree() and not button.disabled:
			button.grab_focus()
			get_viewport().set_input_as_handled()
			return
