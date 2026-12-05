extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func has_border(source: Array[String], width: int, height: int) -> bool:
	for x in range(width):
		if source[0][x] != "#" or source[height - 1][x] != "#":
			return false
	for y in range(height):
		if source[y][0] != "#" or source[y][width - 1] != "#":
			return false
	return true


func _run() -> void:
	change_scene_to_file("res://tools/map_editor.tscn")
	await process_frame
	await process_frame
	var editor = current_scene
	var path := "user://editor_new_map_test.tscn"
	var absolute := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(absolute)

	editor.new_name.text = "editor_new_map_test"
	editor.new_folder.text = "user://"
	editor.new_width.value = 11
	editor.new_height.value = 7
	editor._create_new_map()
	check(FileAccess.file_exists(path), "new map is saved to the chosen folder")
	check(editor.current_scene_path == path, "new map is loaded in the editor")
	check(editor.rows.size() == 7 and editor.rows[0].length() == 11, "new map uses requested bounds")
	check(has_border(editor.rows, 11, 7), "new map has a closed wall border")
	check("\n".join(editor.rows).count("P") == 1, "new map has exactly one player")
	check(editor.level_entries.any(func(entry): return entry.path == path), "new map is added to the level list")

	# Changing the bounds keeps the border closed and preserves the player.
	editor.width_spin.value = 15
	editor.height_spin.value = 9
	editor._apply_resize()
	check(editor.rows.size() == 9 and editor.rows[0].length() == 15, "bounds can grow")
	check(has_border(editor.rows, 15, 9), "grown map keeps a closed border")
	check("\n".join(editor.rows).count("P") == 1, "grown map keeps the player")
	editor.width_spin.value = 9
	editor.height_spin.value = 7
	editor._apply_resize()
	check(editor.rows.size() == 7 and editor.rows[0].length() == 9, "bounds can shrink")
	check(has_border(editor.rows, 9, 7), "shrunk map keeps a closed border")
	check("\n".join(editor.rows).count("P") == 1, "shrunk map keeps the player")

	# The saved scene must contain the edited bounds.
	editor._save()
	var packed := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	check(packed != null, "saved new map loads")
	if packed != null:
		var scene := packed.instantiate()
		var board: GridBoard = scene.get_node("Board")
		var saved_rows := board.layout.split("\n")
		check(saved_rows.size() == 7 and saved_rows[0].length() == 9, "saved map keeps edited bounds")
		scene.free()
	DirAccess.remove_absolute(absolute)

	print("Editor new map: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
