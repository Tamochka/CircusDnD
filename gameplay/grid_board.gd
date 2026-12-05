class_name GridBoard
extends Node2D

const DoorArt = preload("res://gameplay/door_art.gd")
const ExitArt = preload("res://gameplay/exit_art.gd")
const WALL_AUTOTILE := preload("res://assets/world/wall_autotile.png")
const TILE_SIZE := 32
const WORLD_ATLAS := preload("res://assets/world/common_atlas.png")
const FLOOR_TILE := preload("res://assets/world/floor_wood_0.png")
## Wooden parquet variants (art_sources/floor/gen_floor.py), picked per cell so
## the floor doesn't read as one repeated stamp.
const FLOOR_TILES: Array[Texture2D] = [
	preload("res://assets/world/floor_wood_0.png"),
	preload("res://assets/world/floor_wood_1.png"),
	preload("res://assets/world/floor_wood_2.png"),
	preload("res://assets/world/floor_wood_3.png"),
]
const ATLAS_CELL := 256
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const VENT_COLOR := Color("#66c6d6")
const MechanismArt = preload("res://gameplay/mechanism_art.gd")
const WALL_TILE_SIZE := 256
const WALL_MASK_CELLS := {
	0: Vector2i(0, 0),
	10: Vector2i(1, 0),
	5: Vector2i(2, 0),
	15: Vector2i(3, 0),
	4: Vector2i(0, 1),
	1: Vector2i(1, 1),
	2: Vector2i(2, 1),
	8: Vector2i(3, 1),
	6: Vector2i(0, 2),
	3: Vector2i(2, 2),
	12: Vector2i(1, 2),
	9: Vector2i(3, 2),
	14: Vector2i(0, 3),
	7: Vector2i(1, 3),
	13: Vector2i(2, 3),
	11: Vector2i(3, 3),
}

@export_multiline var layout: String
@export var item_texture: Texture2D
@export var button_links: Array[Dictionary] = []
@export var plate_links: Array[Dictionary] = []
@export var vent_links: Array[Dictionary] = []
@export var vent_links_configured := false
@export var portal_switch_links: Array[Dictionary] = []
@export var goblin_routes: Array[Dictionary] = []
@export var patrol_avoid: Array[Vector2i] = []
@export var patrol_forbidden: Array[Vector2i] = []
@export var dragon_route: Array[Vector2i] = []
@export var dragon_spawn_point := Vector2i(-1, -1)
@export_range(0.0, 1.0, 0.01) var dragon_spawn_chance := 0.1
@export var events: Array[Dictionary] = []
@export var logic_scripts: Array[Dictionary] = []
@export var npc_type := ""
## Текстуры стен, по ряду клеток вправо от "cell":
## панорама {"texture", "cell", "span"?} или модульная {"left", "middle", "right", "cell", "span"}.
@export var wall_decor: Array[Dictionary] = []
## Floor blocks of a given wood: {"rect": Rect2i(x, y, w, h), "style": "oak"}.
## Styles are folders of assets/world/floors/<style>_0..3.png
## (warm, oak, ash, cherry, walnut, wenge). Later entries win on overlap.
@export var floor_zones: Array[Dictionary] = []

static var _floor_sets: Dictionary = {}

var bounds: Rect2i
var player_start: Vector2i
var goblin_starts: Array[Vector2i] = []
var hideout_cells: Array[Vector2i] = []
var switch_cells: Array[Vector2i] = []
var npc_cell := Vector2i(-1, -1)
var npc_cells: Array[Vector2i] = []
var exit_cell := Vector2i(-1, -1)
var exit_open := false
var doors: Array[Vector2i] = []
var buttons: Array[Vector2i] = []
var plates: Array[Vector2i] = []
var pressed_plates: Array[Vector2i] = []:
	set(value):
		if pressed_plates != value:
			pressed_plates = value
			queue_redraw()
var mire: Array[Vector2i] = []
var torn_mire: Array[Vector2i] = []
var vents: Array[Vector2i] = []
var items: Array[Vector2i] = []
## Секретные рычаги кампании (символ L). Твёрдые, дёргаются действием.
var levers: Array[Vector2i] = []
var pulled_levers: Array[Vector2i] = []
## Гнёзда под вентиль (O): глухие клетки, в которые вкручивают найденный вентиль.
var sockets: Array[Vector2i] = []
var fitted_sockets: Array[Vector2i] = []
## Ящики (C): толкаются, загораживают обзор, жмут плиты, засыпают ямы.
var crates: Array[Vector2i] = []
## Люки (Z): по ним проходят один раз, потом они проваливаются в яму.
var trapdoors: Array[Vector2i] = []
var pits: Array[Vector2i] = []
## Ямы, засыпанные ящиком: по ним снова ходят.
var filled_pits: Array[Vector2i] = []
## Ящики в полёте (анимация): их клетка пока не рисуется.
var _animating := {}
## Рычаги, дёрнутые в верном порядке, см. sequence_links.
var lit_buttons: Array[Vector2i] = []
## Ход для дверей-метрономов (выставляет уровень).
var metronome_turn := 0
## Дверь-метроном: {"door": Vector2i, "period": 3, "offset": 0} — открыта
## period ходов, закрыта period ходов.
@export var metronome_links: Array[Dictionary] = []
## Рычаги по порядку: {"levers": [Vector2i, ...], "door": Vector2i}. Ошибка — все
## рычаги возвращаются назад.
@export var sequence_links: Array[Dictionary] = []
## Вентиль → дверь: {"socket": Vector2i, "door": Vector2i}. Вставил вентиль
## в гнездо O и прокрутил — дверь открылась. Гнёзда без связи открывают выход.
@export var socket_links: Array[Dictionary] = []
var dragon_start := Vector2i(-1, -1)
var door_styles: Dictionary[Vector2i, String] = {}
var open_doors: Array[Vector2i] = []
var dragon_cells: Array[Vector2i] = []

var _rows: PackedStringArray
var _paths := AStarGrid2D.new()
var _occupied_cells: Array[Vector2i] = []
var _occupied_lookup: Dictionary = {}
## Bumped whenever walkability changes so actors can cache board-dependent work.
var state_version := 0
var _patrol_components: Dictionary = {}
var _patrol_topology: Dictionary = {}
var _cached_patrol_forbidden: Array[Vector2i] = []
var _cached_topology_forbidden: Array[Vector2i] = []
var _blocked_static := PackedByteArray()
var _blocked_dynamic := PackedByteArray()
var _patrol_paths: AStarGrid2D
var _path_avoid: Array[Vector2i] = []
var _path_forbidden: Array[Vector2i] = []
var _button_press_cell := Vector2i(-1, -1)
var _button_press_progress := 0.0
var _button_tween: Tween


func _ready() -> void:
	_rows = layout.replace("\r\n", "\n").strip_edges().split("\n", false)
	if _rows.is_empty() or _rows[0].is_empty():
		_fail_layout("Grid layout must contain at least one non-empty row.")
		return
	for row in _rows:
		if row.length() != _rows[0].length():
			_fail_layout("Grid rows must have the same width.")
			return
	bounds = Rect2i(Vector2i.ZERO, Vector2i(_rows[0].length(), _rows.size()))
	_paths.region = bounds
	_paths.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_paths.update()
	for y in range(bounds.size.y):
		for x in range(bounds.size.x):
			var cell := Vector2i(x, y)
			var symbol := _rows[y][x]
			if DoorArt.is_door(symbol):
				doors.append(cell)
				door_styles[cell] = DoorArt.CLOSED.keys().pick_random() if symbol == DoorArt.RANDOM else symbol
				_paths.set_point_solid(cell)
				continue
			match symbol:
				"#":
					_paths.set_point_solid(cell)
				"P":
					player_start = cell
				"E":
					exit_cell = cell
				"G":
					goblin_starts.append(cell)
				"H":
					hideout_cells.append(cell)
					_paths.set_point_solid(cell)
				"S":
					switch_cells.append(cell)
					_paths.set_point_solid(cell)
				"N":
					npc_cells.append(cell)
					if npc_cell == Vector2i(-1, -1):
						npc_cell = cell
					_paths.set_point_solid(cell)
				"D":
					dragon_start = cell
				"F":
					dragon_spawn_point = cell
				"B":
					buttons.append(cell)
					_paths.set_point_solid(cell)
				"L":
					# Рычаг, подключённый к порталу, работает как переключатель.
					if portal_switch_links.any(func(link): return link.get("switch") == cell):
						switch_cells.append(cell)
					else:
						levers.append(cell)
					_paths.set_point_solid(cell)
				"O":
					sockets.append(cell)
					_paths.set_point_solid(cell)
				"C":
					crates.append(cell)
					_paths.set_point_solid(cell)
				"Z":
					trapdoors.append(cell)
				"T":
					plates.append(cell)
				"M":
					mire.append(cell)
				"V":
					vents.append(cell)
				"I":
					items.append(cell)
	# Topology masks describe the static map plus dynamic blockers (doors,
	# dragon) but deliberately ignore actor occupancy. Patrol target picking
	# reuses this cache instead of rebuilding a full BFS after every step.
	var cell_count := bounds.size.x * bounds.size.y
	_blocked_static.resize(cell_count)
	_blocked_dynamic.resize(cell_count)
	for y in range(bounds.size.y):
		for x in range(bounds.size.x):
			var index := y * bounds.size.x + x
			var tile := _rows[y][x]
			if tile == "#" or tile == "H" or tile == "S" or tile == "N" or tile == "B" or tile == "L" or tile == "O":
				_blocked_static[index] = 1
			elif tile == "C":
				_blocked_dynamic[index] = 1
			elif DoorArt.is_door(tile):
				_blocked_dynamic[index] = 1
	for error in validate_configuration():
		push_error("GridBoard: " + error)
	queue_redraw()


func _fail_layout(message: String) -> void:
	push_error(message)
	_rows = PackedStringArray()
	bounds = Rect2i()


func validate_configuration() -> PackedStringArray:
	var errors := PackedStringArray()
	for index in range(button_links.size()):
		var link: Dictionary = button_links[index]
		var button := _vector_field(link, "button")
		var door := _vector_field(link, "door")
		if button not in buttons:
			errors.append("button_links[%d] points to a non-button cell." % index)
		if door_chain(door).is_empty():
			errors.append("button_links[%d] points to a non-door cell." % index)

	for index in range(plate_links.size()):
		var link: Dictionary = plate_links[index]
		if _vector_field(link, "plate") not in plates:
			errors.append("plate_links[%d] points to a non-plate cell." % index)
		if door_chain(_vector_field(link, "door")).is_empty():
			errors.append("plate_links[%d] points to a non-door cell." % index)

	var portal_connections: Dictionary = {}
	for index in range(vent_links.size()):
		var link: Dictionary = vent_links[index]
		var first := _vector_field(link, "first")
		var second := _vector_field(link, "second")
		if first not in vents or second not in vents or first == second:
			errors.append("vent_links[%d] must connect two different vent cells." % index)
			continue
		portal_connections[first] = int(portal_connections.get(first, 0)) + 1
		portal_connections[second] = int(portal_connections.get(second, 0)) + 1
	for portal in portal_connections:
		if portal_connections[portal] > 2:
			errors.append("portal %s cannot have more than two endpoints." % portal)
	for index in range(portal_switch_links.size()):
		var link: Dictionary = portal_switch_links[index]
		var portal := _vector_field(link, "portal")
		var switch_cell := _vector_field(link, "switch")
		if portal not in vents:
			errors.append("portal_switch_links[%d] points to a non-portal cell." % index)
		if switch_cell not in switch_cells:
			errors.append("portal_switch_links[%d] points to a non-switch cell." % index)

	for index in range(goblin_routes.size()):
		var route: Dictionary = goblin_routes[index]
		var start := _vector_field(route, "start")
		if start not in goblin_starts:
			errors.append("goblin_routes[%d] has no matching goblin start." % index)
		for key in ["points", "return_points"]:
			for point in route.get(key, []):
				if not point is Vector2i or not bounds.has_point(point) or is_wall(point):
					errors.append("goblin_routes[%d] contains an invalid waypoint." % index)
	if dragon_spawn_chance < 0.0 or dragon_spawn_chance > 1.0:
		errors.append("dragon_spawn_chance must be between 0 and 1.")
	if not dragon_route.is_empty() and dragon_start == Vector2i(-1, -1) and dragon_spawn_point == Vector2i(-1, -1):
		errors.append("dragon_route requires a D or F start cell.")
	for index in range(dragon_route.size()):
		if not _dragon_origin_is_clear(dragon_route[index]):
			errors.append("dragon_route[%d] does not have a free 2×2 footprint." % index)

	for index in range(events.size()):
		var event: Dictionary = events[index]
		var trigger := str(event.get("trigger", ""))
		var action := str(event.get("action", ""))
		var source := _vector_field(event, "source")
		var target := _vector_field(event, "target")
		if trigger not in ["item_picked", "door_opened"]:
			errors.append("events[%d] has an unknown trigger." % index)
		if action not in ["spawn_item", "open_doors"]:
			errors.append("events[%d] has an unknown action." % index)
		if not bounds.has_point(source) or not bounds.has_point(target):
			errors.append("events[%d] points outside the map." % index)
		elif action == "open_doors" and door_chain(target).is_empty():
			errors.append("events[%d] tries to open a non-door cell." % index)

	for index in range(logic_scripts.size()):
		var script: Dictionary = logic_scripts[index]
		if str(script.get("trigger", "")) not in ["turn", "item_picked", "door_opened"]:
			errors.append("logic_scripts[%d] has an unknown trigger." % index)
		var stack: Array[String] = []
		for block in script.get("blocks", []):
			var block_type := str(block.get("type", ""))
			if block_type in ["if", "while"]:
				stack.append(block_type)
			elif block_type == "end":
				if stack.is_empty():
					errors.append("logic_scripts[%d] has an extra end." % index)
				else:
					stack.pop_back()
			elif block_type == "else":
				if stack.is_empty() or stack.back() != "if":
					errors.append("logic_scripts[%d] has an else outside an if." % index)
			elif block_type != "action":
				errors.append("logic_scripts[%d] has an unknown block." % index)
		if not stack.is_empty():
			errors.append("logic_scripts[%d] has an unclosed block." % index)

	return errors


func _dragon_origin_is_clear(origin: Vector2i) -> bool:
	for offset in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
		var point: Vector2i = origin + offset
		if not bounds.has_point(point) or is_wall(point):
			return false
	return true


func _vector_field(data: Dictionary, key: String) -> Vector2i:
	var value = data.get(key, Vector2i(-1, -1))
	return value if value is Vector2i else Vector2i(-1, -1)


static func center_of(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * TILE_SIZE


func is_wall(cell: Vector2i) -> bool:
	return not bounds.has_point(cell) or _rows[cell.y][cell.x] == "#" or (cell in doors and cell not in open_doors) or cell in crates


func is_walkable(cell: Vector2i) -> bool:
	return bounds.has_point(cell) and not _paths.is_point_solid(cell)


func _set_dynamic_block(cell: Vector2i, blocked: bool) -> void:
	if not bounds.has_point(cell):
		return
	_blocked_dynamic[cell.y * bounds.size.x + cell.x] = 1 if blocked else 0


## Walkability without actor occupancy. Used by the cached patrol topology so
## transient actor positions do not force a full BFS rebuild.
func _is_topology_walkable(cell: Vector2i) -> bool:
	if not bounds.has_point(cell):
		return false
	var index := cell.y * bounds.size.x + cell.x
	return _blocked_static[index] == 0 and _blocked_dynamic[index] == 0


func door_chain(start: Vector2i) -> Array[Vector2i]:
	var chain: Array[Vector2i] = []
	if start not in doors:
		return chain
	var pending: Array[Vector2i] = [start]
	while not pending.is_empty():
		var current := pending.pop_back() as Vector2i
		if current in chain:
			continue
		chain.append(current)
		for direction in DIRECTIONS:
			var neighbor := current + direction
			if neighbor in doors and neighbor not in chain:
				pending.append(neighbor)
	return chain


func vent_destination(source: Vector2i, switch_states: Dictionary = {}) -> Vector2i:
	if vent_links_configured:
		return preload("res://gameplay/portal_router.gd").destination(source, vent_links, portal_switch_links, switch_states)
	var index := vents.find(source)
	if index < 0:
		return Vector2i(-1, -1)
	var other := index + 1 if index % 2 == 0 else index - 1
	return vents[other] if other < vents.size() else Vector2i(-1, -1)


func set_door_state(cells: Array[Vector2i], open: bool) -> void:
	var changed := false
	for cell in cells:
		var was_open := cell in open_doors
		if was_open == open:
			continue
		if open:
			open_doors.append(cell)
		else:
			open_doors.erase(cell)
		var blocked := not open or cell in dragon_cells
		_paths.set_point_solid(cell, blocked)
		_sync_patrol_cell(cell)
		_set_dynamic_block(cell, blocked)
		changed = true
	if not changed:
		return
	state_version += 1
	_patrol_components.clear()
	_patrol_topology.clear()
	queue_redraw()


func animate_button(cell: Vector2i) -> void:
	if cell not in buttons:
		return
	_button_press_cell = cell
	if _button_tween != null and _button_tween.is_valid():
		_button_tween.kill()
	_set_button_press_progress(0.0)
	_button_tween = create_tween()
	_button_tween.tween_method(_set_button_press_progress, 0.0, 1.0, 0.09)
	_button_tween.tween_method(_set_button_press_progress, 1.0, 0.0, 0.16)
	_button_tween.tween_callback(_clear_button_press)


func _set_button_press_progress(value: float) -> void:
	_button_press_progress = value
	queue_redraw()


func _clear_button_press() -> void:
	_button_press_cell = Vector2i(-1, -1)
	_button_press_progress = 0.0
	queue_redraw()


## Возвращает true, если рычаг дёрнули впервые.
func pull_lever(cell: Vector2i) -> bool:
	if cell not in levers or cell in pulled_levers:
		return false
	pulled_levers.append(cell)
	queue_redraw()
	return true


func mark_mire_torn(cell: Vector2i) -> void:
	if cell not in mire or cell in torn_mire:
		return
	torn_mire.append(cell)
	queue_redraw()


func set_dragon_cells(cells: Array[Vector2i]) -> void:
	var changed := dragon_cells.size() != cells.size()
	for cell in dragon_cells:
		var blocked := cell in doors and cell not in open_doors
		_paths.set_point_solid(cell, blocked)
		_sync_patrol_cell(cell)
		_set_dynamic_block(cell, blocked)
	for cell in cells:
		if cell not in dragon_cells:
			changed = true
		_paths.set_point_solid(cell, true)
		_sync_patrol_cell(cell)
		_set_dynamic_block(cell, true)
	dragon_cells = cells
	if not changed:
		return
	state_version += 1
	_patrol_components.clear()
	_patrol_topology.clear()


func set_occupied_cells(cells: Array[Vector2i]) -> void:
	var wanted := {}
	for cell in cells:
		wanted[cell] = true
	var previous := {}
	for cell in _occupied_cells:
		previous[cell] = true
		if not wanted.has(cell):
			_paths.set_point_solid(cell, false)
			_sync_patrol_cell(cell)
	var next: Array[Vector2i] = []
	for cell in cells:
		if previous.has(cell):
			if cell not in next:
				next.append(cell)
		elif is_walkable(cell):
			_paths.set_point_solid(cell)
			_sync_patrol_cell(cell)
			next.append(cell)
	if next != _occupied_cells:
		state_version += 1
		_patrol_components.clear()
	_occupied_cells = next
	_occupied_lookup.clear()
	for cell in next:
		_occupied_lookup[cell] = true


func release_occupied_cell(cell: Vector2i) -> void:
	if cell in _occupied_cells:
		_occupied_cells.erase(cell)
		_occupied_lookup.erase(cell)
		_paths.set_point_solid(cell, false)
		_sync_patrol_cell(cell)
		state_version += 1
		_patrol_components.clear()


func occupy_cell(cell: Vector2i) -> void:
	if is_walkable(cell):
		_paths.set_point_solid(cell, true)
		_sync_patrol_cell(cell)
		_occupied_cells.append(cell)
		_occupied_lookup[cell] = true
		state_version += 1
		_patrol_components.clear()


func is_occupied(cell: Vector2i) -> bool:
	return _occupied_lookup.has(cell)


func walkable_cells_in(area: Rect2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var left := maxi(area.position.x, bounds.position.x)
	var top := maxi(area.position.y, bounds.position.y)
	var right := mini(area.end.x, bounds.end.x)
	var bottom := mini(area.end.y, bounds.end.y)
	for y in range(top, bottom):
		for x in range(left, right):
			var cell := Vector2i(x, y)
			if is_walkable(cell):
				result.append(cell)
	return result


func has_clear_sight(from: Vector2i, to: Vector2i) -> bool:
	if is_wall(from) or is_wall(to):
		return false
	var delta := to - from
	var sx := signi(delta.x)
	var sy := signi(delta.y)
	var nx := absi(delta.x)
	var ny := absi(delta.y)
	var ix := 0
	var iy := 0
	var point := from
	while ix < nx or iy < ny:
		var cross_x := (1 + 2 * ix) * ny
		var cross_y := (1 + 2 * iy) * nx
		if cross_x == cross_y:
			# A ray through a corner cannot pass through either adjoining wall.
			if is_wall(point + Vector2i(sx, 0)) or is_wall(point + Vector2i(0, sy)):
				return false
			point += Vector2i(sx, sy)
			ix += 1
			iy += 1
		elif cross_x < cross_y:
			point.x += sx
			ix += 1
		else:
			point.y += sy
			iy += 1
		if is_wall(point):
			return false
	return true


## Reachable patrol cells for random target picking. Actor occupancy is ignored
## so the component can stay cached between turns; occupied cells are filtered
## by the caller instead of fragmenting the whole map.
func patrol_topology_reachable(start: Vector2i) -> Array[Vector2i]:
	if not bounds.has_point(start):
		return []
	if _cached_topology_forbidden != patrol_forbidden:
		_cached_topology_forbidden = patrol_forbidden.duplicate()
		_patrol_topology.clear()
	if _patrol_topology.has(start):
		var cached: Array[Vector2i] = _patrol_topology[start].duplicate()
		cached.erase(start)
		return cached
	var result: Array[Vector2i] = []
	var visited := PackedByteArray()
	visited.resize(bounds.size.x * bounds.size.y)
	visited[start.y * bounds.size.x + start.x] = 1
	var pending: Array[Vector2i] = [start]
	var index := 0
	while index < pending.size():
		var cell := pending[index]
		index += 1
		for direction in DIRECTIONS:
			var next := cell + direction
			if not bounds.has_point(next):
				continue
			var next_index := next.y * bounds.size.x + next.x
			if visited[next_index] == 1:
				continue
			visited[next_index] = 1
			if next in patrol_forbidden or not _is_topology_walkable(next):
				continue
			pending.append(next)
			result.append(next)
	if _is_topology_walkable(start) and start not in patrol_forbidden:
		var component: Array[Vector2i] = result.duplicate()
		component.append(start)
		for cell in component:
			_patrol_topology[cell] = component
	return result


# These rules apply only to unassigned random patrols, not pursuit or authored routes.
func random_patrol_reachable(start: Vector2i) -> Array[Vector2i]:
	if _cached_patrol_forbidden != patrol_forbidden:
		_cached_patrol_forbidden = patrol_forbidden.duplicate()
		_patrol_components.clear()
	if _patrol_components.has(start):
		var cached: Array[Vector2i] = _patrol_components[start].duplicate()
		cached.erase(start)
		return cached
	var result: Array[Vector2i] = []
	var pending: Array[Vector2i] = [start]
	var visited := {start: true}
	var index := 0
	while index < pending.size():
		var cell := pending[index]
		index += 1
		for direction in DIRECTIONS:
			var next := cell + direction
			if visited.has(next) or next in patrol_forbidden or not is_walkable(next):
				continue
			visited[next] = true
			pending.append(next)
			result.append(next)
	# A blocked start can exit into multiple components, so only cache a
	# component when the starting cell itself is walkable.
	if is_walkable(start) and start not in patrol_forbidden:
		var component: Array[Vector2i] = result.duplicate()
		component.append(start)
		for cell in component:
			_patrol_components[cell] = component
	return result


## Full path for one random-patrol move. Returning the path lets the goblin read
## both the next cell and the one after it without a second A* query.
func random_patrol_path(start: Vector2i, target: Vector2i) -> Array[Vector2i]:
	if target in patrol_forbidden or not is_walkable(target):
		return []
	if patrol_avoid.is_empty() and patrol_forbidden.is_empty():
		return _paths.get_id_path(start, target)
	if _patrol_paths == null or _path_avoid != patrol_avoid or _path_forbidden != patrol_forbidden:
		_patrol_paths = AStarGrid2D.new()
		_patrol_paths.region = bounds
		_patrol_paths.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		_patrol_paths.update()
		_path_avoid = patrol_avoid.duplicate()
		_path_forbidden = patrol_forbidden.duplicate()
		for y in range(bounds.position.y, bounds.end.y):
			for x in range(bounds.position.x, bounds.end.x):
				var cell := Vector2i(x, y)
				_sync_patrol_cell(cell)
		for cell in patrol_avoid:
			if bounds.has_point(cell):
				_patrol_paths.set_point_weight_scale(cell, 5.0)
	var start_was_solid := _patrol_paths.is_point_solid(start)
	if start_was_solid:
		_patrol_paths.set_point_solid(start, false)
	var path := _patrol_paths.get_id_path(start, target)
	if start_was_solid:
		_patrol_paths.set_point_solid(start, true)
	return path


func random_patrol_next_step(start: Vector2i, target: Vector2i) -> Vector2i:
	var path := random_patrol_path(start, target)
	return path[1] if path.size() >= 2 else start


func _sync_patrol_cell(cell: Vector2i) -> void:
	if _patrol_paths != null and bounds.has_point(cell):
		_patrol_paths.set_point_solid(cell, cell in _path_forbidden or not is_walkable(cell))


func next_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if not is_walkable(to):
		return []
	return _paths.get_id_path(from, to)


func next_step(from: Vector2i, to: Vector2i) -> Vector2i:
	var path := next_path(from, to)
	return path[1] if path.size() >= 2 else from


func path_length(from: Vector2i, to: Vector2i) -> int:
	if not is_walkable(from) or not is_walkable(to):
		return -1
	var path := _paths.get_id_path(from, to)
	if path.is_empty():
		return -1
	return path.size() - 1


func _wall_region(cell: Vector2i) -> Rect2:
	var mask := 0
	if _is_wall(cell + Vector2i.UP):
		mask |= 1
	if _is_wall(cell + Vector2i.RIGHT):
		mask |= 2
	if _is_wall(cell + Vector2i.DOWN):
		mask |= 4
	if _is_wall(cell + Vector2i.LEFT):
		mask |= 8
	var atlas_cell: Vector2i = WALL_MASK_CELLS.get(mask, Vector2i.ZERO)
	return Rect2(atlas_cell * WALL_TILE_SIZE, Vector2.ONE * WALL_TILE_SIZE)


func _is_wall(cell: Vector2i) -> bool:
	return bounds.has_point(cell) and _rows[cell.y][cell.x] == "#"


func _floor_set_for(cell: Vector2i) -> Array:
	for index in range(floor_zones.size() - 1, -1, -1):
		var zone: Dictionary = floor_zones[index]
		var rect: Rect2i = zone.get("rect", Rect2i())
		if rect.has_point(cell):
			return _floor_set(str(zone.get("style", "")))
	return FLOOR_TILES


static func _floor_set(style: String) -> Array:
	if _floor_sets.has(style):
		return _floor_sets[style]
	var textures: Array = []
	for i in 4:
		var path := "res://assets/world/floors/%s_%d.png" % [style, i]
		if ResourceLoader.exists(path):
			textures.append(load(path))
	if textures.is_empty():
		push_warning("GridBoard: unknown floor style '%s'" % style)
		textures = FLOOR_TILES.duplicate()
	_floor_sets[style] = textures
	return textures


## Поле рисуется кусками CHUNK×CHUNK клеток: один огромный CanvasItem на карте 80×80
## перерисовывался целиком каждый кадр (~18 FPS), куски вне экрана движок отсекает.
const CHUNK := 16
var _chunks: Array[Node2D] = []
var _decor_layer: Node2D


func _draw() -> void:
	_ensure_chunks()
	for chunk in _chunks:
		chunk.queue_redraw()
	_decor_layer.queue_redraw()


func _ensure_chunks() -> void:
	var wanted := ceili(bounds.size.x / float(CHUNK)) * ceili(bounds.size.y / float(CHUNK))
	if _chunks.size() == wanted and _decor_layer != null:
		return
	for chunk in _chunks:
		chunk.queue_free()
	_chunks.clear()
	for cy in range(0, bounds.size.y, CHUNK):
		for cx in range(0, bounds.size.x, CHUNK):
			var area := Rect2i(cx, cy, mini(CHUNK, bounds.size.x - cx), mini(CHUNK, bounds.size.y - cy))
			var chunk := _BoardLayer.new()
			chunk.draw_callback = _draw_tiles.bind(area)
			chunk.show_behind_parent = true
			add_child(chunk)
			move_child(chunk, 0)
			_chunks.append(chunk)
	if _decor_layer == null:
		_decor_layer = _BoardLayer.new()
		_decor_layer.draw_callback = _draw_decor
		_decor_layer.show_behind_parent = true
		add_child(_decor_layer)
	move_child(_decor_layer, _chunks.size())


class _BoardLayer extends Node2D:
	var draw_callback: Callable

	func _draw() -> void:
		draw_callback.call(self)


func _draw_tiles(canvas: CanvasItem, area: Rect2i) -> void:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var tile := Rect2(Vector2(x, y) * TILE_SIZE, Vector2.ONE * TILE_SIZE)
			var cell := Vector2i(x, y)
			var floor_set := _floor_set_for(cell)
			canvas.draw_texture_rect(floor_set[absi(x * 7 + y * 13 + x * y) % floor_set.size()], tile, false)
			if _rows[y][x] == "#":
				_draw_wall_cell(canvas, cell, tile)
			if cell in crates and not _animating.has(cell):
				pass  # под ящиком ничего не видно — сам ящик рисуется ниже
			elif cell == exit_cell:
				ExitArt.draw(canvas, tile, exit_open)
			elif cell in doors:
				var is_open := cell in open_doors
				var textures := DoorArt.OPEN if is_open else DoorArt.CLOSED
				var tint := Color(0.82, 0.82, 0.82) if is_open else Color.WHITE
				canvas.draw_texture_rect(textures[door_styles[cell]], tile, false, tint)
				_draw_metronome(canvas, cell, tile)
			elif cell in buttons:
				var button_texture := MechanismArt.BUTTON_PRESSED if cell == _button_press_cell and _button_press_progress > 0.01 else MechanismArt.BUTTON
				canvas.draw_texture_rect(button_texture, tile, false)
			elif cell in levers:
				# Золотой оттенок отличает секретный рычаг от переключателя порталов.
				var lever_texture := MechanismArt.LEVER_ON if cell in pulled_levers else MechanismArt.LEVER_OFF
				canvas.draw_texture_rect(lever_texture, tile, false)
			elif cell in filled_pits:
				canvas.draw_texture_rect(MechanismArt.CRATE_IN_PIT, tile, false)
			elif cell in pits:
				canvas.draw_texture_rect(MechanismArt.PIT, tile, false)
			elif cell in trapdoors:
				canvas.draw_texture_rect(MechanismArt.TRAPDOOR, tile, false)
			elif cell in sockets:
				_draw_socket(canvas, tile, cell in fitted_sockets)
			elif cell in plates:
				var texture := MechanismArt.PLATE_DOWN if cell in pressed_plates else MechanismArt.PLATE
				canvas.draw_texture_rect(texture, tile, false)
			elif cell in mire:
				var web_texture := MechanismArt.WEB_TORN if cell in torn_mire else MechanismArt.WEB
				canvas.draw_texture_rect(web_texture, tile, false)
			elif cell in vents:
				# Портал — шляпа фокусника, почти по поля зарытая в пол.
				var hat := _tex("res://assets/world/props/portal_hat.png")
				if hat:
					canvas.draw_texture_rect(hat, tile.grow(-2), false)
				else:
					canvas.draw_rect(tile.grow(-5), VENT_COLOR, false, 3.0)
			elif cell in items:
				if item_texture:
					canvas.draw_texture_rect(item_texture, tile.grow(-3), false)
				else:
					canvas.draw_texture_rect(MechanismArt.VALVE_ITEM, tile.grow(-2), false)
			# Ящик рисуется поверх всего, что под ним (плита, люк, портал).
			if cell in crates and not _animating.has(cell):
				_draw_crate(canvas, tile, cell in plates)

func _draw_decor(canvas: CanvasItem) -> void:
	# Панорамные стены: текстура тянется по ряду клеток начиная с cell
	# (ширина в клетках = ширина текстуры / высоту, т.е. 1280x256 -> 5 клеток).
	for decor in wall_decor:
		var start: Vector2i = decor.get("cell", Vector2i.ZERO)
		if decor.has("middle"):
			_draw_modular_wall(canvas, decor, start)
			continue
		var texture: Texture2D = decor.get("texture")
		if texture == null:
			continue
		var full_span := maxi(1, roundi(float(texture.get_width()) / texture.get_height()))
		# "span" обрезает ленту под стену короче полной (берётся левая часть).
		var span := clampi(int(decor.get("span", full_span)), 1, full_span)
		var source := Rect2(0, 0, texture.get_width() * span / float(full_span), texture.get_height())
		canvas.draw_texture_rect_region(texture, Rect2(Vector2(start) * TILE_SIZE, Vector2(span, 1) * TILE_SIZE), source)


## Модульная стена: левый торец, середина повторяется, правый торец.
## Стена в одну клетку рисуется серединой.
func _draw_modular_wall(canvas: CanvasItem, decor: Dictionary, start: Vector2i) -> void:
	var span := maxi(1, int(decor.get("span", 1)))
	var middle: Texture2D = decor.get("middle")
	for i in range(span):
		var texture := middle
		if span > 1 and i == 0:
			texture = decor.get("left", middle)
		elif span > 1 and i == span - 1:
			texture = decor.get("right", middle)
		var tile := Rect2(Vector2(start + Vector2i(i, 0)) * TILE_SIZE, Vector2.ONE * TILE_SIZE)
		canvas.draw_texture_rect(texture, tile, false)


## Стены по зонам: золото — Фокусница, зелень — клоун, розовое — Кукла,
## красное — общая зона. Лицевая сторона (под стеной пол) рисуется модулем
## левый/середина/правый, остальное — тонированный автотайл.
const WALL_TINTS := {
	"red": Color.WHITE, "gold": Color("#e8c98a"), "green": Color("#b7c4a4"), "pink": Color("#e4c3c3"),
}
## Верх стены: цвет рамы лицевой панели зоны, обводка как у панелей.
const WALL_TOPS := {
	"red": [Color("#5e2420"), Color("#4c1c19")],
	"gold": [Color("#d8b46a"), Color("#c09a52")],
	"green": [Color("#a6ad8c"), Color("#8f9676")],
	"pink": [Color("#dcc3c5"), Color("#c6a9ac")],
}
const WALL_DECOR := {
	"red": ["chest", "lamp"],
	"green": ["chest"],
	"pink": ["chest", "doll_portrait", "vase", "wheel_poster", "mirror_table"],
	"gold": ["chest", "lamp", "magician_portrait_1", "magician_portrait_2", "constellations", "mirror_table", "vase"],
}
## Пусто — стиль берётся из пути сцены (doll/beppi/clown/magician).
@export var wall_style := ""
static var _wall_textures := {}
var _decor_seed := -1


func _resolved_wall_style() -> String:
	if wall_style != "":
		return wall_style
	var root: Node = owner if owner else self
	var path := root.scene_file_path.get_file()
	if path.begins_with("doll"):
		return "pink"
	if path.begins_with("beppi") or path.begins_with("clown") or path.begins_with("lu"):
		return "green"
	if path.begins_with("magician"):
		return "gold"
	return "red"


static func _tex(path: String) -> Texture2D:
	if not _wall_textures.has(path):
		_wall_textures[path] = load(path) if ResourceLoader.exists(path) else null
	return _wall_textures[path]


func _is_wall_face(cell: Vector2i) -> bool:
	var below := cell + Vector2i.DOWN
	return _is_wall(cell) and bounds.has_point(below) and not _is_wall(below)


func _draw_wall_cell(canvas: CanvasItem, cell: Vector2i, tile: Rect2) -> void:
	var style := _resolved_wall_style()
	if not _is_wall_face(cell):
		# Верх стены: заливка цветом рамы, внутренний кант и чёрная обводка
		# по краям, которые смотрят на пол (как контур у панелей).
		var colors: Array = WALL_TOPS.get(style, WALL_TOPS.red)
		# Вертикальная стена (с полом слева или справа) — нарисованной текстурой.
		var side_floor := (bounds.has_point(cell + Vector2i.LEFT) and not _is_wall(cell + Vector2i.LEFT)) or (bounds.has_point(cell + Vector2i.RIGHT) and not _is_wall(cell + Vector2i.RIGHT))
		var vertical := _tex("res://assets/world/walls/%s_vertical.png" % style)
		if side_floor and vertical:
			canvas.draw_rect(tile, colors[0])
			canvas.draw_texture_rect(vertical, tile, false)
			var cap := Color("#1c1214")
			if bounds.has_point(cell + Vector2i.UP) and not _is_wall(cell + Vector2i.UP):
				canvas.draw_rect(Rect2(tile.position, Vector2(TILE_SIZE, 3)), cap)
			return
		canvas.draw_rect(tile, colors[0])
		var ink := Color("#1c1214")
		var w := 2.5
		var sides := {
			Vector2i.UP: Rect2(tile.position, Vector2(TILE_SIZE, w)),
			Vector2i.LEFT: Rect2(tile.position, Vector2(w, TILE_SIZE)),
			Vector2i.RIGHT: Rect2(tile.position + Vector2(TILE_SIZE - w, 0), Vector2(w, TILE_SIZE)),
		}
		for dir in sides:
			var n: Vector2i = cell + dir
			if bounds.has_point(n) and not _is_wall(n):
				canvas.draw_rect(sides[dir], ink)
				var inner: Rect2 = sides[dir]
				inner.position += Vector2(-dir) * w
				canvas.draw_rect(inner, colors[1])
		return
	var left := _is_wall_face(cell + Vector2i.LEFT)
	var right := _is_wall_face(cell + Vector2i.RIGHT)
	var part := "mid"
	if not left and right:
		part = "left"
	elif left and not right:
		part = "right"
	var texture := _tex("res://assets/world/walls/%s_%s.png" % [style, part])
	if texture:
		canvas.draw_texture_rect(texture, tile, false)
	# Мелкий декор: случайный, но стабильный для клетки и уровня (не мигает
	# при перерисовке). Соседи не висят вплотную и не повторяют друг друга,
	# часть вещей отзеркалена и чуть сдвинута — без узора «через клетку».
	if part != "mid":
		return
	var options: Array = WALL_DECOR.get(style, [])
	if options.is_empty() or not _decor_rolls(cell):
		return
	var index := _decor_index(cell, options.size())
	# Соседняя вещь слева такая же — берём другую.
	var left_cell := cell + Vector2i.LEFT
	if options.size() > 1 and _decor_rolls(left_cell) and _decor_index(left_cell, options.size()) == index:
		index = (index + 1) % options.size()
	var decor := _tex("res://assets/world/decor/%s.png" % options[index])
	if decor == null:
		return
	var flip := _decor_hash(cell, 2) % 2 == 0
	var shift := Vector2(float(_decor_hash(cell, 3) % 5) - 2.0, float(_decor_hash(cell, 4) % 3) - 1.0)
	var rect := Rect2(tile.position + shift, tile.size)
	if flip:
		rect.position.x += rect.size.x
		rect.size.x = -rect.size.x
	canvas.draw_texture_rect(decor, rect, false)


## Примерно половина середин стены получает вещь.
func _decor_rolls(cell: Vector2i) -> bool:
	return _decor_hash(cell, 0) % 100 < 50


func _decor_index(cell: Vector2i, count: int) -> int:
	return _decor_hash(cell, 1) % count


## Хэш клетки с солью уровня: одинаковые карты на разных уровнях украшены по-разному.
func _decor_hash(cell: Vector2i, salt: int) -> int:
	if _decor_seed == -1:
		var root: Node = owner if owner else self
		_decor_seed = absi(hash(root.scene_file_path + layout.substr(0, 64)))
	return absi(hash([cell.x, cell.y, salt, _decor_seed]))


## Гнездо на трубе: пустое или с вкрученным вентилем.
func _draw_socket(canvas: CanvasItem, tile: Rect2, fitted: bool) -> void:
	canvas.draw_texture_rect(MechanismArt.SOCKET_FITTED if fitted else MechanismArt.SOCKET_EMPTY, tile, false)
	if not fitted:
		draw_socket_hint(canvas, tile)


## Пустое гнездо: призрак вентиля — видно, что сюда что-то вкручивается.
static func draw_socket_hint(canvas: CanvasItem, tile: Rect2) -> void:
	var inner := tile.grow(-tile.size.x * 0.2)
	canvas.draw_texture_rect(MechanismArt.VALVE, inner, false, Color(1, 1, 1, 0.35))


static func _draw_valve(canvas: CanvasItem, c: Vector2, r: float, angle: float) -> void:
	canvas.draw_set_transform(c, angle, Vector2.ONE)
	canvas.draw_texture_rect(MechanismArt.VALVE, Rect2(-r, -r, r * 2.0, r * 2.0), false)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func set_solid(cell: Vector2i, solid: bool) -> void:
	if not bounds.has_point(cell):
		return
	_paths.set_point_solid(cell, solid)
	_set_dynamic_block(cell, solid)
	_sync_patrol_cell(cell)
	state_version += 1
	_patrol_components.clear()
	_patrol_topology.clear()
	queue_redraw()


## Толкает ящик на клетку вперёд. В яму — засыпает её (ящик пропадает).
func push_crate(cell: Vector2i, direction: Vector2i) -> bool:
	var dest := cell + direction
	if cell not in crates or not bounds.has_point(dest):
		return false
	if dest in pits:
		pits.erase(dest)
		crates.erase(cell)
		set_solid(cell, false)
		_animate_crate(cell, dest, true)
		return true
	# Ящик не встаёт в дверной проём, на выход и на предметы.
	if not is_walkable(dest) or dest in doors or dest == exit_cell or dest in items:
		return false
	crates.erase(cell)
	crates.append(dest)
	set_solid(cell, false)
	set_solid(dest, true)
	_animate_crate(cell, dest, false)
	return true


## Ящик едет на соседнюю клетку; в яму — проваливается: съезжает, уменьшается
## и темнеет, с толчком в конце. Яма засыпается, когда ящик долетел.
func _animate_crate(from: Vector2i, to: Vector2i, into_pit: bool) -> void:
	var sprite := Sprite2D.new()
	sprite.texture = MechanismArt.CRATE
	sprite.scale = Vector2.ONE * TILE_SIZE / MechanismArt.CRATE.get_width()
	sprite.position = center_of(from)
	add_child(sprite)
	_animating[to] = true
	queue_redraw()
	var tween := sprite.create_tween()
	tween.tween_property(sprite, "position", center_of(to), 0.12).set_ease(Tween.EASE_OUT)
	if into_pit:
		tween.tween_property(sprite, "scale", sprite.scale * 0.72, 0.22).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.parallel().tween_property(sprite, "modulate", Color(0.45, 0.4, 0.4), 0.22)
		tween.parallel().tween_property(sprite, "position", center_of(to) + Vector2(0, 3), 0.22)
	tween.tween_callback(func() -> void:
		_animating.erase(to)
		if into_pit:
			filled_pits.append(to)
			set_solid(to, false)
		sprite.queue_free()
		queue_redraw())


## Герой ушёл с люка — люк проваливается.
func collapse_trapdoor(cell: Vector2i) -> bool:
	if cell not in trapdoors:
		return false
	trapdoors.erase(cell)
	pits.append(cell)
	set_solid(cell, true)
	return true


## Над дверью-метрономом — сколько ходов до смены.
func _draw_metronome(canvas: CanvasItem, cell: Vector2i, tile: Rect2) -> void:
	for link in metronome_links:
		if cell not in door_chain(link.get("door", Vector2i(-1, -1))):
			continue
		var period := maxi(1, int(link.get("period", 3)))
		var left := period - (metronome_turn + int(link.get("offset", 0))) % period
		var color := Color("#7fc97f") if cell in open_doors else Color("#e06a5a")
		var font := ThemeDB.fallback_font
		var text := str(left)
		var font_size := 11
		var center := tile.position + Vector2(TILE_SIZE - 8, 8)
		canvas.draw_circle(center, 7, Color(0, 0, 0, 0.75))
		var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var baseline := center + Vector2(-size.x / 2.0, (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0)
		canvas.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		return


## Ящик с тенью; стоит на плите — под ним тёмный обод вдавленной плиты.
func _draw_crate(canvas: CanvasItem, tile: Rect2, on_plate: bool) -> void:
	var c := tile.get_center()
	if on_plate:
		canvas.draw_rect(tile.grow(-2), Color("#3a2826"))
		canvas.draw_rect(tile.grow(-2), Color("#c9a35c"), false, 1.5)
	canvas.draw_set_transform(c + Vector2(0, TILE_SIZE * 0.36), 0.0, Vector2(1.0, 0.32))
	canvas.draw_circle(Vector2.ZERO, TILE_SIZE * 0.42, Color(0, 0, 0, 0.35))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	canvas.draw_texture_rect(MechanismArt.CRATE, Rect2(tile.position + Vector2(1, -3), Vector2(TILE_SIZE - 2, TILE_SIZE)), false)
