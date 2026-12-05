extends SceneTree
## Отчёт решателя по кампании: минимум ходов до выхода (без гоблинов), стоимость
## рычагов, цель par. Падает, если уровень не решается или par меньше минимума.
## Запуск: godot --headless -s res://tests/level_solver_test.gd

const CampaignData = preload("res://gameplay/campaign.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var verbose := OS.get_cmdline_user_args().has("--verbose")
	for level in CampaignData.all_levels():
		var scene: Node = (load(level.path) as PackedScene).instantiate()
		root.add_child(scene)
		await process_frame
		var board: GridBoard = scene.get_node("Board")
		var solver := LevelSolver.new(board)
		var result := solver.solve()
		# Уровень с поручением: дойти до предмета и вернуться к выходу.
		if not str(scene.get("item_name")).is_empty() and not board.items.is_empty():
			var there := solver.solve(board.items[0], 0, Vector2i(-1, -1), true)
			var back := solver.solve(Vector2i(-1, -1), 0, board.items[0])
			result = {"solved": there.solved and back.solved, "turns": there.turns + back.turns, "actions": there.actions + PackedStringArray(["| взял |"]) + back.actions, "cells": there.cells + back.cells}
		var par := int(level.get("par", 0))
		var line := "%-15s min=%3d par=%3d goblins=%d" % [level.id, result.turns, par, board.goblin_starts.size()]
		if not result.solved:
			failures += 1
			line += "  UNSOLVABLE"
		elif par > 0 and par < result.turns:
			failures += 1
			line += "  PAR<MIN"
		elif par > result.turns + (20 if level.get("tier", "") == "hard" else 15):
			failures += 1
			line += "  PAR TOO LOOSE"
		# Неподвижный сторож чует 8 клеток вокруг и слышит шаги в радиусе 2:
		# кратчайший путь не должен туда заходить, иначе сторож выйдет и перекроет проход.
		for route in board.goblin_routes:
			var points: Array = route.get("points", [])
			if points.size() != 1:
				continue
			var sentry: Vector2i = points[0]
			for cell in result.get("cells", []):
				var d: Vector2i = (cell - sentry).abs()
				if d.x + d.y <= 2 or maxi(d.x, d.y) <= 1:
					failures += 1
					line += "  SENTRY%s NEAR PATH %s" % [sentry, cell]
					break
		print(line)
		if verbose and result.solved:
			print("    ", " ".join(result.actions))
		scene.queue_free()
		await process_frame
	print("Level solver: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
