extends Node2D

const PLAYER_ANIMATIONS := {
	"idle_down": [preload("res://assets/characters/player/front_idle.png")],
	"walk_down": [
		preload("res://assets/characters/player/front_walk_a.png"),
		preload("res://assets/characters/player/front_walk_b.png"),
	],
	"idle_left": [preload("res://assets/characters/player/left_idle.png")],
	"walk_left": [preload("res://assets/characters/player/left_walk.png")],
	"idle_right": [preload("res://assets/characters/player/right_idle.png")],
	"walk_right": [preload("res://assets/characters/player/right_walk.png")],
	"idle_up": [preload("res://assets/characters/player/back_idle.png")],
	"walk_up": [
		preload("res://assets/characters/player/back_walk_a.png"),
		preload("res://assets/characters/player/back_walk_b.png"),
	],
}

var _sprite: AnimatedSprite2D


func _ready() -> void:
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "AnimatedSprite"
	_sprite.scale = Vector2.ONE * 0.125
	_sprite.position = Vector2(0, -2)
	var frames := SpriteFrames.new()
	for animation_name in PLAYER_ANIMATIONS:
		frames.add_animation(animation_name)
		frames.set_animation_speed(animation_name, 6.0)
		frames.set_animation_loop(animation_name, animation_name.begins_with("walk_"))
		for texture in PLAYER_ANIMATIONS[animation_name]:
			frames.add_frame(animation_name, texture)
	_sprite.sprite_frames = frames
	add_child(_sprite)


func _process(_delta: float) -> void:
	var actor = get_parent()
	if actor == null or _sprite == null:
		return
	var direction: Vector2i = actor.facing
	var direction_name := "down"
	if direction == Vector2i.UP:
		direction_name = "up"
	elif direction == Vector2i.LEFT:
		direction_name = "left"
	elif direction == Vector2i.RIGHT:
		direction_name = "right"
	var target := GridBoard.center_of(actor.cell)
	var moving: bool = actor.position.distance_to(target) > 0.1
	var animation_name := ("walk_" if moving else "idle_") + direction_name
	if _sprite.animation != animation_name:
		_sprite.play(animation_name)
