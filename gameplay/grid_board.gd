class_name GridBoard
extends Node2D

const TILE_SIZE := 32
const WORLD_ATLAS := preload("res://assets/world/common_atlas.png")
const ATLAS_CELL := 256
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const VENT_COLOR := Color("#66c6d6")
const BUTTON_COLOR := Color("#f5c542")

@export_multiline var layout: String
@export var item_texture: Texture2D
@export var button_links: Array[Dictionary] = []
@export var plate_links: Array[Dictionary] = []
@export var vent_links: Array[Dictionary] = []
@export var vent_links_configured := false
@export var goblin_routes: Array[Dictionary] = []
@export var patrol_avoid: Array[Vector2i] = []
@export var patrol_forbidden: Array[Vector2i] = []
@export var dragon_route: Array[Vector2i] = []
@export_range(0.0, 1.0, 0.01) var dragon_spawn_chance := 0.1
@export var events: Array[Dictionary] = []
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
var mire: Array[Vector2i] = []
var vents: Array[Vector2i] = []
var items: Array[Vector2i] = []
var dragon_start := Vector2i(-1, -1)
var open_doors: Array[Vector2i] = []
var dragon_cells: Array[Vector2i] = []

var _rows: PackedStringArray
var _paths := AStarGrid2D.new()
var _occupied_cells: Array[Vector2i] = []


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
			match _rows[y][x]:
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
				"X":
					doors.append(cell)
					_paths.set_point_solid(cell)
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

	var used_vents: Array[Vector2i] = []
	for index in range(vent_links.size()):
		var link: Dictionary = vent_links[index]
		var first := _vector_field(link, "first")
		var second := _vector_field(link, "second")
		if first not in vents or second not in vents or first == second:
			errors.append("vent_links[%d] must connect two different vent cells." % index)
			continue
		if first in used_vents or second in used_vents:
			errors.append("vent_links[%d] reuses a vent already paired elsewhere." % index)
		used_vents.append(first)
		used_vents.append(second)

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
	if not dragon_route.is_empty() and dragon_start == Vector2i(-1, -1):
		errors.append("dragon_route requires a D start cell.")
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


func vent_destination(source: Vector2i) -> Vector2i:
	if vent_links_configured:
		for link in vent_links:
			var first: Vector2i = link.get("first", Vector2i(-1, -1))
			var second: Vector2i = link.get("second", Vector2i(-1, -1))
			if first in vents and second in vents:
				if source == first:
					return second
				if source == second:
					return first
		return Vector2i(-1, -1)
	var index := vents.find(source)
	if index < 0:
		return Vector2i(-1, -1)
	var other := index + 1 if index % 2 == 0 else index - 1
	return vents[other] if other < vents.size() else Vector2i(-1, -1)


func set_door_state(cells: Array[Vector2i], open: bool) -> void:
	for cell in cells:
		if open and cell not in open_doors:
			open_doors.append(cell)
		elif not open:
			open_doors.erase(cell)
		_paths.set_point_solid(cell, not open or cell in dragon_cells)
	queue_redraw()


func set_dragon_cells(cells: Array[Vector2i]) -> void:
	for cell in dragon_cells:
		_paths.set_point_solid(cell, cell in doors and cell not in open_doors)
	dragon_cells = cells
	for cell in dragon_cells:
		_paths.set_point_solid(cell, true)


func set_occupied_cells(cells: Array[Vector2i]) -> void:
	for cell in _occupied_cells:
		_paths.set_point_solid(cell, false)
	_occupied_cells.clear()
	for cell in cells:
		if is_walkable(cell):
			_paths.set_point_solid(cell)
			_occupied_cells.append(cell)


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


# These rules apply only to unassigned random patrols, not pursuit or authored routes.
func random_patrol_reachable(start: Vector2i) -> Array[Vector2i]:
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
	return result


func random_patrol_next_step(start: Vector2i, target: Vector2i) -> Vector2i:
	if target in patrol_forbidden or not is_walkable(target):
		return start
	if patrol_avoid.is_empty() and patrol_forbidden.is_empty():
		return next_step(start, target)
	var grid := AStarGrid2D.new()
	grid.region = bounds
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if cell != start and (cell in patrol_forbidden or not is_walkable(cell)):
				grid.set_point_solid(cell)
			elif cell in patrol_avoid:
				grid.set_point_weight_scale(cell, 5.0)
	var path := grid.get_id_path(start, target)
	return path[1] if path.size() >= 2 else start


func next_step(from: Vector2i, to: Vector2i) -> Vector2i:
	if not is_walkable(to):
		return from
	var path := _paths.get_id_path(from, to)
	if path.size() >= 2:
		return path[1]
	return from


func path_length(from: Vector2i, to: Vector2i) -> int:
	if not is_walkable(from) or not is_walkable(to):
		return -1
	var path := _paths.get_id_path(from, to)
	if path.is_empty():
		return -1
	return path.size() - 1


func _draw() -> void:
	for y in range(bounds.size.y):
		for x in range(bounds.size.x):
			var tile := Rect2(Vector2(x, y) * TILE_SIZE, Vector2.ONE * TILE_SIZE)
			var cell := Vector2i(x, y)
			# Each floor pattern covers eight cells; use a consistent variant
			# throughout a level to avoid patchwork edges.
			var floor_variant := 1 if get_parent().name in ["Beppi", "TestMechanics"] else 0
			var mirror_x := int(x / 8) % 2 == 1
			var mirror_y := int(y / 8) % 2 == 1
			var source_x := 7 - x % 8 if mirror_x else x % 8
			var source_y := 7 - y % 8 if mirror_y else y % 8
			var floor_rect := Rect2(floor_variant * ATLAS_CELL + source_x * TILE_SIZE, source_y * TILE_SIZE, TILE_SIZE, TILE_SIZE)
			# Mirrored repetitions meet on the same edge instead of revealing
			# the mismatched edges of the generated floor artwork.
			var floor_origin := tile.position + Vector2(TILE_SIZE if mirror_x else 0, TILE_SIZE if mirror_y else 0)
			draw_set_transform(floor_origin, 0.0, Vector2(-1 if mirror_x else 1, -1 if mirror_y else 1))
			draw_texture_rect_region(WORLD_ATLAS, Rect2(Vector2.ZERO, tile.size), floor_rect, Color(0.72, 0.72, 0.72))
			draw_set_transform(Vector2.ZERO)
			if _rows[y][x] == "#":
				# The atlas contains a left cap, a middle and a right cap.
				var left_wall := x > 0 and _rows[y][x - 1] == "#"
				var right_wall := x + 1 < bounds.size.x and _rows[y][x + 1] == "#"
				# Use the corresponding third of each wall illustration. This
				# keeps the cornice and base at a consistent height on the grid.
				var wall_region := Rect2(ATLAS_CELL + 88, ATLAS_CELL + 28, 80, 192)
				if not left_wall and right_wall:
					wall_region = Rect2(8, ATLAS_CELL + 36, 80, 184)
				elif left_wall and not right_wall:
					wall_region = Rect2(2 * ATLAS_CELL + 168, ATLAS_CELL + 36, 80, 184)
				draw_texture_rect_region(WORLD_ATLAS, tile, wall_region)
			if cell == exit_cell:
				draw_rect(tile.grow(-3), Color("#f0e4dc") if exit_open else Color("#763148"))
				draw_rect(tile.grow(-3), Color("#e5c7c7"), false, 2)
				draw_string(ThemeDB.fallback_font, tile.position + Vector2(0, 19), "ВЫХОД", HORIZONTAL_ALIGNMENT_CENTER, TILE_SIZE, 8, Color("#39242c") if exit_open else Color.WHITE)
			elif cell == player_start and exit_cell != Vector2i(-1, -1):
				draw_rect(tile.grow(-3), Color("#84727b"), false)
				draw_string(ThemeDB.fallback_font, tile.position + Vector2(0, 19), "СТАРТ", HORIZONTAL_ALIGNMENT_CENTER, TILE_SIZE, 8, Color("#b6a2aa"))
			elif cell in doors:
				if cell in open_doors:
					draw_rect(tile.grow(-3), Color("#8b795b"), false, 2.0)
				else:
					draw_rect(tile.grow(-3), Color("#735a3c"))
			elif cell in buttons:
				draw_rect(tile.grow(-8), BUTTON_COLOR)
			elif cell in plates:
				draw_rect(tile.grow(-5), Color("#8b7653"))
				draw_rect(tile.grow(-8), Color("#ddc99c"), false, 2.0)
			elif cell in mire:
				draw_circle(tile.get_center(), 12, Color("#52684a"))
				draw_circle(tile.get_center() + Vector2(-4, -3), 4, Color("#788760"))
			elif cell in vents:
				draw_rect(tile.grow(-5), VENT_COLOR, false, 3.0)
			elif cell in items:
				if item_texture:
					draw_texture_rect(item_texture, tile.grow(-3), false)
				else:
					draw_circle(tile.get_center(), 8, Color("#e6e779"))
