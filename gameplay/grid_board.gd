class_name GridBoard
extends Node2D

const TILE_SIZE := 32
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

@export_multiline var layout: String

var bounds: Rect2i
var player_start: Vector2i
var goblin_start: Vector2i
var switch_cell: Vector2i
var npc_cell: Vector2i

var _rows: PackedStringArray
var _paths := AStarGrid2D.new()


func _ready() -> void:
	_rows = layout.strip_edges().split("\n", false)
	bounds = Rect2i(Vector2i.ZERO, Vector2i(_rows[0].length(), _rows.size()))
	_paths.region = bounds
	_paths.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_paths.update()
	for y in range(bounds.size.y):
		assert(_rows[y].length() == bounds.size.x, "Grid rows must have the same width.")
		for x in range(bounds.size.x):
			var cell := Vector2i(x, y)
			match _rows[y][x]:
				"#":
					_paths.set_point_solid(cell)
				"P":
					player_start = cell
				"G":
					goblin_start = cell
				"S":
					switch_cell = cell
					_paths.set_point_solid(cell)
				"N":
					npc_cell = cell
					_paths.set_point_solid(cell)
	queue_redraw()


static func center_of(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * TILE_SIZE


func is_wall(cell: Vector2i) -> bool:
	return not bounds.has_point(cell) or _rows[cell.y][cell.x] == "#"


func is_walkable(cell: Vector2i) -> bool:
	return bounds.has_point(cell) and not _paths.is_point_solid(cell)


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
	var path := _paths.get_id_path(from, to)
	if path.size() >= 2:
		return path[1]
	return from


func _draw() -> void:
	for y in range(bounds.size.y):
		for x in range(bounds.size.x):
			var tile := Rect2(Vector2(x, y) * TILE_SIZE, Vector2.ONE * TILE_SIZE)
			var tile_color := Color("#292b35") if is_wall(Vector2i(x, y)) else Color("#15161d")
			draw_rect(tile, tile_color)
			draw_rect(tile, Color("#383943"), false)
