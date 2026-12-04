class_name GridDragon
extends Node2D

const UNKNOWN_CELL := Vector2i(-1, -1)

@export var direction := Vector2i.RIGHT
var patrol_route: Array[Vector2i] = []
var cell: Vector2i
var occupied: Array[Vector2i] = []
var _route_index := -1
var _route_target := UNKNOWN_CELL


func place_at(start: Vector2i, board: GridBoard) -> void:
	cell = start
	_route_index = -1
	_route_target = UNKNOWN_CELL
	occupied = _footprint(cell)
	board.set_dragon_cells(occupied)
	position = GridBoard.center_of(cell)


func set_route(route: Array[Vector2i]) -> void:
	patrol_route.assign(route)
	_route_index = -1
	_route_target = UNKNOWN_CELL


func next_direction(board: GridBoard) -> Vector2i:
	var route_step := _next_route_step(board)
	if route_step != cell:
		return route_step - cell
	for point in _footprint(cell + direction):
		if board.is_wall(point):
			return -direction
	return direction


func next_cells(board: GridBoard) -> Array[Vector2i]:
	var proposed := _footprint(cell + next_direction(board))
	for point in proposed:
		if board.is_wall(point) or (point not in occupied and not board.is_walkable(point)):
			return occupied
	return proposed


func take_turn(board: GridBoard, player: GridActor, player_hidden: bool, goblins: Array[GridGoblin]) -> void:
	var intended_direction := next_direction(board)
	var proposed := next_cells(board)
	var player_destination := player.cell
	if not player_hidden and player.cell in proposed:
		var found_player_space := false
		for offset in [intended_direction, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var destination: Vector2i = player.cell + offset
			if destination in proposed or not board.is_walkable(destination):
				continue
			var occupied_by_goblin := false
			for goblin in goblins:
				if goblin.cell == destination:
					occupied_by_goblin = true
			if not occupied_by_goblin:
				player_destination = destination
				found_player_space = true
				break
		if not found_player_space:
			return
	var displaced: Dictionary = {}
	for goblin in goblins:
		if goblin.cell not in proposed:
			continue
		var found := false
		for offset in [intended_direction, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var destination: Vector2i = goblin.cell + offset
			if destination in proposed or (not player_hidden and destination == player_destination) or not board.is_walkable(destination):
				continue
			var available := true
			for other in goblins:
				if other != goblin and (other.cell == destination or displaced.get(other) == destination):
					available = false
			if available:
				displaced[goblin] = destination
				found = true
				break
		if not found:
			return
	direction = intended_direction
	if player_destination != player.cell:
		player.move_to(player_destination)
	for goblin in displaced:
		goblin.move_to(displaced[goblin])
	cell += direction if proposed != occupied else Vector2i.ZERO
	if cell == _route_target:
		_route_target = UNKNOWN_CELL
	occupied = proposed
	board.set_dragon_cells(occupied)
	position = GridBoard.center_of(cell)
	queue_redraw()


func _footprint(origin: Vector2i) -> Array[Vector2i]:
	return [origin, origin + Vector2i.RIGHT, origin + Vector2i.DOWN, origin + Vector2i.ONE]


func _next_route_step(board: GridBoard) -> Vector2i:
	if patrol_route.is_empty():
		return cell
	if _route_target == UNKNOWN_CELL or cell == _route_target:
		for _i in range(patrol_route.size()):
			_route_index = (_route_index + 1) % patrol_route.size()
			var candidate := patrol_route[_route_index]
			if candidate != cell and _route_origin_is_valid(board, candidate):
				_route_target = candidate
				break
	if _route_target == UNKNOWN_CELL:
		return cell
	return _route_path_step(board, _route_target)


func _route_path_step(board: GridBoard, target: Vector2i) -> Vector2i:
	var paths := AStarGrid2D.new()
	paths.region = board.bounds
	paths.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	paths.update()
	for y in range(board.bounds.position.y, board.bounds.end.y):
		for x in range(board.bounds.position.x, board.bounds.end.x):
			var origin := Vector2i(x, y)
			if origin != cell and not _route_origin_is_valid(board, origin):
				paths.set_point_solid(origin)
	var path := paths.get_id_path(cell, target)
	return path[1] if path.size() >= 2 else cell


func _route_origin_is_valid(board: GridBoard, origin: Vector2i) -> bool:
	for point in _footprint(origin):
		if board.is_wall(point):
			return false
		if point not in occupied and not board.is_walkable(point):
			return false
	return true


func _draw() -> void:
	draw_rect(Rect2(-14, -14, 60, 60), Color("#a9424b"))
	draw_string(ThemeDB.fallback_font, Vector2(-8, 20), "ДРАКОН", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
