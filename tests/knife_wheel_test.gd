extends SceneTree
# Колесо ножей: хитбокс клоуна по пикселям, доска, промах; ускорение и занавес.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var failures := 0
	var game = load("res://scenes/minigames/knife_wheel.tscn").instantiate()
	root.add_child(game)
	await process_frame
	if game.classify_local(Vector2.ZERO) != "clown":
		failures += 1; printerr("FAIL: center should hit clown")
	if game.classify_local(Vector2(game.wheel_radius * 0.6, 0)) != "board":
		failures += 1; printerr("FAIL: rim should be board")
	if game.classify_local(Vector2(game.wheel_radius + 50, 0)) != "miss":
		failures += 1; printerr("FAIL: outside should miss")
	var done := [false]
	game.finished.connect(func(_r): done[0] = true)
	for i in 2:
		game.throw_at(game._center + Vector2(game.wheel_radius * 0.6, 0).rotated(game.angle))
		for f in 60:
			await process_frame
			if game.state != game.STATE_FLYING:
				break
	if game.results.size() != 2:
		failures += 1; printerr("FAIL: expected 2 throws, got ", game.results)
	if game.state != game.STATE_CURTAIN and game.state != game.STATE_DONE:
		failures += 1; printerr("FAIL: cliffhanger curtain not started")
	if game.stage < 3:
		failures += 1; printerr("FAIL: wheel did not speed up to blur stage")
	print("knife_wheel_test: ", "OK" if failures == 0 else "FAILED")
	quit(failures)
