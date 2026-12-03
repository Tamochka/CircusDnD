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


func take_turn(board: GridBoard, player_cell: Vector2i, player_hidden: bool, goblins: Array[GridGoblin]) -> void:
	board.set_dragon_cells([])
	var proposed := _footprint(cell + direction)
	var blocked := false
	for point in proposed:
		if not board.is_walkable(point) or (not player_hidden and point == player_cell):
			blocked = true
		for goblin in goblins:
			if goblin.cell == point:
				blocked = true
	if blocked:
		direction = -direction
		proposed = _footprint(cell + direction)
		for point in proposed:
			if not board.is_walkable(point) or (not player_hidden and point == player_cell):
				board.set_dragon_cells(occupied)
				queue_redraw()
				return
			for goblin in goblins:
				if goblin.cell == point:
					board.set_dragon_cells(occupied)
					queue_redraw()
					return
	cell += direction
	occupied = proposed
	board.set_dragon_cells(occupied)
	position = GridBoard.center_of(cell)
	queue_redraw()


func _footprint(origin: Vector2i) -> Array[Vector2i]:
	return [origin, origin + Vector2i.RIGHT, origin + Vector2i.DOWN, origin + Vector2i.ONE]


func _draw() -> void:
	draw_rect(Rect2(-14, -14, 60, 60), Color("#a9424b"))
	draw_string(ThemeDB.fallback_font, Vector2(-8, 20), "ДРАКОН", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
