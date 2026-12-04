extends SceneTree

var game
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)

func _run() -> void:
	change_scene_to_file("res://scenes/levels/test_mechanics.tscn")
	await process_frame
	await process_frame
	game = current_scene
	game.goblins.clear()
	if game.dragon:
		game.dragon = null
	game.board.items.clear()
	game.player.place_at(Vector2i(3, 6))
	game.board.items.append(Vector2i(4, 6))
	game._try_move(Vector2i.RIGHT)
	check(game.inventory.size() == 1 and Vector2i(4, 6) not in game.board.items, "step collects item")
	check(game.turns == 1, "step and pickup use one turn")
	game.board.items.append(Vector2i(5, 6))
	game.board.items.append(Vector2i(6, 6))
	game._try_move(Vector2i.RIGHT, true)
	check(game.inventory.size() == 3 and game.player.cell == Vector2i(6, 6), "dash collects both crossed cells")
	check(game.turns == 2, "dash and pickups use one turn")
	game.player.place_at(Vector2i(6, 3))
	var destination: Vector2i = game.board.vent_destination(Vector2i(6, 3))
	game.board.items.append(destination)
	game._use_vent(Vector2i(6, 3))
	check(game.player.cell == destination and game.inventory.size() == 4, "vent arrival collects item")
	check(game.turns == 3, "vent and pickup use one turn")

	change_scene_to_file("res://scenes/levels/doll.tscn")
	await process_frame
	await process_frame
	game = current_scene
	game.goblins.clear()
	game._talk_to_npc()
	game.dialogue.hide()
	game.player.place_at(Vector2i(25, 10))
	game._try_move(Vector2i.DOWN)
	check(game.item_name in game.inventory and Vector2i(25, 11) not in game.board.items, "cabinet quest item collected on step")
	game.inventory.clear()
	game.board.items.append(Vector2i(25, 11))
	game.player.face(Vector2i.LEFT)
	game._try_interact()
	check(game.active_hideout != null and game.item_name in game.inventory, "cabinet item collected from inside")
	print("Item pickup checks: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
