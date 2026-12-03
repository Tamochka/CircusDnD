extends Node2D

const NO_TARGET := Vector2i(0, 0)

var _failures := 0


func _ready() -> void:
	var board := _make_board()
	_test_vision(board)
	_test_chase_memory_and_search(board)
	_test_hearing(board)
	_test_patrol(board)

	await get_tree().create_timer(0.25).timeout
	if _failures == 0:
		print("GOBLIN_TEST_OK")
	else:
		print("GOBLIN_TEST_FAILED: ", _failures)
	get_tree().quit(0 if _failures == 0 else 1)


func _make_board() -> GridBoard:
	var board := GridBoard.new()
	board.layout = "\n".join([
		"#########",
		"#.......#",
		"#.......#",
		"#...#...#",
		"#.......#",
		"#.......#",
		"#########",
	])
	add_child(board)
	return board


func _make_goblin(board: GridBoard, at: Vector2i, facing: Vector2i) -> GridGoblin:
	var goblin := GridGoblin.new()
	goblin.starting_facing = facing
	goblin.sight_range = 3
	goblin.field_of_view_degrees = 90.0
	goblin.hearing_range = 2
	goblin.search_turns = 3
	goblin.patrol_pause_turns = 0
	# Keep path assertions deterministic; random chase behaviour is tested in-game.
	goblin.random_chase_chance = 0.0
	goblin.patrol_zone = Rect2i(Vector2i.ZERO, board.bounds.size)
	add_child(goblin)
	goblin.place_at(at)
	return goblin


func _check(name: String, condition: bool) -> void:
	if condition:
		print("ok: ", name)
	else:
		_failures += 1
		print("FAIL: ", name)


func _test_vision(board: GridBoard) -> void:
	var goblin := _make_goblin(board, Vector2i(4, 2), Vector2i.RIGHT)
	_check("sees straight ahead", goblin.sees(Vector2i(7, 2), board))
	_check("does not see behind", not goblin.sees(Vector2i(1, 2), board))
	_check("sees adjacent behind", goblin.sees(Vector2i(3, 2), board))
	_check("does not see outside cone", not goblin.sees(Vector2i(2, 4), board))

	goblin.face(Vector2i.DOWN)
	_check("wall blocks sight", not goblin.sees(Vector2i(4, 5), board))
	goblin.queue_free()


func _test_chase_memory_and_search(board: GridBoard) -> void:
	var goblin := _make_goblin(board, Vector2i(4, 2), Vector2i.RIGHT)

	goblin.take_turn(Vector2i(7, 2), board, false)
	_check("visible player starts chase", goblin.state == GridGoblin.State.CHASE)
	_check("chase moves one cell", goblin.cell == Vector2i(5, 2))
	_check("chase remembers player", goblin.last_known_cell == Vector2i(7, 2))

	goblin.take_turn(Vector2i(1, 2), board, false)
	_check("lost sight starts investigation", goblin.state == GridGoblin.State.INVESTIGATE)
	_check("investigation moves to last known", goblin.cell == Vector2i(6, 2))

	goblin.take_turn(Vector2i(1, 2), board, false)
	_check("reaching last known starts search", goblin.state == GridGoblin.State.SEARCH)

	for _i in range(3):
		goblin.take_turn(NO_TARGET, board, false)
	_check("search expires into return", goblin.state == GridGoblin.State.RETURN)

	for _i in range(3):
		goblin.take_turn(NO_TARGET, board, false)
	_check("return reaches home and patrols", goblin.state == GridGoblin.State.PATROL)
	_check("return ends at home", goblin.cell == Vector2i(4, 2))
	goblin.queue_free()


func _test_hearing(board: GridBoard) -> void:
	var goblin := _make_goblin(board, Vector2i(4, 2), Vector2i.RIGHT)
	goblin.take_turn(Vector2i(2, 2), board, true)
	_check("moving player is heard behind", goblin.state == GridGoblin.State.INVESTIGATE)

	goblin.place_at(Vector2i(4, 2))
	goblin.face(Vector2i.RIGHT)
	goblin.take_turn(Vector2i(2, 2), board, false)
	_check("silent player is not heard", goblin.state == GridGoblin.State.PATROL)
	goblin.queue_free()


func _test_patrol(board: GridBoard) -> void:
	var goblin := _make_goblin(board, Vector2i(4, 2), Vector2i.RIGHT)
	goblin.patrol_route = [Vector2i(7, 2)]
	goblin.prepare(board)
	_check("prepare faces patrol step", goblin.next_patrol_cell == Vector2i(5, 2))

	goblin.take_turn(NO_TARGET, board, false)
	_check("patrol follows route", goblin.cell == Vector2i(5, 2))
	_check("patrol previews next cell", goblin.next_patrol_cell == Vector2i(6, 2))

	goblin.take_turn(NO_TARGET, board, false)
	goblin.take_turn(NO_TARGET, board, false)
	_check("patrol reaches waypoint", goblin.cell == Vector2i(7, 2))
	_check("patrol stays in patrol state", goblin.state == GridGoblin.State.PATROL)
	goblin.queue_free()
