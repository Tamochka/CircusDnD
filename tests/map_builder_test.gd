extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	change_scene_to_file("res://tools/map_editor.tscn")
	await process_frame
	await process_frame
	var editor = current_scene
	editor.rows.assign([
		"###########",
		"#P..B...X.#",
		"#..F......#",
		"#.........#",
		"###########",
	])
	editor.links.clear()
	editor.links.append({"button": Vector2i(4, 1), "door": Vector2i(8, 1)})
	editor.plate_links.clear()
	editor.vent_links.clear()
	editor.portal_switch_links.clear()
	editor.goblin_routes.clear()
	editor.dragon_route.clear()
	editor.dragon_spawn_point = Vector2i(3, 2)
	editor.dragon_spawn_chance = 0.35
	editor.events.clear()
	editor.logic_scripts.clear()
	check(editor._map_validation_errors().is_empty(), "complete map passes construction validation")

	editor.rows[0] = "##########."
	check(not editor._map_validation_errors().is_empty(), "broken border is rejected")
	editor.rows[0] = "###########"

	var path := "user://map_builder_test.tscn"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	editor.current_scene_path = path
	editor._save()
	check(not editor.dirty, "validated map saves")
	var packed := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	check(packed != null, "saved constructed map loads")
	if packed != null:
		var scene := packed.instantiate()
		var board: GridBoard = scene.get_node("Board")
		check(board.dragon_spawn_chance == 0.35, "dragon spawn chance survives scene save")
		check(board.layout.split("\n")[2][3] == "F", "dragon spawn point survives scene save")
		scene.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	print("Map builder: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
