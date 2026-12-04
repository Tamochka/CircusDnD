extends Control

const KeyBindings = preload("res://gameplay/input_bindings.gd")

var content: VBoxContainer
var rebinding_action := ""
var action_buttons: Dictionary = {}
var _bg_tween: Tween
var _inside_circus := false
var _transitioning := false

# Зум фона в сторону афиши, чтобы подменю помещалось на ней.
const POSTER_PIVOT := Vector2(1085, 365)
const POSTER_ZOOM := 1.5
const POSTER_RECT := Rect2(875, 170, 335, 430)
const CONTENT_INSET := Vector2(28, 18)
const INK := Color("42171f")
const INK_MUTED := Color("6d4a3e")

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
	{"id": "toggle_speed", "name": "Темп"},
]


func _ready() -> void:
	KeyBindings.refresh()
	resized.connect(_fit_front)
	_fit_front()
	_show_main()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	if rebinding_action.is_empty():
		if _inside_circus and not _transitioning and event.pressed and event.physical_keycode == KEY_ESCAPE:
			_show_main()
			get_viewport().set_input_as_handled()
			return
		var directions := {KEY_W: "ui_up", KEY_S: "ui_down", KEY_A: "ui_left", KEY_D: "ui_right"}
		if directions.has(event.physical_keycode):
			var navigation := InputEventAction.new()
			navigation.action = directions[event.physical_keycode]
			navigation.pressed = event.pressed
			get_viewport().set_input_as_handled()
			get_viewport().push_input(navigation, true)
		return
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
	var invitation: Control = $Front/Invitation
	if content == invitation:
		invitation.hide()
	elif content != null:
		content.hide()
		content.queue_free()
	content = null


func _poster_content_rect() -> Rect2:
	var top_left := POSTER_PIVOT + (POSTER_RECT.position - POSTER_PIVOT) * POSTER_ZOOM
	var size := POSTER_RECT.size * POSTER_ZOOM - CONTENT_INSET * 2.0
	return Rect2(top_left + CONTENT_INSET, size)


func _zoom_background(zoom_in: bool) -> void:
	var art: TextureRect = $Front/Illustration
	art.pivot_offset = POSTER_PIVOT
	if _bg_tween != null and _bg_tween.is_valid():
		_bg_tween.kill()
	var target := Vector2.ONE * (POSTER_ZOOM if zoom_in else 1.0)
	_bg_tween = create_tween()
	_bg_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_bg_tween.tween_property(art, "scale", target, 0.4)


func _make_shell(title: String) -> VBoxContainer:
	_clear_content()
	if _inside_circus:
		$Front/Invitation.hide()
		$Accent.hide()
		var art: TextureRect = $Front/Illustration
		art.texture = load("res://assets/menu/interior_schedule.png")
		art.scale = Vector2.ONE
		content = VBoxContainer.new()
		content.position = Vector2(365, 205)
		content.size = Vector2(550, 300)
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		content.add_theme_constant_override("separation", 3)
		content.theme = $Front/Invitation.theme
		$Front.add_child(content)
		var heading := Label.new()
		heading.text = "РАСПИСАНИЕ ВЫСТУПЛЕНИЙ"
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		heading.add_theme_font_size_override("font_size", 26)
		heading.add_theme_color_override("font_color", INK)
		content.add_child(heading)
		return content
	_zoom_background(true)
	$Accent.show()
	content = VBoxContainer.new()
	var area := _poster_content_rect()
	content.position = area.position
	content.size = area.size
	if title == "УПРАВЛЕНИЕ":
		content.position.y -= 50
		content.size.y += 100
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 12)
	content.theme = $Front/Invitation.theme
	$Front.add_child(content)
	var heading := Label.new()
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_theme_font_size_override("font_size", 36)
	heading.add_theme_color_override("font_color", INK)
	content.add_child(heading)
	content.modulate.a = 0.0
	var fade := content.create_tween()
	fade.tween_interval(0.1)
	fade.tween_property(content, "modulate:a", 1.0, 0.3)
	return content


func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(300, 39 if _inside_circus else 56)
	button.add_theme_font_size_override("font_size", 21 if _inside_circus else 24)
	button.pressed.connect(callback)
	return button


func _show_main() -> void:
	_inside_circus = false
	_transitioning = false
	_clear_content()
	var art: TextureRect = $Front/Illustration
	if _bg_tween != null and _bg_tween.is_valid():
		_bg_tween.kill()
	art.texture = load("res://assets/menu/underground_circus.png")
	art.scale = Vector2.ONE
	art.position = Vector2.ZERO
	art.pivot_offset = Vector2.ZERO
	$Front/Invitation.show()
	content = $Front/Invitation
	$Accent.hide()
	$Front/Invitation.show()
	$Front/Invitation/Play.grab_focus()


func _fit_front() -> void:
	var front: Control = $Front
	var factor := minf(size.x / front.size.x, size.y / front.size.y)
	front.scale = Vector2(factor, factor)
	front.position = (size - front.size * factor) / 2.0


func _quit_game() -> void:
	get_tree().quit()


func _fly_into_circus() -> void:
	if _transitioning:
		return
	_transitioning = true
	$Front/Invitation.hide()
	var art: TextureRect = $Front/Illustration
	# The lit doorway in the 1280×720 artwork; move it to the viewport centre.
	var entrance := Vector2(380, 535)
	art.pivot_offset = entrance
	var fade: ColorRect = $Front/Transition
	fade.show()
	fade.color = Color(1.0, 0.96, 0.86, 0.0)
	fade.color.a = 0.0
	_bg_tween = create_tween()
	_bg_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_bg_tween.tween_property(art, "scale", Vector2(2.2, 2.2), 0.9)
	_bg_tween.parallel().tween_property(art, "position", Vector2(640, 360) - entrance, 0.9)
	_bg_tween.parallel().tween_property(fade, "color:a", 1.0, 0.9)
	await _bg_tween.finished
	_inside_circus = true
	art.texture = load("res://assets/menu/interior_schedule.png")
	art.scale = Vector2.ONE
	art.position = Vector2.ZERO
	art.pivot_offset = Vector2.ZERO
	await get_tree().create_timer(0.18).timeout
	fade.color.a = 1.0
	_show_levels()
	_bg_tween = create_tween()
	_bg_tween.tween_property(fade, "color:a", 0.0, 0.45)
	await _bg_tween.finished
	fade.hide()
	_transitioning = false


func _show_levels() -> void:
	if not _inside_circus:
		_fly_into_circus()
		return
	var shell := _make_shell("РАСПИСАНИЕ ВЫСТУПЛЕНИЙ")
	var first: Button
	for index in range(LEVEL_NAMES.size()):
		var level := _button(LEVEL_NAMES[index], _open_level.bind(index))
		level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shell.add_child(level)
		if first == null:
			first = level
	shell.add_child(_button("Назад", _show_main))
	if first != null:
		first.grab_focus()


func _open_level(index: int) -> void:
	get_tree().change_scene_to_file(LEVEL_SCENES[index])


func _show_options() -> void:
	var shell := _make_shell("НАСТРОЙКИ")
	var music := Label.new()
	music.text = "Музыка — скоро"
	music.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	music.add_theme_font_size_override("font_size", 24)
	music.add_theme_color_override("font_color", INK_MUTED)
	shell.add_child(music)
	var sounds := Label.new()
	sounds.text = "Звуки — скоро"
	sounds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sounds.add_theme_font_size_override("font_size", 24)
	sounds.add_theme_color_override("font_color", INK_MUTED)
	shell.add_child(sounds)
	var speed := _button(_speed_label(), _toggle_fast_mode)
	shell.add_child(speed)
	var speed_hint := Label.new()
	speed_hint.text = "Быстрый режим отключает плавное движение по клеткам."
	speed_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speed_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	speed_hint.add_theme_color_override("font_color", INK_MUTED)
	shell.add_child(speed_hint)
	var rebind := _button("Управление", _show_keybinds)
	shell.add_child(rebind)
	shell.add_child(_button("Назад", _show_main))
	speed.grab_focus()


func _speed_label() -> String:
	return "Анимация: %s" % ("быстрая" if KeyBindings.fast_mode else "плавная")


func _toggle_fast_mode() -> void:
	KeyBindings.toggle_fast_mode()
	call_deferred("_show_options")


func _show_keybinds() -> void:
	var shell := _make_shell("УПРАВЛЕНИЕ")
	var hint := Label.new()
	hint.text = "Нажми действие, затем клавишу. Esc — отмена."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", INK_MUTED)
	shell.add_child(hint)
	action_buttons.clear()
	for action in ACTIONS:
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(1, 32)
		var name_label := Label.new()
		name_label.text = action.name
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.add_theme_color_override("font_color", INK)
		row.add_child(name_label)
		var button := _button("", _begin_rebind.bind(action.id))
		button.custom_minimum_size = Vector2(190, 32)
		button.add_theme_font_size_override("font_size", 19)
		row.add_child(button)
		action_buttons[action.id] = button
		shell.add_child(row)
	_update_action_buttons()
	shell.add_child(_button("Назад", _show_options))
	var first_button: Button = action_buttons.get(ACTIONS[0].id)
	if first_button != null:
		first_button.grab_focus()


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
