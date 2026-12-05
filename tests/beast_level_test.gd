extends SceneTree
# «Сюрприз для клоуна»: цепи ослабляются, двери захлопываются, через вентиль
# успеваем к выходу; если стоять — зверь прорывается и показывается мемориал.

const PATH := "res://scenes/levels/campaign/beppi_surprise.tscn"
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _load() -> Node:
	var game = load(PATH).instantiate()
	root.add_child(game)
	await process_frame
	return game


## Идёт по маршруту из направлений; "!" — действие.
func _walk(game, route: String) -> void:
	var dirs := {"U": Vector2i.UP, "D": Vector2i.DOWN, "L": Vector2i.LEFT, "R": Vector2i.RIGHT}
	for step in route:
		if step == "!":
			game._try_interact()
		elif step == step.to_lower():
			game.player.face(dirs[step.to_upper()])  # повернуться без шага
		else:
			game._try_move(dirs[step])


func _run() -> void:
	# Победа: открыть двери кнопкой, дойти до зверя, ослабить, уйти вентилем.
	var game = await _load()
	game.player.place_at(Vector2i(2, 2))
	game.player.face(Vector2i.RIGHT)
	game._try_interact()
	check(Vector2i(5, 2) in game.board.open_doors and Vector2i(13, 2) in game.board.open_doors, "button opens both doors")
	game.player.place_at(Vector2i(16, 2))
	game.player.face(Vector2i.RIGHT)
	game._try_move(Vector2i.RIGHT)
	check(game.player.cell == Vector2i(16, 2), "beast blocks its cell")
	game._try_interact()
	check(game.released, "chains loosened")
	check(game.board.open_doors.is_empty(), "all doors slammed shut")
	check(game.board.exit_open, "exit opens after release")
	var start_turn: int = game.turns
	_walk(game, "DDl!")  # (16,4), лицом к вентилю (15,4) -> (6,5)
	check(game.player.cell == Vector2i(6, 5), "vent leads out, at %s" % game.player.cell)
	_walk(game, "LLLLl")  # через паутину к (2,5)
	for i in 6:
		if game.player.cell == Vector2i(2, 5):
			break
		game._try_move(Vector2i.LEFT)
	game.player.face(Vector2i.LEFT)
	var used: int = game.turns - start_turn
	check(game.player.cell == Vector2i(2, 5), "reached exit, at %s" % game.player.cell)
	print("ESCAPE_USED ", used, " of ", game.escape_turns)
	check(used < game.escape_turns, "escape fits: %d < %d" % [used, game.escape_turns])
	check(not game.charging, "beast still chained when reaching exit")
	game.queue_free()
	await process_frame

	# Поражение: ослабить и стоять.
	game = await _load()
	game.player.place_at(Vector2i(16, 2))
	game.player.face(Vector2i.RIGHT)
	game._try_interact()
	for i in game.escape_turns + 1:
		game._advance_turn(false)
	check(game.charging, "beast breaks free when time runs out")
	for i in 240:
		await process_frame
		if game.dead:
			break
	check(game.dead, "memorial shown after the charge")
	print("beast_level_test: ", "OK" if failures == 0 else "FAILED")
	quit(failures)
