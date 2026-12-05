extends SceneTree
## Связи механизмов: «рычаги по порядку → дверь» и «вентиль → дверь»
## в редакторе (создание, проверка, удаление при перезаписи клетки)
## и в игре (гнездо со своей дверью не нужно для выхода).

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func run() -> void:
	var editor = load("res://tools/map_editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	editor.rows.assign([
		"#######",
		"#P.L.L#",
		"#.....#",
		"#O.1..#",
		"#######",
	])
	# Последовательность: два рычага, потом дверь.
	editor._start_kind_linking("sequence")
	editor._link_mechanism(Vector2i(5, 1), false)
	editor._link_mechanism(Vector2i(3, 1), false)
	editor._link_mechanism(Vector2i(3, 3), false)
	check(editor.sequence_links.size() == 1, "sequence created")
	check(editor.sequence_links[0].levers == [Vector2i(5, 1), Vector2i(3, 1)], "lever order kept")
	# Вентиль → дверь.
	editor._start_kind_linking("socket")
	editor._link_mechanism(Vector2i(1, 3), false)
	editor._link_mechanism(Vector2i(3, 3), false)
	check(editor.socket_links == [{"socket": Vector2i(1, 3), "door": Vector2i(3, 3)}], "socket linked")
	var errors: PackedStringArray = editor._map_validation_errors()
	var link_errors := Array(errors).filter(func(e): return e.contains("Последовательность") or e.contains("вентиля"))
	check(link_errors.is_empty(), "links validate: %s" % [link_errors])
	# ПКМ по гнезду удаляет связь.
	editor._link_mechanism(Vector2i(1, 3), true)
	check(editor.socket_links.is_empty(), "socket link removed")
	# Сохранение состояния (undo) переносит связи.
	var snap: Dictionary = editor._snapshot()
	check(snap.sequence_links.size() == 1, "snapshot keeps sequences")
	# Удаление связи рычагов кликом по линии; отмена возвращает её.
	editor._restore(snap)
	editor._delete_link_at(Vector2(Vector2i(4, 1) * editor.TILE) + Vector2.ONE * editor.TILE / 2)
	check(editor.sequence_links.is_empty(), "delete tool removes lever link")
	editor._undo()
	check(editor.sequence_links.size() == 1, "undo brings the lever link back")
	# Недоделанная цепочка не переживает отмену.
	editor._sequence_pending.append(Vector2i(3, 1))
	editor._undo()
	check(editor._sequence_pending.is_empty(), "undo clears the pending lever chain")
	# Один набор рычагов — несколько дверей.
	editor.rows[3] = "#O.1.2#"
	editor.sequence_links.clear()
	editor._start_kind_linking("any")
	for c in [Vector2i(3, 1), Vector2i(5, 1), Vector2i(3, 3), Vector2i(5, 3)]:
		editor._link_mechanism(c, false)
	check(editor.sequence_links.size() == 2, "one lever chain opens two doors")
	editor.queue_free()

	# Игра: гнездо со своей дверью не держит выход.
	var level = load("res://scenes/levels/campaign/beppi_4.tscn").instantiate()
	root.add_child(level)
	await process_frame
	var board: GridBoard = level.board
	check(not board.sockets.is_empty(), "beppi_4 has a socket")
	if not board.sockets.is_empty():
		var socket: Vector2i = board.sockets[0]
		check(not level._sockets_done(), "unfitted socket blocks the exit")
		var door: Vector2i = board.doors[0] if not board.doors.is_empty() else Vector2i(-1, -1)
		board.socket_links = [{"socket": socket, "door": door}]
		check(level._socket_door(socket) == door, "socket door resolved")
		check(level._sockets_done() == (board.sockets.size() == 1), "linked socket no longer needed for the exit")
	level.queue_free()
	await process_frame
	print("Mechanism links: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(1 if failures else 0)
