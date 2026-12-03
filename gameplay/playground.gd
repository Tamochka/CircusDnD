extends Node2D

const DASH_RECHARGE_STEPS := 5

var turns := 0
var caught := false
var dash_steps_left := 0
var goblins: Array[GridGoblin] = []
var hideouts: Dictionary[Vector2i, GridHideout] = {}
var switches: Dictionary[Vector2i, ColorSwitch] = {}
var active_hideout: GridHideout

var _hideout_exit: Vector2i

@onready var board: GridBoard = $Board
@onready var player: GridActor = $Player
@onready var switch: ColorSwitch = $ColorSwitch
@onready var npc: DialogueNPC = $CardArtist
@onready var camera := $Camera
@onready var hud: CanvasLayer = $HUD
@onready var status: Label = $HUD/Panel/Margin/Rows/Status
@onready var dialogue: DialoguePanel = $DialogueLayer/DialoguePanel


func _ready() -> void:
	player.place_at(board.player_start)
	goblins.assign($Goblins.get_children())
	while goblins.size() < board.goblin_starts.size():
		var added := goblins[0].duplicate() as GridGoblin
		$Goblins.add_child(added)
		goblins.append(added)
	while goblins.size() > board.goblin_starts.size():
		var removed := goblins.pop_back() as GridGoblin
		removed.queue_free()
	for index in range(goblins.size()):
		if index >= 3 or not goblins[index].patrol_zone.has_point(board.goblin_starts[index]):
			goblins[index].patrol_zone = board.bounds
		goblins[index].place_at(board.goblin_starts[index])
		goblins[index].prepare(board)
	for cell in board.hideout_cells:
		var hideout := GridHideout.new()
		hideout.place_at(cell)
		$Hideouts.add_child(hideout)
		hideouts[cell] = hideout
	for index in range(board.switch_cells.size()):
		var item := switch if index == 0 else switch.duplicate() as ColorSwitch
		if index > 0:
			add_child(item)
		item.position = GridBoard.center_of(board.switch_cells[index])
		switches[board.switch_cells[index]] = item
	switch.visible = not switches.is_empty()
	npc.position = GridBoard.center_of(board.npc_cell)
	camera.start_at(player.position, Vector2(board.bounds.size) * GridBoard.TILE_SIZE)
	dialogue.visibility_changed.connect(_update_hud_visibility)
	$HUD/Panel/Margin/Rows/Controls.text = "WASD / стрелки — шаг   Shift + направление — рывок   E — действие   Пробел — ждать   R — заново"
	_update_status()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo or dialogue.visible:
		return
	if key.physical_keycode == KEY_R:
		get_tree().reload_current_scene()
		return
	if caught:
		return
	match key.physical_keycode:
		KEY_W, KEY_UP:
			_try_move(Vector2i.UP, key.shift_pressed)
		KEY_D, KEY_RIGHT:
			_try_move(Vector2i.RIGHT, key.shift_pressed)
		KEY_S, KEY_DOWN:
			_try_move(Vector2i.DOWN, key.shift_pressed)
		KEY_A, KEY_LEFT:
			_try_move(Vector2i.LEFT, key.shift_pressed)
		KEY_E:
			_try_interact()
		KEY_SPACE:
			_advance_turn(false)


func _try_move(direction: Vector2i, dash_requested := false) -> void:
	if active_hideout != null:
		return
	player.face(direction)
	var next_cell := player.cell + direction
	if dash_requested:
		_try_dash(direction)
		return
	if _has_goblin(next_cell):
		_catch_player()
		return
	if board.is_walkable(next_cell) and not _has_goblin(next_cell):
		player.move_to(next_cell)
		dash_steps_left = maxi(0, dash_steps_left - 1)
		_advance_turn(true)
	else:
		_advance_turn(false)


func _try_dash(direction: Vector2i) -> void:
	if dash_steps_left > 0:
		return
	var first := player.cell + direction
	var second := first + direction
	if _has_goblin(first):
		_catch_player()
		return
	if not board.is_walkable(first):
		return
	if _has_goblin(second):
		_catch_player()
		return
	if not board.is_walkable(second):
		return
	player.move_to(second)
	dash_steps_left = DASH_RECHARGE_STEPS
	_advance_turn(true)


func _touches_goblin(cell: Vector2i) -> bool:
	for goblin in goblins:
		var delta := (goblin.cell - cell).abs()
		if delta.x + delta.y <= 1:
			return true
	return false


func _catch_player() -> void:
	caught = true
	_update_status()


func _try_interact() -> void:
	if active_hideout != null:
		_exit_hideout()
		return
	var target := player.cell + player.facing
	if hideouts.has(target):
		_enter_hideout(hideouts[target])
	elif switches.has(target):
		switches[target].interact()
		_advance_turn(false)
	elif target == board.npc_cell:
		npc.interact(dialogue)


func _enter_hideout(hideout: GridHideout) -> void:
	_hideout_exit = player.cell
	active_hideout = hideout
	hideout.set_occupied(true)
	player.move_to(hideout.cell)
	player.hide()
	_advance_turn(false)


func _exit_hideout() -> void:
	if _has_goblin(_hideout_exit):
		_catch_player()
		return
	active_hideout.set_occupied(false)
	active_hideout = null
	player.move_to(_hideout_exit)
	player.show()
	_advance_turn(true)


func _has_goblin(cell: Vector2i) -> bool:
	for goblin in goblins:
		if goblin.cell == cell:
			return true
	return false


func _advance_turn(player_moved := true) -> void:
	turns += 1
	var player_facing := player.facing if player_moved else Vector2i.ZERO
	var occupied: Array[Vector2i] = []
	for goblin in goblins:
		occupied.append(goblin.cell)
	var player_hidden := active_hideout != null
	if not player_hidden and _touches_goblin(player.cell):
		_catch_player()
		camera.follow(player.position)
		return
	for goblin in goblins:
		occupied.erase(goblin.cell)
		board.set_occupied_cells(occupied)
		goblin.take_turn(player.cell, board, player_moved, player_facing, player_hidden)
		occupied.append(goblin.cell)
		if not player_hidden and _touches_goblin(player.cell):
			caught = true
			break
	board.set_occupied_cells([])
	camera.follow(player.position)
	_update_status()


func _update_hud_visibility() -> void:
	hud.visible = not dialogue.visible


func _update_status() -> void:
	var alerted := 0
	for goblin in goblins:
		if goblin.is_alerted():
			alerted += 1
	var state := "Гоблины настороже: %d/%d" % [alerted, goblins.size()]
	if caught:
		state = "Тебя поймали! Нажми R"
	elif active_hideout != null:
		state = (
			"Выход занят · Пробел — ждать" if _has_goblin(_hideout_exit)
			else "В укрытии · E — выйти · Пробел — ждать"
		)
	var dash_state := "готов" if dash_steps_left == 0 else "шагов: %d" % dash_steps_left
	status.text = "Ход %d  ·  Рывок: %s  ·  %s" % [turns, dash_state, state]
