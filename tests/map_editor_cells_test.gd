extends SceneTree

var failures := 0
func _initialize() -> void:
	_run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
func click(editor: Control, cell: Vector2i) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2(cell * 24) + Vector2(12, 12)
	editor._map_input(event)
func _run() -> void:
	change_scene_to_file("res://tools/map_editor.tscn")
	await process_frame
	await process_frame
	var editor = current_scene
	check(editor.SYMBOLS.has("M") and editor.SYMBOLS.has("T"), "palette includes mire and plate")
	editor.rows.assign(["#########", "#P.T.X..#", "#..M....#", "#########"])
	editor.links.clear()
	editor.plate_links.clear()
	editor.vent_links.clear()
	editor.goblin_routes.clear()
	editor.dragon_route.clear()
	editor.events.clear()
	editor._start_plate_linking()
	click(editor, Vector2i(3, 1))
	click(editor, Vector2i(5, 1))
	check(editor.plate_links.size() == 1, "editor creates plate-door link")
	editor.current_scene_path = "user://cell_editor_roundtrip.tscn"
	editor._save()
	check(not editor.dirty, "editor saves map")
	var packed := ResourceLoader.load("user://cell_editor_roundtrip.tscn", "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	check(packed != null, "saved scene loads")
	if packed:
		var scene := packed.instantiate()
		var board: GridBoard = scene.get_node("Board")
		check(board.plate_links.size() == 1 and board.plate_links[0].plate == Vector2i(3, 1), "plate link survives save")
		check("M" in board.layout and "T" in board.layout, "new cells survive save")
		scene.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://cell_editor_roundtrip.tscn"))
	print("Editor cells: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
