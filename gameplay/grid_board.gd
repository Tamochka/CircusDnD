class_name GridBoard
extends Node2D

const DoorArt = preload("res://gameplay/door_art.gd")
const WALL_AUTOTILE := preload("res://assets/world/wall_autotile.png")
const TILE_SIZE := 32
const WORLD_ATLAS := preload("res://assets/world/common_atlas.png")
const FLOOR_TILE := preload("res://assets/world/floor_checker_2x2.png")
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
			if tile == "#" or tile == "H" or tile == "S" or tile == "N" or tile == "B":
				_blocked_static[index] = 1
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
		for point in route.get("points", []):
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
	return not bounds.has_point(cell) or _rows[cell.y][cell.x] == "#" or (cell in doors and cell not in open_doors)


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


func _draw() -> void:
	for y in range(bounds.size.y):
		for x in range(bounds.size.x):
			var tile := Rect2(Vector2(x, y) * TILE_SIZE, Vector2.ONE * TILE_SIZE)
			var cell := Vector2i(x, y)
			# Fit the supplied 2x2 pattern inside every walkable cell.
			draw_texture_rect(FLOOR_TILE, tile, false)
			if _rows[y][x] == "#":
				draw_rect(tile, Color("#3a292d"))
				draw_texture_rect_region(WALL_AUTOTILE, tile, _wall_region(cell))
			if cell == exit_cell:
				draw_rect(tile.grow(-3), Color("#f0e4dc") if exit_open else Color("#763148"))
				draw_rect(tile.grow(-3), Color("#e5c7c7"), false, 2)
				draw_string(ThemeDB.fallback_font, tile.position + Vector2(0, 19), "ВЫХОД", HORIZONTAL_ALIGNMENT_CENTER, TILE_SIZE, 8, Color("#39242c") if exit_open else Color.WHITE)
			elif cell == player_start and exit_cell != Vector2i(-1, -1):
				draw_rect(tile.grow(-3), Color("#84727b"), false)
				draw_string(ThemeDB.fallback_font, tile.position + Vector2(0, 19), "СТАРТ", HORIZONTAL_ALIGNMENT_CENTER, TILE_SIZE, 8, Color("#b6a2aa"))
			elif cell in doors:
				var is_open := cell in open_doors
				var textures := DoorArt.OPEN if is_open else DoorArt.CLOSED
				var tint := Color(0.82, 0.82, 0.82) if is_open else Color.WHITE
				draw_texture_rect(textures[door_styles[cell]], tile, false, tint)
			elif cell in buttons:
				var button_texture := MechanismArt.BUTTON_PRESSED if cell == _button_press_cell and _button_press_progress > 0.01 else MechanismArt.BUTTON
				draw_texture_rect(button_texture, tile, false)
			elif cell in plates:
				var texture := MechanismArt.PLATE_DOWN if cell in pressed_plates else MechanismArt.PLATE
				draw_texture_rect(texture, tile, false)
			elif cell in mire:
				var web_texture := MechanismArt.WEB_TORN if cell in torn_mire else MechanismArt.WEB
				draw_texture_rect(web_texture, tile, false)
			elif cell in vents:
				draw_rect(tile.grow(-5), VENT_COLOR, false, 3.0)
			elif cell in items:
				if item_texture:
					draw_texture_rect(item_texture, tile.grow(-3), false)
				else:
					draw_circle(tile.get_center(), 8, Color("#e6e779"))
