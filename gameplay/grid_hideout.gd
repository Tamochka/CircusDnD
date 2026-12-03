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
	draw_rect(BODY_RECT, Color("#92295c") if occupied else Color("#f38bb7"))
	if occupied:
		draw_rect(BODY_RECT, Color("#ffc4dc"), false, 2.0)
