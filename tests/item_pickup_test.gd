extends SceneTree

var failures := 0
var game
func _initialize() -> void:
	_run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
func _run() -> void:
	# Build a small stable fixture instead of depending on the editable sandbox map.
	game = load("res://scenes/playground.tscn").instantiate()
	var board = game.get_node("Board")
	board.layout = "############\n#..........#\n#..P...V...#\n#.V........#\n#..........#\n############"
	board.button_links.clear()
	board.plate_links.clear()
	board.vent_links.clear()
	board.vent_links_configured = false
	board.goblin_routes.clear()
	board.patrol_avoid.clear()
	board.patrol_forbidden.clear()
	board.dragon_route.clear()
	board.events.clear()
	if "logic_scripts" in board:
		board.logic_scripts.clear()
	root.add_child(game)
	await process_frame
	game.board.items.append(Vector2i(4, 2))
	game._try_move(Vector2i.RIGHT)
	check(game.inventory.size() == 1 and Vector2i(4, 2) not in game.board.items, "step collects item")
	game.board.items.append(Vector2i(5, 2))
	game.board.items.append(Vector2i(6, 2))
	game._try_move(Vector2i.RIGHT, true)
	check(game.inventory.size() == 3 and game.player.cell == Vector2i(6, 2), "dash collects both crossed items")
	check(game.turns == 2, "step and dash each consume one turn")
	var destination: Vector2i = game.board.vent_destination(Vector2i(7, 2))
	game.board.items.append(destination)
	game._use_vent(Vector2i(7, 2))
	check(game.player.cell == destination and game.inventory.size() == 4, "vent arrival collects item")
	check(game.turns == 3, "vent and pickup consume one turn")
	game.queue_free()
	await process_frame
	change_scene_to_file("res://scenes/levels/doll.tscn")
	await process_frame
	await process_frame
	game = current_scene
	game.goblins.clear()
	game._talk_to_npc()
	game.dialogue.hide()
	var item: Vector2i = game.quest_item_cells[0]
	var cabinet := Vector2i(-1, -1)
	for direction in GridBoard.DIRECTIONS:
		if item + direction in game.board.hideout_cells:
			cabinet = item + direction
	check(cabinet != Vector2i(-1, -1), "quest item has adjacent cabinet")
	if cabinet != Vector2i(-1, -1):
		game._enter_hideout(game.hideouts[cabinet])
		check(game.item_name in game.inventory and item not in game.board.items, "cabinet collects quest item")
	print("Item pickup: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
