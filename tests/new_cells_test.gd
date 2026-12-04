extends SceneTree

var game
var failures := 0
func _initialize() -> void:
	_run.call_deferred()
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
func _run() -> void:
	var config_path := "user://circus_dnd_settings.cfg"
	var had_config := FileAccess.file_exists(config_path)
	var saved_config := FileAccess.get_file_as_bytes(config_path) if had_config else PackedByteArray()
	game = load("res://scenes/playground.tscn").instantiate()
	var board: GridBoard = game.get_node("Board")
	board.layout = "###########\n#P.M.T.X..#\n#..B......#\n###########"
	board.button_links = [{"button": Vector2i(3, 2), "door": Vector2i(7, 1)}]
	board.plate_links = [{"plate": Vector2i(5, 1), "door": Vector2i(7, 1)}]
	board.vent_links = []
	board.goblin_routes = []
	root.add_child(game)
	await process_frame
	check(board.validate_configuration().is_empty(), "board validates new links")
	game._try_move(Vector2i.RIGHT)
	game._try_move(Vector2i.RIGHT, true)
	check(game.player.cell == Vector2i(3, 1), "dash stops on mire")
	var before: int = game.turns
	game._try_move(Vector2i.RIGHT)
	check(game.player.cell == Vector2i(3, 1) and game.turns == before + 1, "mire blocks one turn")
	game._try_move(Vector2i.RIGHT)
	check(game.player.cell == Vector2i(4, 1), "mire releases after one turn")
	game._try_move(Vector2i.RIGHT)
	check(board.is_walkable(Vector2i(7, 1)), "plate opens door when player stands on it")
	game._try_move(Vector2i.LEFT)
	check(not board.is_walkable(Vector2i(7, 1)), "door closes after player leaves")
	game._toggle_doors(Vector2i(3, 2))
	check(board.is_walkable(Vector2i(7, 1)), "button opens same door")
	game._try_move(Vector2i.RIGHT)
	game._try_move(Vector2i.LEFT)
	check(board.is_walkable(Vector2i(7, 1)), "button keeps door open after plate release")
	game._toggle_doors(Vector2i(3, 2))
	check(not board.is_walkable(Vector2i(7, 1)), "button can close door")
	var guard := GridGoblin.new()
	game.add_child(guard)
	guard.place_at(Vector2i(5, 1))
	game.goblins.append(guard)
	game._refresh_pressure_doors()
	check(board.is_walkable(Vector2i(7, 1)), "goblin presses plate")
	board.plates.append(Vector2i(6, 2))
	board.plate_links.append({"plate": Vector2i(6, 2), "door": Vector2i(7, 1)})
	game.player.place_at(Vector2i(6, 2))
	game.goblins.clear()
	game._refresh_pressure_doors()
	check(board.is_walkable(Vector2i(7, 1)), "second occupied plate keeps shared door open")
	game.player.place_at(Vector2i(4, 1))
	game._refresh_pressure_doors()
	check(not board.is_walkable(Vector2i(7, 1)), "shared door closes when all plates are empty")
	game.queue_free()
	await process_frame
	change_scene_to_file("res://ui/main_menu.tscn")
	await process_frame
	await process_frame
	var menu = current_scene
	var first: Control = root.gui_get_focus_owner()
	var event := InputEventKey.new()
	event.physical_keycode = KEY_S
	event.keycode = KEY_S
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	check(root.gui_get_focus_owner() != first, "S navigates menu focus")
	menu._show_options()
	menu._show_keybinds()
	menu._begin_rebind("move_up")
	event.physical_keycode = KEY_W
	event.keycode = KEY_W
	root.push_input(event, true)
	check(menu.rebinding_action.is_empty(), "W can be rebound instead of navigating")
	if had_config:
		var config := FileAccess.open(config_path, FileAccess.WRITE)
		config.store_buffer(saved_config)
		config.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(config_path))
	print("New cells and menu: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
