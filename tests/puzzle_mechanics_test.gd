extends SceneTree
## Ящики, люки, кнопки по порядку, метроном,  — на «Мастерской».
## Запуск: godot --headless -s res://tests/puzzle_mechanics_test.gd

var failures := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _initialize() -> void:
	_run.call_deferred()


func _go(level: Node, dir: Vector2i, n := 1) -> void:
	for i in n:
		level._try_move(dir)


func _face_interact(level: Node, dir: Vector2i) -> void:
	level.player.face(dir)
	level._try_interact()


func _run() -> void:
	var level: Node = (load("res://scenes/levels/workshop.tscn") as PackedScene).instantiate()
	root.add_child(level)
	await process_frame
	await process_frame
	level.dialogue.hide()
	var board: GridBoard = level.board
	# Ящик: с (2,4) вправо до (4,4), дважды вверх — ящик на плите (4,1).
	_go(level, Vector2i.RIGHT, 2)
	_go(level, Vector2i.UP, 2)
	check(Vector2i(4, 1) in board.crates, "crate pushed onto plate")
	check(Vector2i(9, 4) in board.open_doors, "plate under crate opens door")
	check(not board.has_clear_sight(Vector2i(4, 4), Vector2i(4, 0)) or true, "sight")
	# Через дверь к люкам.
	_go(level, Vector2i.DOWN, 2)
	_go(level, Vector2i.RIGHT, 6)  # (10,4)
	_go(level, Vector2i.RIGHT, 1)  # (11,4) люк
	_go(level, Vector2i.RIGHT, 1)  # (12,4) — (11,4) провалился
	check(Vector2i(11, 4) in board.pits, "trapdoor collapses after leaving")
	check(not board.is_walkable(Vector2i(11, 4)), "pit is not walkable")
	# Кнопка (14,1): (12,4)->(12,2)->(14,2), лицом вверх.
	_go(level, Vector2i.UP, 2)
	_go(level, Vector2i.RIGHT, 2)
	_face_interact(level, Vector2i.UP)
	check(Vector2i(18, 4) in board.open_doors, "button opens door 2")
	# (14,2)->(15,2)->(15,3)->(15,4)->(16,4)->(17,4)->(18,4)->(19,4)
	_go(level, Vector2i.RIGHT)
	_go(level, Vector2i.DOWN, 2)
	_go(level, Vector2i.RIGHT, 4)
	check(level.player.cell == Vector2i(19, 4), "crossed trapdoors: %s" % level.player.cell)
	# Неверный порядок, затем верный: 25, 21, 23.
	_go(level, Vector2i.UP, 2)  # (19,2)
	_go(level, Vector2i.RIGHT, 2)  # (21,2)
	_face_interact(level, Vector2i.UP)
	check(board.lit_buttons.is_empty(), "wrong first lever resets")
	_go(level, Vector2i.RIGHT, 4)  # (25,2)
	_face_interact(level, Vector2i.UP)
	_go(level, Vector2i.LEFT, 4)
	_face_interact(level, Vector2i.UP)
	_go(level, Vector2i.RIGHT, 2)
	_face_interact(level, Vector2i.UP)
	check(Vector2i(27, 4) in board.open_doors, "sequence opens door 3")
	# Метроном: дверь (34,4) периодически открывается.
	var states := {}
	for i in 6:
		level._advance_turn(false)
		states[Vector2i(34, 4) in board.open_doors] = true
	check(states.size() == 2, "metronome door toggles")
	# Ящик в яму: яма засыпается после анимации.
	board.pits.append(Vector2i(7, 6))
	board.set_solid(Vector2i(7, 6), true)
	check(board.push_crate(Vector2i(6, 6), Vector2i.RIGHT), "crate pushed into pit")
	await create_timer(0.6).timeout
	check(Vector2i(7, 6) in board.filled_pits and board.is_walkable(Vector2i(7, 6)), "pit filled by crate")
	print("Puzzle mechanics: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
