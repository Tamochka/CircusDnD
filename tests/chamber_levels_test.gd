extends SceneTree

const MENU := "res://ui/main_menu.tscn"
const NAMES := ["Кукла", "Бэппи", "Фокусница", "Тест механик"]
const PATHS := ["doll", "beppi", "magician", "test_mechanics"]
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)

func find_button(parent: Node, caption: String) -> Button:
	for child in parent.get_children():
		if child is Button and child.text == caption:
			return child
		var found := find_button(child, caption)
		if found != null:
			return found
	return null

func _run() -> void:
	for index in range(NAMES.size()):
		change_scene_to_file(MENU)
		await process_frame
		await process_frame
		var menu = current_scene
		# Test the level buttons independently of the animated transition.
		menu._inside_circus = true
		root.get_node("Campaign").show_extras = true
		menu._show_levels()
		menu._show_act("Вне программы")
		var button := find_button(menu.content, NAMES[index])
		check(button != null, "Level button exists: " + NAMES[index])
		if button == null:
			continue
		button.pressed.emit()
		await process_frame
		await process_frame
		check(current_scene != null and current_scene.scene_file_path == "res://scenes/levels/%s.tscn" % PATHS[index], "Level opens: " + NAMES[index])
		if current_scene != null and current_scene.has_method("_unhandled_key_input"):
			var event := InputEventKey.new()
			event.pressed = true
			event.physical_keycode = KEY_ESCAPE
			var level = current_scene
			level._unhandled_key_input(event)
			await process_frame
			check(level._pause_layer != null, "Escape opens pause: " + NAMES[index])
			level._show_pause_hint()
			await process_frame
			check(level._pause_box.get_children().any(func(c): return c is Label and c.text == level.objective.text and not c.text.is_empty()), "Hint shows objective: " + NAMES[index])
			level._show_pause_main()
			await process_frame
			var to_menu: Button = null
			for child in level._pause_box.get_children():
				if child is Button and child.text == "Меню" and not child.is_queued_for_deletion():
					to_menu = child
			to_menu.pressed.emit()
			await process_frame
			await process_frame
			check(current_scene != null and current_scene.scene_file_path == MENU, "Pause menu returns to menu: " + NAMES[index])
	print("Chamber navigation: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
