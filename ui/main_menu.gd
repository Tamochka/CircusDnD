extends Control

const VolumeSettings = preload("res://ui/volume_settings.gd")
const KeyBindings = preload("res://gameplay/input_bindings.gd")
const UserMaps = preload("res://gameplay/user_maps.gd")

var content: VBoxContainer
var rebinding_action := ""
var action_buttons: Dictionary = {}
var _bg_tween: Tween
var _inside_circus := false
var _transitioning := false
var _maps_note: Button
var _maps_pin: Label
var _map_import_dialog: FileDialog
var _map_status: Label
var _esc_target: Callable
var _last_act := ""

# Заставка: эскиз цирка в серо-красной гамме, меню — на пустой табличке справа.
const SPLASH := "res://assets/menu/circus_splash.png"
# Зум фона в сторону таблички, чтобы подменю помещалось на ней:
# точка опоры подобрана так, что табличка встаёт в центр экрана.
const POSTER_PIVOT := Vector2(1274, 553)
const POSTER_ZOOM := 2.85
const POSTER_RECT := Rect2(880, 393, 343, 184)
const CONTENT_INSET := Vector2(36, 14)
# Вход в арену (центр круглого шатра) — сюда «влетаем» в цирк.
const ENTRANCE := Vector2(507, 380)
const INK := Color("2a2a2e")
const INK_MUTED := Color("5e5e64")

const LEVEL_NAMES := ["Кукла", "Бэппи", "Фокусница", "Тест механик", "Сюрприз для клоуна"]
const LEVEL_SCENES := [
	"res://scenes/levels/doll.tscn",
	"res://scenes/levels/beppi.tscn",
	"res://scenes/levels/magician.tscn",
	"res://scenes/levels/test_mechanics.tscn",
	"res://scenes/levels/campaign/beppi_surprise.tscn",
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


## Пункт «Финал» в «Вне программы» — не уровень, а сюжетная цепочка.
const FINALE_ENTRY := "finale"


func _ready() -> void:
	KeyBindings.refresh()
	var sound := get_node_or_null("/root/Sound")
	if sound != null:
		sound.play_menu()
	resized.connect(_fit_front)
	_fit_front()
	_show_main()


func _input(event: InputEvent) -> void:
	if _note_reader != null:
		if (event is InputEventKey or event is InputEventMouseButton) and event.pressed and not event.is_echo():
			_note_reader.queue_free()
			_note_reader = null
			get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey:
		return
	if rebinding_action.is_empty():
		if _inside_circus and not _transitioning and event.pressed and event.physical_keycode == KEY_ESCAPE:
			(_esc_target if _esc_target.is_valid() else _show_main).call()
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


const UNLOCK_CODE := "gamejam"


## Код сверяем без регистра, пробелов и дефисов: «Game Jam», «game-jam» — тоже.
static func unlock_code_ok(text: String) -> bool:
	return text.to_lower().replace(" ", "").replace("-", "").replace("_", "") == UNLOCK_CODE


func _unlock_all(text: String, field: LineEdit) -> void:
	if not unlock_code_ok(text):
		field.text = ""
		field.placeholder_text = "Неверный код"
		return
	Campaign.set_flag("unlock_all", 1)
	call_deferred("_show_options")


func _clear_content() -> void:
	var invitation: Control = $Front/Invitation
	if content == invitation:
		invitation.hide()
	elif content != null:
		content.hide()
		content.queue_free()
	content = null
	if _maps_note != null:
		_maps_note.queue_free()
		_maps_note = null
	if _maps_pin != null:
		_maps_pin.queue_free()
		_maps_pin = null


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
		heading.text = title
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
	content.add_theme_constant_override("separation", 6)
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
	button.custom_minimum_size = Vector2(300, 39 if _inside_circus else 44)
	button.add_theme_font_size_override("font_size", 21 if _inside_circus else 24)
	button.pressed.connect(callback)
	return button


func _show_main() -> void:
	if _transitioning:
		return
	if _inside_circus:
		_fly_out_of_circus()
		return
	if content != null and content != $Front/Invitation:
		_transitioning = true
		var submenu := content
		_bg_tween = create_tween()
		_bg_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_bg_tween.tween_property(submenu, "modulate:a", 0.0, 0.18)
		_bg_tween.parallel().tween_property($Front/Illustration, "scale", Vector2.ONE, 0.35)
		await _bg_tween.finished
		_transitioning = false
	_clear_content()
	var art: TextureRect = $Front/Illustration
	art.texture = load(SPLASH)
	art.scale = Vector2.ONE
	art.position = Vector2.ZERO
	art.pivot_offset = Vector2.ZERO
	$Front/Invitation.show()
	content = $Front/Invitation
	$Accent.hide()
	$Front/Invitation/Play.grab_focus()


func _fly_out_of_circus() -> void:
	if _transitioning:
		return
	_transitioning = true
	_clear_content()
	var art: TextureRect = $Front/Illustration
	var fade: ColorRect = $Front/Transition
	var entrance := ENTRANCE
	fade.show()
	fade.color = Color(1.0, 0.96, 0.86, 0.0)

	_bg_tween = create_tween()
	_bg_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_bg_tween.tween_property(art, "scale", Vector2(2.2, 2.2), 0.3)
	_bg_tween.parallel().tween_property(fade, "color:a", 1.0, 0.3)
	await _bg_tween.finished

	_inside_circus = false
	art.texture = load(SPLASH)
	art.pivot_offset = entrance
	art.position = Vector2(640, 360) - entrance
	art.scale = Vector2(2.2, 2.2)
	$Front/Invitation.show()

	_bg_tween = create_tween()
	_bg_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_bg_tween.tween_property(art, "scale", Vector2.ONE, 0.9)
	_bg_tween.parallel().tween_property(art, "position", Vector2.ZERO, 0.9)
	_bg_tween.parallel().tween_property(fade, "color:a", 0.0, 0.75)
	await _bg_tween.finished

	art.pivot_offset = Vector2.ZERO
	fade.hide()
	_transitioning = false
	content = $Front/Invitation
	$Accent.hide()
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
	var entrance := ENTRANCE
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


const PROLOGUE := "res://ui/prologue.tscn"
const NotesData = preload("res://gameplay/notes.gd")
const ChamberLevel = preload("res://gameplay/chamber_level.gd")
var _note_reader: CanvasLayer


func _notes_found() -> int:
	return NotesData.NOTES.filter(func(n): return Campaign.has_note(n.id)).size()


## Собранные записки; ненайденные — закрытой строкой.
func _show_notes() -> void:
	_esc_target = _show_levels
	var shell := _make_shell("ЗАПИСКИ")
	# Записок много: две колонки в прокрутке, чтобы не вылезать за афишу.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, maxf(160.0, shell.size.y - 130.0))
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	var first: Button
	for entry in NotesData.NOTES:
		var found := Campaign.has_note(entry.id)
		var button := _button(entry.title if found else "— не найдена —", _read_note.bind(entry.id))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not found:
			button.disabled = true
			button.focus_mode = Control.FOCUS_NONE
		elif first == null:
			first = button
		button.custom_minimum_size.x = 0
		button.add_theme_font_size_override("font_size", 18)
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		grid.add_child(button)
	var back := _button("Назад", _show_levels)
	shell.add_child(back)
	(first if first != null else back).grab_focus()


func _read_note(id: String) -> void:
	_note_reader = ChamberLevel.show_note_panel(self, NotesData.find(id))


func _show_levels() -> void:
	if not _inside_circus and int(Campaign.get_flag("prologue_seen", 0)) == 0 and not Campaign.is_completed("doll_1"):
		get_tree().change_scene_to_file(PROLOGUE)
		return
	if not _inside_circus:
		_fly_into_circus()
		return
	_esc_target = _show_main
	var shell := _make_shell("РАСПИСАНИЕ ВЫСТУПЛЕНИЙ")
	var first: Button
	var column: Array[Button] = []
	# Пролог — всегда первой строкой афиши.
	var prologue := _button("Пролог", func(): get_tree().change_scene_to_file(PROLOGUE))
	prologue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell.add_child(prologue)
	column.append(prologue)
	for group in _level_groups():
		var unlocked := false
		for entry in group.levels:
			unlocked = unlocked or not entry.get("locked", false)
		var act := _button(group.title, _show_act.bind(group.title))
		act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shell.add_child(act)
		if not unlocked:
			act.text = group.title + "   — закрыто —"
			act.disabled = true
			act.focus_mode = Control.FOCUS_NONE
			continue
		column.append(act)
		if first == null or group.title == _last_act:
			first = act
	# Keep the poster focused on performances; custom maps live on a small pinned note beside it.
	var pinned_maps := _make_pinned_maps_note()
	$Front.add_child(pinned_maps)
	$Front.move_child(_maps_pin, $Front.get_child_count() - 1)
	var notes := _button("Записки  %d/%d" % [_notes_found(), NotesData.NOTES.size()], _show_notes)
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell.add_child(notes)
	column.append(notes)
	var back := _button("Назад", _show_main)
	shell.add_child(back)
	column.append(back)
	# Вверх/вниз — по столбцу актов, вправо — записка «Свои карты».
	for i in column.size():
		var button := column[i]
		var above := column[(i - 1 + column.size()) % column.size()]
		var below := column[(i + 1) % column.size()]
		button.focus_neighbor_top = button.get_path_to(above)
		button.focus_neighbor_bottom = button.get_path_to(below)
		button.focus_previous = button.get_path_to(above)
		button.focus_next = button.get_path_to(below)
		button.focus_neighbor_right = button.get_path_to(pinned_maps)
	var home: Button = first if first != null else back
	for side in ["focus_neighbor_left", "focus_neighbor_top", "focus_neighbor_bottom", "focus_previous", "focus_next"]:
		pinned_maps.set(side, pinned_maps.get_path_to(home))
	home.grab_focus()


## Уровни одного акта; стрелки/WASD листают, Esc — назад к актам.
func _show_act(title: String) -> void:
	_last_act = title
	_esc_target = _show_levels
	var group: Dictionary = {}
	for candidate in _level_groups():
		if candidate.title == title:
			group = candidate
	var shell := _make_shell(title.to_upper())
	var level_scroll := ScrollContainer.new()
	level_scroll.custom_minimum_size = Vector2(0, 200)
	level_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	level_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	level_scroll.follow_focus = true
	shell.add_child(level_scroll)
	var level_list := VBoxContainer.new()
	level_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_list.add_theme_constant_override("separation", 2)
	level_scroll.add_child(level_list)
	var focus: Button
	for entry in group.get("levels", []):
		var level := _button(entry.name, _open_level_path.bind(entry.path))
		level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		level_list.add_child(level)
		if entry.get("locked", false):
			level.disabled = true
			level.focus_mode = Control.FOCUS_NONE
			continue
		# Фокус на последнем открытом — с него обычно продолжают.
		focus = level
	var back := _button("Назад", _show_levels)
	shell.add_child(back)
	(focus if focus != null else back).grab_focus()
	_wrap_column(level_list.get_children().filter(func(b): return b.focus_mode != Control.FOCUS_NONE) + [back])


func _wrap_column(buttons: Array) -> void:
	for i in buttons.size():
		var button: Control = buttons[i]
		var above: Control = buttons[(i - 1 + buttons.size()) % buttons.size()]
		var below: Control = buttons[(i + 1) % buttons.size()]
		button.focus_neighbor_top = button.get_path_to(above)
		button.focus_neighbor_bottom = button.get_path_to(below)
		button.focus_neighbor_left = button.get_path()
		button.focus_neighbor_right = button.get_path()


func _level_groups() -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	for entry in _level_entries():
		if entry.has("header"):
			groups.append({"title": entry.header, "levels": []})
		elif not groups.is_empty():
			groups[-1].levels.append(entry)
	return groups


func _make_pinned_maps_note() -> Button:
	var note := Button.new()
	note.text = "Свои\nкарты"
	note.position = Vector2(906, 292)
	note.size = Vector2(118, 72)
	note.rotation = deg_to_rad(2.0)
	note.custom_minimum_size = note.size
	note.add_theme_font_size_override("font_size", 19)
	note.add_theme_color_override("font_color", Color("503a2b"))
	note.add_theme_color_override("font_hover_color", Color("6a2028"))
	note.add_theme_color_override("font_pressed_color", Color("6a2028"))
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("e6d2a8")
	paper.border_color = Color("8e6b47")
	paper.set_border_width_all(1)
	paper.shadow_color = Color(0.04, 0.02, 0.02, 0.42)
	paper.shadow_size = 5
	note.add_theme_stylebox_override("normal", paper)
	var hover := paper.duplicate() as StyleBoxFlat
	hover.bg_color = Color("f0dfb9")
	note.add_theme_stylebox_override("hover", hover)
	note.add_theme_stylebox_override("focus", hover)
	note.add_theme_stylebox_override("pressed", paper)
	note.pressed.connect(_show_user_maps)
	_maps_note = note
	var pin := Label.new()
	pin.text = "●"
	pin.position = Vector2(955, 281)
	pin.add_theme_font_size_override("font_size", 15)
	pin.add_theme_color_override("font_color", Color("8d3033"))
	pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_maps_pin = pin
	$Front.add_child(pin)
	return note


func _open_level(index: int) -> void:
	get_tree().change_scene_to_file(LEVEL_SCENES[index])


func _level_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var segment := ""
	for level in Campaign.all_levels():
		if level.segment != segment:
			segment = level.segment
			var title: String = level.segment_title
			entries.append({"header": title})
		var unlocked := Campaign.is_unlocked(level.id)
		var label: String = level.name if unlocked else "— закрыто —"
		var best := Campaign.best_turns(level.id)
		if best >= 0:
			label += "   ✓ %d х." % best
		entries.append({"name": label, "path": level.path, "locked": not unlocked})
	# «Вне программы» — только после полного прохождения кампании.
	if not Campaign.extras_open():
		return entries
	entries.append({"header": "Вне программы"})
	# Финал целиком: возвращение Дракона → фокус с картами → колесо.
	entries.append({"name": "Финал", "path": FINALE_ENTRY})
	for index in range(LEVEL_SCENES.size()):
		entries.append({"name": LEVEL_NAMES[index], "path": LEVEL_SCENES[index]})
	var directory := DirAccess.open("res://scenes/levels")
	if directory == null:
		return entries
	for filename in directory.get_files():
		if not filename.ends_with(".tscn"):
			continue
		var path := "res://scenes/levels".path_join(filename)
		if path in LEVEL_SCENES:
			continue
		entries.append({"name": filename.get_basename().replace("_", " ").capitalize(), "path": path})
	return entries


func _open_level_path(path: String) -> void:
	if path == FINALE_ENTRY:
		preload("res://ui/story_scene.gd").play(get_tree(), Campaign.FINALE, "")
		return
	get_tree().change_scene_to_file(path)


func _show_user_maps() -> void:
	var shell := _make_shell("СВОИ КАРТЫ")
	shell.position = Vector2(365, 222)
	shell.size = Vector2(550, 308)
	shell.alignment = BoxContainer.ALIGNMENT_BEGIN
	shell.add_theme_constant_override("separation", 6)
	var heading := shell.get_child(0) as Label
	if heading != null:
		heading.add_theme_font_size_override("font_size", 24)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 160)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shell.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 3)
	scroll.add_child(list)
	var maps := _user_map_paths()
	if maps.is_empty():
		var empty := Label.new()
		empty.text = "Пока пусто. Создай первую карту."
		empty.custom_minimum_size.y = 150
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_color_override("font_color", INK_MUTED)
		list.add_child(empty)
	for path in maps:
		var map_button := _button(path.get_file().get_basename().replace("_", " "), _open_user_map.bind(path))
		map_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_child(map_button)
	_map_status = Label.new()
	_map_status.add_theme_color_override("font_color", INK_MUTED)
	_map_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_map_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shell.add_child(_map_status)
	var import_button := _button("Импортировать карту", _choose_map_import)
	var create := _button("Создать карту", _open_map_editor)
	create.add_theme_stylebox_override("normal", _maps_paper_style())
	_esc_target = _show_levels
	var back := _button("Назад", _show_levels)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 8)
	shell.add_child(actions)
	for button in [import_button, create, back]:
		button.custom_minimum_size = Vector2(168, 38)
		button.add_theme_font_size_override("font_size", 16)
		actions.add_child(button)
	create.grab_focus()


func _user_map_paths() -> Array[String]:
	return UserMaps.paths()


func _open_user_map(path: String) -> void:
	var packed := UserMaps.playable(path)
	if packed == null:
		_map_status.text = "Не удалось прочитать карту."
		return
	var error := get_tree().change_scene_to_packed(packed)
	if error != OK:
		_map_status.text = "Не удалось запустить карту: " + error_string(error)


func _choose_map_import() -> void:
	if _map_import_dialog == null:
		_map_import_dialog = FileDialog.new()
		_map_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_map_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_map_import_dialog.add_filter("*.circusmap", "Карты CircusDnD")
		_map_import_dialog.file_selected.connect(_import_user_map)
		add_child(_map_import_dialog)
	_map_import_dialog.popup_centered_ratio(0.7)


func _import_user_map(source: String) -> void:
	if UserMaps.read_map(source).is_empty():
		_map_status.text = "Не удалось прочитать файл карты."
		return
	var error := UserMaps.ensure_directory()
	if error != OK:
		_map_status.text = "Не удалось создать папку рядом с игрой: " + error_string(error)
		return
	var target := UserMaps.directory().path_join(source.get_file())
	if FileAccess.file_exists(target):
		_map_status.text = "Карта с таким именем уже существует."
		return
	error = DirAccess.copy_absolute(source, target)
	if error != OK:
		_map_status.text = "Не удалось импортировать карту: " + error_string(error)
		return
	_show_user_maps()
	_map_status.text = "Карта импортирована."


func _open_map_editor() -> void:
	get_tree().change_scene_to_file("res://tools/map_editor.tscn")


func _maps_paper_style() -> StyleBoxFlat:
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("e6d2a8")
	paper.border_color = Color("8e6b47")
	paper.set_border_width_all(1)
	return paper


func _show_options() -> void:
	var shell := _make_shell("НАСТРОЙКИ")
	var music := VolumeSettings.add_sliders(shell, INK, INK_MUTED, minf(620.0, shell.size.x))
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
	var unlocked := int(Campaign.get_flag("unlock_all", 0)) == 1
	if unlocked:
		var done := Label.new()
		done.text = "Все уровни открыты"
		done.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		done.add_theme_color_override("font_color", INK_MUTED)
		shell.add_child(done)
	else:
		# Все уровни — только по коду.
		var code := LineEdit.new()
		code.placeholder_text = "Код доступа"
		code.alignment = HORIZONTAL_ALIGNMENT_CENTER
		code.custom_minimum_size = Vector2(0, 36)
		code.text_submitted.connect(func(text: String) -> void: _unlock_all(text, code))
		shell.add_child(code)
	shell.add_child(_button("Назад", _show_main))
	music.grab_focus()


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
