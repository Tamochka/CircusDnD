extends "res://gameplay/playground.gd"

const VolumeSettings = preload("res://ui/volume_settings.gd")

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
	if _pause_layer != null:
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
			_close_pause()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE and not dialogue.visible:
		_open_pause()
		get_viewport().set_input_as_handled()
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


var _pause_layer: CanvasLayer
var _pause_box: VBoxContainer


func _open_pause() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.layer = 30
	add_child(_pause_layer)
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.01, 0.03, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("2a1216f0")
	style.border_color = Color("c9a45c")
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	_pause_box = VBoxContainer.new()
	_pause_box.custom_minimum_size = Vector2(460, 0)
	_pause_box.add_theme_constant_override("separation", 12)
	panel.add_child(_pause_box)
	_show_pause_main()


func _close_pause() -> void:
	if _pause_layer != null:
		_pause_layer.queue_free()
		_pause_layer = null


func _pause_clear(title: String) -> void:
	for child in _pause_box.get_children():
		child.queue_free()
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_color", Color("f3d79a"))
	_pause_box.add_child(label)


func _pause_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 46)
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(callback)
	_pause_box.add_child(button)
	return button


func _pause_text(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color("f4dfbd"))
	_pause_box.add_child(label)


func _show_pause_main() -> void:
	_pause_clear("ПАУЗА")
	_pause_button("Продолжить", _close_pause).grab_focus.call_deferred()
	_pause_button("Настройки", _show_pause_settings)
	_pause_button("Подсказка", _show_pause_hint)
	_pause_button("Меню", func(): get_tree().change_scene_to_file("res://ui/main_menu.tscn"))


func _show_pause_hint() -> void:
	_pause_clear("ПОДСКАЗКА")
	_show_objective()
	_pause_text(objective.text if not objective.text.is_empty() else "Найди выход.")
	_pause_button("Назад", _show_pause_main).grab_focus.call_deferred()


func _show_pause_settings() -> void:
	_pause_clear("НАСТРОЙКИ")
	VolumeSettings.add_sliders(_pause_box, Color("f4dfbd"), Color("a17e69"), _pause_box.custom_minimum_size.x)
	_pause_button("Анимация: %s" % ("быстрая" if KeyBindings.fast_mode else "плавная"), func():
		KeyBindings.toggle_fast_mode()
		_show_pause_settings.call_deferred()).grab_focus.call_deferred()
	_pause_button("Назад", _show_pause_main)
