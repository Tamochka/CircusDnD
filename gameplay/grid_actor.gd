class_name GridActor
extends Node2D

@export var body_color := Color("#cdefff")
@export var starting_facing := Vector2i.DOWN

var cell: Vector2i
var facing: Vector2i


func place_at(destination: Vector2i) -> void:
	cell = destination
	facing = starting_facing
	position = GridBoard.center_of(cell)
	queue_redraw()


func face(direction: Vector2i) -> void:
	facing = direction
	queue_redraw()


func move_to(destination: Vector2i) -> void:
	if destination != cell:
		face(destination - cell)
		cell = destination
		position = GridBoard.center_of(cell)


func _draw() -> void:
	draw_rect(Rect2(-11, -11, 22, 22), body_color)
