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
const GOBLIN_ANIMATIONS := {
	"idle_down": [preload("res://assets/characters/goblin/front_idle.png")],
	"walk_down": [
		preload("res://assets/characters/goblin/front_walk_a.png"),
		preload("res://assets/characters/goblin/front_walk_b.png"),
	],
	"idle_left": [preload("res://assets/characters/goblin/side_idle_left.png")],
	"walk_left": [
		preload("res://assets/characters/goblin/side_walk_left.png"),
		preload("res://assets/characters/goblin/side_idle_left.png"),
	],
	"idle_right": [preload("res://assets/characters/goblin/side_idle_right.png")],
	"walk_right": [
		preload("res://assets/characters/goblin/side_walk_right.png"),
		preload("res://assets/characters/goblin/side_idle_right.png"),
	],
	"idle_up": [preload("res://assets/characters/goblin/back_idle.png")],
	"walk_up": [
		preload("res://assets/characters/goblin/back_walk_a.png"),
		preload("res://assets/characters/goblin/back_walk_b.png"),
	],
}

@export var patrol_zone: Rect2i
## Optional fixed patrol points in grid cells. When empty, targets are picked
## randomly from patrol_zone.
@export var patrol_route: Array[Vector2i] = []
@export_range(1, 12) var sight_range := 3
@export_range(0.0, 1.0, 0.05) var random_chase_chance := 0.0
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
var _blocked_turns := 0
## Часовой с заданным направлением: не крутится, смотрит только сюда.
var fixed_facing := Vector2i.ZERO
## Сколько ещё ходов гоблин сидит в паутине (попадает только в погоне).
var web_turns := 0
var _pause_turns := 0
var _search_turns_left := 0
var _scan_index := 0
var _random := RandomNumberGenerator.new()
var _sprite: AnimatedSprite2D
var _spotted := false


func _ready() -> void:
	_random.randomize()
	body_texture = null
	body_color = Color.TRANSPARENT
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "AnimatedSprite"
	_sprite.scale = Vector2.ONE * 0.16
	_sprite.position = Vector2(0, -2)
	var frames := SpriteFrames.new()
	for animation_name in GOBLIN_ANIMATIONS:
		frames.add_animation(animation_name)
		frames.set_animation_speed(animation_name, 6.0)
		frames.set_animation_loop(animation_name, animation_name.begins_with("walk_"))
		for texture in GOBLIN_ANIMATIONS[animation_name]:
			frames.add_frame(animation_name, texture)
	_sprite.sprite_frames = frames
	var outline := ShaderMaterial.new()
	outline.shader = preload("res://gameplay/sprite_outline.gdshader")
	_sprite.material = outline
	add_child(_sprite)


func _process(_delta: float) -> void:
	if _sprite == null:
		return
	var direction_name := "down"
	if facing == Vector2i.UP:
		direction_name = "up"
	elif facing == Vector2i.LEFT:
		direction_name = "left"
	elif facing == Vector2i.RIGHT:
		direction_name = "right"
	var remaining := position.distance_to(GridBoard.center_of(cell))
	var moving := remaining > 0.1
	var animation_name := ("walk_" if moving else "idle_") + direction_name
	if _sprite.animation != animation_name:
		_sprite.play(animation_name)
	# Little waddle-hop while walking, matching the player's movement feel.
	var hop := sin((1.0 - clampf(remaining / GridBoard.TILE_SIZE, 0.0, 1.0)) * PI) if moving else 0.0
	_sprite.position.y = -2.0 - hop * 2.5
	_sprite.rotation = sin(Time.get_ticks_msec() * 0.012) * 0.06 * hop


func place_at(destination: Vector2i) -> void:
	super.place_at(destination)
	_home_cell = destination
	_patrol_target = UNKNOWN_CELL
	# The next patrol target must be the first waypoint. The map editor may
	# include the goblin's start cell in the route, while hand-authored scenes
	# usually do not, so begin before index 0 and let the picker advance once.
	_route_index = -1
	_pause_turns = 0
	_search_turns_left = 0
	_scan_index = 0
	web_turns = 0
	last_known_cell = UNKNOWN_CELL
	next_patrol_cell = destination
	_set_state(State.PATROL, true)


## Баланс обзора: часовой с фиксированным взглядом видит на 1 дальше,
## крутящийся часовой — обычно, ходячий — на 1 ближе.
func apply_sight_balance(base := 3) -> void:
	if fixed_facing != Vector2i.ZERO:
		sight_range = base + 1
	elif patrol_route.size() == 1:
		sight_range = base
	else:
		sight_range = base - 1


func prepare(board: GridBoard) -> void:
	_board = board
	if state != State.PATROL:
		return
	if _patrol_target == UNKNOWN_CELL:
		_patrol_target = _pick_patrol_target(board)
	if _patrol_target == UNKNOWN_CELL:
		return
	var step := _patrol_next_step(board, _patrol_target)
	if step != cell:
		next_patrol_cell = step
		face(step - cell)


func take_turn(
	target: Vector2i,
	board: GridBoard,
	player_moved := true,
	_player_facing := Vector2i.ZERO,
	player_hidden := false
) -> void:
	_board = board

	if web_turns > 0:
		# Застрял в паутине: рвёт её, но с места пока не сходит.
		web_turns -= 1
		next_patrol_cell = cell
		if not player_hidden and sees(target, board):
			last_known_cell = target
		if web_turns == 0:
			board.mark_mire_torn(cell)
		return

	if not player_hidden and sees(target, board):
		last_known_cell = target
		var distance := maxi(absi(target.x - cell.x), absi(target.y - cell.y))
		# Заметил издалека: один ход стоит и вглядывается («?»). Если герой
		# всё ещё на виду на следующий ход — погоня («!»). Вплотную — сразу.
		if state != State.CHASE and distance > 1 and not _spotted:
			_spotted = true
			_set_state(State.INVESTIGATE)
			next_patrol_cell = cell
			if absi(target.x - cell.x) >= absi(target.y - cell.y):
				face(Vector2i(signi(target.x - cell.x), 0))
			else:
				face(Vector2i(0, signi(target.y - cell.y)))
			return
		_spotted = false
		_set_state(State.CHASE)
		if _random.randf() < random_chase_chance and _random_chase_step(target, board):
			return
		_chase_step(target, target, board)
		return
	_spotted = false

	if not player_hidden and hears(target, player_moved, board):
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


func hears(target: Vector2i, player_moved: bool, board: GridBoard) -> bool:
	if not player_moved or hearing_range <= 0:
		return false
	# A cardinal path cannot be shorter than Manhattan distance.
	if absi(target.x - cell.x) + absi(target.y - cell.y) > hearing_range:
		return false
	var distance := board.path_length(cell, target)
	return distance >= 0 and distance <= hearing_range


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


func _random_chase_step(player_cell: Vector2i, board: GridBoard) -> bool:
	var options: Array[Vector2i] = []
	for offset in SCAN_DIRECTIONS:
		var destination := cell + offset
		if destination != player_cell and board.is_walkable(destination):
			options.append(destination)
	if options.is_empty():
		return false
	var destination := options[_random.randi_range(0, options.size() - 1)]
	next_patrol_cell = destination
	face(destination - cell)
	move_to(destination)
	return true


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
	if cell in board.mire and cell not in board.torn_mire:
		web_turns = 1
		_pop_mark("✱", Color("#e8e2ff"))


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


## Переводит гоблина на другой маршрут патруля (например, после тревоги).
func set_patrol_route(points: Array[Vector2i]) -> void:
	patrol_route = points
	_patrol_target = UNKNOWN_CELL
	_route_index = -1
	_pause_turns = 0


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

	var path := _patrol_path(board, _patrol_target)
	if path.size() < 2:
		# По маршруту не перескакиваем точку, если проход занят другим
		# гоблином: ждём, пока освободится.
		# Если точка закрыта насовсем (дверь), через 3 хода идём к следующей.
		if not patrol_route.is_empty() and _blocked_turns < 3:
			_blocked_turns += 1
			next_patrol_cell = cell
			return
		_blocked_turns = 0
		_patrol_target = UNKNOWN_CELL
		next_patrol_cell = cell
		_scan_next_direction()
		return

	_blocked_turns = 0
	move_to(path[1])
	if cell == _patrol_target:
		_patrol_target = UNKNOWN_CELL
		_pause_turns = patrol_pause_turns
		next_patrol_cell = cell
		_scan_next_direction()
	else:
		# The same path already knows the following cell, so facing the arrow
		# does not need a second A* query.
		next_patrol_cell = path[2] if path.size() >= 3 else cell
		if next_patrol_cell != cell:
			face(next_patrol_cell - cell)


func _patrol_path(board: GridBoard, target: Vector2i) -> Array[Vector2i]:
	if patrol_route.is_empty():
		return board.random_patrol_path(cell, target)
	return board.next_path(cell, target)


func _patrol_next_step(board: GridBoard, target: Vector2i) -> Vector2i:
	var path := _patrol_path(board, target)
	return path[1] if path.size() >= 2 else cell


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
	var reachable := board.patrol_topology_reachable(cell)
	if reachable.is_empty():
		return UNKNOWN_CELL
	# The full map is the common case and can be sampled in O(1) instead of
	# scanning thousands of cells several times per goblin.
	if area == board.bounds:
		return _pick_full_map_target(board, reachable)
	var candidates: Array[Vector2i] = []
	var far_candidates: Array[Vector2i] = []
	for candidate in reachable:
		if not area.has_point(candidate) or board.is_occupied(candidate):
			continue
		candidates.append(candidate)
		if maxi(absi(candidate.x - cell.x), absi(candidate.y - cell.y)) >= 3:
			far_candidates.append(candidate)
	var far_has_normal := false
	var any_has_normal := false
	for candidate in candidates:
		if candidate not in board.patrol_avoid:
			any_has_normal = true
	for candidate in far_candidates:
		if candidate not in board.patrol_avoid:
			far_has_normal = true
	var choices := far_candidates if not far_candidates.is_empty() and (far_has_normal or not any_has_normal) else candidates
	if choices.is_empty():
		return UNKNOWN_CELL
	# Avoid cells remain possible targets, but are chosen eight times less often.
	var total_weight := 0
	for candidate in choices:
		total_weight += 1 if candidate in board.patrol_avoid else 8
	var draw := _random.randi_range(1, total_weight)
	for candidate in choices:
		draw -= 1 if candidate in board.patrol_avoid else 8
		if draw <= 0:
			return candidate
	return UNKNOWN_CELL


func _pick_full_map_target(board: GridBoard, reachable: Array[Vector2i]) -> Vector2i:
	var fallback := UNKNOWN_CELL
	var attempts := mini(reachable.size(), 24)
	for _i in range(attempts):
		var candidate: Vector2i = reachable[_random.randi_range(0, reachable.size() - 1)]
		if board.is_occupied(candidate):
			continue
		if fallback == UNKNOWN_CELL:
			fallback = candidate
		# Prefer targets at least three cells away, matching the old scan.
		if maxi(absi(candidate.x - cell.x), absi(candidate.y - cell.y)) < 3:
			continue
		# Avoid cells stay possible, but roughly eight times rarer.
		if candidate in board.patrol_avoid and _random.randf() > 0.125:
			continue
		return candidate
	return fallback


func _scan_next_direction() -> void:
	if fixed_facing != Vector2i.ZERO:
		face(fixed_facing)
		return
	# Смотрим только туда, где есть свободная клетка: в углу не пялимся в стену.
	for _i in range(SCAN_DIRECTIONS.size()):
		var direction: Vector2i = SCAN_DIRECTIONS[_scan_index % SCAN_DIRECTIONS.size()]
		_scan_index += 1
		if _board == null or _board.is_walkable(cell + direction):
			face(direction)
			return


func _set_state(new_state: int, force := false) -> void:
	if state == new_state and not force:
		return
	var was_alerted := is_alerted()
	state = new_state
	state_changed.emit(state)
	if not force and is_inside_tree():
		if state == State.CHASE:
			_pop_mark("!", Color("#ff5c5c"))
		elif is_alerted() and not was_alerted:
			_pop_mark("?", Color("#ffd166"))
	queue_redraw()


## Comic-style "!"/"?" that pops above the goblin's head when it notices you.
func _pop_mark(text: String, color: Color) -> void:
	var mark := Label.new()
	mark.text = text
	mark.z_index = 25
	mark.add_theme_font_size_override("font_size", 16)
	mark.add_theme_color_override("font_color", color)
	mark.add_theme_color_override("font_outline_color", Color(0.12, 0.04, 0.08))
	mark.add_theme_constant_override("outline_size", 5)
	mark.size = Vector2(20, 20)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.position = Vector2(-10, -34)
	mark.pivot_offset = Vector2(10, 18)
	mark.scale = Vector2(0.2, 0.2)
	add_child(mark)
	var tween := mark.create_tween()
	tween.tween_property(mark, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.55)
	tween.tween_property(mark, "modulate:a", 0.0, 0.25)
	tween.tween_callback(mark.queue_free)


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
	# On crowded stress maps most cones are off-screen. Skip their per-cell
	# sight checks and draw calls entirely.
	var canvas_scale := maxf(get_global_transform_with_canvas().get_scale().x, 1.0)
	var margin := float(sight_range * GridBoard.TILE_SIZE) * canvas_scale
	var screen_origin := get_global_transform_with_canvas().origin
	if not get_viewport_rect().grow(margin).has_point(screen_origin):
		return

	var color := Color(1.0, 0.86, 0.45, 0.2)
	if state == State.INVESTIGATE or state == State.SEARCH:
		color = Color(1.0, 0.6, 0.25, 0.26)
	elif state == State.CHASE:
		color = Color(1.0, 0.3, 0.25, 0.32)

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
			# Inner rim keeps the zone readable on the dark wooden floor.
			draw_rect(tile_rect.grow(-1.5), Color(color, color.a * 1.6), false, 1.0)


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
