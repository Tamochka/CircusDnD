class_name ColorSwitch
extends Node2D

signal toggled(is_on: bool)

const MechanismArt = preload("res://gameplay/mechanism_art.gd")

var is_on := false


func interact() -> void:
	is_on = not is_on
	queue_redraw()
	toggled.emit(is_on)


func _draw() -> void:
	var size := Vector2.ONE * GridBoard.TILE_SIZE
	draw_texture_rect(MechanismArt.LEVER_ON if is_on else MechanismArt.LEVER_OFF, Rect2(-size / 2, size), false)
