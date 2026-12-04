extends SceneTree
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
func run() -> void:
	var board := GridBoard.new()
	board.layout = "#######\n#..X..#\n#######"
	root.add_child(board)
	await process_frame
	var start := Vector2i(1, 1)
	var far := Vector2i(5, 1)
	check(far not in board.random_patrol_reachable(start), "closed door separates components")
	var door: Array[Vector2i] = [Vector2i(3, 1)]
	board.set_door_state(door, true)
	check(far in board.random_patrol_reachable(start), "opening door invalidates component cache")
	board.patrol_forbidden.assign([Vector2i(3, 1)])
	check(far not in board.random_patrol_reachable(start), "changing forbidden zone invalidates cache")
	board.patrol_forbidden.clear()
	var blocked: Array[Vector2i] = [Vector2i(3, 1)]
	board.set_occupied_cells(blocked)
	check(far not in board.random_patrol_reachable(start), "occupied cell blocks component")
	board.release_occupied_cell(Vector2i(3, 1))
	check(far in board.random_patrol_reachable(start), "releasing cell restores component")
	board.patrol_avoid.assign([Vector2i(2, 1)])
	check(board.random_patrol_next_step(start, far) == Vector2i(2, 1), "weighted path finds only route")
	board.occupy_cell(Vector2i(3, 1))
	check(board.random_patrol_next_step(start, far) == start, "weighted path sees new obstacle")
	board.release_occupied_cell(Vector2i(3, 1))
	check(board.random_patrol_next_step(start, far) == Vector2i(2, 1), "weighted path sees removed obstacle")
	print("Patrol cache: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
