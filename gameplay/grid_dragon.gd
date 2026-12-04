class_name GridDragon
extends Node2D

const UNKNOWN_CELL := Vector2i(-1, -1)
const MOVE_DURATION := 0.18
const FRONT_IDLE := preload("res://assets/characters/dragon/front_idle.png")
const SIDE_IDLE_LEFT := preload("res://assets/characters/dragon/side_idle_left.png")
const SIDE_IDLE_RIGHT := preload("res://assets/characters/dragon/side_idle_right.png")
const FRONT_WALK_A := preload("res://assets/characters/dragon/front_walk_a.png")
const FRONT_WALK_B := preload("res://assets/characters/dragon/front_walk_b.png")
const SIDE_WALK_LEFT := preload("res://assets/characters/dragon/side_walk_left.png")
const SIDE_WALK_RIGHT := preload("res://assets/characters/dragon/side_walk_right.png")

@export var direction := Vector2i.RIGHT
var patrol_route: Array[Vector2i] = []
var cell: Vector2i
var occupied: Array[Vector2i] = []
var _visual: AnimatedSprite2D
var _move_tween: Tween
var _route_index := -1
var _route_target := UNKNOWN_CELL
var _path_grid: AStarGrid2D
var _path_region := Rect2i()
var _cached_version := -1
var _cached_cell := UNKNOWN_CELL
var _cached_direction := Vector2i.ZERO
var _cached_next_direction := Vector2i.ZERO


func _ready() -> void:
	_visual = AnimatedSprite2D.new()
	_visual.name = "Visual"
	_visual.sprite_frames = _make_sprite_frames()
	_visual.position = Vector2(GridBoard.TILE_SIZE / 2.0, -GridBoard.TILE_SIZE / 2.0)
	_visual.scale = Vector2(0.25, 0.25)
	add_child(_visual)
	_play_idle(direction)


func _make_sprite_frames() -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	_add_animation(frames, "idle_down", [FRONT_IDLE], 1.0)
	_add_animation(frames, "idle_left", [SIDE_IDLE_LEFT], 1.0)
	_add_animation(frames, "idle_right", [SIDE_IDLE_RIGHT], 1.0)
	_add_animation(frames, "walk_down", [FRONT_WALK_A, FRONT_WALK_B], 8.0)
	_add_animation(frames, "walk_left", [SIDE_WALK_LEFT], 1.0)
	_add_animation(frames, "walk_right", [SIDE_WALK_RIGHT], 1.0)
	return frames


func _add_animation(frames: SpriteFrames, animation: String, textures: Array[Texture2D], speed: float) -> void:
	frames.add_animation(animation)
	frames.set_animation_speed(animation, speed)
	frames.set_animation_loop(animation, true)
	for texture in textures:
		frames.add_frame(animation, texture)


func place_at(start: Vector2i, board: GridBoard) -> void:
	cell = start
	_route_index = -1
	_route_target = UNKNOWN_CELL
	_cached_version = -1
	occupied = _footprint(cell)
	board.set_dragon_cells(occupied)
	position = GridBoard.center_of(cell)
	_play_idle(direction)


func set_route(route: Array[Vector2i]) -> void:
	patrol_route.assign(route)
	_route_index = -1
	_route_target = UNKNOWN_CELL
	_cached_version = -1


func next_direction(board: GridBoard) -> Vector2i:
	# Player input and the turn loop ask for this several times per state; the
	# result only changes when the board, cell or fallback direction changes.
	if (
		board.state_version == _cached_version
		and cell == _cached_cell
		and direction == _cached_direction
	):
		return _cached_next_direction
	var result := _compute_next_direction(board)
	_cached_version = board.state_version
	_cached_cell = cell
	_cached_direction = direction
	_cached_next_direction = result
	return result


func _compute_next_direction(board: GridBoard) -> Vector2i:
	var route_step := _next_route_step(board)
	if route_step != cell:
		return route_step - cell
	for point in _footprint(cell + direction):
		if board.is_wall(point):
			return -direction
	return direction


func next_cells(board: GridBoard) -> Array[Vector2i]:
	return next_cells_for(board, next_direction(board))


func next_cells_for(board: GridBoard, intended_direction: Vector2i) -> Array[Vector2i]:
	var proposed := _footprint(cell + intended_direction)
	for point in proposed:
		if board.is_wall(point) or (point not in occupied and not board.is_walkable(point)):
			return occupied
	return proposed


func take_turn(board: GridBoard, player: GridActor, player_hidden: bool, goblins: Array[GridGoblin]) -> void:
	var intended_direction := next_direction(board)
	var proposed := next_cells_for(board, intended_direction)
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
	var moved := proposed != occupied
	cell += direction if moved else Vector2i.ZERO
	if cell == _route_target:
		_route_target = UNKNOWN_CELL
	occupied = proposed
	board.set_dragon_cells(occupied)
	if moved:
		_animate_step(direction)
	else:
		_play_idle(direction)


func _animate_step(movement_direction: Vector2i) -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_visual.play(_walk_animation(movement_direction))
	_move_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_move_tween.tween_property(self, "position", GridBoard.center_of(cell), MOVE_DURATION)
	_move_tween.tween_callback(_play_idle.bind(movement_direction))


func _play_idle(facing: Vector2i) -> void:
	if _visual == null:
		return
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_visual.play(_idle_animation(facing))


func _idle_animation(facing: Vector2i) -> StringName:
	if facing.x < 0:
		return &"idle_left"
	if facing.x > 0:
		return &"idle_right"
	return &"idle_down"


func _walk_animation(movement_direction: Vector2i) -> StringName:
	if movement_direction.x < 0:
		return &"walk_left"
	if movement_direction.x > 0:
		return &"walk_right"
	return &"walk_down"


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
	# Keep one grid per dragon and only flip cells whose validity changed. The
	# old version allocated a full AStarGrid2D and rebuilt it on every query,
	# and take_turn asked for the route twice.
	if _path_grid == null or _path_region != board.bounds:
		_path_grid = AStarGrid2D.new()
		_path_grid.region = board.bounds
		_path_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		_path_grid.update()
		_path_region = board.bounds
	for y in range(board.bounds.position.y, board.bounds.end.y):
		for x in range(board.bounds.position.x, board.bounds.end.x):
			var origin := Vector2i(x, y)
			var solid := origin != cell and not _route_origin_is_valid(board, origin)
			if _path_grid.is_point_solid(origin) != solid:
				_path_grid.set_point_solid(origin, solid)
	var path := _path_grid.get_id_path(cell, target)
	return path[1] if path.size() >= 2 else cell


func _route_origin_is_valid(board: GridBoard, origin: Vector2i) -> bool:
	for point in _footprint(origin):
		if board.is_wall(point):
			return false
		if point not in occupied and not board.is_walkable(point):
			return false
	return true
