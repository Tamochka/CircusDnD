extends SceneTree

var failures := 0


func _initialize() -> void:
	var board := GridBoard.new()
	board.layout = "#####\n#B..#\n#M..#\n#####"
	root.add_child(board)
	await process_frame

	board.animate_button(Vector2i(1, 1))
	_check(board._button_press_cell == Vector2i(1, 1), "button press animation starts on the interacted cell")
	await create_timer(0.4).timeout
	_check(board._button_press_cell == Vector2i(-1, -1), "button press animation returns and clears")

	board.mark_mire_torn(Vector2i(1, 2))
	_check(Vector2i(1, 2) in board.torn_mire, "escaped mire is marked as torn")
	_check(Vector2i(1, 1) not in board.torn_mire, "unescaped mire stays untouched")
	print("MECHANISM_FEEDBACK_TEST_%s" % ("OK" if failures == 0 else "FAILED"))
	quit(0 if failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)
