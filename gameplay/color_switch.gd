class_name ColorSwitch
extends Node2D

signal toggled(is_on: bool)

const OFF_COLOR := Color("#eb4d57")
const ON_COLOR := Color("#56d889")

var is_on := false


func interact() -> void:
	is_on = not is_on
	queue_redraw()
	toggled.emit(is_on)


func _draw() -> void:
	draw_rect(Rect2(-13, -13, 26, 26), ON_COLOR if is_on else OFF_COLOR)
