class_name GridHideout
extends Node2D

const WARDROBE := preload("res://assets/world/props/wardrobe.png")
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
	draw_texture_rect(WARDROBE, Rect2(-19, -40, 38, 56), false, tint)
