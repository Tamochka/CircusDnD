extends SceneTree
# Гоблин, стоящий вплотную к замершему герою, ловит его сразу, шагая на его клетку.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var failures := 0
	var game = load("res://scenes/playground.tscn").instantiate()
	var board = game.get_node("Board")
	for key in ["button_links", "plate_links", "vent_links", "portal_switch_links", "goblin_routes", "events", "logic_scripts"]:
		board.get(key).clear()
	board.layout = "########\n#P...G.#\n########"
	root.add_child(game)
	await process_frame
	var goblin = game.goblins[0]
	var adjacent_turn := -1
	for i in range(12):
		if game.caught:
			break
		game._advance_turn(false)
		if adjacent_turn < 0 and game.proximity_turns.has(goblin):
			adjacent_turn = game.turns
	if not game.caught:
		failures += 1
		printerr("FAIL: idle hero was not caught")
	elif game.turns != adjacent_turn + 1:
		failures += 1
		printerr("FAIL: catch took full proximity countdown, turns=", game.turns)
	if goblin.cell != game.player.cell:
		failures += 1
		printerr("FAIL: goblin did not step onto hero cell")
	if not game.catch_overlay.visible:
		failures += 1
		printerr("FAIL: death screen hidden")
	print("Goblin instakill: ", "OK" if failures == 0 else "FAIL", " turns=", game.turns)
	quit(failures)
