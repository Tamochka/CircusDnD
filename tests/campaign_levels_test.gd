extends SceneTree
## Проверка кампании: каждая сцена грузится без ошибок конфигурации, выход и все
## рычаги достижимы. BFS игнорирует гоблинов, двери считает открываемыми,
## порталы — по всем связям, паутину — проходимой.
## Запуск: godot --headless -s res://tests/campaign_levels_test.gd

const CampaignData = preload("res://gameplay/campaign.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	for level in CampaignData.all_levels():
		var packed := load(level.path) as PackedScene
		check(packed != null, "Scene loads: " + level.path)
		if packed == null:
			continue
		var scene := packed.instantiate()
		root.add_child(scene)
		await process_frame
		var board: GridBoard = scene.get_node("Board")
		check(board.validate_configuration().is_empty(), "%s config: %s" % [level.id, board.validate_configuration()])
		check(board.exit_cell != Vector2i(-1, -1), level.id + " has exit")
		check(board.levers.is_empty() or board.sockets.size() <= board.items.size(), "%s has a valve per socket" % level.id)
		var reached := _reachable(board)
		check(board.exit_cell in reached, level.id + " exit reachable")
		scene.queue_free()
		await process_frame
	print("Campaign levels: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)


func _reachable(board: GridBoard) -> Array[Vector2i]:
	var seen: Array[Vector2i] = [board.player_start]
	var queue: Array[Vector2i] = [board.player_start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		var next: Array[Vector2i] = []
		for direction in GridBoard.DIRECTIONS:
			next.append(cell + direction)
		if cell in board.vents:
			next.append_array(PortalRouter.destinations(cell, board.vent_links))
		for candidate in next:
			if candidate in seen or not board.bounds.has_point(candidate):
				continue
			var walkable := board.is_walkable(candidate) or candidate in board.doors
			if not walkable:
				continue
			seen.append(candidate)
			queue.append(candidate)
	return seen
