extends Node

## Keeps the manual Dragon route editor available even when the toolbar is collapsed.
## Press R while the map editor is focused, then click D and the waypoints in order.
func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode != KEY_R or event.ctrl_pressed or event.meta_pressed:
		return
	var editor := get_parent()
	if editor != null and editor.has_method("_start_dragon_route_editing"):
		editor.call("_start_dragon_route_editing")
		get_viewport().set_input_as_handled()
