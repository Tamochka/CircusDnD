extends SceneTree

var failures := 0
func _initialize() -> void:
	_run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
func _run() -> void:
	var board := GridBoard.new()
	board.layout = "#########\n#.......#\n#..#....#\n#.......#\n#.......#\n#.......#\n#########"
	root.add_child(board)
	await process_frame
	check(not board.has_clear_sight(Vector2i(2, 2), Vector2i(4, 2)), "wall blocks horizontal sight")
	check(not board.has_clear_sight(Vector2i(2, 2), Vector2i(3, 3)), "single wall blocks diagonal corner")
	check(not board.has_clear_sight(Vector2i(3, 3), Vector2i(2, 2)), "corner sight is symmetric")
	check(board.has_clear_sight(Vector2i(1, 1), Vector2i(2, 1)), "open sight works")
	var door_board := GridBoard.new()
	door_board.layout = "#######\n#..X..#\n#######"
	root.add_child(door_board)
	await process_frame
	check(not door_board.has_clear_sight(Vector2i(2, 1), Vector2i(4, 1)), "closed door blocks sight")
	var door_chain: Array[Vector2i] = [Vector2i(3, 1)]
	door_board.set_door_state(door_chain, true)
	check(door_board.has_clear_sight(Vector2i(2, 1), Vector2i(4, 1)), "open door allows sight")
	door_board.queue_free()
	var guard := GridGoblin.new()
	root.add_child(guard)
	guard.place_at(Vector2i(2, 2))
	guard.face(Vector2i.RIGHT)
	guard.hearing_range = 2
	check(not guard.sees(Vector2i(3, 3), board), "goblin cannot see around wall corner")
	check(not guard.hears(Vector2i(4, 2), true, board), "wall blocks short-range hearing when detour is long")
	check(guard.hears(Vector2i(2, 3), true, board), "nearby movement remains audible")
	board.patrol_forbidden.assign([Vector2i(4, 3)])
	guard.place_at(Vector2i(3, 3))
	check(board.random_patrol_next_step(guard.cell, Vector2i(5, 3)) != Vector2i(4, 3), "random path avoids forbidden cells")
	guard.patrol_pause_turns = 0
	for i in 300:
		check(guard._pick_patrol_target(board) not in board.patrol_forbidden, "random target is never forbidden")
	for i in 100:
		guard._patrol_step(board)
		check(guard.cell not in board.patrol_forbidden, "random patrol never traverses forbidden area")
	guard.place_at(Vector2i(3, 3))
	board.patrol_forbidden.clear()
	board.patrol_avoid.assign([Vector2i(4, 3)])
	check(board.random_patrol_next_step(guard.cell, Vector2i(5, 3)) != Vector2i(4, 3), "random path prefers detour around low-priority area")
	guard.patrol_route.assign([Vector2i(4, 3)])
	board.patrol_forbidden.assign([Vector2i(4, 3)])
	check(guard._patrol_next_step(board, Vector2i(4, 3)) == Vector2i(4, 3), "authored route remains independent of random-patrol zones")
	board.queue_free()
	guard.queue_free()
	await process_frame
	change_scene_to_file("res://tools/map_editor.tscn")
	await process_frame
	await process_frame
	var editor = current_scene
	editor.rows.assign(["#########", "#P.T.X..#", "#.......#", "#########"])
	editor.patrol_avoid.clear()
	editor.patrol_forbidden.clear()
	editor._select_zone_mode(1)
	paint(editor, Vector2i(3, 1), false)
	check(Vector2i(3, 1) in editor.patrol_avoid and editor.rows[1][3] == "T", "avoid overlay preserves plate")
	editor._select_zone_mode(2)
	paint(editor, Vector2i(1, 1), false)
	check(Vector2i(1, 1) in editor.patrol_forbidden and editor.rows[1][1] == "P", "forbidden overlay preserves spawn")
	editor.current_scene_path = "user://goblin_zone_roundtrip.tscn"
	editor._save()
	var packed := ResourceLoader.load("user://goblin_zone_roundtrip.tscn", "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	check(packed != null and not editor.dirty, "editor saves zone map")
	if packed:
		var scene := packed.instantiate()
		var saved: GridBoard = scene.get_node("Board")
		check(Vector2i(3, 1) in saved.patrol_avoid and Vector2i(1, 1) in saved.patrol_forbidden, "both zone types survive save")
		scene.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://goblin_zone_roundtrip.tscn"))
	print("Goblin zones and sensing: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
func paint(editor: Control, cell: Vector2i, erase: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT if erase else MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2(cell * 24) + Vector2(12, 12)
	editor._map_input(event)
