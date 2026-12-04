class_name GridActor
extends Node2D

const KeyBindings = preload("res://gameplay/input_bindings.gd")
const BODY_RECT := Rect2(-14, -14, 28, 28)
@export var body_texture: Texture2D
@export var body_color := Color("#cdefff")
@export var starting_facing := Vector2i.DOWN

var cell: Vector2i
var facing: Vector2i
var _move_tween: Tween


func place_at(destination: Vector2i) -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = null
	cell = destination
	facing = starting_facing
	position = GridBoard.center_of(cell)
	queue_redraw()


func face(direction: Vector2i) -> void:
	if direction != Vector2i.ZERO:
		facing = direction
	queue_redraw()


func move_to(destination: Vector2i) -> void:
	if destination == cell:
		return
	# Keep facing a unit direction even after a dash or a vent jump. Interaction
	# targets are cell + facing, so a (0, 2) facing would look two cells ahead.
	var offset := destination - cell
	face(Vector2i(signi(offset.x), signi(offset.y)))
	cell = destination
	_animate_to(GridBoard.center_of(cell))


## Cell logic changes immediately; only the sprite catches up. That keeps turns,
## collision and tests deterministic while still removing the one-frame snap.
func _animate_to(target: Vector2) -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	var duration := KeyBindings.move_duration()
	if duration <= 0.0:
		position = target
		_move_tween = null
		return
	var distance := clampf(position.distance_to(target) / GridBoard.TILE_SIZE, 0.35, 1.0)
	_move_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_move_tween.tween_property(self, "position", target, duration * distance)


func _draw() -> void:
	_draw_ground_shadow()
	if body_texture:
		draw_texture_rect(body_texture, BODY_RECT, false)
	else:
		draw_rect(BODY_RECT, body_color)


## Soft contact shadow so sprites sit on the floor instead of floating over it.
func _draw_ground_shadow() -> void:
	draw_set_transform(Vector2(0, 11), 0.0, Vector2(1.0, 0.38))
	draw_circle(Vector2.ZERO, 11.0, Color(0, 0, 0, 0.22))
	draw_circle(Vector2.ZERO, 7.0, Color(0, 0, 0, 0.18))
	draw_set_transform(Vector2.ZERO)
