class_name GridBoard
extends Node2D

const TILE_SIZE := 32
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

@export_multiline var layout: String
@export var item_texture: Texture2D
@export var button_links: Array[Dictionary] = []
@export var vent_links: Array[Dictionary] = []
@export var vent_links_configured := false
@export var goblin_routes: Array[Dictionary] = []
@export var events: Array[Dictionary] = []
@export var npc_type := ""

var bounds: Rect2i
var player_start: Vector2i
var goblin_starts: Array[Vector2i] = []
var hideout_cells: Array[Vector2i] = []
var switch_cells: Array[Vector2i] = []
var npc_cell := Vector2i(-1, -1)
var exit_cell := Vector2i(-1, -1)
var exit_open := false
var doors: Array[Vector2i] = []
var buttons: Array[Vector2i] = []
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
				"V":
					vents.append(cell)
				"I":
					items.append(cell)
	queue_redraw()


func _fail_layout(message: String) -> void:
	push_error(message)
	_rows = PackedStringArray()
	bounds = Rect2i()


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
	var offset := to - from
	var steps := maxi(absi(offset.x), absi(offset.y))
	var previous := from
	for step in range(1, steps + 1):
		var point := from + Vector2i((Vector2(offset) * (float(step) / steps)).round())
		if is_wall(point):
			return false
		if point.x != previous.x and point.y != previous.y:
			if is_wall(Vector2i(point.x, previous.y)) and is_wall(Vector2i(previous.x, point.y)):
				return false
		previous = point
	return not is_wall(to)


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
			var tile_color := Color("#292b35") if is_wall(Vector2i(x, y)) else Color("#15161d")
			draw_rect(tile, tile_color)
			draw_rect(tile, Color("#383943"), false)
			var cell := Vector2i(x, y)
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
				draw_rect(tile.grow(-8), Color("#f5c542"))
			elif cell in vents:
				draw_rect(tile.grow(-5), Color("#66c6d6"), false, 3.0)
			elif cell in items:
				if item_texture:
					draw_texture_rect(item_texture, tile.grow(-3), false)
				else:
					draw_circle(tile.get_center(), 8, Color("#e6e779"))
