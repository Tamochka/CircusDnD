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
	event.position = Vector2(cell * editor.TILE) + Vector2.ONE * editor.TILE / 2
	editor._map_input(event)


func _run() -> void:
	change_scene_to_file("res://tools/map_editor.tscn")
	await process_frame
	await process_frame
	var editor = current_scene
	editor.rows.assign(["###########", "#P.V......#", "#...V.V.S.#", "###########"])
	editor.links.clear()
	editor.plate_links.clear()
	editor.vent_links.clear()
	editor.portal_switch_links.clear()
	editor.dragon_route.clear()
	editor.events.clear()

	var a := Vector2i(3, 1)
	var b := Vector2i(4, 2)
	var c := Vector2i(6, 2)
	var switch_cell := Vector2i(8, 2)
	editor._start_vent_linking()
	click(editor, a)
	click(editor, b)
	click(editor, a)
	click(editor, c)
	check(editor.vent_links.size() == 2, "editor allows a portal to receive two endpoints")

	editor._start_portal_switch_linking()
	click(editor, switch_cell)
	click(editor, a)
	check(editor.portal_switch_links == [{"portal": a, "switch": switch_cell}], "editor connects switch to selected portal")

	editor.current_scene_path = "user://portal_editor_roundtrip.tscn"
	editor._save()
	var packed := ResourceLoader.load(editor.current_scene_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	check(packed != null, "portal editor scene saves")
	if packed != null:
		var scene := packed.instantiate()
		var board: GridBoard = scene.get_node("Board")
		check(board.vent_links.size() == 2, "both portal endpoints survive scene save")
		check(board.portal_switch_links == [{"portal": a, "switch": switch_cell}], "switch connection survives scene save")
		scene.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://portal_editor_roundtrip.tscn"))
	print("Portal editor: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
