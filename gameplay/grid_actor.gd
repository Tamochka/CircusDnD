class_name GridActor
extends Node2D

const BODY_RECT := Rect2(-14, -14, 28, 28)

@export var body_texture: Texture2D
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
	if body_texture:
		draw_texture_rect(body_texture, BODY_RECT, false)
	else:
		draw_rect(BODY_RECT, body_color)
