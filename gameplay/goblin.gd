## The goblin moves exactly one cell per turn, like the player. Detection is a
## facing cone plus line of sight; nearby footsteps start an investigation.
## Chasing is decided by the map: the goblin follows A* paths and remembers the
## last seen cell, so breaking line of sight makes it search the wrong place.

class_name GridGoblin
extends GridActor

signal state_changed(new_state: int)

enum State {
	PATROL,
	INVESTIGATE,
	CHASE,
	SEARCH,
	RETURN,
}

const UNKNOWN_CELL := Vector2i(-1, -1)
const SCAN_DIRECTIONS: Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.RIGHT,
	Vector2i.DOWN,
	Vector2i.LEFT,
]

@export var patrol_zone: Rect2i
## Optional fixed patrol points in grid cells. When empty, targets are picked
## randomly from patrol_zone.
@export var patrol_route: Array[Vector2i] = []
@export_range(1, 12) var sight_range := 3
@export_range(10.0, 360.0) var field_of_view_degrees := 90.0
@export_range(0, 6) var hearing_range := 2
@export_range(0, 6) var search_turns := 4
@export_range(0, 6) var patrol_pause_turns := 1

var state := State.PATROL
var last_known_cell := UNKNOWN_CELL
var next_patrol_cell: Vector2i

var _board: GridBoard
var _home_cell: Vector2i
var _patrol_target := UNKNOWN_CELL
var _route_index := 0
var _pause_turns := 0
var _search_turns_left := 0
var _scan_index := 0
var _random := RandomNumberGenerator.new()


func _ready() -> void:
	_random.randomize()


func place_at(destination: Vector2i) -> void:
	super.place_at(destination)
	_home_cell = destination
	_patrol_target = UNKNOWN_CELL
	_route_index = 0
	_pause_turns = 0
	_search_turns_left = 0
	_scan_index = 0
	last_known_cell = UNKNOWN_CELL
	next_patrol_cell = destination
	_set_state(State.PATROL, true)


func prepare(board: GridBoard) -> void:
	_board = board
	if state != State.PATROL:
		return
	if _patrol_target == UNKNOWN_CELL:
		_patrol_target = _pick_patrol_target(board)
	if _patrol_target == UNKNOWN_CELL:
		return
	var step := board.next_step(cell, _patrol_target)
	if step != cell:
		next_patrol_cell = step
		face(step - cell)


func take_turn(
	target: Vector2i,
	board: GridBoard,
	player_moved := true,
	player_facing := Vector2i.ZERO,
	player_hidden := false
) -> void:
	_board = board

	if not player_hidden and sees(target, board):
		last_known_cell = target
		_set_state(State.CHASE)
		var chase_target := _choose_chase_target(
			target, board, player_facing if player_moved else Vector2i.ZERO
		)
		_chase_step(chase_target, target, board)
		return

	if not player_hidden and hears(target, player_moved):
		last_known_cell = target
		_set_state(State.INVESTIGATE)

	match state:
		State.CHASE:
			_set_state(State.INVESTIGATE)
			_investigate_step(board)
		State.INVESTIGATE:
			_investigate_step(board)
		State.SEARCH:
			_search_step(board)
		State.RETURN:
			_return_step(board)
		_:
			_patrol_step(board)


func sees(target: Vector2i, board: GridBoard) -> bool:
	var offset := target - cell
	if offset == Vector2i.ZERO:
		return true

	var distance := maxi(absi(offset.x), absi(offset.y))
	if distance > sight_range and distance > 1:
		return false
	if not board.has_clear_sight(cell, target):
		return false
	if distance <= 1:
		return true

	var half_fov := deg_to_rad(field_of_view_degrees) * 0.5
	var facing_angle := Vector2(facing).angle()
	var target_angle := Vector2(offset).angle()
	return absf(angle_difference(facing_angle, target_angle)) <= half_fov


func hears(target: Vector2i, player_moved: bool) -> bool:
	if not player_moved or hearing_range <= 0:
		return false
	var offset := target - cell
	return maxi(absi(offset.x), absi(offset.y)) <= hearing_range


func is_alerted() -> bool:
	return state == State.INVESTIGATE or state == State.CHASE or state == State.SEARCH


func get_state_name() -> String:
	match state:
		State.PATROL:
			return "патрулирует"
		State.INVESTIGATE:
			return "насторожился"
		State.CHASE:
			return "преследует"
		State.SEARCH:
			return "ищет"
		State.RETURN:
			return "возвращается"
	return "неизвестно"


func _choose_chase_target(
	target: Vector2i,
	board: GridBoard,
	player_facing: Vector2i
) -> Vector2i:
	if player_facing == Vector2i.ZERO:
		return target
	if maxi(absi(target.x - cell.x), absi(target.y - cell.y)) <= 1:
		return target

	var direct_steps := board.path_length(cell, target)
	if direct_steps < 0:
		return target

	var best_target := target
	var best_score := direct_steps
	var forward := player_facing
	var side := Vector2i(forward.y, -forward.x)
	var candidates: Array[Vector2i] = [
		target + forward,
		target + forward * 2,
		target + forward + side,
		target + forward - side,
		target + side,
		target - side,
	]

	for candidate in candidates:
		if candidate == target or candidate == cell:
			continue
		if not board.is_walkable(candidate):
			continue
		var goblin_steps := board.path_length(cell, candidate)
		var player_steps := board.path_length(target, candidate)
		if goblin_steps < 0 or player_steps < 0:
			continue
		var score := goblin_steps - player_steps
		if score < best_score:
			best_score = score
			best_target = candidate

	return best_target


func _chase_step(move_target: Vector2i, player_cell: Vector2i, board: GridBoard) -> void:
	next_patrol_cell = cell
	if move_target == cell:
		return
	var step := board.next_step(cell, move_target)
	if step == cell:
		return
	move_to(step)
	if player_cell != cell:
		face(player_cell - cell)


func _investigate_step(board: GridBoard) -> void:
	next_patrol_cell = cell
	if last_known_cell == UNKNOWN_CELL:
		_set_state(State.RETURN)
		return
	if cell == last_known_cell:
		_begin_search()
		return

	var step := board.next_step(cell, last_known_cell)
	if step == cell:
		_begin_search()
		return

	move_to(step)
	if cell == last_known_cell:
		_begin_search()


func _begin_search() -> void:
	if search_turns <= 0:
		_set_state(State.RETURN)
		return
	_set_state(State.SEARCH)
	_search_turns_left = search_turns
	_scan_next_direction()
	_search_turns_left -= 1


func _search_step(_board: GridBoard) -> void:
	next_patrol_cell = cell
	if _search_turns_left <= 0:
		_set_state(State.RETURN)
		return
	_scan_next_direction()
	_search_turns_left -= 1


func _return_step(board: GridBoard) -> void:
	next_patrol_cell = cell
	if cell == _home_cell:
		_set_state(State.PATROL)
		_patrol_target = UNKNOWN_CELL
		return

	var step := board.next_step(cell, _home_cell)
	if step == cell:
		_set_state(State.PATROL)
		_patrol_target = UNKNOWN_CELL
		return

	move_to(step)
	if cell == _home_cell:
		_set_state(State.PATROL)
		_patrol_target = UNKNOWN_CELL


func _patrol_step(board: GridBoard) -> void:
	if _pause_turns > 0:
		_pause_turns -= 1
		next_patrol_cell = cell
		_scan_next_direction()
		return

	if _patrol_target == UNKNOWN_CELL:
		_patrol_target = _pick_patrol_target(board)
		if _patrol_target == UNKNOWN_CELL:
			_scan_next_direction()
			return

	if cell == _patrol_target:
		_patrol_target = UNKNOWN_CELL
		_pause_turns = patrol_pause_turns
		next_patrol_cell = cell
		_scan_next_direction()
		return

	var step := board.next_step(cell, _patrol_target)
	if step == cell:
		_patrol_target = UNKNOWN_CELL
		next_patrol_cell = cell
		_scan_next_direction()
		return

	move_to(step)
	if cell == _patrol_target:
		_patrol_target = UNKNOWN_CELL
		_pause_turns = patrol_pause_turns
		next_patrol_cell = cell
		_scan_next_direction()
	else:
		next_patrol_cell = board.next_step(cell, _patrol_target)
		if next_patrol_cell != cell:
			face(next_patrol_cell - cell)


func _pick_patrol_target(board: GridBoard) -> Vector2i:
	if not patrol_route.is_empty():
		for _i in range(patrol_route.size()):
			_route_index = (_route_index + 1) % patrol_route.size()
			var waypoint := patrol_route[_route_index]
			if waypoint != cell and board.is_walkable(waypoint):
				return waypoint
		return UNKNOWN_CELL

	var area := patrol_zone
	if area.size.x <= 0 or area.size.y <= 0:
		area = board.bounds
	var candidates := board.walkable_cells_in(area)
	var far_candidates: Array[Vector2i] = []
	for candidate in candidates:
		if candidate == cell:
			continue
		if maxi(absi(candidate.x - cell.x), absi(candidate.y - cell.y)) >= 3:
			far_candidates.append(candidate)
	if far_candidates.is_empty():
		far_candidates = candidates
	if far_candidates.is_empty():
		return UNKNOWN_CELL
	return far_candidates[_random.randi_range(0, far_candidates.size() - 1)]


func _scan_next_direction() -> void:
	var direction: Vector2i = SCAN_DIRECTIONS[_scan_index % SCAN_DIRECTIONS.size()]
	_scan_index += 1
	face(direction)


func _set_state(new_state: int, force := false) -> void:
	if state == new_state and not force:
		return
	state = new_state
	state_changed.emit(state)
	queue_redraw()


func _draw() -> void:
	_draw_vision()
	super._draw()
	if state == State.CHASE:
		draw_rect(BODY_RECT.grow(1), Color("#ff7474"), false, 2.0)
	elif state == State.INVESTIGATE or state == State.SEARCH:
		draw_rect(BODY_RECT.grow(1), Color("#ffd166"), false, 2.0)

	if state == State.PATROL and patrol_route.is_empty() and next_patrol_cell != cell:
		var forward := Vector2(next_patrol_cell - cell)
		var side := forward.orthogonal()
		var arrow := PackedVector2Array([
			-forward * 5 + side * 7, forward * 7, -forward * 5 - side * 7
		])
		draw_polyline(arrow, Color("#111219"), 2.5, true)

	_draw_state_mark()


func _draw_vision() -> void:
	if _board == null:
		return

	var color := Color(1.0, 0.8, 0.35, 0.08)
	if state == State.INVESTIGATE or state == State.SEARCH:
		color = Color(1.0, 0.55, 0.2, 0.12)
	elif state == State.CHASE:
		color = Color(1.0, 0.25, 0.2, 0.16)

	for y in range(cell.y - sight_range, cell.y + sight_range + 1):
		for x in range(cell.x - sight_range, cell.x + sight_range + 1):
			var target := Vector2i(x, y)
			if target == cell or not sees(target, _board):
				continue
			var tile_rect := Rect2(
				Vector2(target - cell) * float(GridBoard.TILE_SIZE)
					- Vector2.ONE * (GridBoard.TILE_SIZE * 0.5),
				Vector2.ONE * GridBoard.TILE_SIZE
			)
			draw_rect(tile_rect, color)


func _draw_state_mark() -> void:
	var mark := ""
	var color := Color.WHITE
	if state == State.CHASE:
		mark = "!"
		color = Color("#ff7474")
	elif state == State.INVESTIGATE or state == State.SEARCH:
		mark = "?"
		color = Color("#ffd166")
	if mark.is_empty():
		return
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(-5, -23), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, color)
