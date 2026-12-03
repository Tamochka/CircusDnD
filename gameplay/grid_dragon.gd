class_name GridDragon
extends Node2D

@export var direction := Vector2i.RIGHT
var cell: Vector2i
var occupied: Array[Vector2i] = []


func place_at(start: Vector2i, board: GridBoard) -> void:
	cell = start
	occupied = _footprint(cell)
	board.set_dragon_cells(occupied)
	position = GridBoard.center_of(cell)


func next_direction(board: GridBoard) -> Vector2i:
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
	occupied = proposed
	board.set_dragon_cells(occupied)
	position = GridBoard.center_of(cell)
	queue_redraw()


func _footprint(origin: Vector2i) -> Array[Vector2i]:
	return [origin, origin + Vector2i.RIGHT, origin + Vector2i.DOWN, origin + Vector2i.ONE]


func _draw() -> void:
	draw_rect(Rect2(-14, -14, 60, 60), Color("#a9424b"))
	draw_string(ThemeDB.fallback_font, Vector2(-8, 20), "ДРАКОН", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
