extends SceneTree
const Maps = preload("res://gameplay/user_maps.gd")
var errors := 0
func _initialize(): run.call_deferred()
func check(ok: bool, text: String):
	if not ok:
		errors += 1
		printerr("FAIL: ", text)
func run():
	var path := Maps.directory().path_join("__test_circus_map.circusmap")
	var imported := Maps.directory().path_join("__test_import.circusmap")
	var source := ProjectSettings.globalize_path("user://__test_import.circusmap")
	for p in [path, imported, source]:
		if FileAccess.file_exists(p):
			printerr("Fixture exists: ", p)
			quit(1)
			return
	change_scene_to_file("res://tools/map_editor.tscn")
	await process_frame
	await process_frame
	var editor = current_scene
	editor._open_new_map()
	check(editor.new_folder.text == Maps.directory(), "default map folder next to game")
	editor.new_name.text = "__test_circus_map"
	editor.new_width.value = 9
	editor.new_height.value = 7
	editor._create_new_map()
	check(FileAccess.file_exists(path), "editor creates map")
	check(editor.current_scene_path == path, "editor selects map")
	editor.rows[1] = "#G......#"
	editor.patrol_forbidden.assign([Vector2i(2,2)])
	editor._save()
	var data := Maps.read_map(path)
	check(not data.is_empty() and data.layout.contains("G"), "map contents survive save")
	check(data.get("patrol_forbidden", []) == [Vector2i(2,2)], "metadata survives save")
	editor._refresh_level_entries()
	check(editor.level_entries.any(func(e): return e.path == path), "editor rediscovers map")
	change_scene_to_file("res://ui/main_menu.tscn")
	await process_frame
	await process_frame
	var menu = current_scene
	menu._inside_circus = true
	menu._show_user_maps()
	check(path in menu._user_map_paths(), "menu lists map")
	check(DirAccess.copy_absolute(path, source) == OK, "prepare external map")
	menu._import_user_map(source)
	check(FileAccess.file_exists(imported), "import copies map")
	menu._open_user_map(path)
	await process_frame
	await process_frame
	check(current_scene.get("user_map_path") == path, "open map")
	check(current_scene.board.goblin_starts.size() == 1, "loaded map has goblin")
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_R
	key.keycode = KEY_R
	current_scene._unhandled_key_input(key)
	await process_frame
	await process_frame
	check(current_scene.get("user_map_path") == path, "restart map")
	key.physical_keycode = KEY_ESCAPE
	current_scene._unhandled_key_input(key)
	await process_frame
	await process_frame
	check(current_scene.scene_file_path == "res://ui/main_menu.tscn", "return to menu")
	for p in [path, imported, source]: DirAccess.remove_absolute(p)
	print("User maps: ", "PASS" if errors == 0 else "FAIL")
	quit(1 if errors else 0)
