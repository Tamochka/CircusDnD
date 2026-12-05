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
	editor.rows.assign([
		"#########",
		"#P..B..X#",
		"#.......#",
		"#..V....#",
		"#########",
	])
	editor.links.clear()
	editor.links.append({"button": Vector2i(4, 1), "door": Vector2i(7, 1)})
	editor.plate_links.clear()
	editor.vent_links.clear()
	editor.goblin_routes.clear()
	editor.events.clear()
	editor.undo_stack.clear()
	editor.redo_stack.clear()
	editor._refresh_canvas()

	# Undo and redo a cell paint.
	editor.selected = 1
	click(editor, Vector2i(2, 2))
	check(editor.rows[2][2] == "#", "paint changed the cell")
	check(editor.undo_stack.size() == 1, "paint recorded one undo step")
	editor._undo()
	check(editor.rows[2][2] == ".", "undo restored the cell")
	editor._redo()
	check(editor.rows[2][2] == "#", "redo repainted the cell")

	# Shrinking drops out-of-bounds links but keeps the player and borders.
	editor.width_spin.value = 7
	editor.height_spin.value = 5
	editor._apply_resize()
	check(editor.rows.size() == 5 and editor.rows[0].length() == 7, "resize changed dimensions")
	var bordered := true
	for x in range(7):
		if editor.rows[0][x] != "#" or editor.rows[4][x] != "#":
			bordered = false
	for y in range(5):
		if editor.rows[y][0] != "#" or editor.rows[y][6] != "#":
			bordered = false
	check(bordered, "resize kept a closed wall border")
	check("P" in "\n".join(editor.rows), "resize kept the player")
	check(editor.links.is_empty(), "resize dropped links outside the map")

	# Undo the resize, then grow and verify old cells survive.
	editor._undo()
	check(editor.rows.size() == 5 and editor.rows[0].length() == 9, "undo restored the old size")
	check(editor.links.size() == 1, "undo restored the old link")
	editor.width_spin.value = 12
	editor.height_spin.value = 7
	editor._apply_resize()
	check(editor.rows.size() == 7 and editor.rows[0].length() == 12, "grow changed dimensions")
	check(editor.rows[1][1] == "P" and editor.rows[1][4] == "B", "grow preserved old cells")
	check(editor.rows[1][7] == "X", "grow preserved the door")

	print("Editor undo/resize: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
