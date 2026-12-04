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
	board.layout = String.chr(10).join(["#######", "#..#..#", "#..###.", "#.....#", "#######"])
	root.add_child(board)
	await process_frame
	check(board._wall_region(Vector2i(3, 1)).position == Vector2(512, 0), "vertical wall uses the vertical segment")
	check(board._wall_region(Vector2i(3, 0)).position == Vector2(0, 768), "three-way junction uses the T piece")
	check(board._wall_region(Vector2i(3, 2)).position == Vector2(512, 512), "corner uses the corner piece")
	check(board._wall_region(Vector2i(2, 0)).position == Vector2(256, 0), "horizontal wall uses the horizontal segment")
	check(board._wall_region(Vector2i(0, 0)).position != board._wall_region(Vector2i(3, 1)).position, "end cap differs from vertical segment")
	print("Wall autotile: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
