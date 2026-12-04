class_name GridHideout
extends Node2D

const BODY_RECT := Rect2(-13, -13, 26, 26)

var cell: Vector2i
var occupied := false


func place_at(destination: Vector2i) -> void:
	cell = destination
	position = GridBoard.center_of(cell)


func set_occupied(value: bool) -> void:
	occupied = value
	queue_redraw()


func _draw() -> void:
	var tint := Color(1.15, 1.08, 1.03) if occupied else Color.WHITE
	draw_texture_rect_region(GridBoard.WORLD_ATLAS, Rect2(-16, -19, 32, 36), Rect2(554, 0, 171, 256), tint)
