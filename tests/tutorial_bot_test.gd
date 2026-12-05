extends SceneTree
## Бот проходит уровни акта I по задуманному решению с живыми гоблинами.
## Каждый уровень гоняется много раз: гоблины частично случайны.
## Запуск: godot --headless -s res://tests/tutorial_bot_test.gd

const RUNS := 30
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _check("doll_1", "res://scenes/levels/campaign/doll_1.tscn", _doll_1)
	await _check("doll_2", "res://scenes/levels/campaign/doll_2.tscn", _doll_2)
	await _check("doll_4", "res://scenes/levels/campaign/doll_4.tscn", _doll_4)
	await _check("doll_5", "res://scenes/levels/campaign/doll_5.tscn", _doll_5)
	await _check("doll_6", "res://scenes/levels/campaign/doll_6.tscn", _doll_6)
	await _check("beppi_final", "res://scenes/levels/campaign/beppi_final.tscn", _beppi_final)
	print("Tutorial bot: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)


func _check(id: String, path: String, plan: Callable) -> void:
	var wins := 0
	for run in RUNS:
		var level: Node = (load(path) as PackedScene).instantiate()
		root.add_child(level)
		await process_frame
		await process_frame
		level.dialogue.hide()
		var ok: bool = plan.call(level)
		if ok and not level.caught and level.player.cell == level.board.exit_cell:
			wins += 1
		elif OS.get_cmdline_user_args().has("--why"):
			print("  ", id, " caught=", level.caught, " cell=", level.player.cell, " turn=", level.turns, " goblins=", level.goblins.map(func(g): return g.cell))
		level.queue_free()
		await process_frame
	print("%s: %d/%d" % [id, wins, RUNS])
	if wins < RUNS:
		failures += 1


func _walk(level: Node, direction: Vector2i, steps: int) -> bool:
	for i in steps:
		if level.caught:
			return false
		level._try_move(direction)
	return not level.caught


func _doll_1(level: Node) -> bool:
	# Шаг к шкафу, лицом к нему, внутрь.
	level._try_move(Vector2i.RIGHT)
	level._try_move(Vector2i.DOWN)
	level._try_interact()
	if level.active_hideout == null:
		return false
	# Ждём, пока гоблин пройдёт по нижнему ряду и уйдёт влево.
	var waited := 0
	while waited < 60:
		var goblin = level.goblins[0]
		if goblin.cell.y == 3 and goblin.cell.x <= 2:
			break
		level._advance_turn(false)
		waited += 1
	level._try_interact()
	return _walk(level, Vector2i.RIGHT, 8)


func _doll_2(level: Node) -> bool:
	if not _walk(level, Vector2i.RIGHT, 2):
		return false
	level._try_move(Vector2i.RIGHT, true)
	return _walk(level, Vector2i.RIGHT, 5)


## Сквозняк: рывок через каждый проход; между 2-м и 3-м рывок не успевает
## перезарядиться, поэтому шаг назад-вперёд.
func _doll_5(level: Node) -> bool:
	if not _walk(level, Vector2i.RIGHT, 3):
		return false
	level._try_move(Vector2i.RIGHT, true)  # 4 -> 6
	if not _walk(level, Vector2i.RIGHT, 6):  # 6 -> 12
		return false
	level._try_move(Vector2i.RIGHT, true)  # 12 -> 14
	if not _walk(level, Vector2i.RIGHT, 4) or not _walk(level, Vector2i.LEFT, 1) or not _walk(level, Vector2i.RIGHT, 1):
		return false
	if level.dash_steps_left != 0:
		return false
	level._try_move(Vector2i.RIGHT, true)  # 18 -> 20
	return _walk(level, Vector2i.RIGHT, 6)


func _wait_until(level: Node, condition: Callable, limit := 80) -> bool:
	for i in limit:
		if condition.call():
			return true
		level._advance_turn(false)
		if level.caught:
			return false
	return false


func _heading_right_past(goblin: Node, x: int) -> bool:
	return goblin.cell.x >= x and goblin.next_patrol_cell.x > goblin.cell.x


## Две смены: ждать в тамбуре, пока караульный уйдёт вправо, перебежать коридор.
func _doll_4(level: Node) -> bool:
	if not _walk(level, Vector2i.RIGHT, 8) or not _walk(level, Vector2i.DOWN, 1):  # (9,1) -> (9,2)
		return false
	var a: Node = level.goblins[0]
	var b: Node = level.goblins[1]
	if not _wait_until(level, func(): return _heading_right_past(a, 12)):
		return false
	if not _walk(level, Vector2i.DOWN, 2) or not _walk(level, Vector2i.LEFT, 6) or not _walk(level, Vector2i.DOWN, 2):  # (3,6) — в 2 клетках от обоих коридоров
		return false
	if not _wait_until(level, func(): return _heading_right_past(b, 7)):
		return false
	if not _walk(level, Vector2i.DOWN, 2) or not _walk(level, Vector2i.RIGHT, 8) or not _walk(level, Vector2i.DOWN, 3):
		return false
	return _walk(level, Vector2i.RIGHT, 6)


## Гардероб: ждать в тамбуре, пока сторож пойдёт по нижней стороне колонны
## влево, и пройти по верхней стороне вправо.
func _ring(level: Node, goblin: Node, right_x: int, length: int, lead := 2, tail := 2) -> bool:
	if not _wait_until(level, func(): return goblin.cell.y == 3 and goblin.cell.x >= right_x - 2 and goblin.cell.x < right_x and goblin.next_patrol_cell.x < goblin.cell.x):
		return false
	return (
		_walk(level, Vector2i.RIGHT, lead)
		and _walk(level, Vector2i.UP, 1)
		and _walk(level, Vector2i.RIGHT, length)
		and _walk(level, Vector2i.DOWN, 1)
		and _walk(level, Vector2i.RIGHT, tail)
	)


func _doll_6(level: Node) -> bool:
	if not _walk(level, Vector2i.RIGHT, 3):  # (4,2)
		return false
	if not _ring(level, level.goblins[0], 12, 6):  # -> (14,2)
		return false
	if not _ring(level, level.goblins[1], 24, 8):  # -> (26,2)
		return false
	return _walk(level, Vector2i.RIGHT, 4)


## Испытание Бэппи: кнопка, три манежа; перед третьим — плита и рывок
## в дверь, в третьем на верхней стороне паутина (лишний ход).
func _beppi_final(level: Node) -> bool:
	level._try_move(Vector2i.UP)
	level._try_interact()
	if not _walk(level, Vector2i.RIGHT, 3):  # (4,2)
		return false
	if not _ring(level, level.goblins[0], 12, 6):  # -> (14,2)
		return false
	if not _ring(level, level.goblins[1], 24, 8, 2, 1):  # -> (25,2) плита
		return false
	if level.dash_steps_left != 0:
		return false
	level._try_move(Vector2i.RIGHT, true)  # -> (27,2)
	if not _ring(level, level.goblins[2], 36, 9, 1, 2):  # +1 ход на паутине
		return false
	return not level.caught
