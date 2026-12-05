extends SceneTree
## Аудит всех уровней кампании: символы, которых не знает редактор карт,
## точки маршрутов гоблинов на непроходимых клетках и недостижимые отрезки
## маршрутов. Запуск: godot --headless --path . -s tests/level_audit_test.gd

const EDITOR := preload("res://tools/map_editor.gd")
const DoorArt = preload("res://gameplay/door_art.gd")

var problems := 0


func _initialize() -> void:
	run.call_deferred()


func report(level: String, text: String) -> void:
	problems += 1
	print("%s: %s" % [level, text])


func run() -> void:
	var campaign := root.get_node("Campaign")
	for level in campaign.all_levels():
		var scene: PackedScene = load(level.path)
		var node := scene.instantiate()
		var board := _find_board(node)
		if board == null:
			node.free()
			continue
		root.add_child(node)
		await process_frame
		var rows: Array = Array(board.layout.split("\n", false))
		var unknown := {}
		for y in rows.size():
			for x in rows[y].length():
				var s: String = rows[y][x]
				if s not in EDITOR.SYMBOLS and not DoorArt.is_door(s):
					unknown[s] = int(unknown.get(s, 0)) + 1
		if not unknown.is_empty():
			report(level.id, "символы, которых нет в редакторе: %s" % unknown)
		for i in board.goblin_routes.size():
			var route: Dictionary = board.goblin_routes[i]
			var previous: Vector2i = route.get("start", Vector2i(-1, -1))
			for key in ["points", "return_points"]:
				for point in route.get(key, []):
					var s := _at(rows, point)
					if s in ["#", "H", "S", "N", "B", "L", "O", "C", "вне карты"] or DoorArt.is_door(s):
						report(level.id, "гоблин %d, %s: точка %s на «%s»" % [i + 1, key, point, s])
					elif not _reachable(board, previous, point):
						report(level.id, "гоблин %d, %s: от %s до %s нет пути" % [i + 1, key, previous, point])
					previous = point
		for error in board.validate_configuration():
			report(level.id, "board: " + error)
		node.queue_free()
		await process_frame
	print("Level audit: ", "PASS" if problems == 0 else "FAIL (%d)" % problems)
	quit(1 if problems else 0)


func _find_board(node: Node) -> GridBoard:
	if node is GridBoard:
		return node
	for child in node.get_children():
		var found := _find_board(child)
		if found != null:
			return found
	return null


func _at(rows: Array, cell: Vector2i) -> String:
	if cell.y < 0 or cell.y >= rows.size() or cell.x < 0 or cell.x >= rows[cell.y].length():
		return "вне карты"
	return rows[cell.y][cell.x]


## BFS по статике: двери считаем проходимыми (их открывают).
func _reachable(board: GridBoard, from: Vector2i, to: Vector2i) -> bool:
	var seen := {from: true}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if cell == to:
			return true
		for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = cell + d
			if seen.has(next) or not board.bounds.has_point(next):
				continue
			if not board.is_walkable(next) and next not in board.doors and next != to:
				continue
			seen[next] = true
			queue.append(next)
	return false
