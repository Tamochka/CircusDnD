extends SceneTree
## Гоняет каждого гоблина с маршрутом 300 ходов (герой спрятан) и ищет:
## застрял надолго, пропустил точку маршрута, ушёл из сцены.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var problems := 0
	for entry in load("res://gameplay/campaign.gd").all_levels():
		var level = load(entry.path).instantiate()
		root.add_child(level)
		await process_frame
		var board: GridBoard = level.board
		var gobs: Array = level.goblins
		var routed := []
		for g in gobs:
			if not g.patrol_route.is_empty():
				routed.append(g)
		if routed.is_empty():
			level.queue_free(); await process_frame; continue
		var visits := {}
		var still := {}
		var worst := {}
		for g in gobs:
			visits[g] = []
			still[g] = 0
			worst[g] = 0
		for turn in 300:
			var occupied: Array[Vector2i] = []
			for g in gobs: occupied.append(g.cell)
			board.set_occupied_cells(occupied)
			for g in gobs:
				board.release_occupied_cell(g.cell)
				var before: Vector2i = g.cell
				g.take_turn(Vector2i(-50, -50), board, false, Vector2i.ZERO, true)
				board.occupy_cell(g.cell)
				if g.cell == before:
					still[g] += 1
					worst[g] = maxi(worst[g], still[g])
				else:
					still[g] = 0
				var t: Vector2i = g._patrol_target
				if t != g.UNKNOWN_CELL and (visits[g].is_empty() or visits[g][-1] != t):
					visits[g].append(t)
			board.set_occupied_cells([])
		for g in routed:
			var route: Array = g.patrol_route
			var missing := route.filter(func(p): return not visits[g].has(p))
			var skips := 0
			var seq: Array = visits[g]
			for i in range(1, seq.size()):
				var ok := false
				for k in route.size():
					if route[k] == seq[i - 1] and route[(k + 1) % route.size()] == seq[i]:
						ok = true
				if not ok:
					skips += 1
			# Пропуск 1–2 точек допустим: путь иногда перекрывает часовой.
			# Маршрут из одной клетки — часовой на посту, он и должен стоять.
			var sentry := route.all(func(p): return p == route[0])
			if not sentry and (not missing.is_empty() or worst[g] > 6 or skips > 2):
				problems += 1
				print("%s goblin@%s route=%d missing=%s maxStill=%d skips=%d state=%s" % [entry.id, g._home_cell, route.size(), missing, worst[g], skips, g.get_state_name()])
		level.queue_free()
		await process_frame
	print("Goblin routes: ", "PASS" if problems == 0 else "FAIL (%d)" % problems)
	quit(1 if problems else 0)
