class_name GridGoblin
extends GridActor

@export var patrol_zone: Rect2i

var is_chasing := false
var _home_cell: Vector2i
var _random := RandomNumberGenerator.new()


func place_at(destination: Vector2i) -> void:
	super.place_at(destination)
	_home_cell = destination


func sees(target: Vector2i, board: GridBoard) -> bool:
	var offset := target - cell
	if offset == 2 * facing:
		return not board.is_wall(cell + facing) and not board.is_wall(target)
	if absi(offset.x) > 1 or absi(offset.y) > 1 or board.is_wall(target):
		return false
	if offset.x != 0 and offset.y != 0:
		var horizontal := cell + Vector2i(offset.x, 0)
		var vertical := cell + Vector2i(0, offset.y)
		return not (board.is_wall(horizontal) and board.is_wall(vertical))
	return true


func update_awareness(target: Vector2i, board: GridBoard) -> void:
	is_chasing = sees(target, board)
	queue_redraw()


func take_turn(target: Vector2i, board: GridBoard) -> void:
	if sees(target, board):
		move_to(board.next_step(cell, target))
	elif not patrol_zone.has_point(cell):
		move_to(board.next_step(cell, _home_cell))
	else:
		var options: Array[Vector2i] = []
		for direction in GridBoard.DIRECTIONS:
			var neighbor := cell + direction
			if patrol_zone.has_point(neighbor) and board.is_walkable(neighbor):
				options.append(neighbor)
		if not options.is_empty():
			move_to(options[_random.randi_range(0, options.size() - 1)])
	update_awareness(target, board)


func _draw() -> void:
	super._draw()
	if is_chasing:
		draw_rect(Rect2(-13, -13, 26, 26), Color("#ff7474"), false, 2.0)
