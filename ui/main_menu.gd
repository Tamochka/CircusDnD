extends Control

const KeyBindings = preload("res://gameplay/input_bindings.gd")

var content: VBoxContainer
var rebinding_action := ""
var action_buttons: Dictionary = {}

const LEVEL_NAMES := ["Кукла", "Бэппи", "Фокусница", "Тест механик"]
const LEVEL_SCENES := [
	"res://scenes/levels/doll.tscn",
	"res://scenes/levels/beppi.tscn",
	"res://scenes/levels/magician.tscn",
	"res://scenes/levels/test_mechanics.tscn",
]
const ACTIONS := [
	{"id": "move_up", "name": "Вверх"},
	{"id": "move_down", "name": "Вниз"},
	{"id": "move_left", "name": "Влево"},
	{"id": "move_right", "name": "Вправо"},
	{"id": "interact", "name": "Действие"},
	{"id": "wait", "name": "Ждать"},
	{"id": "restart", "name": "Заново"},
]


func _ready() -> void:
	KeyBindings.refresh()
	resized.connect(_fit_front)
	_fit_front()
	_show_main()


func _unhandled_key_input(event: InputEvent) -> void:
	if rebinding_action.is_empty() or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_ESCAPE:
		rebinding_action = ""
		_update_action_buttons()
		return
	if event.physical_keycode == KEY_SHIFT or event.physical_keycode == KEY_CTRL:
		return
	KeyBindings.set_key(rebinding_action, event.physical_keycode)
	rebinding_action = ""
	_update_action_buttons()
	get_viewport().set_input_as_handled()


func _clear_content() -> void:
	if content == $Front/Invitation:
		$Front.hide()
		$Accent.show()
	elif content != null:
		content.hide()
		content.queue_free()
	content = null


func _make_shell(title: String) -> VBoxContainer:
	_clear_content()
	content = VBoxContainer.new()
	content.position = Vector2(150, 92)
	content.size = Vector2(980, 540)
	content.add_theme_constant_override("separation", 18)
	add_child(content)
	var heading := Label.new()
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 52)
	heading.add_theme_color_override("font_color", Color("#f2d7c4"))
	content.add_child(heading)
	return content


func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(360, 56)
	button.add_theme_font_size_override("font_size", 24)
	button.pressed.connect(callback)
	return button


func _show_main() -> void:
	_clear_content()
	content = $Front/Invitation
	$Accent.hide()
	$Front.show()
	$Front/Invitation/Play.grab_focus()


func _fit_front() -> void:
	var front: Control = $Front
	var factor := minf(size.x / front.size.x, size.y / front.size.y)
	front.scale = Vector2(factor, factor)
	front.position = (size - front.size * factor) / 2.0


func _quit_game() -> void:
	get_tree().quit()


func _show_levels() -> void:
	var shell := _make_shell("ВЫБОР УРОВНЯ")
	for index in range(LEVEL_NAMES.size()):
		var level := _button(LEVEL_NAMES[index], _open_level.bind(index))
		level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shell.add_child(level)
	shell.add_child(_button("Назад", _show_main))


func _open_level(index: int) -> void:
	get_tree().change_scene_to_file(LEVEL_SCENES[index])


func _show_options() -> void:
	var shell := _make_shell("OPTION")
	var music := Label.new()
	music.text = "Музыка   —   [плейсхолдер]"
	music.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	music.add_theme_font_size_override("font_size", 24)
	music.add_theme_color_override("font_color", Color("#ded8df"))
	shell.add_child(music)
	var sounds := Label.new()
	sounds.text = "Звуки   —   [плейсхолдер]"
	sounds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sounds.add_theme_font_size_override("font_size", 24)
	sounds.add_theme_color_override("font_color", Color("#ded8df"))
	shell.add_child(sounds)
	shell.add_child(_button("Перебиндить кнопки", _show_keybinds))
	shell.add_child(_button("Назад", _show_main))


func _show_keybinds() -> void:
	var shell := _make_shell("ПЕРЕБИНД КНОПОК")
	var hint := Label.new()
	hint.text = "Нажми кнопку действия, затем нужную клавишу. Esc отменяет ожидание."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", Color("#aaa5b4"))
	shell.add_child(hint)
	action_buttons.clear()
	for action in ACTIONS:
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(1, 42)
		var name_label := Label.new()
		name_label.text = action.name
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(name_label)
		var button := _button("", _begin_rebind.bind(action.id))
		button.custom_minimum_size = Vector2(240, 42)
		row.add_child(button)
		action_buttons[action.id] = button
		shell.add_child(row)
	_update_action_buttons()
	shell.add_child(_button("Назад", _show_options))


func _begin_rebind(action: String) -> void:
	rebinding_action = action
	_update_action_buttons()


func _update_action_buttons() -> void:
	for action in ACTIONS:
		var button: Button = action_buttons.get(action.id)
		if button == null:
			continue
		if rebinding_action == action.id:
			button.text = "Нажми клавишу..."
		else:
			button.text = OS.get_keycode_string(KeyBindings.key_for(action.id))
