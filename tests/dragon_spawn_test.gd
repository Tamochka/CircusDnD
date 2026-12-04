extends SceneTree

const UserMaps = preload("res://gameplay/user_maps.gd")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	var authored_dragon = load("res://scenes/playground.tscn").instantiate()
	var authored_board: GridBoard = authored_dragon.get_node("Board")
	authored_board.layout = "############\n#P...D.....#\n#..........#\n#..........#\n############"
	authored_board.button_links.clear()
	authored_board.plate_links.clear()
	authored_board.vent_links.clear()
	authored_board.portal_switch_links.clear()
	authored_board.goblin_routes.clear()
	authored_board.events.clear()
	authored_board.logic_scripts.clear()
	authored_board.dragon_route.clear()
	authored_board.dragon_spawn_point = Vector2i(-1, -1)
	authored_board.dragon_spawn_chance = 0.0
	root.add_child(authored_dragon)
	await process_frame
	check(authored_board.dragon_start == Vector2i(5, 1), "D is parsed as the immediate dragon start")
	check(authored_dragon.dragon != null, "D spawns the dragon immediately")
	if authored_dragon.dragon != null:
		check(authored_dragon.dragon.cell == Vector2i(5, 1), "immediate dragon uses the D cell")
	authored_dragon.queue_free()
	await process_frame

	var spawn_point_game = load("res://scenes/playground.tscn").instantiate()
	var spawn_board: GridBoard = spawn_point_game.get_node("Board")
	spawn_board.layout = "################\n#P............F#\n#..............#\n#..............#\n################"
	spawn_board.button_links.clear()
	spawn_board.plate_links.clear()
	spawn_board.vent_links.clear()
	spawn_board.portal_switch_links.clear()
	spawn_board.goblin_routes.clear()
	spawn_board.events.clear()
	spawn_board.logic_scripts.clear()
	spawn_board.dragon_route.clear()
	spawn_board.dragon_spawn_chance = 1.0
	root.add_child(spawn_point_game)
	await process_frame
	check(spawn_board.dragon_start == Vector2i(-1, -1), "F does not create an immediate D start")
	check(spawn_board.dragon_spawn_point == Vector2i(14, 1), "F is parsed as the dragon spawn point")
	check(spawn_point_game.dragon != null, "F can spawn the dragon from its authored point")
	if spawn_point_game.dragon != null:
		check(spawn_point_game.dragon.cell == Vector2i(14, 1), "spawned dragon uses the F cell")
	var saved_path := "user://dragon_spawn_test.circusmap"
	check(UserMaps.save_board(saved_path, spawn_board) == OK, "dragon spawn point saves to a user map")
	var saved_data := UserMaps.read_map(saved_path)
	check(saved_data.get("dragon_spawn_point", Vector2i(-1, -1)) == Vector2i(14, 1), "dragon spawn point survives user map serialization")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(saved_path))
	spawn_point_game.queue_free()
	await process_frame

	print("Dragon spawn: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
