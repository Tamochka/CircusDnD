extends "res://gameplay/playground.gd"

@export var item_name := ""
@export var search_hint := ""
@export var reminder: PackedStringArray
@export var acceptance: PackedStringArray
@export var reminder_emotions: PackedInt32Array
@export var acceptance_emotions: PackedInt32Array
@export var item_in_cabinet := false

var requested := false
var objective: Label
var quest_item_cells: Array[Vector2i] = []


func _ready() -> void:
	super()
	for goblin in goblins:
		goblin.body_texture = preload("res://assets/characters/goblin_jester.png")
	npc.visible = board.npc_cell != Vector2i(-1, -1)
	board.exit_open = not npc.visible
	if npc.visible and not item_name.is_empty():
		quest_item_cells.assign(board.items.duplicate())
		board.items.clear()
		board.queue_redraw()
	else:
		requested = true
	var rows := status.get_parent()
	inventory_label.reparent(rows, false)
	inventory_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	objective = Label.new()
	objective.visible = false
	objective.add_theme_color_override("font_color", Color("f4dfbd"))
	objective.add_theme_font_size_override("font_size", 17)
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective.custom_minimum_size.x = 500
	rows.add_child(objective)
	$HUD/Panel/Margin/Rows/Controls.text += "   Esc — меню"
	_show_objective()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE and not dialogue.visible:
		get_tree().change_scene_to_file("res://ui/main_menu.tscn")
		return
	super(event)


func _try_interact() -> void:
	var target := player.cell + player.facing
	if active_hideout == null and (target == board.exit_cell or player.cell == board.exit_cell):
		if board.exit_open:
			get_tree().change_scene_to_file("res://ui/main_menu.tscn")
		else:
			_show_objective("Выход заперт. ")
		return
	super()


func _talk_to_npc() -> void:
	if not requested:
		requested = true
		_reveal_quest_items()
	elif item_name in inventory:
		inventory.erase(item_name)
		board.exit_open = true
		board.queue_redraw()
		npc.lines = acceptance
		npc.emotion_by_line = acceptance_emotions
		_update_inventory()
	elif not board.exit_open:
		npc.lines = reminder
		npc.emotion_by_line = reminder_emotions
	super()
	_show_objective()


func _collect_item(cell: Vector2i) -> bool:
	if npc.visible and not requested:
		_show_objective()
		return false
	_store_item(cell, item_name)
	_show_objective()
	return true


func _reveal_quest_items() -> void:
	for cell in quest_item_cells:
		if cell not in board.items:
			board.items.append(cell)
	board.queue_redraw()


func _enter_hideout(hideout: GridHideout) -> void:
	super(hideout)
	if item_in_cabinet and requested:
		for direction in GridBoard.DIRECTIONS:
			var shelf := hideout.cell + direction
			if shelf in board.items:
				_collect_item(shelf)
				break


func _show_objective(prefix := "") -> void:
	var goal := ""
	if not npc.visible:
		goal = "Испытай реквизит. Выход рядом со стартом."
	elif board.exit_open:
		goal = "Дверь у начала пути открыта. Подойди и нажми %s." % OS.get_keycode_string(KeyBindings.key_for("interact"))
	elif item_name in inventory:
		goal = "В рюкзаке — %s. Отнеси находку обратно." % item_name
	elif requested:
		goal = search_hint
	else:
		goal = "%s ждёт у старта. Нажми %s рядом с персонажем." % [npc.display_name, OS.get_keycode_string(KeyBindings.key_for("interact"))]
	objective.text = prefix + goal
