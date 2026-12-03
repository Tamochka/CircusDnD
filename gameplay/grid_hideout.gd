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
	draw_rect(BODY_RECT, Color("#772e47") if occupied else Color("#4f303c"))
	draw_rect(BODY_RECT, Color("#ebd9cf") if occupied else Color("#ac7c86"), false, 1.5)
	draw_line(Vector2(0, -12), Vector2(0, 12), Color("#271d25"), 1.5)
	for side in [-1, 1]:
		draw_rect(Rect2(side * 3 - 1, 1, 2, 4), Color("#ead9c4"))
		for y in [-8, -5]:
			draw_line(Vector2(side * 3, y), Vector2(side * 9, y), Color("#281e26"))
