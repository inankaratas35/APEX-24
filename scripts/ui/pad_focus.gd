class_name PadFocus
extends Node
## Makes a screen fully drivable with a gamepad or the arrow keys: it hands out focus as
## soon as one is used, keeps focus inside the menu, and turns B / Esc into "back".

var back: Callable        # optional: what B does on this screen

func _input(event: InputEvent) -> void:
	var root := get_parent() as Control
	if root == null or not root.is_visible_in_tree():
		return
	if back.is_valid() and event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		back.call()
		return
	var wants := event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed
	wants = wants or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5)
	wants = wants or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up")
	if not wants or get_viewport().gui_get_focus_owner() != null:
		return
	if focus_first(root):
		get_viewport().set_input_as_handled()

## Every control under `root` that a player could be on right now, in reading order.
static func focusables(root: Node) -> Array[Control]:
	var out: Array[Control] = []
	for node in root.find_children("*", "Control", true, false):
		var control := node as Control
		if control.focus_mode != Control.FOCUS_ALL or not control.is_visible_in_tree() or _leaving(control, root):
			continue
		if control is BaseButton and (control as BaseButton).disabled:
			continue
		out.append(control)
	return out

static func _leaving(node: Node, root: Node) -> bool:
	while node != null and node != root:
		if node.is_queued_for_deletion():
			return true
		node = node.get_parent()
	return false

static func focus_first(root: Node) -> bool:
	var list := focusables(root)
	if list.is_empty():
		return false
	list[0].grab_focus()
	return true

## For a menu that is one column: up and down walk it in order and wrap round, and focus
## cannot wander off to whatever lies behind.
static func wire_column(root: Node) -> void:
	var list := focusables(root)
	for i in list.size():
		var control := list[i]
		var previous := control.get_path_to(list[(i - 1 + list.size()) % list.size()])
		var next := control.get_path_to(list[(i + 1) % list.size()])
		control.focus_neighbor_top = previous
		control.focus_previous = previous
		control.focus_neighbor_bottom = next
		control.focus_next = next
		control.focus_neighbor_left = NodePath(".")
		control.focus_neighbor_right = NodePath(".")
