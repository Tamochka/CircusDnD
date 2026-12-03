extends Node2D

var turns := 0
var caught := false

@onready var board: GridBoard = $Board
@onready var player: GridActor = $Player
@onready var goblin: GridGoblin = $Goblin
@onready var switch: ColorSwitch = $ColorSwitch
@onready var camera := $Camera
@onready var status: Label = $HUD/Panel/Margin/Rows/Status


func _ready() -> void:
	player.place_at(board.player_start)
	goblin.place_at(board.goblin_start)
	switch.position = GridBoard.center_of(board.switch_cell)
	camera.start_at(player.position, Vector2(board.bounds.size) * GridBoard.TILE_SIZE)
	goblin.update_awareness(player.cell, board)
	_update_status()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_R:
		get_tree().reload_current_scene()
		return
	if caught:
		return
	match key.physical_keycode:
		KEY_W, KEY_UP:
			_try_move(Vector2i.UP)
		KEY_D, KEY_RIGHT:
			_try_move(Vector2i.RIGHT)
		KEY_S, KEY_DOWN:
			_try_move(Vector2i.DOWN)
		KEY_A, KEY_LEFT:
			_try_move(Vector2i.LEFT)
		KEY_E:
			_try_interact()
		KEY_SPACE:
			_advance_turn()


func _try_move(direction: Vector2i) -> void:
	player.face(direction)
	var next_cell := player.cell + direction
	if board.is_walkable(next_cell) and next_cell != goblin.cell:
		player.move_to(next_cell)
		_advance_turn()


func _try_interact() -> void:
	if player.cell + player.facing == board.switch_cell:
		switch.interact()
		_advance_turn()


func _advance_turn() -> void:
	turns += 1
	goblin.take_turn(player.cell, board)
	caught = goblin.cell == player.cell
	camera.follow(player.position)
	_update_status()


func _update_status() -> void:
	var switch_state := "зелёный" if switch.is_on else "красный"
	var goblin_state := "заметил тебя" if goblin.is_chasing else "бродит"
	if caught:
		goblin_state = "поймал! Нажми R"
	status.text = "Ход %d  ·  Квадрат: %s  ·  Гоблин %s" % [turns, switch_state, goblin_state]
