class_name GridGoblin
extends GridActor

@export var patrol_zone: Rect2i
@export_range(1, 8) var sight_radius := 2
@export_range(0, 4) var extra_forward_sight := 1

var is_chasing := false
var next_patrol_cell: Vector2i
var _home_cell: Vector2i
var _random := RandomNumberGenerator.new()


func place_at(destination: Vector2i) -> void:
	super.place_at(destination)
	_home_cell = destination
	next_patrol_cell = destination
	is_chasing = false


func sees(target: Vector2i, board: GridBoard) -> bool:
	var offset := target - cell
	var distance := maxi(absi(offset.x), absi(offset.y))
	var in_forward_extension := (
		offset == facing * distance and distance <= sight_radius + extra_forward_sight
	)
	if distance > sight_radius and not in_forward_extension:
		return false
	return board.has_clear_sight(cell, target)


func plan_next_turn(target: Vector2i, board: GridBoard) -> void:
	is_chasing = sees(target, board)
	next_patrol_cell = cell
	if not is_chasing:
		next_patrol_cell = _pick_patrol_step(board)
	queue_redraw()


func take_turn(target: Vector2i, board: GridBoard) -> void:
	if sees(target, board):
		move_to(board.next_step(cell, target))
	else:
		var destination := next_patrol_cell
		if destination == cell:
			destination = _pick_patrol_step(board)
		move_to(destination)
	plan_next_turn(target, board)


func _pick_patrol_step(board: GridBoard) -> Vector2i:
	if not patrol_zone.has_point(cell):
		return board.next_step(cell, _home_cell)
	var options: Array[Vector2i] = []
	for direction in GridBoard.DIRECTIONS:
		var neighbor := cell + direction
		if patrol_zone.has_point(neighbor) and board.is_walkable(neighbor):
			options.append(neighbor)
	if options.is_empty():
		return cell
	return options[_random.randi_range(0, options.size() - 1)]


func _draw() -> void:
	super._draw()
	if is_chasing:
		draw_rect(Rect2(-13, -13, 26, 26), Color("#ff7474"), false, 2.0)
	elif next_patrol_cell != cell:
		var forward := Vector2(next_patrol_cell - cell)
		var side := forward.orthogonal()
		var arrow := PackedVector2Array([
			-forward * 4 + side * 5, forward * 5, -forward * 4 - side * 5
		])
		draw_polyline(arrow, Color("#111219"), 2.5, true)
