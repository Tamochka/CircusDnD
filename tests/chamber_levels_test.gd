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

func _run() -> void:
	for index in range(NAMES.size()):
		change_scene_to_file(MENU)
		await process_frame
		await process_frame
		var menu = current_scene
		# Test the level buttons independently of the animated transition.
		menu._inside_circus = true
		menu._show_levels()
		var button: Button
		for child in menu.content.get_children():
			if child is Button and child.text == NAMES[index]:
				button = child
				break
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
			current_scene._unhandled_key_input(event)
			await process_frame
			await process_frame
			check(current_scene != null and current_scene.scene_file_path == MENU, "Escape returns to menu: " + NAMES[index])
	print("Chamber navigation: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
