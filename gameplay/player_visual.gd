extends Node2D

const PLAYER_ANIMATIONS := {
	"idle_down": [preload("res://assets/characters/player/front_idle.png")],
	"walk_down": [
		preload("res://assets/characters/player/front_walk_a.png"),
		preload("res://assets/characters/player/front_walk_b.png"),
	],
	"idle_left": [preload("res://assets/characters/player/left_idle.png")],
	"walk_left": [
		preload("res://assets/characters/player/left_walk.png"),
		preload("res://assets/characters/player/left_idle.png"),
	],
	"idle_right": [preload("res://assets/characters/player/right_idle.png")],
	"walk_right": [
		preload("res://assets/characters/player/right_walk.png"),
		preload("res://assets/characters/player/right_idle.png"),
	],
	"idle_up": [preload("res://assets/characters/player/back_idle.png")],
	"walk_up": [
		preload("res://assets/characters/player/back_walk_a.png"),
		preload("res://assets/characters/player/back_walk_b.png"),
	],
}

## Герой чуть ниже гоблинов (гоблин ≈34 px, герой ≈32 px): эльф — низшая каста.
const BASE_SCALE := 0.14
## Опускаем спрайт вместе с уменьшением, чтобы ноги стояли там же.
const BASE_Y := 0.5

var _sprite: AnimatedSprite2D
var _was_moving := false
var _time := 0.0
var _land_tween: Tween


func _ready() -> void:
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "AnimatedSprite"
	_sprite.scale = Vector2.ONE * BASE_SCALE
	_sprite.position = Vector2(0, BASE_Y)
	var frames := SpriteFrames.new()
	for animation_name in PLAYER_ANIMATIONS:
		frames.add_animation(animation_name)
		frames.set_animation_speed(animation_name, 8.0)
		frames.set_animation_loop(animation_name, animation_name.begins_with("walk_"))
		for texture in PLAYER_ANIMATIONS[animation_name]:
			frames.add_frame(animation_name, texture)
	_sprite.sprite_frames = frames
	var outline := ShaderMaterial.new()
	outline.shader = preload("res://gameplay/sprite_outline.gdshader")
	_sprite.material = outline
	add_child(_sprite)


func _process(delta: float) -> void:
	_time += delta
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
	_animate_body(actor, target, moving)


## Procedural juice on top of the frame animation: a small hop while walking,
## a squash on landing and a slow breathing bob while standing still.
func _animate_body(actor: Node2D, target: Vector2, moving: bool) -> void:
	if moving:
		var tile := float(GridBoard.TILE_SIZE)
		var progress := 1.0 - clampf(actor.position.distance_to(target) / tile, 0.0, 1.0)
		var hop := sin(progress * PI)
		_sprite.position.y = BASE_Y - hop * 3.0
		_sprite.scale = Vector2(BASE_SCALE * (1.0 - hop * 0.04), BASE_SCALE * (1.0 + hop * 0.06))
	elif _was_moving:
		_land()
	elif _land_tween == null or not _land_tween.is_valid():
		var breath := sin(_time * 2.4) * 0.012
		_sprite.position.y = BASE_Y
		_sprite.scale = Vector2(BASE_SCALE * (1.0 - breath * 0.5), BASE_SCALE * (1.0 + breath))
	_was_moving = moving


func _land() -> void:
	if _land_tween != null and _land_tween.is_valid():
		_land_tween.kill()
	_sprite.position.y = BASE_Y
	_sprite.scale = Vector2(BASE_SCALE * 1.08, BASE_SCALE * 0.92)
	_land_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_land_tween.tween_property(_sprite, "scale", Vector2.ONE * BASE_SCALE, 0.16)
