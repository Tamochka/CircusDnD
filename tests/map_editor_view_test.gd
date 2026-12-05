extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func key(code: int, shift := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.shift_pressed = shift
	return event


func wheel(button: int, shift := false) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.factor = 1.0
	event.shift_pressed = shift
	return event


func _run() -> void:
	change_scene_to_file("res://tools/map_editor.tscn")
	await process_frame
	await process_frame
	var editor = current_scene

	# A small map is centered inside the scroll area.
	editor.rows.assign(["#####", "#P..#", "#####"])
	editor._refresh_canvas()
	await process_frame
	await process_frame
	var canvas_center: Vector2 = editor.canvas.global_position + editor.canvas.size / 2.0
	var scroll_center: Vector2 = editor.scroll.global_position + editor.scroll.size / 2.0
	check(canvas_center.distance_to(scroll_center) < 3.0, "small map is centered in the viewport")

	# A large map keeps its full size and becomes scrollable.
	var big: Array[String] = []
	for y in range(70):
		var line := ""
		for x in range(60):
			line += "#" if x == 0 or y == 0 or x == 59 or y == 69 else "."
		big.append(line)
	big[35] = big[35].substr(0, 30) + "P" + big[35].substr(31)
	editor.rows.assign(big)
	editor._refresh_canvas()
	await process_frame
	check(editor.canvas.custom_minimum_size == Vector2(60 * 24, 70 * 24), "large map keeps its pixel size")
	check(editor.center.custom_minimum_size.x >= 60 * 24, "scroll area covers the large map")

	# Arrow keys pan the view.
	editor.scroll.scroll_horizontal = 0
	editor.scroll.scroll_vertical = 0
	editor._unhandled_key_input(key(KEY_RIGHT))
	check(editor.scroll.scroll_horizontal > 0, "right arrow pans the map")
	editor._unhandled_key_input(key(KEY_DOWN))
	check(editor.scroll.scroll_vertical > 0, "down arrow pans the map")

	# Wheel scrolls vertically, Shift+wheel horizontally.
	editor.scroll.scroll_vertical = 0
	editor._map_input(wheel(MOUSE_BUTTON_WHEEL_DOWN))
	check(editor.scroll.scroll_vertical > 0, "wheel scrolls down")
	editor.scroll.scroll_horizontal = 0
	editor._map_input(wheel(MOUSE_BUTTON_WHEEL_DOWN, true))
	check(editor.scroll.scroll_horizontal > 0, "shift+wheel scrolls horizontally")

	# Home centers the view on a large map.
	editor.scroll.scroll_horizontal = 0
	editor.scroll.scroll_vertical = 0
	editor._unhandled_key_input(key(KEY_HOME))
	check(editor.scroll.scroll_horizontal > 0 and editor.scroll.scroll_vertical > 0, "Home centers the map")

	print("Editor view: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
